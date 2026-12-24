import 'dart:convert';

import 'package:chatbot_mutiple_mobile/core/failure.dart';
import 'package:chatbot_mutiple_mobile/data/api_people_repository.dart';
import 'package:chatbot_mutiple_mobile/models/conversation.dart';
import 'package:chatbot_mutiple_mobile/models/person.dart';
import 'package:chatbot_mutiple_mobile/repositories/people_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_server.dart';

const _people = '/api/v1/people';
const _stats = '$_people/stats';
const _one = '$_people/khach-1';
const _mark = '$_one/mark-customer';

Map<String, Object?> _detail({
  String? name = 'Khách A',
  String? phone,
  String stage = 'lead',
}) => {
  'id': 'khach-1',
  'name': name,
  'phone': phone,
  'lead_stage': stage,
  'identified': true,
};

void main() {
  late Harness server;
  late ApiPeopleRepository repo;

  setUp(() async {
    server = Harness();
    await server.signIn();
    repo = ApiPeopleRepository(server.api);
  });

  void page(List<Object?> items, {int total = 1}) => server.on(
    _people,
    (_) => reply(200, jsonEncode({'items': items, 'total': total})),
  );

  test('danh sách: tham số, dòng hỏng bị bỏ, còn trang', () async {
    page([
      {
        'id': 'khach-1',
        'name': ' Khách A ',
        'email': null,
        'phone': '+84900000001',
        'lead_stage': 'lead',
        'qualified': true,
        'source': {'channel': 'web', 'page_url': 'https://vidu.com/gia'},
        'last_activity': '2026-01-01T02:00:00Z',
      },
      {'id': 'khach-2', 'lead_stage': 'loai-moi', 'source': null},
      {'name': 'thiếu mã'},
    ], total: 41);
    final result = await repo.fetchPage(
      const PeopleQuery(
        group: PeopleGroup.signedIn,
        stage: PersonStage.lead,
        search: ' lan ',
      ),
      page: 2,
    );
    expect(server.requests.single.url.queryParameters, {
      'view': 'signed_in',
      'stage': 'lead',
      'search': 'lan',
      'page': '2',
      'page_size': '20',
    });
    expect(result.hasMore, isTrue);
    expect(result.rows.map((row) => row.id), ['khach-1', 'khach-2']);
    final row = result.rows.first;
    expect(
      (row.name, row.phone, row.stage, row.qualified, row.source.pageUrl),
      (
        'Khách A',
        '+84900000001',
        PersonStage.lead,
        true,
        'https://vidu.com/gia',
      ),
    );
    expect(row.lastActivity, DateTime.utc(2026, 1, 1, 2));
    expect(result.rows.last.stage, PersonStage.unknown);
  });

  test('trang cuối, danh sách trống, và danh sách hỏng hết', () async {
    page([_detail()], total: 40);
    expect((await repo.fetchPage(const PeopleQuery(), page: 2)).hasMore, false);
    expect(server.requests.last.url.queryParameters, {
      'view': 'identified',
      'page': '2',
      'page_size': '20',
    });
    page([], total: 0);
    expect((await repo.fetchPage(const PeopleQuery())).rows, isEmpty);
    page([1, {}]);
    await expectLater(
      repo.fetchPage(const PeopleQuery()),
      throwsA(isA<UnexpectedResponseFailure>()),
    );
  });

  test('tìm số gõ kiểu trong nước thì bỏ số 0 đầu', () async {
    page([]);
    for (final (typed, sent) in [
      ('0900 000 001', '900000001'),
      ('0900.000', '900000'),
      ('+84 900', '+84 900'),
      ('00123', '00123'),
      ('09', '09'),
      ('0912 Lan', '0912 Lan'),
    ]) {
      await repo.fetchPage(PeopleQuery(search: typed));
      expect(server.requests.last.url.queryParameters['search'], sent);
    }
  });

  test('số tổng quan', () async {
    server.on(
      _stats,
      (_) => reply(
        200,
        '{"total_people":12,"anonymous":30,"signed_in":4,"new_leads_7d":3,'
        '"customers":5,"synced_to_crm":0}',
      ),
    );
    final stats = await repo.fetchStats();
    expect(
      [for (final group in PeopleGroup.values) stats.of(group)],
      [12, 30, 4],
    );
    expect((stats.newLeads, stats.customers), (3, 5));
  });

  test('chi tiết: đủ phần, mục hỏng bị bỏ', () async {
    server.on(
      _one,
      (_) => reply(
        200,
        jsonEncode({
          ..._detail(phone: '+84900000001'),
          'email': 'khach@example.com',
          'summary': 'Hỏi giá',
          'captured_attributes': {
            'company': 'Công ty A',
            'tags': ['x'],
          },
          'timeline': [
            {'stage': 'visitor', 'at': '2026-01-01T02:00:00Z'},
            {'stage': 'lead', 'at': 'hỏng'},
            'hỏng',
          ],
          'conversations': [
            {
              'session_id': 'hoi-thoai-1',
              'agent_name': 'Bot',
              'status': 'closed',
              'last_message': 'Cảm ơn',
              'created_at': '2026-01-01T02:00:00Z',
            },
            {'status': 'open'},
          ],
        }),
      ),
    );
    final person = await repo.fetch('khach-1');
    expect(person.identified, isTrue);
    expect(person.summary, 'Hỏi giá');
    expect(person.attributes.keys, ['company', 'tags']);
    expect(person.timeline.single.stage, PersonStage.visitor);
    expect(person.conversations.single.sessionId, 'hoi-thoai-1');
    expect(person.conversations.single.status, ConversationStatus.closed);
  });

  test('sửa: chỉ gửi phần đổi, số rỗng là xoá', () async {
    server.on(_one, (_) => reply(200, jsonEncode(_detail())));
    await repo.update('khach-1', fullName: 'Khách B');
    await repo.update('khach-1', phone: '');
    expect(server.requests.map((r) => (r.method, r.body)), [
      ('PATCH', '{"full_name":"Khách B"}'),
      ('PATCH', '{"phone":""}'),
    ]);
  });

  test('không rõ kết quả: đọc lại, không gửi lại', () async {
    var saved = _detail();
    server.on(_one, (request) {
      if (request.method == 'GET') return reply(200, jsonEncode(saved));
      saved = _detail(name: 'Khách B', phone: '+84900000002');
      return reply(502);
    });
    final person = await repo.update(
      'khach-1',
      fullName: 'Khách B',
      phone: '+84 900 000 002',
    );
    expect(person.name, 'Khách B');
    expect(server.requests.map((r) => r.method), ['PATCH', 'GET']);

    // Đọc lại chưa thấy đổi: giữ lỗi gốc.
    server.on(
      _one,
      (request) => request.method == 'GET'
          ? reply(200, jsonEncode(_detail()))
          : reply(502),
    );
    await expectLater(
      repo.update('khach-1', fullName: 'Khách C'),
      throwsA(isA<ServerFailure>()),
    );
    // Đọc lại cũng lỗi: vẫn là lỗi gốc.
    server.on(_one, (request) => reply(request.method == 'GET' ? 403 : 502));
    await expectLater(
      repo.update('khach-1', fullName: 'Khách C'),
      throwsA(isA<ServerFailure>()),
    );
  });

  test('bị từ chối thì báo ngay, không đọc lại', () async {
    server.on(_one, (_) => reply(400, '{"detail":"Bad"}'));
    await expectLater(
      repo.update('khach-1', phone: '+84900000001'),
      throwsA(isA<BadRequestFailure>()),
    );
    expect(server.requests, hasLength(1));
  });

  test('đánh dấu là khách, kể cả khi mất phản hồi', () async {
    server
      ..on(_mark, (_) => reply(200, jsonEncode(_detail(stage: 'customer'))))
      ..on(_one, (_) => reply(200, jsonEncode(_detail(stage: 'customer'))));
    expect((await repo.markCustomer('khach-1')).stage, PersonStage.customer);
    expect(server.requests.single.method, 'POST');
    server.on(_mark, (_) => reply(500));
    expect((await repo.markCustomer('khach-1')).stage, PersonStage.customer);
    expect(server.sentTo(_mark), hasLength(2));
  });
}
