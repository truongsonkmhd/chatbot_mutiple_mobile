import 'dart:async';

import 'package:chatbot_mutiple_mobile/app/push_controller.dart';
import 'package:chatbot_mutiple_mobile/core/failure.dart';
import 'package:chatbot_mutiple_mobile/models/push.dart';
import 'package:chatbot_mutiple_mobile/repositories/auth_repository.dart';
import 'package:chatbot_mutiple_mobile/repositories/push_device.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_clock.dart';
import '../support/fake_push.dart';
import '../support/fakes.dart';
import '../support/fixtures.dart';

void main() {
  late FakeAuthRepository auth;
  late FakePushDevice device;
  late FakePushRepository server;
  late FakePushStore store;
  late FakeClock clock;

  setUp(() {
    auth = FakeAuthRepository.signedIn();
    device = FakePushDevice();
    server = FakePushRepository();
    store = FakePushStore();
    clock = FakeClock();
  });

  Future<PushController> start({bool? enabled}) async {
    if (enabled != null) {
      store.choices[myUserId] = PushChoice(enabled: enabled);
    }
    final push = PushController(
      auth: auth,
      device: device,
      repository: server,
      store: store,
      clock: clock,
    );
    addTearDown(push.dispose);
    await pumpEventQueue();
    return push;
  }

  void signOut([SignedOutReason reason = SignedOutReason.signedOut]) =>
      auth.emit(SignedOut(reason), newEpoch: true);
  void signIn([String id = myUserId]) =>
      auth.emit(SignedIn(testUser(id: id)), newEpoch: true);

  test('lần đầu: không tự xin quyền, chỉ mời bật', () async {
    device.granted = PushPermission.askable;
    final push = await start();
    expect(push.prompt, PushPrompt.enable);
    expect(device.calls, isNot(contains('request')));
    expect(device.calls, isNot(contains('register')));
  });

  test('bật: xin quyền, đăng ký, nhớ theo người dùng', () async {
    device.granted = PushPermission.askable;
    final push = await start();
    expect(await push.turnOn(), PushStatus.on);
    expect(device.calls, ['unregister', 'request', 'register']);
    expect(device.keys, ['khoa-cong-khai']);
    expect(server.tokens, ['+ma-1']);
    expect(store.choices[myUserId]?.enabled, isTrue);
    expect(push.prompt, PushPrompt.none);
  });

  test('từ chối: ẩn nhắc 7 ngày, chưa coi là đã chọn', () async {
    device
      ..granted = PushPermission.askable
      ..answer = PushPermission.askable;
    final push = await start();
    expect(await push.turnOn(), PushStatus.off);
    expect(push.wanted, isFalse);
    expect(push.prompt, PushPrompt.none);
    await clock.elapse(const Duration(days: 7, minutes: 1));
    expect(push.prompt, PushPrompt.enable);
  });

  test('chặn hẳn, rồi mở quyền trong cài đặt máy: tự bật tiếp', () async {
    device
      ..granted = PushPermission.askable
      ..answer = PushPermission.blocked;
    final push = await start();
    expect(await push.turnOn(), PushStatus.blocked);
    expect(push.prompt, PushPrompt.blocked);
    await push.openSettings();
    await push.recheck();
    expect(push.status, PushStatus.blocked);
    device.granted = PushPermission.granted;
    await push.recheck();
    expect(push.status, PushStatus.on);

    device.granted = PushPermission.blocked;
    await push.recheck();
    expect(push.status, PushStatus.blocked);
  });

  test('để sau: ẩn 7 ngày, còn nhớ khi mở lại app', () async {
    final push = await start();
    push.later();
    expect(push.prompt, PushPrompt.none);
    await pumpEventQueue();
    final again = await start();
    expect(again.prompt, PushPrompt.none);
    await clock.elapse(const Duration(days: 8));
    await again.recheck();
    expect(again.prompt, PushPrompt.enable);
  });

  test('mốc xa vô lý do đồng hồ sai thì bỏ qua', () async {
    store.choices[myUserId] = PushChoice(
      hiddenUntil: clock.now().add(const Duration(days: 400)),
    );
    expect((await start()).prompt, PushPrompt.enable);
  });

  test('đã tắt thì mở app không nhắc, không hỏi server', () async {
    final push = await start(enabled: false);
    expect(push.prompt, PushPrompt.none);
    expect(server.configCalls, 0);
    expect(device.calls, ['unregister']);
  });

  test('đang bật: mỗi lần mở app đăng ký lại, không huỷ trước', () async {
    final push = await start(enabled: true);
    expect(push.status, PushStatus.on);
    expect(device.calls, ['register']);
    expect(server.tokens, ['+ma-1']);
  });

  test('đang bật mà quyền bị gỡ: không tự xin lại', () async {
    device.granted = PushPermission.askable;
    final push = await start(enabled: true);
    expect(push.status, PushStatus.off);
    expect(push.prompt, PushPrompt.enable);
    expect(device.calls, isEmpty);
  });

  test('mất mạng lúc mở app: im lặng, lần hiện lại app thử tiếp', () async {
    server.onRegister = (_) async => throw const NetworkFailure();
    final push = await start(enabled: true);
    expect(push.status, PushStatus.error);
    expect(push.failure, isA<NetworkFailure>());
    expect(push.prompt, PushPrompt.none);
    server.onRegister = (_) async {};
    await push.recheck();
    expect(push.status, PushStatus.on);
  });

  test('server chưa bật, máy không hỗ trợ, máy không nhận được', () async {
    server.key = null;
    var push = await start();
    expect(push.status, PushStatus.serverOff);
    expect(push.prompt, PushPrompt.none);
    expect(await push.turnOn(), PushStatus.serverOff);

    server.key = 'k';
    for (final (canRetry, status) in [
      (true, PushStatus.error),
      (false, PushStatus.unavailable),
    ]) {
      device.onRegister = () async =>
          throw PushUnavailableException(canRetry: canRetry);
      expect(await push.turnOn(), status);
    }

    device = FakePushDevice(supported: false);
    push = await start(enabled: true);
    expect(push.status, PushStatus.unsupported);
    expect(push.prompt, PushPrompt.none);
    push.setVisibleSession(sessionId);
    expect(device.calls, isEmpty);
    expect(device.visible, isEmpty);
  });

  test('máy treo khi đăng ký: báo lỗi sau hạn', () async {
    final push = await start();
    device.onRegister = () => Completer<String>().future;
    final result = push.turnOn();
    await clock.elapse(PushController.deviceTimeout);
    expect(await result, PushStatus.error);
    expect(clock.activeTimers, 0);
  });

  test(
    'đăng ký xong SAU khi đã đăng xuất: huỷ ngay, không báo server',
    () async {
      final push = await start();
      final registering = Completer<String>();
      device.onRegister = () => registering.future;
      unawaited(push.turnOn());
      await pumpEventQueue();
      signOut();
      await pumpEventQueue();
      registering.complete('ma-muon');
      await pumpEventQueue();
      expect(device.calls.last, 'unregister');
      expect(device.receiving, isFalse);
      expect(server.tokens, isEmpty);
      expect(push.status, PushStatus.off);
    },
  );

  test('server trả lời muộn cho người trước không áp cho người sau', () async {
    final answer = Completer<void>();
    server.onRegister = (_) => answer.future;
    final push = await start(enabled: true);
    signOut();
    signIn(colleagueId);
    await pumpEventQueue();
    answer.complete();
    await pumpEventQueue();
    expect(push.wanted, isFalse);
    expect(push.status, PushStatus.off);
    expect(device.receiving, isFalse);
    // Lệnh bỏ mã của người trước không gửi bằng phiên của người sau.
    expect(server.tokens, ['+ma-1']);
  });

  test('đăng ký treo của người trước không huỷ lượt của người sau', () async {
    store.choices[colleagueId] = const PushChoice(enabled: true);
    final old = Completer<String>();
    device.onRegister = () => old.future;
    final push = await start(enabled: true);
    device.onRegister = () async => 'ma-moi';
    signOut();
    signIn(colleagueId);
    await pumpEventQueue();
    expect(push.status, PushStatus.on);
    old.complete('ma-cu');
    await pumpEventQueue();
    expect(device.receiving, isTrue);
    expect(push.status, PushStatus.on);
    expect(server.tokens, ['+ma-moi']);
  });

  test('đang đọc lựa chọn mà đổi người: bỏ kết quả cũ', () async {
    store.choices[myUserId] = const PushChoice(enabled: true);
    final push = PushController(
      auth: auth,
      device: device,
      repository: server,
      store: store,
      clock: clock,
    );
    addTearDown(push.dispose);
    signOut();
    signIn(colleagueId);
    await pumpEventQueue();
    expect(push.wanted, isFalse);
    expect(device.calls, isNot(contains('register')));
  });

  test('bật tắt nhanh liên tiếp: đúng trạng thái cuối', () async {
    for (final turns in [2, 3, 4, 5]) {
      device = FakePushDevice();
      server = FakePushRepository();
      store = FakePushStore();
      // Máy và server đều chậm.
      device.onUnregister = () => pumpEventQueue(times: 3);
      server.onUnregister = (_) => pumpEventQueue(times: 5);
      server.onRegister = (_) => pumpEventQueue(times: 2);
      final push = await start();
      for (var i = 0; i < turns; i++) {
        i.isEven ? unawaited(push.turnOn()) : push.turnOff();
        await pumpEventQueue(times: i * 2);
      }
      await pumpEventQueue(times: 200);
      final on = turns.isOdd;
      expect(push.status, on ? PushStatus.on : PushStatus.off);
      expect(push.wanted, on);
      expect(device.receiving, on, reason: '$turns lần');
      expect(store.choices[myUserId]?.enabled, on);
      final last = server.tokens.lastOrNull ?? '-';
      expect(last.startsWith('+'), on, reason: '${server.tokens}');
    }
  });

  test('tắt khi lệnh đăng ký chưa về: lệnh bỏ đi sau', () async {
    final answer = Completer<void>();
    server.onRegister = (_) => answer.future;
    final push = await start();
    unawaited(push.turnOn());
    await pumpEventQueue();
    push.turnOff();
    await pumpEventQueue();
    expect(push.status, PushStatus.off);
    expect(device.receiving, isFalse);
    expect(server.tokens, ['+ma-1']);
    answer.complete();
    await pumpEventQueue();
    expect(server.tokens, ['+ma-1', '-ma-1']);
    expect(push.status, PushStatus.off);
  });

  test('mã đổi khi đang chạy: gửi lại; đã tắt hoặc đăng xuất thì bỏ', () async {
    final push = await start(enabled: true);
    device
      ..changeToken('ma-1')
      ..changeToken('ma-2');
    await pumpEventQueue();
    expect(server.tokens, ['+ma-1', '+ma-2']);

    server.onRegister = (_) async => throw const NetworkFailure();
    device.changeToken('ma-3');
    await pumpEventQueue();
    expect(push.status, PushStatus.error);

    push.turnOff();
    await pumpEventQueue();
    device.changeToken('ma-4');
    signOut();
    device.changeToken('ma-5');
    await pumpEventQueue();
    expect(server.tokens, ['+ma-1', '+ma-2', '+ma-3', '-ma-3']);
  });

  test('hết phiên, đăng xuất: huỷ trên máy; vào lại thì bật tiếp', () async {
    final push = await start(enabled: true);
    for (final reason in [SignedOutReason.expired, SignedOutReason.signedOut]) {
      signOut(reason);
      await pumpEventQueue();
      expect(device.receiving, isFalse);
      expect(push.status, PushStatus.off);
      signIn();
      await pumpEventQueue();
      expect(push.status, PushStatus.on);
      expect(device.receiving, isTrue);
    }
    // Chỉ đổi lý do, không phải đổi phiên.
    signOut();
    final calls = device.calls.length;
    auth.emit(const SignedOut(SignedOutReason.signedOutLocallyOnly));
    await pumpEventQueue();
    expect(device.calls, hasLength(calls));
  });

  test('mở app mà không có phiên: huỷ phần còn sót trên máy', () async {
    auth = FakeAuthRepository();
    await start();
    expect(device.calls, isEmpty);
    auth.emit(const SignedOut());
    await pumpEventQueue();
    expect(device.calls, ['unregister']);
  });

  test('mất quyền xem hội thoại: thôi nhận', () async {
    await start(enabled: true);
    auth.emit(SignedIn(testUser(permissions: const {})));
    await pumpEventQueue();
    expect(device.receiving, isFalse);
    expect(server.tokens, ['+ma-1', '-ma-1']);
  });

  test('kho máy hỏng: để yên máy, không nhắc, vẫn bật tay được', () async {
    store.error = const StorageFailure();
    final push = await start();
    expect(push.prompt, PushPrompt.none);
    expect(device.calls, isEmpty);
    expect(await push.turnOn(), PushStatus.on);
  });
}
