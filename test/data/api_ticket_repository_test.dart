import 'dart:convert';

import 'package:chatbot_mutiple_mobile/core/failure.dart';
import 'package:chatbot_mutiple_mobile/data/api_ticket_repository.dart';
import 'package:chatbot_mutiple_mobile/models/ticket.dart';
import 'package:chatbot_mutiple_mobile/repositories/ticket_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'fake_server.dart';

const _tickets = '/api/v1/tickets';
const _one = '$_tickets/phieu-1';
const _comments = '$_one/comments';
const _me = 'toi';

Map<String, Object?> _row([int n = 1]) => {
  'id': 'phieu-$n',
  'ticket_number': n,
  'display_number': 'TKT-$n',
  'title': 'Phiếu $n',
  'status': 'open',
  'priority': 'high',
  'tags': <String>[],
  'assignee_user_id': null,
  'assignee_name': null,
  'ai_state': 'human',
  'sla_due_at': '2026-01-01T03:00:00Z',
  'created_at': '2026-01-01T01:00:00Z',
  'updated_at': '2026-01-01T02:00:00Z',
};

Map<String, Object?> _activity(
  String id, {
  String type = 'comment',
  String? body,
  bool internal = true,
  Map<String, Object?> metadata = const {},
}) => {
  'id': id,
  'activity_type': type,
  'actor_type': 'user',
  'actor_user_id': _me,
  'actor_name': 'Tôi',
  'body': body,
  'is_internal': internal,
  'activity_metadata': metadata,
  'created_at': '2026-01-01T02:00:00Z',
};

Map<String, Object?> _detail(
  Map<String, Object?> ticket, {
  List<Object?> activities = const [],
  List<Object?> runs = const [],
  List<Object?> sessions = const [],
}) => {
  'ticket': ticket,
  'activities': activities,
  'runs': runs,
  'linked_session_ids': sessions,
  'can_notify_customer': sessions.isNotEmpty,
};

void main() {
  late Harness server;
  late ApiTicketRepository repo;

  setUp(() async {
    server = Harness();
    await server.signIn();
    repo = ApiTicketRepository(server.api);
  });

  void on(String path, Object? body, [int status = 200]) =>
      server.on(path, (_) => reply(status, jsonEncode(body)));

  void page(List<Object?> rows, {int? total}) => on(_tickets, {
    'tickets': rows,
    'pagination': {'total': total ?? rows.length},
  });

  const query = (
    group: TicketGroup.all,
    priority: null,
    owner: TicketOwner.anyone,
    search: '',
  );

  List<http.Request> writes(String path) => [
    for (final request in server.sentTo(path))
      if (request.method != 'GET') request,
  ];

  test('danh sách: tham số, dòng hỏng bị bỏ, còn trang', () async {
    page([
      _row(),
      {'id': 'hong'},
    ], total: 51);
    final result = await repo.fetchPage(
      (
        group: TicketGroup.done,
        priority: TicketPriority.urgent,
        owner: TicketOwner.mine,
        search: ' in ',
      ),
      currentUserId: _me,
      page: 2,
    );
    expect(server.requests.single.url.queryParameters, {
      'status': 'resolved,closed',
      'priority': 'urgent',
      'assignee_id': _me,
      'search': 'in',
      'sort': 'updated',
      'page': '2',
      'page_size': '25',
    });
    expect(result.total, 51);
    expect(result.hasMore, isTrue);
    final row = result.rows.single;
    expect(row.code, 'TKT-1');
    expect(row.priority, TicketPriority.high);
    expect(row.dueAt, DateTime.utc(2026, 1, 1, 3));

    await repo.fetchPage((
      group: TicketGroup.all,
      priority: null,
      owner: TicketOwner.nobody,
      search: ' ',
    ), currentUserId: _me);
    final sent = server.requests.last.url.queryParameters;
    expect(sent['unassigned'], 'true');
    expect(sent.keys, isNot(contains('status')));
    expect(sent.keys, isNot(contains('search')));
  });

  test('nhóm đang mở gồm cả phiếu chờ khách xác nhận', () async {
    page([]);
    await repo.fetchPage((
      group: TicketGroup.open,
      priority: null,
      owner: TicketOwner.anyone,
      search: '',
    ), currentUserId: _me);
    final status = server.requests.single.url.queryParameters['status']!;
    expect(status.split(','), hasLength(7));
    expect(status, contains('resolved_pending_confirmation'));
    expect(status, isNot(contains('closed')));
  });

  test('không đọc được dòng nào thì là lỗi, không phải trống', () async {
    page([
      {'id': 'hong'},
    ]);
    await expectLater(
      repo.fetchPage(query, currentUserId: _me),
      throwsA(isA<UnexpectedResponseFailure>()),
    );
  });

  test('chi tiết: bỏ phần hỏng, giá trị lạ không làm hỏng màn', () async {
    on(
      _one,
      _detail(
        {
          ..._row(),
          'status': 'loai-moi',
          'priority': 'loai-moi',
          'tags': ['a', 3, ' '],
          'assignee_user_id': 'binh',
          'assignee': {'id': 'binh', 'full_name': null, 'email': 'b@vidu.com'},
          'customer': {'id': 'k', 'full_name': 'Khách A', 'email': null},
          'original_title': 'Tên cũ',
          'resolution_outcome': 'fixed',
        },
        activities: [
          _activity('1', body: 'Chào', internal: false),
          {'thiếu': 'mã'},
          _activity('2', type: 'loai-moi'),
        ],
        runs: [
          {'run_type': 'investigation', 'status': 'budget_exceeded'},
        ],
        sessions: ['s1', null, 's2'],
      ),
    );
    final detail = await repo.fetch('phieu-1');
    final ticket = detail.ticket;
    expect(ticket.status, TicketStatus.unknown);
    expect(ticket.priority, TicketPriority.unknown);
    expect(ticket.tags, ['a']);
    expect(ticket.assigneeName, 'b@vidu.com');
    expect(ticket.customerName, 'Khách A');
    expect(ticket.outcome, TicketOutcome.fixed);
    expect(detail.activities, hasLength(2));
    expect(detail.activities.first.sentToCustomer, isTrue);
    expect(detail.activities.last.kind, TicketActivityKind.unknown);
    expect(detail.runs.single.status, TicketRunStatus.partial);
    expect(detail.sessionIds, ['s1', 's2']);
    expect(detail.canNotifyCustomer, isTrue);
  });

  test('số đếm và kết quả điều tra', () async {
    on('$_tickets/stats', {
      'open': 4,
      'awaiting_approval': 2,
      'sla_breaching': 1,
    });
    final stats = await repo.fetchStats();
    expect((stats.open, stats.awaitingApproval, stats.dueSoon), (4, 2, 1));
    on('$_one/investigation', {
      'run': null,
      'proposal': {'status': 'pending'},
      'rca': {'reviewed_at': '2026-01-01T02:00:00Z'},
    });
    final findings = await repo.fetchFindings('phieu-1');
    expect(findings.proposal, TicketProposalStatus.pending);
    expect(findings.hasCause && findings.causeReviewed, isTrue);
  });

  test('sửa: gửi đúng một trường, bỏ giao gửi null', () async {
    on(_one, _row());
    await repo.setStatus('phieu-1', TicketStatus.inProgress);
    await repo.setPriority('phieu-1', TicketPriority.low);
    await repo.assign('phieu-1', null);
    expect(
      [for (final r in writes(_one)) (r.method, r.body)],
      [
        ('PATCH', '{"status":"in_progress"}'),
        ('PATCH', '{"priority":"low"}'),
        ('PATCH', '{"assignee_user_id":null}'),
      ],
    );
  });

  test('sửa không rõ kết quả: đọc lại, không gửi lại', () async {
    var priority = 'high';
    var saves = true;
    server.on(_one, (request) {
      if (request.method == 'GET') {
        return reply(
          200,
          jsonEncode(_detail({..._row(), 'priority': priority})),
        );
      }
      if (saves) priority = 'low';
      return reply(502);
    });
    final ticket = await repo.setPriority('phieu-1', TicketPriority.low);
    expect(ticket.priority, TicketPriority.low);
    expect(writes(_one), hasLength(1));
    saves = false;
    await expectLater(
      repo.setPriority('phieu-1', TicketPriority.urgent),
      throwsA(isA<ServerFailure>()),
    );
    expect(writes(_one), hasLength(2));
  });

  test('máy chủ từ chối thì không đọc lại', () async {
    on(_one, {'detail': 'Illegal status transition'}, 400);
    await expectLater(
      repo.setStatus('phieu-1', TicketStatus.open),
      throwsA(isA<BadRequestFailure>()),
    );
    expect(server.requests, hasLength(1));
  });

  test('giải quyết và mở lại; lời nhắn trống thì không gửi', () async {
    on('$_one/resolve', _row());
    on('$_one/reopen', _row());
    await repo.resolve(
      'phieu-1',
      outcome: TicketOutcome.fixed,
      customerMessage: '',
    );
    await repo.resolve(
      'phieu-1',
      outcome: TicketOutcome.workaround,
      customerMessage: 'Xong rồi ạ',
    );
    await repo.reopen('phieu-1');
    expect(
      [for (final r in server.sentTo('$_one/resolve')) jsonDecode(r.body)],
      [
        {'outcome': 'fixed'},
        {'outcome': 'workaround', 'customer_message': 'Xong rồi ạ'},
      ],
    );
    expect(server.sentTo('$_one/reopen').single.body, '{}');
  });

  test(
    'giải quyết mất phản hồi: người khác vừa làm thì chưa phải xong',
    () async {
      server.on('$_one/resolve', (_) => reply(504));
      on(
        _one,
        _detail({
          ..._row(),
          'status': 'resolved_pending_confirmation',
          'resolution_outcome': 'fixed',
          'customer_resolution_message': 'Lời của đồng nghiệp',
        }),
      );
      Future<Ticket> resolve(String message) => repo.resolve(
        'phieu-1',
        outcome: TicketOutcome.fixed,
        customerMessage: message,
      );
      await expectLater(resolve('Lời của tôi'), throwsA(isA<ServerFailure>()));
      expect((await resolve('Lời của đồng nghiệp')).status.settled, isTrue);
    },
  );

  test(
    'bình luận mất phản hồi: chỉ nhận cái mới, đúng loại, của mình',
    () async {
      server.on(_comments, (_) => reply(502));
      final activities = [_activity('cu', body: 'Chào')];
      server.on(
        _one,
        (_) => reply(200, jsonEncode(_detail(_row(), activities: activities))),
      );
      Future<TicketActivity> send() => repo.addComment(
        'phieu-1',
        (body: 'Chào', internal: false),
        currentUserId: _me,
        knownIds: {'cu'},
      );
      await expectLater(send(), throwsA(isA<ServerFailure>()));
      activities.add(_activity('noi-bo', body: 'Chào'));
      await expectLater(send(), throwsA(isA<ServerFailure>()));
      activities.add(_activity('moi', body: 'Chào', internal: false));
      expect((await send()).id, 'moi');
      expect(jsonDecode(server.sentTo(_comments).last.body), {
        'body': 'Chào',
        'is_internal': false,
      });
      expect(server.sentTo(_comments), hasLength(3));
    },
  );

  test('phiếu và bản nháp của hội thoại', () async {
    on('$_tickets/by-session/s1', null);
    on('$_tickets/draft-from-session/s1', {
      'title': 'Hỏi giá',
      'description': 'Khách hỏi giá phòng',
    });
    expect(await repo.fetchBySession('s1'), isNull);
    expect((await repo.draftFromSession('s1')).title, 'Hỏi giá');
    on('$_tickets/by-session/s1', _row());
    expect((await repo.fetchBySession('s1'))?.id, 'phieu-1');
  });

  group('tạo', () {
    const draft = (
      title: 'Máy lạnh hỏng',
      description: '',
      priority: TicketPriority.medium,
      sessionId: 's1',
      customerEmail: null,
      customerName: null,
    );
    Map<String, Object?> mine(int n, {String? original}) => {
      ..._row(n),
      'title': original == null ? 'Máy lạnh hỏng' : 'AI viết lại',
      'original_title': original,
      'created_by_user_id': _me,
    };

    test('gửi đúng trường, trả phiếu mới', () async {
      on(_tickets, _detail(mine(8)), 201);
      final ticket = await repo.create(draft, currentUserId: _me, after: 7);
      expect(ticket.number, 8);
      expect(jsonDecode(server.requests.single.body), {
        'title': 'Máy lạnh hỏng',
        'priority': 'medium',
        'session_id': 's1',
      });
    });

    test('mất phản hồi: tìm trong phiếu mới hơn mốc, không gửi lại', () async {
      List<Object?> rows = [_row(7)];
      server.on(
        _tickets,
        (request) => request.method == 'POST'
            ? reply(502)
            : reply(
                200,
                jsonEncode({
                  'tickets': rows,
                  'pagination': {'total': rows.length},
                }),
              ),
      );
      expect(await repo.newestNumber(), 7);
      Future<Ticket> create() =>
          repo.create(draft, currentUserId: _me, after: 7);
      // Phiếu cũ trùng tên không được nhận nhầm.
      on('$_tickets/phieu-7', _detail(mine(7), sessions: ['s1']));
      await expectLater(create(), throwsA(isA<ServerFailure>()));
      expect(server.sentTo('$_tickets/phieu-7'), isEmpty);
      rows = [_row(9), _row(8), _row(7)];
      on('$_tickets/phieu-9', _detail(_row(9), sessions: ['s1']));
      on(
        '$_tickets/phieu-8',
        _detail(mine(8, original: 'Máy lạnh hỏng'), sessions: ['s1']),
      );
      expect((await create()).number, 8);
      expect(writes(_tickets), hasLength(2));
    });
  });
}
