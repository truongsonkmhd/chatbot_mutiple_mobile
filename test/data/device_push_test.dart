import 'package:chatbot_mutiple_mobile/data/device_push.dart';
import 'package:chatbot_mutiple_mobile/repositories/push_device.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _methods = MethodChannel('chatbotmulti/push');
const _tokens = EventChannel('chatbotmulti/push/tokens');
const _opened = EventChannel('chatbotmulti/push/opened');
const _session = '0b9f6a52-7c1d-4e7e-9a55-3d1f2c4b5a60';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final push = DevicePush();
  final calls = <MethodCall>[];

  void answer(Object? Function(MethodCall call) handler) {
    messenger.setMockMethodCallHandler(_methods, (call) async {
      calls.add(call);
      return handler(call);
    });
  }

  setUp(() {
    calls.clear();
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
  });
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    messenger.setMockMethodCallHandler(_methods, null);
  });

  Matcher unavailable({required bool canRetry}) => throwsA(
    isA<PushUnavailableException>().having(
      (error) => error.canRetry,
      'canRetry',
      canRetry,
    ),
  );

  test('đọc ba trạng thái quyền, lạ thì coi như bị chặn', () async {
    for (final (wire, expected) in [
      ('granted', PushPermission.granted),
      ('askable', PushPermission.askable),
      ('blocked', PushPermission.blocked),
      ('khac', PushPermission.blocked),
    ]) {
      answer((_) => wire);
      expect(await push.permission(), expected, reason: wire);
      expect(await push.requestPermission(), expected, reason: wire);
    }
    expect(calls.take(2).map((call) => call.method), [
      'permission',
      'requestPermission',
    ]);
  });

  test('đăng ký gửi đúng khoá và trả mã', () async {
    answer((_) => 'webpush:{}');
    expect(await push.register('khoa'), 'webpush:{}');
    expect(calls.single.method, 'register');
    expect(calls.single.arguments, 'khoa');
  });

  test('đăng ký hỏng thì ném PushUnavailableException', () async {
    answer((_) => throw PlatformException(code: 'unavailable'));
    await expectLater(push.register('khoa'), unavailable(canRetry: true));
    answer((_) => throw PlatformException(code: 'unsupported'));
    await expectLater(push.register('khoa'), unavailable(canRetry: false));
    answer((_) => null);
    await expectLater(push.register('khoa'), unavailable(canRetry: true));
  });

  test('chuyển các lệnh còn lại xuống máy', () async {
    answer((call) => call.method == 'takeOpenedSession' ? _session : null);
    expect(await push.takeOpenedSession(), _session);
    await push.setVisibleSession(_session);
    await push.setVisibleSession(null);
    await push.unregister();
    await push.openSettings();
    expect(calls.map((call) => (call.method, call.arguments)), [
      ('takeOpenedSession', null),
      ('setVisibleSession', _session),
      ('setVisibleSession', null),
      ('unregister', null),
      ('openSettings', null),
    ]);
  });

  test('nhiều nơi cùng nghe được một luồng, nghe lại vẫn chạy', () async {
    for (final (channel, stream) in [
      (_tokens, () => push.tokenChanges),
      (_opened, () => push.openedSessions),
    ]) {
      messenger.setMockStreamHandler(
        channel,
        MockStreamHandler.inline(
          onListen: (_, events) => events.success(_session),
        ),
      );
      expect(await Future.wait([stream().first, stream().first]), [
        _session,
        _session,
      ]);
      expect(await stream().first, _session);
      messenger.setMockStreamHandler(channel, null);
    }
  });

  test('nền tảng khác: không gọi xuống máy', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    answer((_) => fail('không được gọi'));
    expect(push.supported, isFalse);
    expect(await push.permission(), PushPermission.blocked);
    expect(await push.requestPermission(), PushPermission.blocked);
    await expectLater(push.register('khoa'), unavailable(canRetry: false));
    await push.openSettings();
    await push.unregister();
    await push.setVisibleSession(_session);
    expect(await push.takeOpenedSession(), isNull);
    expect(await push.tokenChanges.isEmpty, isTrue);
    expect(await push.openedSessions.isEmpty, isTrue);
    expect(calls, isEmpty);
  });
}
