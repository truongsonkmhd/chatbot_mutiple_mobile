import 'dart:async';

import 'package:chatbot_mutiple_mobile/app/presence_controller.dart';
import 'package:chatbot_mutiple_mobile/core/failure.dart';
import 'package:chatbot_mutiple_mobile/repositories/auth_repository.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_clock.dart';
import '../support/fake_profile.dart';
import '../support/fakes.dart';
import '../support/fixtures.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  late FakeClock clock;
  late FakeAuthRepository auth;
  late FakeProfileRepository profile;
  late PresenceController presence;

  void move(List<AppLifecycleState> states) =>
      states.forEach(binding.handleAppLifecycleStateChanged);
  void hide() => move([AppLifecycleState.inactive, AppLifecycleState.hidden]);
  void show() => move([AppLifecycleState.inactive, AppLifecycleState.resumed]);

  SignedIn as({bool? online, String id = myUserId}) =>
      SignedIn(testUser(id: id).withProfile(isOnline: online));

  setUp(() {
    move([AppLifecycleState.resumed]);
    clock = FakeClock();
    auth = FakeAuthRepository();
    profile = FakeProfileRepository(auth);
    presence = PresenceController(auth: auth, profile: profile, clock: clock);
  });
  tearDown(() => presence.dispose());

  int beats() => profile.calls.length;
  Future<void> pass(int seconds) => clock.elapse(Duration(seconds: seconds));

  test('chỉ báo khi đã đăng nhập và đang trực', () async {
    await pass(300);
    auth.emit(as());
    auth.emit(as(online: false));
    await pass(300);
    expect(beats(), 0);
    auth.emit(as(online: true));
    await pass(0);
    expect(beats(), 1);
    auth.emit(as(online: false));
    await pass(300);
    expect(beats(), 1);
    expect(clock.activeTimers, 0);
  });

  test('theo khoảng server trả, có chặn dưới', () async {
    profile.onHeartbeat = () async => const Duration(seconds: 90);
    auth.emit(as(online: true), newEpoch: true);
    await pass(89);
    expect(beats(), 1);
    await pass(1);
    expect(beats(), 2);
    profile.onHeartbeat = () async => const Duration(milliseconds: 1);
    await pass(90);
    expect(beats(), 3);
    await pass(10);
    expect(beats(), 5);
  });

  test('lỗi thì im lặng, lượt sau thử lại', () async {
    profile.onHeartbeat = () async => throw const NetworkFailure();
    auth.emit(as(online: true));
    await pass(59);
    expect(beats(), 1);
    await pass(1);
    expect(beats(), 2);
  });

  test('ra nền thì dừng; quay lại chỉ báo khi đã tới hạn', () async {
    auth.emit(as(online: true));
    await pass(20);
    hide();
    await pass(10);
    show();
    await pass(29);
    expect(beats(), 1);
    await pass(1);
    expect(beats(), 2);
    hide();
    await pass(600);
    expect(beats(), 2);
    show();
    await pass(0);
    expect(beats(), 3);
  });

  test('làm mới phiên không báo dồn; đổi người thì báo ngay', () async {
    auth.emit(as(online: true), newEpoch: true);
    await pass(10);
    auth.emit(as(online: true));
    await pass(10);
    expect(beats(), 1);
    auth.emit(const SignedOut(), newEpoch: true);
    await pass(600);
    expect(beats(), 1);
    auth.emit(as(online: true, id: colleagueId), newEpoch: true);
    await pass(0);
    expect(beats(), 2);
  });

  test('lượt đang treo không chồng lượt mới', () async {
    final answer = Completer<Duration?>();
    profile.onHeartbeat = () => answer.future;
    auth.emit(as(online: true));
    hide();
    await pass(600);
    show();
    await pass(0);
    expect(beats(), 1);
    answer.complete(const Duration(seconds: 30));
    await pass(0);
    expect(beats(), 2);
  });
}
