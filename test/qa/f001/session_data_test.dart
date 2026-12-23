import 'dart:async';
import 'dart:convert';

import 'package:chatbot_mutiple_mobile/app/config.dart';
import 'package:chatbot_mutiple_mobile/core/failure.dart';
import 'package:chatbot_mutiple_mobile/data/api_auth_repository.dart';
import 'package:chatbot_mutiple_mobile/data/api_client.dart';
import 'package:chatbot_mutiple_mobile/data/secure_session_store.dart';
import 'package:chatbot_mutiple_mobile/repositories/auth_repository.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import '../../support/fake_clock.dart';
import '../support/qa_server.dart';

void main() {
  late QaServer server;
  late ApiAuthRepository auth;
  late ApiClient api;

  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    FlutterSecureStorage.setMockInitialValues({});
    final clock = FakeClock();
    server = QaServer(clock);
    final client = server.client;
    final config = AppConfig.tryParse('https://api.example.com')!;
    auth = ApiAuthRepository(
      config: config,
      client: client,
      store: const SecureSessionStore(),
      clock: clock,
    );
    api = ApiClient(config: config, client: client, auth: auth);
  });
  tearDown(() => expect(server.violations, isEmpty));

  Future<void> signIn() async {
    await auth.signIn(email: server.an.email, password: server.an.password);
    server.requests.clear();
  }

  Future<List<Object?>> fiveCalls() => Future.wait([
    for (var i = 0; i < 5; i++)
      api
          .get('/chats/counts', query: {'n': '$i'})
          .then<Object?>((value) => value, onError: (Object e) => e),
  ]);

  test('F001-3 năm request cùng 401: một refresh, cả năm thành công', () async {
    await signIn();
    server.expireAccess();
    final results = await fiveCalls();
    expect(results, everyElement(isA<Map<String, Object?>>()));
    expect(server.to(qaRefresh), hasLength(1));
    expect(server.to(qaCounts), hasLength(10));
  });

  test(
    'F001-3 một 401 về muộn, sau khi đã refresh: không refresh nữa',
    () async {
      await signIn();
      final gate = Completer<void>();
      server.intercepts[qaCounts] = (request) async {
        if (request.url.queryParameters['cham'] != '1') return null;
        final response = server.answer(request);
        if (response.statusCode == 401) await gate.future;
        return response;
      };
      server.expireAccess();
      final slow = api.get('/chats/counts', query: {'cham': '1'});
      await api.get('/chats/counts');
      expect(server.to(qaRefresh), hasLength(1));
      gate.complete();
      await slow;
      expect(server.to(qaRefresh), hasLength(1));
    },
  );

  test('F001-8 năm request cùng 401, refresh 401: hết phiên một lần', () async {
    await signIn();
    final states = <SessionState>[];
    auth.addListener(() => states.add(auth.state));
    server
      ..expireAccess()
      ..expireRefresh();
    final results = await fiveCalls();
    expect(results, everyElement(isA<AppFailure>()));
    expect(server.to(qaRefresh), hasLength(1));
    expect(states, hasLength(1));
    expect(
      states.single,
      isA<SignedOut>().having(
        (state) => state.reason,
        'reason',
        SignedOutReason.expired,
      ),
    );
  });

  test(
    'F001-4 năm request cùng 401, refresh mất mạng: báo mạng, giữ phiên',
    () async {
      await signIn();
      server
        ..expireAccess()
        ..intercepts[qaRefresh] = (_) => throw http.ClientException('đứt');
      expect(await fiveCalls(), everyElement(isA<NetworkFailure>()));
      expect(auth.state, isA<SignedIn>());
      server.intercepts.clear();
      await api.get('/chats/counts');
      expect(auth.state, isA<SignedIn>());
    },
  );

  test('401 mãi sau refresh: thử lại đúng một lần, không lặp vô hạn', () async {
    await signIn();
    server.intercepts[qaCounts] = (_) => QaServer.json(401, null);
    await expectLater(
      api.get('/chats/counts'),
      throwsA(isA<UnauthorizedFailure>()),
    );
    expect(server.to(qaCounts), hasLength(2));
    expect(server.to(qaRefresh), hasLength(1));
  });

  test('quyền và tên mới nhận khi refresh được cập nhật và lưu', () async {
    await signIn();
    server.an.permissions = {'view_all_chats'};
    await auth.refresh();
    expect((auth.state as SignedIn).user.permissions, {'view_all_chats'});
    final stored = await const SecureSessionStore().read();
    expect(stored?.user.permissions, {'view_all_chats'});
  });

  test('chuyển hướng sang máy khác: không đi theo, không gửi Bearer', () async {
    await signIn();
    server.intercepts[qaCounts] = (_) => http.Response(
      '',
      307,
      headers: {'location': 'https://noi-khac.example.net/x'},
    );
    await expectLater(
      api.get('/chats/counts'),
      throwsA(isA<UnexpectedResponseFailure>()),
    );
    expect(server.requests.map((r) => r.url.host).toSet(), {'api.example.com'});
  });

  test('không token, mật khẩu hay lời server nào lọt vào log', () async {
    final logs = StringBuffer();
    final oldDebugPrint = debugPrint;
    debugPrint = (message, {wrapWidth}) => logs.writeln(message);
    addTearDown(() => debugPrint = oldDebugPrint);
    await runZoned(
      () async {
        await signIn();
        server.expireAccess();
        await fiveCalls();
        for (final status in [400, 403, 404, 409, 422, 500]) {
          server.intercepts[qaCounts] = (_) =>
              QaServer.json(status, {'detail': 'bi-mat ${server.an.email}'});
          try {
            await api.get('/chats/counts');
          } on AppFailure catch (failure) {
            logs.writeln(failure);
          }
        }
        server.online = false;
        await auth.signOut();
        logs.writeln(auth.state);
      },
      zoneSpecification: ZoneSpecification(
        print: (_, _, _, line) => logs.writeln(line),
      ),
    );
    expect(logs.toString(), isNot(contains('bi-mat')));
    expect(logs.toString(), isNot(contains(server.an.password)));
    expect(logs.toString(), isNot(contains(server.an.email)));
  });

  test('tiếng Việt UTF-8 đúng khi server không ghi charset', () async {
    await signIn();
    expect((auth.state as SignedIn).user.fullName, 'Nhân viên An');
    server.intercepts[qaCounts] = (_) =>
        http.Response.bytes(utf8.encode('{"detail":"Không đủ quyền"}'), 403);
    await expectLater(
      api.get('/chats/counts'),
      throwsA(
        isA<ForbiddenFailure>().having(
          (failure) => failure.detail,
          'detail',
          'Không đủ quyền',
        ),
      ),
    );
  });
}
