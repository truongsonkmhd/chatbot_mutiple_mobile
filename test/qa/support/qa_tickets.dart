import 'dart:convert';

import 'package:http/http.dart' as http;

import 'qa_server.dart';

const qaTickets = '/api/v1/tickets';

/// Phần phiếu hỗ trợ của server giả.
final class QaTickets {
  QaTickets(this.server) {
    server.tickets = _answer;
  }

  final QaServer server;

  /// false: gói dịch vụ không có phần này.
  bool allowed = true;
  final List<QaRow> tickets = [];
  final Map<Object?, List<QaRow>> activities = {};
  final Map<Object?, List<String>> sessions = {};
  final Map<Object?, List<QaRow>> runs = {};

  /// Chữ khách nhận được, theo thứ tự.
  final List<String> toCustomer = [];

  String get _now => server.clock.now().toUtc().toIso8601String();

  QaRow add({
    required String title,
    String status = 'open',
    String priority = 'medium',
    String? assigneeId,
    String? createdBy,
    String? description,
    List<String> conversations = const [],
  }) {
    final n = tickets.length + 1;
    final row = <String, Object?>{
      'id': 'phieu-$n',
      'ticket_number': n,
      'display_number': 'TKT-$n',
      'title': title,
      'original_title': title,
      'description': description,
      'status': status,
      'priority': priority,
      'tags': <String>[],
      'assignee_user_id': assigneeId,
      'ai_state': 'human',
      'sla_due_at': null,
      'created_by_user_id': createdBy,
      'created_at': _now,
      'updated_at': _now,
    };
    tickets.add(row);
    sessions[row['id']] = [...conversations];
    _log(row, 'status_change', null, body: 'Ticket created', to: 'open');
    return row;
  }

  QaRow _log(
    QaRow ticket,
    String type,
    QaAccount? actor, {
    String? body,
    bool internal = true,
    String? from,
    String? to,
    QaRow? metadata,
  }) {
    final list = activities.putIfAbsent(ticket['id'], () => []);
    final row = <String, Object?>{
      'id': '${ticket['id']}-${list.length}',
      'activity_type': type,
      'actor_type': actor == null ? 'system' : 'user',
      'actor_user_id': actor?.id,
      'actor_name': actor?.name,
      'body': body,
      'is_internal': internal,
      'activity_metadata': metadata ?? {'from': ?from, 'to': ?to},
      'created_at': _now,
    };
    list.add(row);
    return row;
  }

  bool _canNotify(QaRow row) => sessions[row['id']]!.isNotEmpty;

  QaRow _out(QaRow row) {
    final assignee = [
      server.an,
      server.binh,
    ].where((a) => a.id == row['assignee_user_id']).firstOrNull;
    return {
      ...row,
      'assignee_name': assignee?.name,
      'assignee': assignee == null
          ? null
          : {
              'id': assignee.id,
              'full_name': assignee.name,
              'email': assignee.email,
            },
      'customer': null,
    };
  }

  QaRow _detail(QaRow row) => {
    'ticket': _out(row),
    'activities': activities[row['id']],
    'runs': runs[row['id']] ?? const [],
    'linked_session_ids': sessions[row['id']],
    'possible_duplicates': const [],
    'can_notify_customer': _canNotify(row),
  };

  static const _settled = {'resolved_pending_confirmation', 'resolved'};

  http.Response? _answer(http.Request request) {
    final path = request.url.path;
    if (!path.startsWith(qaTickets)) return null;
    http.Response refuse(int status, String why) =>
        QaServer.json(status, {'detail': why});
    final account = server.sessionOf(request)?.account;
    if (account == null) return refuse(401, 'Expired');
    if (!allowed) return refuse(403, 'Not in plan');
    final manages = account.permissions.contains('manage_tickets');
    if (!manages && !account.permissions.contains('view_tickets')) {
      return refuse(403, 'Missing permission');
    }
    final body = request.body.isEmpty
        ? const <String, Object?>{}
        : jsonDecode(request.body) as QaRow;
    if (request.method != 'GET' && !manages && body['is_internal'] != true) {
      server.violations.add('${request.method} $path khi không có quyền');
      return refuse(403, 'Missing permission');
    }
    final parts = path.split('/').skip(4).toList();
    switch ((request.method, parts)) {
      case ('GET', []):
        return _list(request.url.queryParameters);
      case ('POST', []):
        final session = body['session_id'] as String?;
        final row = add(
          title: body['title']! as String,
          description: body['description'] as String?,
          priority: body['priority']! as String,
          createdBy: account.id,
          conversations: [?session],
        );
        if (session != null) toCustomer.add('Đã ghi nhận');
        return QaServer.json(201, _detail(row));
      case ('GET', ['stats']):
        int count(bool Function(Object? status) test) =>
            tickets.where((row) => test(row['status'])).length;
        return QaServer.json(200, {
          'open': count((s) => s != 'closed' && s != 'resolved'),
          'awaiting_approval': count((s) => s == 'awaiting_approval'),
          'sla_breaching': 0,
        });
      case ('GET', ['by-session', final id]):
        final row = tickets
            .where((row) => sessions[row['id']]!.contains(id))
            .firstOrNull;
        return QaServer.json(200, row == null ? null : _out(row));
      case ('GET', ['draft-from-session', final id]):
        return QaServer.json(200, {'title': 'Từ $id', 'description': 'Nháp'});
    }
    final row = tickets.where((row) => row['id'] == parts[0]).firstOrNull;
    if (row == null) return refuse(404, 'Ticket not found');
    final from = row['status'] as String;
    switch ((request.method, parts.elementAtOrNull(1))) {
      case ('GET', null):
        return QaServer.json(200, _detail(row));
      case ('GET', 'investigation'):
        return QaServer.json(200, {
          'run': null,
          'hypotheses': const [],
          'events': const [],
          'rca': null,
          'proposal': {'status': 'pending'},
        });
      case ('PATCH', null):
        if (body.length != 1) server.violations.add('sửa phiếu: $body');
        row.addAll(body);
        switch (body.keys.single) {
          case 'status':
            _log(
              row,
              'status_change',
              account,
              body: 'Status changed',
              from: from,
              to: body['status']! as String,
            );
          case 'assignee_user_id':
            _log(row, 'assignment', account, metadata: body);
        }
      case ('POST', 'comments'):
        final internal = body['is_internal']! as bool;
        if (!internal) toCustomer.add(body['body']! as String);
        return QaServer.json(
          201,
          _log(
            row,
            'comment',
            account,
            body: body['body'] as String?,
            internal: internal,
          ),
        );
      case ('POST', 'resolve'):
        row
          ..['status'] = 'resolved_pending_confirmation'
          ..['resolution_outcome'] = body['outcome']
          ..['customer_resolution_message'] = body['customer_message'];
        if (_canNotify(row)) {
          toCustomer.add(body['customer_message'] as String? ?? 'Mẫu');
        }
        _log(
          row,
          'status_change',
          account,
          from: from,
          to: 'resolved_pending_confirmation',
        );
      case ('POST', 'reopen'):
        if (!_settled.contains(from) && from != 'closed') {
          return refuse(400, 'Only resolved or closed tickets');
        }
        row['status'] = 'reopened';
        _log(row, 'reopened', account);
      default:
        return refuse(405, 'Method not allowed');
    }
    return QaServer.json(200, _out(row));
  }

  http.Response _list(Map<String, String> query) {
    final page = int.parse(query['page']!);
    final size = int.parse(query['page_size']!);
    final status = query['status']?.split(',');
    final rows = [
      for (final row in tickets.reversed)
        if ((status?.contains(row['status']) ?? true) &&
            (query['priority'] ?? row['priority']) == row['priority'] &&
            (query['assignee_id'] ?? row['assignee_user_id']) ==
                row['assignee_user_id'] &&
            (query['unassigned'] != 'true' ||
                row['assignee_user_id'] == null) &&
            '${row['title']} ${row['display_number']}'.toLowerCase().contains(
              (query['search'] ?? '').toLowerCase(),
            ))
          _out(row),
    ];
    return QaServer.json(200, {
      'tickets': rows.skip((page - 1) * size).take(size).toList(),
      'pagination': {
        'total': rows.length,
        'page': page,
        'page_size': size,
        'total_pages': (rows.length / size).ceil(),
      },
    });
  }
}
