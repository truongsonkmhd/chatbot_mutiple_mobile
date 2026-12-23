import 'dart:async';

import 'package:chatbot_mutiple_mobile/core/failure.dart';
import 'package:chatbot_mutiple_mobile/models/user.dart';
import 'package:chatbot_mutiple_mobile/repositories/auth_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import '../support/fixtures.dart';
import 'fake_server.dart';

const path = '/viec';
const fullPath = '/api/v1/viec';

Matcher signedOut(SignedOutReason reason) =>
    isA<SignedOut>().having((s) => s.reason, 'lý do', reason);

void main() {
  late Harness h;
  setUp(() => h = Harness());

  AppUser user() => (h.auth.state as SignedIn).user;
  Future<void> login() =>
      h.auth.signIn(email: 'nhanvien+1@example.com', password: 'a&b=c ê');

  group('signIn', () {
    test('gửi form, lưu phiên, tăng epoch', () async {
      h.on(loginPath, (_) => tokens('1', expiresIn: 1800));
      await login();

      final request = h.requests.single;
      expect(request.method, 'POST');
      expect(
        request.headers['content-type'],
        startsWith('application/x-www-form-urlencoded'),
      );
      expect(request.body, contains('nhanvien%2B1%40example.com'));
      expect(request.bodyFields, {
        'username': 'nhanvien+1@example.com',
        'password': 'a&b=c ê',
      });
      expect(request.url.hasQuery, isFalse);
      expect(request.headers.keys, isNot(contains('Cookie')));
      expect(bearer(request), isNull);

      expect(user().fullName, 'Nhân Viên A');
      expect(h.auth.epoch, 1);
      expect(h.states, hasLength(1));
      expect(h.store.session?.accessToken, 'access-1');
      expect(
        h.store.session?.accessExpiresAt,
        testNow.add(const Duration(minutes: 30)),
      );
    });

    final failures = <String, (http.Response, Matcher)>{
      '401': (
        reply(401, errorJson('Sai')),
        isA<UnauthorizedFailure>().having((f) => f.detail, 'detail', 'Sai'),
      ),
      '403': (reply(403, errorJson('Chính sách')), isA<ForbiddenFailure>()),
      '429': (reply(429), isA<RateLimitedFailure>()),
      '503': (reply(503), isA<ServerFailure>()),
      'JSON hỏng': (reply(200, '{'), isA<UnexpectedResponseFailure>()),
      'thân rỗng': (reply(200), isA<UnexpectedResponseFailure>()),
      'thiếu token': (
        reply(200, '{"user":$meJson}'),
        isA<UnexpectedResponseFailure>(),
      ),
    };
    failures.forEach((name, value) {
      test('$name: ném lỗi, không đổi phiên', () async {
        final (response, matcher) = value;
        await h.auth.restore();
        h.states.clear();
        h.on(loginPath, (_) => response);
        await expectLater(login(), throwsA(matcher));
        expect(h.auth.state, signedOut(SignedOutReason.none));
        expect(h.auth.epoch, 0);
        expect(h.states, isEmpty);
        expect(h.store.writes, 0);
        expect(
          h.requests,
          hasLength(1),
          reason: 'không làm mới, không thử lại',
        );
      });
    });

    test('mất mạng và quá giờ', () async {
      await expectLater(login(), throwsA(isA<NetworkFailure>()));

      h.on(loginPath, (_) => Completer<http.Response>().future);
      final result = expectLater(login(), throwsA(isA<TimeoutFailure>()));
      await pumpEventQueue();
      await h.clock.elapse(const Duration(seconds: 15));
      await result;
    });

    test('không lưu được thì báo lỗi và thu hồi phiên vừa mở', () async {
      h.store.writeError = StateError('hỏng');
      h.on(loginPath, (_) => tokens('1'));
      h.on(logoutPath, (_) => reply(200));
      await expectLater(login(), throwsA(isA<StorageFailure>()));
      await pumpEventQueue();
      expect(h.auth.state, isNot(isA<SignedIn>()));
      expect(h.auth.epoch, 0);
      expect(bearer(h.sentTo(logoutPath).single), 'Bearer access-1');
    });

    test('hai lần đăng nhập chồng nhau: máy và bộ nhớ khớp nhau', () async {
      var count = 0;
      h.on(loginPath, (_) => tokens('${++count}'));
      h.on(logoutPath, (_) => reply(200));
      final first = login();
      await expectLater(login(), throwsA(isA<SessionChangedFailure>()));
      await first;
      await pumpEventQueue();
      expect(h.auth.epoch, 1);
      expect(h.store.session?.accessToken, await h.auth.accessToken());
      expect(h.sentTo(logoutPath), hasLength(1));
    });
  });

  group('restore', () {
    test('không có phiên', () async {
      await h.auth.restore();
      expect(h.auth.state, signedOut(SignedOutReason.none));
      expect(h.requests, isEmpty);
    });

    test('không đọc được máy thì ra đăng nhập, không ném lỗi', () async {
      h.store.readError = StateError('hỏng');
      await h.auth.restore();
      expect(h.auth.state, signedOut(SignedOutReason.none));
    });

    test('vào ngay bằng user đã lưu, quyền mới tới sau', () async {
      h = Harness(session: stored('0'));
      final pending = Completer<http.Response>();
      h.on(refreshPath, (_) => pending.future);
      await h.auth.restore();
      expect(user().permissions, manageAssigned);

      pending.complete(
        tokens(
          '1',
          source: loginJson.replaceAll('manage_assigned', 'manage_all'),
        ),
      );
      await pumpEventQueue();
      expect(user().canManageAllChats, isTrue);
      expect(h.store.session?.accessToken, 'access-1');
      expect(h.auth.epoch, 0);
    });

    test('mất mạng hoặc server lỗi vẫn giữ phiên', () async {
      for (final handler in <Handler?>[null, (_) => reply(500)]) {
        h = Harness(session: stored('0'));
        if (handler != null) h.on(refreshPath, handler);
        await h.auth.restore();
        await pumpEventQueue();
        expect(h.sentTo(refreshPath), hasLength(1));
        expect(h.auth.state, isA<SignedIn>());
        expect(h.store.session?.accessToken, 'access-0');
      }
    });

    test('phiên đã chết thì ra đăng nhập với lý do hết hạn', () async {
      h = Harness(session: stored('0'));
      h.on(refreshPath, (_) => reply(401));
      await h.auth.restore();
      await pumpEventQueue();
      expect(h.auth.state, signedOut(SignedOutReason.expired));
      expect(h.auth.epoch, 1);
      expect(h.store.session, isNull);
    });

    test('gọi hai lần chỉ chạy một lần', () async {
      await Future.wait([h.auth.restore(), h.auth.restore()]);
      await h.auth.restore();
      expect(h.store.reads, 1);
      expect(h.states, hasLength(1));
    });
  });

  group('refresh', () {
    setUp(() => h.signIn(expiresIn: 1800));

    test('chỉ request này có Cookie, và không có Bearer', () async {
      h.on(refreshPath, (_) => tokens('2'));
      h.on(fullPath, (_) => reply(200));
      h.on(logoutPath, (_) => reply(200));
      await h.auth.refresh();
      await h.api.post(path);
      await h.auth.signOut();

      expect(h.requests, hasLength(3));
      for (final request in h.requests) {
        final isRefresh = request.url.path == refreshPath;
        expect(
          request.headers['Cookie'],
          isRefresh ? 'refresh_token=refresh-1' : isNull,
        );
        expect(bearer(request), isRefresh ? isNull : 'Bearer access-2');
      }
    });

    test('gọi đồng thời thì gộp; epoch giữ nguyên', () async {
      h.on(refreshPath, (_) => tokens('2'));
      await Future.wait([h.auth.refresh(), h.auth.refresh()]);
      expect(h.requests, hasLength(1));
      expect(h.auth.epoch, 1);
      expect(h.states, [isA<SignedIn>()]);
      expect(h.store.session?.refreshToken, 'refresh-2');

      await h.auth.refresh();
      expect(h.requests, hasLength(2));
      expect(h.requests.last.headers['Cookie'], 'refresh_token=refresh-2');
    });

    for (final status in [401, 403]) {
      test('$status thì hết phiên', () async {
        h.on(refreshPath, (_) => reply(status));
        await expectLater(h.auth.refresh(), throwsA(isA<RejectedFailure>()));
        await pumpEventQueue();
        expect(h.auth.state, signedOut(SignedOutReason.expired));
        expect(h.auth.epoch, 2);
        expect(h.store.session, isNull);
      });
    }

    test('lỗi khác thì giữ phiên', () async {
      for (final response in [reply(429), reply(502), reply(200, '{}')]) {
        h.on(refreshPath, (_) => response);
        await expectLater(h.auth.refresh(), throwsA(isA<AppFailure>()));
        expect(h.auth.state, isA<SignedIn>());
      }
      expect(h.store.session?.accessToken, 'access-1');
      expect(h.auth.epoch, 1);
    });

    test('không ghi được vẫn dùng token mới', () async {
      h.store.writeError = StateError('hỏng');
      h.on(refreshPath, (_) => tokens('2'));
      await h.auth.refresh();
      expect(await h.auth.accessToken(), 'access-2');
    });

    test('làm mới trước khi hết hạn 60 giây', () async {
      h.on(refreshPath, (_) => tokens('2', expiresIn: 1800));
      await h.clock.elapse(const Duration(minutes: 28, seconds: 59));
      expect(await h.auth.accessToken(), 'access-1');
      await h.clock.elapse(const Duration(seconds: 1));
      expect(await h.auth.accessToken(), 'access-2');
      expect(h.requests, hasLength(1));
    });

    test(
      'làm mới sớm bị lỗi: còn hạn thì dùng tiếp, hết hạn thì báo',
      () async {
        await h.clock.elapse(const Duration(minutes: 29, seconds: 30));
        expect(await h.auth.accessToken(), 'access-1');
        await h.clock.elapse(const Duration(seconds: 30));
        await expectLater(h.auth.accessToken(), throwsA(isA<NetworkFailure>()));
        expect(h.auth.state, isA<SignedIn>());
      },
    );

    test('thiếu hạn hoặc hạn lạ thì chờ 401, không làm mới liên tục', () async {
      for (final expiresIn in [null, 0, -5, 60]) {
        h.on(refreshPath, (_) => tokens('2', expiresIn: expiresIn));
        await h.auth.refresh();
        h.requests.clear();
        await h.auth.accessToken();
        expect(h.requests, isEmpty);
      }
    });
  });

  group('signOut', () {
    setUp(() => h.signIn(expiresIn: 1800));

    test('xóa máy trước rồi thu hồi', () async {
      h.on(logoutPath, (_) {
        expect(h.store.session, isNull);
        expect(h.auth.state, isA<SignedOut>());
        return reply(200);
      });
      await h.auth.signOut();
      expect(h.states, [signedOut(SignedOutReason.signedOut)]);
      expect(h.auth.epoch, 2);
      expect(bearer(h.requests.single), 'Bearer access-1');

      await h.auth.signOut();
      expect(h.requests, hasLength(1));
    });

    test('access hết hạn thì làm mới rồi mới thu hồi', () async {
      await h.clock.elapse(const Duration(minutes: 31));
      h.on(refreshPath, (_) => tokens('2'));
      h.on(logoutPath, (_) => reply(200));
      await h.auth.signOut();
      expect(
        [for (final r in h.requests) r.url.path],
        [refreshPath, logoutPath],
      );
      expect(bearer(h.requests.last), 'Bearer access-2');
      expect(h.states, [signedOut(SignedOutReason.signedOut)]);
      expect(h.store.session, isNull, reason: 'không ghi lại token mới');
    });

    test('server báo access hết hạn cũng làm mới rồi thu hồi', () async {
      h.on(refreshPath, (_) => tokens('2'));
      h.on(
        logoutPath,
        (r) => reply(bearer(r) == 'Bearer access-2' ? 200 : 401),
      );
      await h.auth.signOut();
      expect(h.sentTo(logoutPath), hasLength(2));
      expect(h.auth.state, signedOut(SignedOutReason.signedOut));
    });

    test('phiên trên server đã chết thì coi như xong', () async {
      h.on(logoutPath, (_) => reply(401));
      h.on(refreshPath, (_) => reply(401));
      await h.auth.signOut();
      expect(h.auth.state, signedOut(SignedOutReason.signedOut));
    });

    test('mất mạng: vẫn ra, báo chỉ đăng xuất trên máy', () async {
      await h.auth.signOut();
      expect(h.states, [
        signedOut(SignedOutReason.signedOut),
        signedOut(SignedOutReason.signedOutLocallyOnly),
      ]);
      expect(h.auth.epoch, 2, reason: 'đổi lý do không phải đổi phiên');
      expect(h.store.session, isNull);
    });

    test('không xóa được máy cũng báo, vẫn thu hồi', () async {
      h.store.clearError = StateError('hỏng');
      h.on(logoutPath, (_) => reply(200));
      await h.auth.signOut();
      expect(h.sentTo(logoutPath), hasLength(1));
      expect(h.auth.state, signedOut(SignedOutReason.signedOutLocallyOnly));
    });

    test('tổng thời gian thu hồi tối đa 10 giây', () async {
      await h.clock.elapse(const Duration(minutes: 31));
      final refreshing = Completer<http.Response>();
      h.on(refreshPath, (_) => refreshing.future);
      h.on(logoutPath, (_) => Completer<http.Response>().future);
      var done = false;
      final result = h.auth.signOut().then((_) => done = true);
      await pumpEventQueue();
      await h.clock.elapse(const Duration(seconds: 6));
      refreshing.complete(tokens('2'));
      await pumpEventQueue();
      expect(h.sentTo(logoutPath), hasLength(1));
      expect(done, isFalse);
      await h.clock.elapse(const Duration(seconds: 4));
      await result;
      expect(h.auth.state, signedOut(SignedOutReason.signedOutLocallyOnly));
      expect(h.clock.activeTimers, 0);
    });

    test('đã đăng nhập lại thì kết quả thu hồi cũ không đổi gì', () async {
      final pending = Completer<http.Response>();
      h.on(logoutPath, (_) => pending.future);
      final result = h.auth.signOut();
      await pumpEventQueue();
      h.on(loginPath, (_) => tokens('b'));
      await login();
      pending.complete(reply(500));
      await result;
      expect(h.auth.state, isA<SignedIn>());
      expect(h.store.session?.accessToken, 'access-b');
    });
  });

  group('refresh về muộn', () {
    late Completer<http.Response> pending;
    late Future<void> refreshing;

    setUp(() async {
      await h.signIn();
      pending = Completer();
      h.on(refreshPath, (_) => pending.future);
      h.on(logoutPath, (_) => reply(200));
      refreshing = expectLater(
        h.auth.refresh(),
        throwsA(isA<SessionChangedFailure>()),
      );
      await pumpEventQueue();
    });

    test('sau logout thì không ghi máy', () async {
      await h.auth.signOut();
      final writes = h.store.writes;
      pending.complete(tokens('muon'));
      await refreshing;
      await pumpEventQueue();
      expect(h.store.writes, writes);
      expect(h.store.session, isNull);
      expect(h.auth.state, signedOut(SignedOutReason.signedOut));
    });

    for (final late in ['token mới', '401']) {
      test('sau khi đổi tài khoản, $late không chạm phiên mới', () async {
        await h.auth.signOut();
        final source = loginJson.replaceAll(myUserId, colleagueId);
        h.on(loginPath, (_) => tokens('b', source: source));
        await login();
        h.on(refreshPath, (_) => tokens('b2', source: source));
        await h.auth.refresh();
        expect(
          h.requests.last.headers['Cookie'],
          'refresh_token=refresh-b',
          reason: 'không nhập vào lượt làm mới của tài khoản cũ',
        );

        pending.complete(late == '401' ? reply(401) : tokens('muon'));
        await refreshing;
        await pumpEventQueue();
        expect(user().id, colleagueId);
        expect(h.auth.epoch, 3);
        expect(h.store.session?.accessToken, 'access-b2');
      });
    }

    test('sau dispose thì im lặng', () async {
      h.states.clear();
      h.auth.dispose();
      pending.complete(tokens('muon'));
      await refreshing;
      expect(h.states, isEmpty);
    });
  });

  test('logout khi đang ghi token: máy vẫn sạch', () async {
    await h.signIn();
    final writing = Completer<void>();
    h.store.beforeWrite = () => writing.future;
    h.on(refreshPath, (_) => tokens('2'));
    h.on(logoutPath, (_) => reply(200));
    final refreshing = h.auth.refresh();
    await pumpEventQueue();
    expect(h.store.writes, 2);

    final leaving = h.auth.signOut();
    expect(h.auth.state, isA<SignedOut>(), reason: 'ra ngay, không chờ máy');
    writing.complete();
    await Future.wait([refreshing, leaving]);
    expect(h.store.session, isNull);
    expect(bearer(h.requests.last), 'Bearer access-2');
  });
}
