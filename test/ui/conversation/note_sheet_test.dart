import 'dart:async';

import 'package:chatbot_mutiple_mobile/app/app.dart';
import 'package:chatbot_mutiple_mobile/app/strings.dart';
import 'package:chatbot_mutiple_mobile/app/theme.dart';
import 'package:chatbot_mutiple_mobile/core/failure.dart';
import 'package:chatbot_mutiple_mobile/models/conversation.dart';
import 'package:chatbot_mutiple_mobile/models/outgoing_message.dart';
import 'package:chatbot_mutiple_mobile/repositories/auth_repository.dart';
import 'package:chatbot_mutiple_mobile/ui/conversation/composer.dart';
import 'package:chatbot_mutiple_mobile/ui/conversation/conversation_drafts.dart';
import 'package:chatbot_mutiple_mobile/ui/conversation/conversation_screen.dart';
import 'package:chatbot_mutiple_mobile/ui/conversation/conversation_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_clock.dart';
import '../../support/fakes.dart';
import '../../support/fixtures.dart';

ConversationNote mine(int id, String body, {String? agentName}) =>
    ConversationNote(
      id: id,
      body: body,
      createdAt: testNow,
      userId: myUserId,
      agentName: agentName,
    );

void main() {
  late FakeAuthRepository auth;
  late FakeConversationRepository repo;
  late FakeOutbox outbox;
  late FakeClock clock;

  setUp(() {
    auth = FakeAuthRepository.signedIn();
    repo = FakeConversationRepository(testDetail(userId: myUserId));
    outbox = FakeOutbox();
    clock = FakeClock();
  });

  ConversationDetail withNote(String body) => testDetail(
    userId: myUserId,
    notes: [testNote(id: 8, body: body)],
  );

  Future<void> openScreen(WidgetTester tester, {ThemeData? theme}) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: theme ?? AppTheme.light,
        home: ConversationScreen(
          key: UniqueKey(),
          sessionId: sessionId,
          auth: auth,
          conversations: repo,
          outbox: outbox,
          images: FakeImageLibrary(),
          clock: clock,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  final menuItem = find.text(AppStrings.writeNote);
  final sheet = find.byType(BottomSheet);
  final field = find.descendant(of: sheet, matching: find.byType(TextField));
  final reply = find.descendant(
    of: find.byType(Composer),
    matching: find.byType(TextField),
  );
  final save = find.descendant(of: sheet, matching: find.byType(FilledButton));
  final closeButton = find.byTooltip(AppStrings.closeNote);

  Future<void> openMenu(WidgetTester tester) async {
    await tester.tap(find.byTooltip(AppStrings.moreActions));
    await tester.pumpAndSettle();
  }

  Future<void> openSheet(WidgetTester tester) async {
    await openMenu(tester);
    await tester.tap(menuItem);
    await tester.pumpAndSettle();
    expect(sheet, findsOneWidget);
  }

  Future<void> write(WidgetTester tester, String text) async {
    await tester.enterText(field, text);
    await tester.pump();
  }

  String textOf(WidgetTester tester, Finder finder) =>
      tester.widget<TextField>(finder).controller!.text;
  bool canSave(WidgetTester tester) =>
      tester.widget<FilledButton>(save).onPressed != null;

  group('mục trong menu', () {
    for (final (name, detail) in [
      ('mình giữ', testDetail(userId: myUserId)),
      ('đồng nghiệp giữ', testDetail(userId: colleagueId)),
      ('AI giữ', testDetail()),
      ('đã đóng', testDetail(status: ConversationStatus.closed)),
      ('Zalo cá nhân', testDetail(channel: 'zalo_personal')),
    ]) {
      for (final (role, permissions, shown) in [
        ('quản lý phần mình', manageAssigned, true),
        ('quản lý tất cả', manageAll, true),
        ('chỉ xem', viewOnly, false),
      ]) {
        testWidgets('$name × $role', (tester) async {
          auth = FakeAuthRepository(
            SignedIn(testUser(permissions: permissions)),
          );
          repo.detail = detail;
          await openScreen(tester);
          await openMenu(tester);
          expect(menuItem, shown ? findsOneWidget : findsNothing);
          if (!shown) return;
          await tester.tap(menuItem);
          await tester.pumpAndSettle();
          await write(tester, 'Nhớ gọi lại');
          await tester.tap(save);
          await tester.pumpAndSettle();
          expect(repo.noteCalls, hasLength(1));
        });
      }
    }
  });

  group('lưu', () {
    testWidgets(
      'khoá lưu và đóng khi chờ; xong thì đóng, hiện ngay, hết nháp',
      (tester) async {
        repo.detail = testDetail(userId: myUserId, notes: [testNote()]);
        final result = Completer<ConversationDetail>();
        repo.onAddNote = (_) => result.future;
        await openScreen(tester);
        await openSheet(tester);
        expect(find.text(AppStrings.notePrivate), findsOneWidget);
        expect(canSave(tester), isFalse);
        await write(tester, ' Khách thích tầng cao ');

        await tester.tap(save);
        await tester.tap(save);
        await tester.pump();
        expect(repo.noteCalls, hasLength(1));
        expect(repo.noteCalls.single.body, 'Khách thích tầng cao');
        expect(repo.noteCalls.single.currentUserId, myUserId);
        expect(repo.noteCalls.single.knownNoteIds, {7});
        expect(find.text(AppStrings.savingNote), findsOneWidget);
        expect(canSave(tester), isFalse);
        expect(tester.widget<TextField>(field).readOnly, isTrue);

        // Nút đóng, chạm ngoài, nút Back và kéo xuống đều không đóng được.
        await tester.tap(closeButton);
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await tester.fling(
          find.text(AppStrings.notePrivate),
          const Offset(0, 400),
          2000,
        );
        await tester.pumpAndSettle();
        expect(sheet, findsOneWidget);

        result.complete(withNote('Khách thích tầng cao'));
        await tester.pumpAndSettle();
        expect(sheet, findsNothing);
        expect(find.text('Khách thích tầng cao'), findsOneWidget);
        await openSheet(tester);
        expect(textOf(tester, field), '');
      },
    );

    testWidgets('chữ ghi chú không bao giờ vào hàng gửi hay ô trả lời', (
      tester,
    ) async {
      await openScreen(tester);
      await tester.enterText(reply, 'Chào khách');
      await openSheet(tester);
      await write(tester, 'Bí mật');
      expect(textOf(tester, reply), 'Chào khách');

      repo.onAddNote = (_) async => throw const ValidationFailure();
      await tester.tap(save);
      await tester.pumpAndSettle();
      await tester.tap(closeButton);
      await tester.pumpAndSettle();
      expect(textOf(tester, reply), 'Chào khách');
      await openSheet(tester);
      expect(textOf(tester, field), 'Bí mật');

      repo.onAddNote = (body) async => withNote(body);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(outbox.sent, isEmpty);
      expect(repo.sendCalls, isEmpty);
      expect(textOf(tester, reply), 'Chào khách');

      await tester.tap(find.byTooltip(AppStrings.send));
      await tester.pumpAndSettle();
      expect(outbox.sent.single.text, 'Chào khách');
    });

    for (final (failure, text) in <(AppFailure, String)>[
      (const ForbiddenFailure(), AppStrings.errorNoteForbidden),
      (const NotFoundFailure(), AppStrings.conversationGone),
      (const ValidationFailure(), AppStrings.errorUnknown),
      (const NetworkFailure(), AppStrings.noteOutcomeUnknown),
      (const TimeoutFailure(), AppStrings.noteOutcomeUnknown),
      (const ServerFailure(503), AppStrings.noteOutcomeUnknown),
    ]) {
      testWidgets('${failure.runtimeType}: giữ chữ, báo tại tấm, tải lại', (
        tester,
      ) async {
        repo.onAddNote = (_) async => throw failure;
        await openScreen(tester);
        await openSheet(tester);
        await write(tester, 'Ghi chú');
        final fetches = repo.calls.where((call) => call == 'fetch').length;
        await tester.tap(save);
        await tester.pumpAndSettle();
        expect(
          find.descendant(of: sheet, matching: find.text(text)),
          findsOneWidget,
        );
        expect(textOf(tester, field), 'Ghi chú');
        expect(canSave(tester), isTrue);
        expect(repo.noteCalls, hasLength(1));
        expect(
          repo.calls.where((call) => call == 'fetch'),
          hasLength(fetches + 1),
        );
      });
    }

    testWidgets('đếm theo 4000 ký tự, quá thì khoá Lưu', (tester) async {
      await openScreen(tester);
      await openSheet(tester);
      expect(find.text('0/4000'), findsOneWidget);
      await write(tester, '   ');
      expect(canSave(tester), isFalse);
      await write(tester, '😀' * 4000);
      expect(find.text('4000/4000'), findsOneWidget);
      expect(canSave(tester), isTrue);
      await write(tester, 'a' * 4001);
      expect(find.text('4001/4000'), findsOneWidget);
      expect(canSave(tester), isFalse);
    });

    for (final status in [OutgoingStatus.sending, OutgoingStatus.notSent]) {
      testWidgets('còn tin ${status.name} vẫn ghi chú được', (tester) async {
        repo.onAddNote = (body) async => withNote(body);
        await openScreen(tester);
        outbox.put(
          OutgoingMessage(
            clientId: 'client-9',
            sessionId: sessionId,
            text: 'Tin chờ',
            createdAt: testNow,
            status: status,
          ),
        );
        await tester.pumpAndSettle();
        await openSheet(tester);
        await write(tester, 'Ghi chú');
        await tester.tap(save);
        await tester.pumpAndSettle();
        expect(find.text('Ghi chú'), findsOneWidget);
        expect(find.text('Tin chờ'), findsOneWidget);
        expect(outbox.unsentCount, 1);
        expect(outbox.discarded, isEmpty);
      });
    }

    testWidgets('poll cũ về muộn không làm ghi chú mới biến mất', (
      tester,
    ) async {
      final before = repo.detail;
      repo.onAddNote = (body) async => repo.detail = withNote(body);
      await openScreen(tester);
      await openSheet(tester);
      await write(tester, 'Ghi chú');
      final late = Completer<ConversationDetail>();
      repo.onFetch = (_) => late.future;
      await clock.elapse(ConversationViewModel.pollInterval);
      repo.onFetch = (_) async => repo.detail;
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(find.text('Ghi chú'), findsOneWidget);
      late.complete(before);
      await tester.pumpAndSettle();
      expect(find.text('Ghi chú'), findsOneWidget);

      final fetches = repo.calls.length;
      await clock.elapse(ConversationViewModel.pollInterval);
      await tester.pumpAndSettle();
      expect(repo.calls.length, greaterThan(fetches));
      expect(find.text('Ghi chú'), findsOneWidget);
    });

    testWidgets('mất quyền giữ trong lúc lưu: vẫn báo', (tester) async {
      repo.onAddNote = (body) async => testDetail(
        userId: colleagueId,
        notes: [testNote(body: body)],
      );
      await openScreen(tester);
      await openSheet(tester);
      await write(tester, 'Ghi chú');
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.errorNotHolder), findsOneWidget);
    });
  });

  group('nháp', () {
    testWidgets('còn khi đóng tấm và khi mở lại màn', (tester) async {
      await openScreen(tester);
      await openSheet(tester);
      await write(tester, 'Đang viết');
      await tester.tap(closeButton);
      await tester.pumpAndSettle();
      expect(sheet, findsNothing);
      await openScreen(tester);
      expect(textOf(tester, reply), '');
      await openSheet(tester);
      expect(textOf(tester, field), 'Đang viết');
    });

    test('hết phiên giữ cho đúng người; đổi người hoặc đăng xuất thì xoá', () {
      final drafts = ConversationDrafts.of(auth)
        ..write(sessionId, 'trả lời')
        ..writeNote(sessionId, 'ghi chú');
      auth
        ..emit(const SignedOut(SignedOutReason.expired), newEpoch: true)
        ..emit(SignedIn(testUser()), newEpoch: true);
      expect(drafts.readNote(sessionId), 'ghi chú');
      expect(drafts.read(sessionId), 'trả lời');
      auth
        ..emit(const SignedOut(SignedOutReason.expired), newEpoch: true)
        ..emit(SignedIn(testUser(id: colleagueId)), newEpoch: true);
      expect(drafts.readNote(sessionId), '');

      drafts.writeNote(sessionId, 'ghi chú');
      auth.emit(const SignedOut(), newEpoch: true);
      expect(drafts.readNote(sessionId), '');
    });

    testWidgets('cả app: hết phiên khi đang lưu thì tấm mất, nháp còn', (
      tester,
    ) async {
      final result = Completer<ConversationDetail>();
      repo.onAddNote = (_) => result.future;
      await tester.pumpWidget(
        ChatBotMultiApp(
          dependencies: fakeDependencies(
            auth: auth,
            conversations: repo,
            outbox: outbox,
            clock: clock,
          ),
          loginBuilder: (_, _) => const Scaffold(body: Text('đăng nhập')),
          inboxBuilder: (_, _, onOpen) => Scaffold(
            body: TextButton(
              onPressed: () => onOpen(sessionId),
              child: const Text('hộp thư'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('hộp thư'));
      await tester.pumpAndSettle();
      await openSheet(tester);
      await write(tester, 'Đang viết');
      await tester.tap(save);
      await tester.pump();
      auth.emit(const SignedOut(SignedOutReason.expired), newEpoch: true);
      await tester.pumpAndSettle();
      expect(find.text('đăng nhập'), findsOneWidget);
      expect(sheet, findsNothing);
      result.completeError(const SessionChangedFailure());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      auth.emit(SignedIn(testUser()), newEpoch: true);
      await tester.pumpAndSettle();
      await openSheet(tester);
      expect(textOf(tester, field), 'Đang viết');
      expect(canSave(tester), isTrue);
      expect(find.text(AppStrings.noteOutcomeUnknown), findsOneWidget);

      // Đăng nhập lại và ghi chú hoá ra đã lưu.
      await tester.tap(closeButton);
      await tester.pumpAndSettle();
      repo.detail = testDetail(userId: myUserId, notes: [mine(8, 'Đang viết')]);
      await clock.elapse(ConversationViewModel.pollInterval);
      await tester.pumpAndSettle();
      await openSheet(tester);
      expect(textOf(tester, field), '');
      expect(find.text(AppStrings.noteOutcomeUnknown), findsNothing);
      expect(repo.noteCalls, hasLength(1));
    });
  });

  group('chưa rõ đã lưu', () {
    final warning = find.text(AppStrings.noteOutcomeUnknown);

    Future<void> saveUnsure(WidgetTester tester) async {
      repo.onAddNote = (_) async => throw const TimeoutFailure();
      await openScreen(tester);
      await openSheet(tester);
      await write(tester, 'Ghi chú');
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(warning, findsOneWidget);
    }

    Future<void> reopen(WidgetTester tester) async {
      await tester.tap(closeButton);
      await tester.pumpAndSettle();
      await openScreen(tester);
      await openSheet(tester);
    }

    testWidgets('mở lại vẫn nhắc, sửa chữ vẫn nhắc, lưu xong thì hết', (
      tester,
    ) async {
      await saveUnsure(tester);
      await reopen(tester);
      expect(textOf(tester, field), 'Ghi chú');
      expect(warning, findsOneWidget);
      await write(tester, 'Ghi chú khác');
      expect(warning, findsOneWidget);
      await reopen(tester);
      expect(warning, findsOneWidget);

      repo.onAddNote = (body) async => withNote(body);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(sheet, findsNothing);
      await openSheet(tester);
      expect(textOf(tester, field), '');
      expect(warning, findsNothing);
    });

    testWidgets('chưa rõ, server lưu muộn: bấm Lưu lại không lưu lần hai', (
      tester,
    ) async {
      await openScreen(tester);
      await openSheet(tester);
      await write(tester, 'Khách cần xuất hoá đơn');
      repo.onAddNote = (_) async => throw const TimeoutFailure();
      await tester.tap(save);
      await tester.pump();
      await tester.pump();
      expect(repo.noteCalls, hasLength(1));

      // Chưa lượt tải nào kịp thấy ghi chú cho tới khi bấm Lưu lại.
      repo.detail = testDetail(
        userId: myUserId,
        notes: [mine(900, 'Khách cần xuất hoá đơn')],
      );
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(repo.noteCalls, hasLength(1));
      expect(sheet, findsNothing);
    });

    testWidgets('chưa rõ mà không đọc lại được: chưa lưu, giữ chữ', (
      tester,
    ) async {
      await openScreen(tester);
      await openSheet(tester);
      await write(tester, 'Khách cần xuất hoá đơn');
      repo.onAddNote = (_) async => throw const TimeoutFailure();
      repo.onFetch = (_) async => throw const NetworkFailure();
      await tester.tap(save);
      await tester.pumpAndSettle();
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(repo.noteCalls, hasLength(1));
      expect(sheet, findsOneWidget);
      expect(find.text('Khách cần xuất hoá đơn'), findsOneWidget);
    });

    testWidgets('bị từ chối chắc chắn: mở lại không nhắc', (tester) async {
      repo.onAddNote = (_) async => throw const ForbiddenFailure();
      await openScreen(tester);
      await openSheet(tester);
      await write(tester, 'Ghi chú');
      await tester.tap(save);
      await tester.pumpAndSettle();
      await reopen(tester);
      expect(textOf(tester, field), 'Ghi chú');
      expect(warning, findsNothing);
    });

    testWidgets('chưa rõ rồi bị từ chối: vẫn nhắc về lần trước', (
      tester,
    ) async {
      await saveUnsure(tester);
      repo.onAddNote = (_) async => throw const ForbiddenFailure();
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(
        find.textContaining(AppStrings.errorNoteForbidden),
        findsOneWidget,
      );
      expect(
        find.textContaining(AppStrings.noteOutcomeUnknown),
        findsOneWidget,
      );
      await reopen(tester);
      expect(warning, findsOneWidget);
    });

    testWidgets('rời màn khi đang lưu: mở lại còn nháp và lời nhắc', (
      tester,
    ) async {
      final result = Completer<ConversationDetail>();
      repo.onAddNote = (_) => result.future;
      await openScreen(tester);
      await openSheet(tester);
      await write(tester, 'Ghi chú');
      await tester.tap(save);
      await tester.pump();
      // Cả cây bị gỡ, như khi app đổi vỏ.
      await tester.pumpWidget(const SizedBox());
      await openScreen(tester);
      await openSheet(tester);
      expect(textOf(tester, field), 'Ghi chú');
      expect(warning, findsOneWidget);
      result.completeError(const SessionChangedFailure());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(warning, findsOneWidget);
    });

    testWidgets(
      'đã thấy trong hội thoại khi tấm còn mở: Lưu không gửi lần hai',
      (tester) async {
        await saveUnsure(tester);
        repo.detail = testDetail(userId: myUserId, notes: [mine(8, 'Ghi chú')]);
        await clock.elapse(ConversationViewModel.pollInterval);
        await tester.pumpAndSettle();
        await tester.tap(save);
        await tester.pumpAndSettle();
        expect(sheet, findsNothing);
        expect(repo.noteCalls, hasLength(1));
      },
    );

    for (final (name, note) in [
      ('id cũ', mine(7, 'Ghi chú')),
      ('khác nội dung', mine(8, 'Khác')),
      ('của đồng nghiệp', testNote(id: 8, body: 'Ghi chú')),
      ('của AI', mine(8, 'Ghi chú', agentName: 'Mây')),
    ]) {
      testWidgets('ghi chú $name không làm mất nháp', (tester) async {
        repo.detail = testDetail(userId: myUserId, notes: [testNote()]);
        await saveUnsure(tester);
        repo.detail = testDetail(userId: myUserId, notes: [note]);
        await reopen(tester);
        expect(textOf(tester, field), 'Ghi chú');
        expect(warning, findsOneWidget);
      });
    }

    test('dấu cùng vòng đời với nháp', () {
      final drafts = ConversationDrafts.of(auth)
        ..markNoteUnsure(sessionId, newestKnownId: 7)
        ..markNoteUnsure(sessionId, newestKnownId: 9);
      expect(drafts.unsureNoteAfter(sessionId), 7);
      auth
        ..emit(const SignedOut(SignedOutReason.expired), newEpoch: true)
        ..emit(SignedIn(testUser()), newEpoch: true);
      expect(drafts.unsureNoteAfter(sessionId), 7);
      auth
        ..emit(const SignedOut(SignedOutReason.expired), newEpoch: true)
        ..emit(SignedIn(testUser(id: colleagueId)), newEpoch: true);
      expect(drafts.unsureNoteAfter(sessionId), isNull);
      drafts.markNoteUnsure(sessionId, newestKnownId: 7);
      auth.emit(const SignedOut(), newEpoch: true);
      expect(drafts.unsureNoteAfter(sessionId), isNull);
    });
  });

  for (final (name, theme) in [
    ('sáng', AppTheme.light),
    ('tối', AppTheme.dark),
  ]) {
    for (final (size, keyboard, scale) in [
      (const Size(640, 360), 180.0, 1.0),
      (const Size(640, 360), 180.0, 2.0),
      (const Size(320, 568), 0.0, 2.0),
      (const Size(320, 568), 250.0, 2.0),
    ]) {
      testWidgets('không tràn ${size.width}x${size.height}, phím $keyboard, '
          'chữ $scale, nền $name', (tester) async {
        final semantics = tester.ensureSemantics();
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        final result = Completer<ConversationDetail>();
        repo.onAddNote = (_) => result.future;
        await openScreen(tester, theme: theme);
        await openMenu(tester);
        await tester.ensureVisible(menuItem);
        await tester.tap(menuItem);
        await tester.pumpAndSettle();
        tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final bottom = size.height - keyboard;
        final top = tester.getBottomLeft(closeButton).dy;

        await write(tester, 'Dòng\n' * 12);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        // Con trỏ ở cuối vẫn nằm trong phần nhìn thấy.
        final editable = tester.state<EditableTextState>(
          find.descendant(of: field, matching: find.byType(EditableText)),
        );
        final render = editable.renderEditable;
        final caret = render.localToGlobal(
          render
              .getLocalRectForCaret(editable.textEditingValue.selection.extent)
              .bottomLeft,
        );
        expect(caret.dy, lessThanOrEqualTo(bottom));
        expect(caret.dy, greaterThan(top));
        expect(tester.getSize(field).height, greaterThanOrEqualTo(48));
        expect(tester.getSize(closeButton).height, greaterThanOrEqualTo(48));
        expect(tester.getSize(save).height, greaterThanOrEqualTo(48));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

        await tester.tap(save);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        result.completeError(const NetworkFailure());
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final error = tester.getRect(find.text(AppStrings.noteOutcomeUnknown));
        expect(error.top, lessThan(bottom));
        expect(error.bottom, greaterThan(top));
        semantics.dispose();
      });
    }
  }
}
