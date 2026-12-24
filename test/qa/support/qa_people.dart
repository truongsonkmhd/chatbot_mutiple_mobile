import 'dart:convert';

import 'package:http/http.dart' as http;

import 'qa_server.dart';

const qaPeople = '/api/v1/people';
const qaPeopleStats = '$qaPeople/stats';

/// Phần khách hàng của server giả.
final class QaPeople {
  QaPeople(this.server) {
    server.people = _answer;
  }

  final QaServer server;

  /// false: gói dịch vụ không có phần này.
  bool allowed = true;

  /// Bản ghi đầy đủ như GET /people/{id}.
  final List<QaRow> people = [];

  QaRow add(
    int n, {
    String? name,
    String? phone,
    String? email,
    String stage = 'visitor',
    List<int> conversations = const [],
  }) {
    final at = server.clock
        .now()
        .toUtc()
        .subtract(Duration(minutes: n))
        .toIso8601String();
    final row = <String, Object?>{
      'id': 'khach-$n',
      'name': name,
      'email': email,
      'phone': phone,
      'lead_stage': stage,
      'qualified': false,
      'source': {'channel': 'web', 'page_url': null, 'via': null},
      'created_at': at,
      'last_activity': at,
      'captured_attributes': <String, Object?>{},
      'timeline': [
        {'stage': 'visitor', 'at': at},
      ],
      'conversations': [
        for (final id in conversations)
          {
            'session_id': 'hoi-thoai-$id',
            'agent_name': 'Bot',
            'status': 'open',
            'last_message': 'Tin cuối $id.',
            'created_at': at,
          },
      ],
    };
    people.add(row);
    return row;
  }

  static bool _identified(QaRow row) =>
      row['email'] != null || row['phone'] != null;

  static QaRow _detail(QaRow row) => {
    ...row,
    'identified': _identified(row),
    'is_anonymous': !_identified(row),
  };

  http.Response? _answer(http.Request request) {
    final path = request.url.path;
    if (!path.startsWith(qaPeople)) return null;
    final account = server.sessionOf(request)?.account;
    http.Response refuse(int status, String why) =>
        QaServer.json(status, {'detail': why});
    if (account == null) return refuse(401, 'Expired');
    if (!allowed || account.permissions.isEmpty) return refuse(403, 'Not here');
    if (path == qaPeople) return _list(request.url.queryParameters);
    if (path == qaPeopleStats) {
      int count(bool Function(QaRow row) test) => people.where(test).length;
      return QaServer.json(200, {
        'total_people': count(_identified),
        'anonymous': count((row) => !_identified(row)),
        'signed_in': 0,
        'new_leads_7d': count((row) => row['lead_stage'] == 'lead'),
        'customers': count((row) => row['lead_stage'] == 'customer'),
        'synced_to_crm': 0,
      });
    }
    final parts = path.split('/');
    final row = people.where((row) => row['id'] == parts[4]).firstOrNull;
    if (row == null) return refuse(404, 'Person not found');
    switch ((request.method, parts.elementAtOrNull(5))) {
      case ('GET', null):
        break;
      case ('PATCH', null):
        final body = jsonDecode(request.body) as QaRow;
        if (body.keys.any((key) => key != 'full_name' && key != 'phone')) {
          server.violations.add('sửa khách: $body');
        }
        if (body['phone'] case final String phone) {
          final number = phone.replaceAll(RegExp(r'[\s\-().]'), '');
          if (number.isNotEmpty &&
              !RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(number)) {
            return refuse(400, 'Use international format');
          }
          if (people.any((r) => r != row && r['phone'] == number)) {
            return refuse(400, 'That number already belongs to another person');
          }
          row['phone'] = number.isEmpty ? null : number;
        }
        if (body['full_name'] case final String name when name.isNotEmpty) {
          row['name'] = name;
        }
      case ('POST', 'mark-customer'):
        if (!_identified(row)) return refuse(400, 'Person is anonymous');
        row['lead_stage'] = 'customer';
      default:
        return refuse(405, 'Method not allowed');
    }
    return QaServer.json(200, _detail(row));
  }

  http.Response _list(Map<String, String> query) {
    final search = (query['search'] ?? '').toLowerCase();
    final page = int.parse(query['page'] ?? '1');
    final size = int.parse(query['page_size'] ?? '20');
    final rows = [
      for (final row in people)
        if (_identified(row) == (query['view'] == 'identified') &&
            query['view'] != 'signed_in' &&
            (query['stage'] ?? row['lead_stage']) == row['lead_stage'] &&
            '${row['name']} ${row['phone']}'.toLowerCase().contains(search))
          _detail(row),
    ];
    return QaServer.json(200, {
      'items': rows.skip((page - 1) * size).take(size).toList(),
      'total': rows.length,
      'page': page,
      'page_size': size,
    });
  }
}
