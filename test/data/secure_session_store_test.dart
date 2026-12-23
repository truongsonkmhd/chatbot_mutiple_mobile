import 'package:chatbot_mutiple_mobile/core/failure.dart';
import 'package:chatbot_mutiple_mobile/data/secure_session_store.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_server.dart';

class BrokenStorage extends Fake implements FlutterSecureStorage {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      Future<String?>.error(PlatformException(code: 'hong', message: 'bí mật'));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const store = SecureSessionStore();

  test('ghi, đọc, xóa', () async {
    FlutterSecureStorage.setMockInitialValues({});
    expect(await store.read(), isNull);

    await store.write(stored('1', expiresAt: DateTime.utc(2026)));
    final session = await store.read();
    expect(session?.accessToken, 'access-1');
    expect(session?.refreshToken, 'refresh-1');
    expect(session?.accessExpiresAt, DateTime.utc(2026));
    expect(
      await const FlutterSecureStorage().readAll(),
      hasLength(1),
      reason: 'token và user nằm chung một khóa',
    );

    await store.clear();
    expect(await store.read(), isNull);
  });

  test('dữ liệu hỏng thì coi như trống', () async {
    for (final raw in ['', '{', '[]', 'null', '{"access_token":"a"}']) {
      FlutterSecureStorage.setMockInitialValues({
        SecureSessionStore.storageKey: raw,
      });
      expect(await store.read(), isNull, reason: raw);
    }
  });

  test('kho của máy lỗi thì ném StorageFailure', () async {
    final broken = SecureSessionStore(BrokenStorage());
    final failure = throwsA(isA<StorageFailure>());
    await expectLater(broken.read(), failure);
    await expectLater(broken.write(stored('1')), failure);
    await expectLater(broken.clear(), failure);
  });
}
