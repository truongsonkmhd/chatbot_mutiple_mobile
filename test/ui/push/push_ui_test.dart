import 'dart:async';

import 'package:chatbot_mutiple_mobile/app/app.dart';
import 'package:chatbot_mutiple_mobile/app/push_strings.dart';
import 'package:chatbot_mutiple_mobile/app/strings.dart';
import 'package:chatbot_mutiple_mobile/core/failure.dart';
import 'package:chatbot_mutiple_mobile/models/push.dart';
import 'package:chatbot_mutiple_mobile/repositories/push_device.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../qa/support/qa_server.dart' show loadRealFont;
import '../../support/fake_push.dart';
import '../../support/fakes.dart';
import '../../support/fixtures.dart';

void main() {
  setUpAll(loadRealFont);

  late FakePushDevice device;
  late FakePushRepository server;
  late FakePushStore store;

  setUp(() {
    device = FakePushDevice();
    server = FakePushRepository();
    store = FakePushStore();
  });

  Future<void> pumpApp(WidgetTester tester, {bool push = true}) async {
    await tester.pumpWidget(
      ChatBotMultiApp(
        key: UniqueKey(),
        dependencies: fakeDependencies(
          auth: FakeAuthRepository.signedIn(),
          pushDevice: push ? device : null,
          pushRepository: server,
          pushStore: store,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> openSettings(WidgetTester tester) async {
    await tap(tester, find.byTooltip(AppStrings.account));
    await tap(tester, find.widgetWithText(ListTile, PushStrings.title));
    expect(find.text(PushStrings.thisDevice), findsOneWidget);
  }

  Finder toggle(String label) => find.widgetWithText(SwitchListTile, label);
  bool isOn(WidgetTester tester, String label) =>
      tester.widget<SwitchListTile>(toggle(label)).value;

  final prompt = find.text(PushStrings.prompt);

  testWidgets('dải nhắc: bật xong thì hết và báo', (tester) async {
    device.granted = PushPermission.askable;
    await pumpApp(tester);
    expect(prompt, findsOneWidget);
    await tap(tester, find.text(PushStrings.enable));
    expect(prompt, findsNothing);
    expect(find.text(PushStrings.turnedOn), findsOneWidget);
    expect(device.receiving, isTrue);
  });

  testWidgets('dải nhắc: để sau', (tester) async {
    await pumpApp(tester);
    await tap(tester, find.text(PushStrings.later));
    expect(prompt, findsNothing);
    expect(store.choices[myUserId]?.hiddenUntil, isNotNull);
  });

  testWidgets('dải nhắc: từ chối, chặn hẳn, lỗi mạng', (tester) async {
    device
      ..granted = PushPermission.askable
      ..answer = PushPermission.askable;
    await pumpApp(tester);
    await tap(tester, find.text(PushStrings.enable));
    expect(prompt, findsNothing);
    expect(find.text(PushStrings.declined), findsOneWidget);

    store.choices.clear();
    device
      ..granted = PushPermission.askable
      ..answer = PushPermission.blocked;
    await pumpApp(tester);
    await tap(tester, find.text(PushStrings.enable));
    expect(find.text(PushStrings.promptBlocked), findsOneWidget);
    await tap(tester, find.text(PushStrings.openSettings));
    expect(device.calls.last, 'settings');

    store.choices.clear();
    device.granted = PushPermission.granted;
    server.onRegister = (_) async => throw const NetworkFailure();
    await pumpApp(tester);
    await tap(tester, find.text(PushStrings.enable));
    expect(prompt, findsOneWidget);
    expect(find.textContaining(PushStrings.failed), findsOneWidget);
    expect(find.textContaining('ma-'), findsNothing);
  });

  testWidgets('đang bật thì khoá nút, không gọi hai lần', (tester) async {
    final answer = Completer<String>();
    device.onRegister = () => answer.future;
    await pumpApp(tester);
    await tester.tap(find.text(PushStrings.enable));
    await tester.tap(find.text(PushStrings.enable));
    await tester.pumpAndSettle();
    expect(find.text(PushStrings.enabling), findsOneWidget);
    expect(device.calls.where((call) => call == 'register'), hasLength(1));
    answer.complete('ma');
    await tester.pumpAndSettle();
    expect(prompt, findsNothing);
  });

  testWidgets('không có phần thông báo: không dải nhắc, không mục', (
    tester,
  ) async {
    await pumpApp(tester, push: false);
    expect(prompt, findsNothing);
    await tap(tester, find.byTooltip(AppStrings.account));
    expect(find.text(PushStrings.title), findsNothing);
  });

  testWidgets('iOS: không nhắc, màn cài đặt nói rõ chưa hỗ trợ', (
    tester,
  ) async {
    device = FakePushDevice(supported: false);
    await pumpApp(tester);
    expect(prompt, findsNothing);
    await openSettings(tester);
    expect(find.text(PushStrings.unsupported), findsOneWidget);
    expect(toggle(PushStrings.deviceSwitch), findsNothing);
    expect(isOn(tester, PushStrings.kindLabel(PushKind.newMessage)), isTrue);
  });

  testWidgets('cài đặt: bật, gửi thử, tắt', (tester) async {
    store.choices[myUserId] = const PushChoice(enabled: false);
    await pumpApp(tester);
    await openSettings(tester);
    expect(find.text(PushStrings.off), findsOneWidget);
    expect(find.text(PushStrings.sendTest), findsNothing);

    await tap(tester, toggle(PushStrings.deviceSwitch));
    expect(find.text(PushStrings.on), findsOneWidget);
    await tap(tester, find.text(PushStrings.sendTest));
    expect(server.testCalls, 1);
    expect(find.text(PushStrings.testSent), findsOneWidget);

    server.onTest = () async => throw const NetworkFailure();
    await tap(tester, find.text(PushStrings.sendTest));
    expect(find.text(AppStrings.errorNetwork), findsOneWidget);

    await tap(tester, toggle(PushStrings.deviceSwitch));
    expect(find.text(PushStrings.off), findsOneWidget);
    expect(device.receiving, isFalse);
  });

  testWidgets('cài đặt: chặn trong máy, quay về app thì tự bật', (
    tester,
  ) async {
    store.choices[myUserId] = const PushChoice(enabled: false);
    device.granted = PushPermission.blocked;
    await pumpApp(tester);
    await openSettings(tester);
    expect(find.text(PushStrings.blocked), findsOneWidget);
    await tap(tester, find.text(PushStrings.openSettings));

    device.granted = PushPermission.granted;
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(find.text(PushStrings.on), findsOneWidget);

    device.onOpenSettings = () async => throw StateError('hỏng');
    device.granted = PushPermission.blocked;
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    await tap(tester, find.text(PushStrings.openSettings));
    expect(find.text(PushStrings.openSettingsFailed), findsOneWidget);
  });

  testWidgets('cài đặt: máy chủ chưa bật, lỗi, máy không nhận được', (
    tester,
  ) async {
    server.key = null;
    await pumpApp(tester);
    expect(prompt, findsNothing);
    await openSettings(tester);
    expect(find.text(PushStrings.serverOff), findsOneWidget);
    server.key = 'k';
    await tap(tester, find.text(PushStrings.checkAgain));
    expect(find.text(PushStrings.off), findsOneWidget);

    device.onRegister = () async => throw const PushUnavailableException();
    await tap(tester, toggle(PushStrings.deviceSwitch));
    expect(find.text(PushStrings.failed), findsOneWidget);
    device.onRegister = () async =>
        throw const PushUnavailableException(canRetry: false);
    await tap(tester, find.text(AppStrings.retry));
    expect(find.text(PushStrings.unavailable), findsOneWidget);
    expect(toggle(PushStrings.deviceSwitch), findsNothing);
  });

  testWidgets('loại thông báo: đổi ngay, lỗi thì hoàn lại', (tester) async {
    await pumpApp(tester);
    await openSettings(tester);
    final label = PushStrings.kindLabel(PushKind.assigned);
    final answer = Completer<void>();
    server.onSetKind = (_, _) => answer.future;
    await tap(tester, toggle(label));
    expect(isOn(tester, label), isFalse);
    answer.completeError(const NetworkFailure());
    await tester.pumpAndSettle();
    expect(isOn(tester, label), isTrue);
    expect(find.textContaining(PushStrings.kindNotSaved), findsOneWidget);
    expect(isOn(tester, PushStrings.kindLabel(PushKind.newChat)), isTrue);
  });

  testWidgets('loại thông báo: đổi liên tiếp thì lưu giá trị cuối', (
    tester,
  ) async {
    await pumpApp(tester);
    await openSettings(tester);
    final label = PushStrings.kindLabel(PushKind.newMessage);
    final first = Completer<void>();
    server.onSetKind = (_, _) => first.future;
    await tap(tester, toggle(label));
    await tap(tester, toggle(label));
    await tap(tester, toggle(label));
    await tap(tester, toggle(label));
    server.onSetKind = (_, _) async {};
    first.complete();
    await tester.pumpAndSettle();
    expect(server.kindCalls, [
      (PushKind.newMessage, false),
      (PushKind.newMessage, true),
    ]);
    expect(isOn(tester, label), isTrue);
  });

  testWidgets('loại thông báo: không tải được thì thử lại', (tester) async {
    server.onFetchKinds = () async => throw const NetworkFailure();
    await pumpApp(tester);
    await openSettings(tester);
    expect(find.text(PushStrings.kindsFailed), findsOneWidget);
    server.onFetchKinds = () async => server.kinds;
    await tap(tester, find.text(AppStrings.retry));
    expect(isOn(tester, PushStrings.kindLabel(PushKind.newMessage)), isTrue);
  });

  for (final brightness in Brightness.values) {
    testWidgets('320x568 chữ 200% ${brightness.name}: không tràn, đủ nhãn', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = const Size(320, 568);
      tester.platformDispatcher
        ..textScaleFactorTestValue = 2
        ..platformBrightnessTestValue = brightness;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);

      Future<void> check() async {
        expect(tester.takeException(), isNull);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
      }

      await pumpApp(tester);
      expect(prompt, findsOneWidget);
      await check();
      store.choices[myUserId] = const PushChoice(enabled: true);
      device.granted = PushPermission.blocked;
      await pumpApp(tester);
      expect(find.text(PushStrings.promptBlocked), findsOneWidget);
      await check();
      await openSettings(tester);
      await check();
      device.granted = PushPermission.granted;
      await pumpApp(tester);
      await openSettings(tester);
      expect(find.text(PushStrings.on), findsOneWidget);
      await check();
      await tester.drag(find.byType(ListView).last, const Offset(0, -600));
      await tester.pumpAndSettle();
      await check();
      semantics.dispose();
    });
  }
}
