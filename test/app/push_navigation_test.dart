import 'dart:async';

import 'package:chatbot_mutiple_mobile/app/app.dart';
import 'package:chatbot_mutiple_mobile/repositories/auth_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_push.dart';
import '../support/fakes.dart';
import '../support/fixtures.dart';

void main() {
  late FakeAuthRepository auth;
  late FakePushDevice device;
  late int closedCount;

  setUp(() {
    auth = FakeAuthRepository.signedIn();
    device = FakePushDevice();
    closedCount = 0;
  });

  Future<void> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(
      ChatBotMultiApp(
        dependencies: fakeDependencies(auth: auth, pushDevice: device),
        loginBuilder: (_, _) => const Scaffold(body: Text('đăng nhập')),
        inboxBuilder: (_, _, onOpen) => Scaffold(
          body: TextButton(
            onPressed: () async {
              await onOpen('A');
              closedCount++;
            },
            child: const Text('hộp thư'),
          ),
        ),
        conversationBuilder: (_, _, id) =>
            Scaffold(appBar: AppBar(), body: Text('hội thoại $id')),
      ),
    );
    await tester.pump();
  }

  Finder conversation(String id) => find.text('hội thoại $id');

  Future<void> tapPush(WidgetTester tester, String id) async {
    device.tap(id);
    await tester.pumpAndSettle();
  }

  Future<void> back(WidgetTester tester) async {
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
  }

  testWidgets('khởi động lạnh: chờ khôi phục phiên rồi mới mở', (tester) async {
    auth = FakeAuthRepository();
    device.opened = 'A';
    await pumpApp(tester);
    expect(find.byType(SplashScreen), findsOneWidget);
    auth.emit(SignedIn(testUser()));
    await tester.pumpAndSettle();
    expect(conversation('A'), findsOneWidget);
    await back(tester);
    expect(find.text('hộp thư'), findsOneWidget);
  });

  testWidgets('khởi động lạnh mà máy trả đích muộn: vẫn mở', (tester) async {
    final opened = Completer<String?>();
    device.onTakeOpened = () => opened.future;
    await pumpApp(tester);
    opened.complete('A');
    await tester.pumpAndSettle();
    expect(conversation('A'), findsOneWidget);
  });

  testWidgets('chưa đăng nhập hoặc hết phiên: bỏ đích', (tester) async {
    auth = FakeAuthRepository();
    device.opened = 'A';
    await pumpApp(tester);
    auth.emit(const SignedOut());
    await tester.pumpAndSettle();
    await tapPush(tester, 'B');
    expect(find.text('đăng nhập'), findsOneWidget);
    auth.emit(SignedIn(testUser()), newEpoch: true);
    await tester.pumpAndSettle();
    expect(find.text('hộp thư'), findsOneWidget);
    expect(conversation('A'), findsNothing);
    expect(conversation('B'), findsNothing);
  });

  testWidgets('đích về muộn sau khi đổi phiên: bỏ', (tester) async {
    final opened = Completer<String?>();
    device.onTakeOpened = () => opened.future;
    await pumpApp(tester);
    auth
      ..emit(const SignedOut(SignedOutReason.signedOut), newEpoch: true)
      ..emit(SignedIn(testUser(id: colleagueId)), newEpoch: true);
    opened.complete('A');
    await tester.pumpAndSettle();
    expect(conversation('A'), findsNothing);
  });

  testWidgets('không có quyền xem: bỏ đích', (tester) async {
    auth = FakeAuthRepository.signedIn(permissions: const {});
    device.opened = 'A';
    await pumpApp(tester);
    await tester.pumpAndSettle();
    auth.emit(SignedIn(testUser()));
    await tester.pumpAndSettle();
    expect(find.text('hộp thư'), findsOneWidget);
  });

  testWidgets('đang ở hội thoại khác: thay chỗ, không chồng', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('hộp thư'));
    await tester.pumpAndSettle();
    for (final id in ['B', 'A', 'B', 'C']) {
      await tapPush(tester, id);
      expect(conversation(id), findsOneWidget);
    }
    expect(closedCount, 0, reason: 'hộp thư chờ tới khi thật sự quay về');
    await back(tester);
    expect(find.text('hộp thư'), findsOneWidget);
    expect(closedCount, 1);

    // Mở lại bình thường được.
    await tester.tap(find.text('hộp thư'));
    await tester.pumpAndSettle();
    expect(conversation('A'), findsOneWidget);
  });

  testWidgets('chạm liên tiếp khi màn đang chuyển: ra màn cuối', (
    tester,
  ) async {
    await pumpApp(tester);
    device
      ..tap('A')
      ..tap('B');
    await tester.pump(const Duration(milliseconds: 50));
    device.tap('C');
    await tester.pumpAndSettle();
    expect(conversation('C'), findsOneWidget);
    await back(tester);
    expect(find.text('hộp thư'), findsOneWidget);
  });

  testWidgets('chạm ngay khi đang quay về: vẫn mở', (tester) async {
    await pumpApp(tester);
    await tapPush(tester, 'A');
    await tester.tap(find.byType(BackButton));
    await tester.pump(const Duration(milliseconds: 20));
    await tapPush(tester, 'A');
    expect(conversation('A'), findsOneWidget);
  });

  testWidgets('đang mở hộp thoại, bảng chọn, màn khác: đóng rồi mở', (
    tester,
  ) async {
    await pumpApp(tester);
    final context = tester.element(find.text('hộp thư'));
    unawaited(
      Navigator.of(context).push<void>(
        MaterialPageRoute(builder: (_) => const Scaffold(body: Text('khác'))),
      ),
    );
    await tester.pumpAndSettle();
    Object? answer = 'chưa đóng';
    unawaited(
      showDialog<bool>(
        context: context,
        builder: (_) => const AlertDialog(title: Text('hỏi')),
      ).then((value) => answer = value),
    );
    await tester.pumpAndSettle();
    await tapPush(tester, 'A');
    expect(answer, isNull);
    expect(conversation('A'), findsOneWidget);
    await back(tester);
    expect(find.text('hộp thư'), findsOneWidget);
  });

  testWidgets('hội thoại đang xem: báo máy đúng lúc', (tester) async {
    await pumpApp(tester);
    await tapPush(tester, 'A');
    expect(device.visible, ['A']);

    final context = tester.element(conversation('A'));
    unawaited(
      showDialog<void>(
        context: context,
        builder: (_) => const AlertDialog(title: Text('hỏi')),
      ),
    );
    await tester.pumpAndSettle();
    expect(device.visible, ['A'], reason: 'hộp thoại không che cả màn');
    Navigator.of(context).pop();
    await tester.pumpAndSettle();

    unawaited(
      Navigator.of(context).push<void>(
        MaterialPageRoute(builder: (_) => const Scaffold(body: Text('ảnh'))),
      ),
    );
    await tester.pumpAndSettle();
    expect(device.visible, ['A', null]);
    Navigator.of(tester.element(find.text('ảnh'))).pop();
    await tester.pumpAndSettle();
    expect(device.visible, ['A', null, 'A']);

    device.visible.clear();
    for (final state in const [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    expect(device.visible, [null, 'A']);

    device.visible.clear();
    await tapPush(tester, 'B');
    expect(device.visible.last, 'B');
    await back(tester);
    expect(device.visible.last, isNull);

    await tapPush(tester, 'C');
    auth.emit(const SignedOut(SignedOutReason.expired), newEpoch: true);
    await tester.pumpAndSettle();
    expect(device.visible.last, isNull);
  });

  testWidgets('máy chưa có phần thông báo: app chạy như cũ', (tester) async {
    device = FakePushDevice(supported: false, opened: 'A');
    await pumpApp(tester);
    await tester.pumpAndSettle();
    expect(find.text('hộp thư'), findsOneWidget);
    expect(device.visible, isEmpty);
  });
}
