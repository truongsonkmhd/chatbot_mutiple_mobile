import 'package:chatbot_mutiple_mobile/core/failure.dart';
import 'package:chatbot_mutiple_mobile/data/api_inbox_repository.dart';
import 'package:chatbot_mutiple_mobile/models/conversation.dart';
import 'package:chatbot_mutiple_mobile/repositories/inbox_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fixtures.dart';
import 'fake_server.dart';

const recentPath = '/api/v1/chats/recent';
const countsPath = '/api/v1/chats/counts';

void main() {
  late Harness h;
  late InboxRepository inbox;

  setUp(() async {
    h = Harness();
    await h.signIn();
    inbox = ApiInboxRepository(h.api);
    h.on(recentPath, (_) => reply(200, listJson));
    h.on(countsPath, (_) => reply(200, countsJson));
  });

  Map<String, String> lastQuery() => h.requests.last.url.queryParameters;

  test('trang đầu với bộ lọc mặc định', () async {
    final page = await inbox.fetchPage(const InboxQuery());
    expect(page.rawCount, 1);
    expect(page.rows.single.sessionId, sessionId);
    expect(page.rows.single.lastMessage, 'Xin chào');
    expect(h.requests.single.method, 'GET');
    expect(lastQuery(), {
      'view': 'waiting',
      'sort': 'waiting_longest',
      'skip': '0',
      'limit': '25',
    });
  });

  test('đủ bộ lọc, trang sau', () async {
    await inbox.fetchPage(
      const InboxQuery(
        view: InboxView.resolvedByAi,
        sort: InboxSort.newest,
        search: ' chị Lan & 1 ',
        channel: 'messenger',
      ),
      skip: 50,
      limit: 75,
    );
    expect(lastQuery(), {
      'view': 'resolved_by_ai',
      'sort': 'newest',
      'skip': '50',
      'limit': '75',
      'q': 'chị Lan & 1',
      'channel': 'messenger',
    });
  });

  test('kẹp limit và độ dài từ khóa theo giới hạn server', () async {
    await inbox.fetchPage(InboxQuery(search: '😀' * 101), limit: 130);
    expect(lastQuery()['limit'], '100');
    expect(lastQuery()['q'], '😀' * 100);
    await inbox.fetchPage(const InboxQuery(search: '  '), limit: 0);
    expect(lastQuery()['limit'], '1');
    expect(lastQuery(), isNot(contains('q')));
  });

  test('số đếm gửi đầu ngày theo giờ UTC, có Z', () async {
    final counts = await inbox.fetchCounts(
      todayStart: DateTime.utc(2026, 1, 1, 17).toLocal(),
    );
    expect(lastQuery(), {'today_start': '2026-01-01T17:00:00.000Z'});
    expect(counts.waitingForHuman, 1);
    expect(counts.assignedToMe, 2);
    expect(counts.channels, {'web': 4, 'messenger': 1});
  });

  test('bỏ dòng hỏng nhưng vẫn đếm', () async {
    final good = listJson.trim();
    final body =
        '[{},${good.substring(1, good.length - 1)},null,{"session_id":"x"}]';
    h.on(recentPath, (_) => reply(200, body));
    final page = await inbox.fetchPage(const InboxQuery());
    expect(page.rows.single.sessionId, sessionId);
    expect(page.rawCount, 4);

    h.on(recentPath, (_) => reply(200, '[{}]'));
    final tail = await inbox.fetchPage(const InboxQuery(), skip: 25);
    expect((tail.rows.length, tail.rawCount), (0, 1));

    h.on(recentPath, (_) => reply(200, '[]'));
    final empty = await inbox.fetchPage(const InboxQuery());
    expect((empty.rows.length, empty.rawCount), (0, 0));
  });

  test('lỗi server được giữ nguyên nghĩa; dạng trả về lạ', () async {
    h.on(recentPath, (_) => reply(403, errorJson('Không có quyền')));
    await expectLater(
      inbox.fetchPage(const InboxQuery()),
      throwsA(isA<ForbiddenFailure>()),
    );
    for (final body in ['{}', '', '[1]', '[{}]']) {
      h.on(recentPath, (_) => reply(200, body));
      await expectLater(
        inbox.fetchPage(const InboxQuery()),
        throwsA(isA<UnexpectedResponseFailure>()),
        reason: body,
      );
    }
  });
}
