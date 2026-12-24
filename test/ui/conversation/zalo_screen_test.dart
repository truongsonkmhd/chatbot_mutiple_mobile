import 'package:chatbot_mutiple_mobile/app/strings.dart';
import 'package:chatbot_mutiple_mobile/app/theme.dart';
import 'package:chatbot_mutiple_mobile/app/zalo_strings.dart';
import 'package:chatbot_mutiple_mobile/core/failure.dart';
import 'package:chatbot_mutiple_mobile/data/memory_zalo_outbox.dart';
import 'package:chatbot_mutiple_mobile/models/zalo.dart';
import 'package:chatbot_mutiple_mobile/repositories/zalo_repository.dart';
import 'package:chatbot_mutiple_mobile/ui/conversation/composer.dart';
import 'package:chatbot_mutiple_mobile/ui/conversation/conversation_screen.dart';
import 'package:chatbot_mutiple_mobile/ui/conversation/conversation_view_model.dart';
import 'package:chatbot_mutiple_mobile/ui/conversation/zalo_composer.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../qa/support/qa_server.dart' show loadRealFont;
import '../../support/fake_clock.dart';
import '../../support/fake_zalo.dart';
import '../../support/fakes.dart';
import '../../support/fixtures.dart';

void main() {
  setUpAll(loadRealFont);

  late FakeAuthRepository auth;
  late FakeZaloRepository server;
  late FakeConversationRepository conversations;
  late MemoryZaloOutbox outbox;
  late FakeClock clock;

  setUp(() {
    auth = FakeAuthRepository.signedIn();
    server = FakeZaloRepository();
    conversations = FakeConversationRepository(
      testDetail(channel: 'zalo_personal', userId: myUserId),
    );
    clock = FakeClock();
    outbox = MemoryZaloOutbox(repository: server, auth: auth, clock: clock);
  });

  void unheld() => conversations.detail = testDetail(channel: 'zalo_personal');

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }
  }

  Future<void> open(WidgetTester tester, {ThemeData? theme}) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: theme ?? AppTheme.light,
        home: ConversationScreen(
          sessionId: sessionId,
          auth: auth,
          conversations: conversations,
          outbox: FakeOutbox(),
          images: FakeImageLibrary(),
          clock: clock,
          zalo: ZaloChannel(repository: server, outbox: outbox),
        ),
      ),
    );
    await settle(tester);
  }

  Future<void> poll(WidgetTester tester) async {
    await clock.elapse(ConversationViewModel.pollInterval);
    await settle(tester);
  }

  final input = find.byType(TextField);
  String draft(WidgetTester tester) =>
      tester.widget<TextField>(input).controller!.text;
  Finder button(String label) => find.ancestor(
    of: find.text(label),
    matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
  );
  bool enabled(WidgetTester tester, String label) =>
      tester.widget<ButtonStyleButton>(button(label)).enabled;
  Future<void> press(WidgetTester tester, String label) async {
    await tester.ensureVisible(button(label).last);
    await tester.tap(button(label).last);
    await settle(tester);
  }

  Future<void> say(WidgetTester tester, String text) async {
    await tester.enterText(input, text);
    await tester.pump();
    await tester.tap(find.byTooltip(AppStrings.send));
    await settle(tester);
  }

  testWidgets('ô soạn Zalo riêng, gửi xong thì trống', (tester) async {
    await open(tester);
    expect(find.byType(ZaloComposer), findsOneWidget);
    expect(find.byType(Composer), findsNothing);
    await say(tester, 'Chào bạn');
    expect(draft(tester), isEmpty);
    expect(server.sendCalls.single.text, 'Chào bạn');
    expect(conversations.sendCalls, isEmpty);
    expect(find.text('Chào bạn'), findsOneWidget);
    expect(find.textContaining('Đã gửi'), findsOneWidget);
  });

  testWidgets('khoá: nói lý do, giữ chữ, phím tắt cũng không gửi', (
    tester,
  ) async {
    server.state = zaloState(blocked: 'session_lost');
    await open(tester);
    final reason = ZaloStrings.blocked('session_lost');
    expect(find.text(reason), findsOneWidget);
    await tester.enterText(input, 'đang soạn');
    await tester.pump();
    await tester.tap(find.byTooltip(reason));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await settle(tester);
    expect(server.sendCalls, isEmpty);
    expect(draft(tester), 'đang soạn');
    server.state = zaloState();
    await poll(tester);
    expect(find.text(reason), findsNothing);
    expect(draft(tester), 'đang soạn');
  });

  testWidgets('404: chỉ xem kèm lời giải thích, hội thoại vẫn hiện', (
    tester,
  ) async {
    server.onFetch = () async => throw const NotFoundFailure();
    conversations.detail = testDetail(
      channel: 'zalo_personal',
      userId: myUserId,
      messages: [testMessage(text: 'Còn phòng không?')],
    );
    await open(tester);
    expect(input, findsNothing);
    expect(find.textContaining(ZaloStrings.off), findsOneWidget);
    expect(find.text('Còn phòng không?'), findsOneWidget);
  });

  group('tin lỗi', () {
    testWidgets('mất phản hồi: có Gửi lại, không có Soạn lại', (tester) async {
      server
        ..state = zaloState(complete: false)
        ..onSend = (_) async => throw const TimeoutFailure();
      await open(tester);
      await say(tester, 'Chào bạn');
      expect(find.text(ZaloStrings.outcomeUnknown), findsOneWidget);
      expect(button(AppStrings.compose), findsNothing);
      expect(button(AppStrings.discard), findsOneWidget);
      server.onSend = (_) async =>
          const ZaloCommand(commandId: 'x', status: ZaloSendStatus.sent);
      await press(tester, AppStrings.resend);
      expect(server.sendCalls.map((c) => c.clientId).toSet(), hasLength(1));
      expect(server.sendCalls, hasLength(2));
    });

    testWidgets('server từ chối: Soạn lại đưa chữ về ô', (tester) async {
      server.onSend = (_) async => throw const ValidationFailure();
      await open(tester);
      await say(tester, 'Chào bạn');
      expect(button(AppStrings.resend), findsNothing);
      await press(tester, AppStrings.compose);
      expect(draft(tester), 'Chào bạn');
      expect(outbox.unsentCount, 0);
      server.onSend = (_) async =>
          const ZaloCommand(commandId: 'x', status: ZaloSendStatus.sent);
      await tester.tap(find.byTooltip(AppStrings.send));
      await settle(tester);
      expect(server.sendCalls.map((c) => c.clientId).toSet(), hasLength(2));
    });

    for (final status in [ZaloSendStatus.failed, ZaloSendStatus.cancelled]) {
      testWidgets('${status.name}: Soạn lại, bấm hai lần không nhân đôi', (
        tester,
      ) async {
        server.state = zaloState(
          sends: [
            zaloSend('x', status: status, text: 'Lỗi', lastError: 'mode_off'),
          ],
        );
        await open(tester);
        expect(find.text(ZaloStrings.status(status)), findsOneWidget);
        expect(find.text(ZaloStrings.blocked('mode_off')), findsOneWidget);
        expect(button(AppStrings.resend), findsNothing);
        await press(tester, AppStrings.compose);
        await press(tester, AppStrings.compose);
        expect(draft(tester), 'Lỗi');
        expect(server.sendCalls, isEmpty);
      });
    }

    testWidgets('unknown: chỉ dặn mở Zalo kiểm tra, không có nút', (
      tester,
    ) async {
      server.state = zaloState(
        sends: [zaloSend('x', status: ZaloSendStatus.unknown)],
      );
      await open(tester);
      expect(find.text(ZaloStrings.unknownHint), findsOneWidget);
      for (final label in [
        AppStrings.resend,
        AppStrings.compose,
        AppStrings.discard,
      ]) {
        expect(button(label), findsNothing);
      }
    });
  });

  group('nháp', () {
    setUp(() {
      unheld();
      server.state = zaloState(drafts: [zaloDraft()]);
    });

    testWidgets('ghi rõ chưa gửi; duyệt phải xác nhận nguyên văn', (
      tester,
    ) async {
      await open(tester);
      expect(find.text(ZaloStrings.draftTitle('Bot')), findsOneWidget);
      expect(input, findsNothing);
      final inDialog = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Dạ bên em còn phòng ạ'),
      );
      await press(tester, ZaloStrings.approve);
      expect(inDialog, findsOneWidget);
      await press(tester, AppStrings.cancel);
      expect(server.approveCalls, isEmpty);
      await press(tester, ZaloStrings.approve);
      await press(tester, ZaloStrings.approve);
      expect(server.approveCalls.single.text, 'Dạ bên em còn phòng ạ');
      expect(find.text(ZaloStrings.approved), findsOneWidget);
    });

    testWidgets('nháp đổi lúc đang hỏi: không gửi', (tester) async {
      await open(tester);
      await press(tester, ZaloStrings.approve);
      server.state = zaloState(
        drafts: [zaloDraft(text: 'Bản khác', revision: 4)],
      );
      await press(tester, ZaloStrings.approve);
      expect(server.approveCalls, isEmpty);
      expect(find.text(ZaloStrings.draftChanged), findsOneWidget);
      expect(find.text('Bản khác'), findsOneWidget);
    });

    testWidgets('chưa gửi được: khoá Duyệt, vẫn bỏ được', (tester) async {
      server.state = zaloState(blocked: 'mode_off', drafts: [zaloDraft()]);
      await open(tester);
      expect(enabled(tester, ZaloStrings.approve), isFalse);
      expect(
        find.textContaining(ZaloStrings.blocked('mode_off')),
        findsOneWidget,
      );
      await press(tester, ZaloStrings.discardDraft);
      expect(server.discardCalls, ['nhap-1']);
    });

    testWidgets('đồng nghiệp đang giữ: không có nút', (tester) async {
      conversations.detail = testDetail(
        channel: 'zalo_personal',
        userId: colleagueId,
        userName: 'B',
      );
      await open(tester);
      expect(button(ZaloStrings.approve), findsNothing);
      expect(button(ZaloStrings.discardDraft), findsNothing);
    });
  });

  testWidgets('Đóng khi server còn tin chờ: hỏi thêm một lần', (tester) async {
    server.state = zaloState(
      sends: [zaloSend('x', status: ZaloSendStatus.pending)],
    );
    await open(tester);
    await press(tester, AppStrings.close);
    expect(find.text(ZaloStrings.waitingBody(1)), findsOneWidget);
    await press(tester, AppStrings.cancel);
    expect(conversations.calls, isNot(contains('close')));
    await press(tester, AppStrings.close);
    await press(tester, ZaloStrings.goOn);
    expect(find.text(ZaloStrings.closeBody), findsOneWidget);
  });

  for (final (name, theme) in [
    ('sáng', AppTheme.light),
    ('tối', AppTheme.dark),
  ]) {
    for (final held in [true, false]) {
      testWidgets('320x568 chữ 200% nền $name, giữ: $held, không tràn', (
        tester,
      ) async {
        tester.view
          ..devicePixelRatio = 1
          ..physicalSize = const Size(320, 568);
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        if (!held) unheld();
        server
          ..state = zaloState(
            blocked: 'thread_not_allowed',
            attention: 'needs_staff',
            drafts: [
              if (!held)
                zaloDraft(text: 'Dạ còn ạ. ' * 30, intent: 'needs_review'),
            ],
            sends: [
              for (final status in ZaloSendStatus.values)
                zaloSend(status.name, status: status, text: 'Tin ' * 20),
            ],
          )
          ..onSend = (_) async => throw const TimeoutFailure();
        await open(tester, theme: theme);
        expect(tester.takeException(), isNull);
        if (held) {
          await tester.enterText(input, 'dòng\n' * 12);
          await tester.pump();
          expect(tester.takeException(), isNull);
          tester.view.viewInsets = const FakeViewPadding(bottom: 260);
          await settle(tester);
          expect(tester.takeException(), isNull);
          tester.view.viewInsets = FakeViewPadding.zero;
          server.state = zaloState(complete: false);
          await poll(tester);
          await say(tester, 'Tin dài ' * 20);
        } else {
          server.state = zaloState(
            drafts: [zaloDraft(text: 'Dạ còn ạ. ' * 30)],
          );
          await poll(tester);
          await press(tester, ZaloStrings.approve);
          expect(find.byType(AlertDialog), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
      });
    }
  }
}
