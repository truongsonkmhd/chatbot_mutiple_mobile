import 'dart:async';
import 'dart:convert';

import 'package:chatbot_mutiple_mobile/core/failure.dart';
import 'package:chatbot_mutiple_mobile/data/api_push_repository.dart';
import 'package:chatbot_mutiple_mobile/data/secure_push_store.dart';
import 'package:chatbot_mutiple_mobile/models/push.dart';
import 'package:chatbot_mutiple_mobile/repositories/auth_repository.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'fake_server.dart';

const _config = '/api/v1/users/push/config';
const _token = '/api/v1/users/token/fcm-token';
const _settings = '/api/v1/notifications/settings';
const _test = '/api/v1/notifications/test';

void main() {
  late Harness server;
  late ApiPushRepository repo;

  setUp(() async {
    server = Harness();
    await server.signIn();
    repo = ApiPushRepository(server.api, server.auth);
  });

  test('khoá công khai: có, trống, server cũ, sai dạng', () async {
    server.on(_config, (_) => reply(200, '{"web_push_public_key":"khoa"}'));
    expect(await repo.serverPublicKey(), 'khoa');
    for (final body in ['{"web_push_public_key":null}', '{}']) {
      server.on(_config, (_) => reply(200, body));
      expect(await repo.serverPublicKey(), isNull);
    }
    server.on(_config, (_) => reply(404));
    expect(await repo.serverPublicKey(), isNull);
    server.on(_config, (_) => reply(200, '[]'));
    await expectLater(
      repo.serverPublicKey(),
      throwsA(isA<UnexpectedResponseFailure>()),
    );
  });

  test('đúng đường dẫn, phương thức và thân', () async {
    server
      ..on(_token, (_) => reply(200))
      ..on(_test, (_) => reply(200))
      ..on(
        _settings,
        (_) => reply(
          200,
          '{"notify_new_message":true,"notify_chat_transfer":false,'
          '"notify_chat_assigned":true,"notify_new_chat":false}',
        ),
      );
    await repo.register('ma');
    await repo.unregister('ma');
    await repo.sendTest();
    expect(await repo.fetchKinds(), {
      PushKind.newMessage: true,
      PushKind.transferred: false,
      PushKind.assigned: true,
      PushKind.newChat: false,
    });
    await repo.setKind(PushKind.transferred, true);
    expect(server.requests.map((r) => (r.method, r.url.path, r.body)), [
      ('POST', _token, jsonEncode({'token': 'ma', 'is_phone': true})),
      ('DELETE', _token, jsonEncode({'token': 'ma'})),
      ('POST', _test, ''),
      ('GET', _settings, ''),
      ('PUT', _settings, '{"notify_chat_transfer":true}'),
    ]);
  });

  test('cài đặt thiếu trường thì báo lỗi', () async {
    server.on(_settings, (_) => reply(200, '{"notify_new_message":true}'));
    await expectLater(
      repo.fetchKinds(),
      throwsA(isA<UnexpectedResponseFailure>()),
    );
  });

  group('đăng xuất', () {
    Future<String> logoutBody() async {
      server.on(logoutPath, (_) => reply(200));
      await server.auth.signOut();
      expect(
        (server.auth.state as SignedOut).reason,
        SignedOutReason.signedOut,
      );
      return server.sentTo(logoutPath).single.body;
    }

    test('gửi kèm mã, kể cả khi đăng ký chưa có kết quả', () async {
      server.on(_token, (_) => Completer<http.Response>().future);
      repo.register('ma').ignore();
      await pumpEventQueue();
      expect(await logoutBody(), '{"fcm_token":"ma"}');
      expect(server.auth.deviceToken, isNull);
    });

    test('đăng ký bị từ chối, hoặc đã bỏ đăng ký: không kèm', () async {
      server.on(_token, (_) => reply(422));
      await expectLater(repo.register('ma'), throwsA(isA<ValidationFailure>()));
      expect(server.auth.deviceToken, isNull);
      server.on(_token, (r) => reply(r.method == 'DELETE' ? 404 : 200));
      await repo.register('ma');
      await repo.unregister('ma');
      expect(await logoutBody(), '');
    });

    test('chưa bỏ được đăng ký thì đăng xuất vẫn kèm', () async {
      server.on(_token, (r) => reply(r.method == 'DELETE' ? 500 : 200));
      await repo.register('ma');
      await expectLater(repo.unregister('ma'), throwsA(isA<ServerFailure>()));
      expect(await logoutBody(), '{"fcm_token":"ma"}');
    });

    test('làm mới token giữa chừng vẫn kèm mã', () async {
      server
        ..on(_token, (_) => reply(200))
        ..on(refreshPath, (_) => tokens('2'))
        ..on(
          logoutPath,
          (r) => reply(bearer(r) == 'Bearer access-2' ? 200 : 401),
        );
      await repo.register('ma');
      await server.auth.signOut();
      expect(server.sentTo(logoutPath).last.body, '{"fcm_token":"ma"}');
    });
  });

  group('nhớ trên máy', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    const store = SecurePushStore();

    test('tách theo người dùng', () async {
      FlutterSecureStorage.setMockInitialValues({});
      expect((await store.read('a')).enabled, isNull);
      final until = DateTime.utc(2026, 1, 8);
      await store.write('a', const PushChoice(enabled: true));
      await store.write('b', PushChoice(hiddenUntil: until));
      expect((await store.read('a')).enabled, isTrue);
      expect((await store.read('b')).enabled, isNull);
      expect((await store.read('b')).hiddenUntil, until);
    });

    test('dữ liệu hỏng thì coi như chưa chọn', () async {
      for (final raw in ['', '[]', '{"enabled":1,"hidden_until":"x"}']) {
        FlutterSecureStorage.setMockInitialValues({
          SecurePushStore.keyFor('a'): raw,
        });
        final choice = await store.read('a');
        expect((choice.enabled, choice.hiddenUntil), (null, null));
      }
    });
  });
}
