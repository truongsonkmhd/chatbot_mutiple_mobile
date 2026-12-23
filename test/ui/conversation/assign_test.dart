import 'dart:async';

import 'package:chatbot_mutiple_mobile/app/strings.dart';
import 'package:chatbot_mutiple_mobile/app/theme.dart';
import 'package:chatbot_mutiple_mobile/core/failure.dart';
import 'package:chatbot_mutiple_mobile/models/conversation.dart';
import 'package:chatbot_mutiple_mobile/models/outgoing_message.dart';
import 'package:chatbot_mutiple_mobile/models/user.dart';
import 'package:chatbot_mutiple_mobile/repositories/auth_repository.dart';
import 'package:chatbot_mutiple_mobile/ui/conversation/conversation_screen.dart';
import 'package:chatbot_mutiple_mobile/ui/conversation/conversation_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../qa/support/qa_server.dart' show loadRealFont;
import '../../support/fake_clock.dart';
import '../../support/fakes.dart';
import '../../support/fixtures.dart';

const _name = 'Nhân Viên B';

List<Teammate> _team(int count) => [
  for (var i = 1; i <= count; i++)
    Teammate(
      id: 'nv-$i',
      email: 'nv$i@example.com',
      fullName: 'Người số $i.',
      isOnline: i == 3,
    ),
];

void main() {
  setUpAll(loadRealFont);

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

  Future<void> openScreen(WidgetTester tester, {ThemeData? theme}) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: theme ?? AppTheme.light,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => ConversationScreen(
                    sessionId: sessionId,
                    auth: auth,
                    conversations: repo,
                    outbox: outbox,
                    images: FakeImageLibrary(),
                    clock: clock,
                  ),
                ),
              ),
              child: const Text('danh sách'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('danh sách'));
    await tester.pumpAndSettle();
  }

  final menuItem = find.text(AppStrings.assign);
  final sheet = find.byType(BottomSheet);
  final dialog = find.byType(AlertDialog);
  final list = find.text('danh sách');
  final confirm = find.descendant(
    of: dialog,
    matching: find.byType(FilledButton),
  );
  Finder tile(String name) => find.widgetWithText(ListTile, name);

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

  Future<void> pick(WidgetTester tester, [String name = _name]) async {
    await openSheet(tester);
    await tester.tap(tile(name));
    await tester.pumpAndSettle();
    expect(dialog, findsOneWidget);
  }

  Future<void> assign(WidgetTester tester) async {
    await pick(tester);
    await tester.tap(confirm);
    await tester.pumpAndSettle();
  }

  group('mục trong menu', () {
    for (final (name, detail, mine, all) in [
      ('mình giữ', testDetail(userId: myUserId), true, true),
      ('đồng nghiệp giữ', testDetail(userId: colleagueId), false, true),
      ('AI giữ', testDetail(), true, true),
      (
        'đang chờ',
        testDetail(status: ConversationStatus.transferred),
        true,
        true,
      ),
      (
        'đã đóng',
        testDetail(status: ConversationStatus.closed, userId: myUserId),
        false,
        false,
      ),
      ('Zalo cá nhân', testDetail(channel: 'zalo_personal'), true, true),
    ]) {
      for (final (role, permissions, shown) in [
        ('quản lý phần mình', manageAssigned, mine),
        ('quản lý tất cả', manageAll, all),
        ('chỉ xem', viewOnly, false),
      ]) {
        testWidgets('$name × $role', (tester) async {
          auth = FakeAuthRepository.signedIn(permissions: permissions);
          repo.detail = detail;
          await openScreen(tester);
          await openMenu(tester);
          expect(menuItem, shown ? findsOneWidget : findsNothing);
        });
      }
    }
  });

  group('bảng chọn', () {
    testWidgets('bỏ mình, hiện ai đang trực, thiếu tên thì dùng email', (
      tester,
    ) async {
      repo.onTeammates = () async => const [
        Teammate(id: myUserId, email: 'toi@example.com', fullName: 'Tôi'),
        Teammate(id: 'c', email: 'c@example.com'),
        Teammate(
          id: colleagueId,
          email: 'b@example.com',
          fullName: _name,
          isOnline: true,
        ),
      ];
      await openScreen(tester);
      await openSheet(tester);
      expect(find.byType(ListTile), findsNWidgets(2));
      expect(find.text('Tôi'), findsNothing);
      expect(
        find.descendant(
          of: tile(_name),
          matching: find.text('Đang trực · b@example.com'),
        ),
        findsOneWidget,
      );
      expect(find.text('c@example.com'), findsOneWidget);
      expect(
        find.descendant(of: sheet, matching: find.byType(TextField)),
        findsNothing,
      );
    });

    testWidgets('trên 8 người mới có ô tìm; tìm theo tên hoặc email', (
      tester,
    ) async {
      final field = find.descendant(
        of: sheet,
        matching: find.byType(TextField),
      );
      repo.onTeammates = () async => _team(8);
      await openScreen(tester);
      await openSheet(tester);
      expect(field, findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(sheet, findsNothing);
      expect(dialog, findsNothing);

      repo.onTeammates = () async => _team(9);
      await openSheet(tester);
      expect(field, findsOneWidget);
      final top = tester.getTopLeft(field);
      await tester.enterText(field, ' SỐ 7. ');
      await tester.pumpAndSettle();
      expect(find.byType(ListTile), findsOneWidget);
      await tester.enterText(field, 'nv4@');
      await tester.pumpAndSettle();
      expect(tile('Người số 4.'), findsOneWidget);
      expect(tester.getTopLeft(field), top, reason: 'ô tìm không nhảy');
      await tester.enterText(field, 'zzz');
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.teammatesNoMatch('zzz')), findsOneWidget);
    });

    testWidgets('đang tải, lỗi, thử lại, rỗng', (tester) async {
      final gate = Completer<List<Teammate>>();
      repo.onTeammates = () => gate.future;
      await openScreen(tester);
      await openMenu(tester);
      await tester.tap(menuItem);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text(AppStrings.teammatesLoading), findsOneWidget);
      gate.completeError(const NetworkFailure());
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.errorNetwork), findsOneWidget);

      repo.onTeammates = () async => throw const ServerFailure(500);
      await tester.tap(find.text(AppStrings.retry));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.teammatesLoadFailed), findsOneWidget);

      repo.onTeammates = () async => const [
        Teammate(id: myUserId, email: 'a@example.com'),
      ];
      await tester.tap(find.text(AppStrings.retry));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.teammatesEmpty), findsOneWidget);
      expect(find.text(AppStrings.retry), findsNothing);
      expect(repo.reassignCalls, isEmpty);
    });

    testWidgets('đóng bảng khi đang tải thì kết quả về muộn vô hại', (
      tester,
    ) async {
      final gate = Completer<List<Teammate>>();
      repo.onTeammates = () => gate.future;
      await openScreen(tester);
      await openMenu(tester);
      await tester.tap(menuItem);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(sheet, findsNothing);
      gate.complete(_team(1));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(dialog, findsNothing);
    });
  });

  group('xác nhận', () {
    for (final (name, detail, permissions, body) in [
      (
        'mình giữ',
        testDetail(userId: myUserId),
        manageAssigned,
        AppStrings.assignLosesAccess,
      ),
      (
        'chưa ai giữ',
        testDetail(),
        manageAssigned,
        '${AppStrings.assignCustomerNotified} ${AppStrings.assignLosesAccess}',
      ),
      (
        'chưa ai giữ, xem được tất cả',
        testDetail(),
        manageAll,
        AppStrings.assignCustomerNotified,
      ),
      (
        'Zalo cá nhân chưa ai giữ',
        testDetail(channel: 'zalo_personal'),
        manageAssigned,
        AppStrings.assignLosesAccess,
      ),
      (
        'mình giữ, xem được tất cả',
        testDetail(userId: myUserId),
        manageAll,
        null,
      ),
    ]) {
      testWidgets(name, (tester) async {
        auth = FakeAuthRepository.signedIn(permissions: permissions);
        repo.detail = detail;
        await openScreen(tester);
        await pick(tester);
        final texts = [
          for (final text in tester.widgetList<Text>(
            find.descendant(of: dialog, matching: find.byType(Text)),
          ))
            text.data,
        ];
        expect(texts, [
          'Giao cuộc trò chuyện này cho $_name?',
          ?body,
          AppStrings.cancel,
          AppStrings.assignButton,
        ]);
        await tester.tap(find.text(AppStrings.cancel));
        await tester.pumpAndSettle();
        expect(dialog, findsNothing);
        expect(repo.reassignCalls, isEmpty);
        // Huỷ rồi vẫn mở lại được.
        await openSheet(tester);
      });
    }
  });

  group('giao', () {
    testWidgets('khoá khi chờ; xong về danh sách và báo ở đó', (tester) async {
      final gate = Completer<void>();
      repo.onReassign = (_) => gate.future;
      await openScreen(tester);
      await pick(tester);
      // Hai chạm trong cùng một khung hình.
      await tester.tap(confirm);
      await tester.tap(confirm, warnIfMissed: false);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(ConversationScreen), findsOneWidget);
      expect(repo.reassignCalls, [(toUserId: colleagueId, canViewAll: false)]);
      expect(
        find.bySemanticsLabel(RegExp(AppStrings.assigning)),
        findsOneWidget,
      );
      expect(
        tester
            .widget<TextButton>(
              find.widgetWithText(TextButton, AppStrings.close),
            )
            .onPressed,
        isNull,
      );

      repo.onFetch = (_) async => throw const NotFoundFailure();
      gate.complete();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await clock.elapse(ConversationViewModel.pollInterval);
      expect(find.text(AppStrings.conversationGone), findsNothing);
      await tester.pumpAndSettle();
      expect(list, findsOneWidget);
      expect(find.byType(ConversationScreen), findsNothing);
      expect(find.text(AppStrings.assigned(_name)), findsOneWidget);
      expect(repo.calls, ['fetch', 'teammates', 'reassign']);
    });

    testWidgets('chạm đúp vào một người: chỉ một hộp hỏi, không rời màn', (
      tester,
    ) async {
      await openScreen(tester);
      await openSheet(tester);
      await tester.tap(tile(_name));
      await tester.tap(tile(_name), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(dialog, findsOneWidget);
      expect(find.byType(ConversationScreen), findsOneWidget);
    });

    testWidgets('bị từ chối: ở lại, báo, bấm lại được', (tester) async {
      repo.onReassign = (_) async => throw const ForbiddenFailure();
      await openScreen(tester);
      await assign(tester);
      expect(find.text(AppStrings.errorAssignForbidden), findsOneWidget);
      repo.onReassign = (_) async {};
      await assign(tester);
      expect(list, findsOneWidget);
      expect(repo.reassignCalls, hasLength(2));
    });

    testWidgets('chưa rõ rồi 404: nói đã giao, không hiện màn lỗi', (
      tester,
    ) async {
      repo.onReassign = (_) async {
        repo.onFetch = (_) async => throw const NotFoundFailure();
        throw const NetworkFailure();
      };
      await openScreen(tester);
      await assign(tester);
      expect(find.text(AppStrings.assigned(_name)), findsOneWidget);
      expect(find.text(AppStrings.conversationGone), findsNothing);
      await tester.tap(find.text(AppStrings.toList));
      await tester.pumpAndSettle();
      expect(list, findsOneWidget);
    });

    testWidgets('rời màn khi đang giao: vẫn báo kết quả', (tester) async {
      for (final (failure, message) in [
        (null, AppStrings.assigned(_name)),
        (const ForbiddenFailure(), AppStrings.errorAssignForbidden),
      ]) {
        final gate = Completer<void>();
        repo.onReassign = (_) => gate.future;
        await openScreen(tester);
        await pick(tester);
        await tester.tap(confirm);
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        await tester.tap(find.byTooltip(AppStrings.backToList));
        await tester.pumpAndSettle();
        failure == null ? gate.complete() : gate.completeError(failure);
        await tester.pumpAndSettle();
        expect(list, findsOneWidget);
        expect(find.text(message), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('đổi phiên khi đang chọn hoặc đang hỏi: không giao', (
      tester,
    ) async {
      await openScreen(tester);
      await openSheet(tester);
      auth.emit(SignedIn(testUser()), newEpoch: true);
      await tester.tap(tile(_name));
      await tester.pumpAndSettle();
      if (dialog.evaluate().isNotEmpty) {
        await tester.tap(confirm);
        await tester.pumpAndSettle();
      }
      expect(repo.reassignCalls, isEmpty);

      await pick(tester);
      auth.emit(SignedIn(testUser()), newEpoch: true);
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      expect(repo.reassignCalls, isEmpty);
    });

    testWidgets('mất quyền xem khi đang chọn: không hỏi, không giao', (
      tester,
    ) async {
      await openScreen(tester);
      await openSheet(tester);
      repo.onFetch = (_) async => throw const NotFoundFailure();
      await clock.elapse(ConversationViewModel.pollInterval);
      await tester.tap(tile(_name));
      await tester.pumpAndSettle();
      expect(dialog, findsNothing);
      expect(repo.reassignCalls, isEmpty);
      expect(find.text(AppStrings.conversationGone), findsOneWidget);
    });

    for (final status in [OutgoingStatus.sending, OutgoingStatus.notSent]) {
      testWidgets('còn tin ${status.name}: chặn, chưa mở bảng', (tester) async {
        outbox.put(
          OutgoingMessage(
            clientId: 'client-9',
            sessionId: sessionId,
            text: 'Tin vừa gửi',
            createdAt: testNow,
            status: status,
          ),
        );
        await openScreen(tester);
        await openMenu(tester);
        await tester.tap(menuItem);
        await tester.pumpAndSettle();
        expect(sheet, findsNothing);
        expect(find.text(AppStrings.errorUnsent(1)), findsOneWidget);
        expect(repo.calls, isNot(contains('teammates')));
      });
    }
  });

  group('màn nhỏ, chữ to', () {
    const longName = 'Nguyễn Hoàng Thị Phương Thảo Nguyên Bảo Ngọc';
    for (final (name, theme) in [
      ('sáng', AppTheme.light),
      ('tối', AppTheme.dark),
    ]) {
      for (final keyboard in [0.0, 250.0]) {
        testWidgets('320x568 chữ 200%, nền $name, phím $keyboard: không tràn', (
          tester,
        ) async {
          const bar = 48.0;
          void insets(double keyboard) => tester.view
            ..viewInsets = FakeViewPadding(bottom: keyboard)
            ..padding = FakeViewPadding(bottom: keyboard > 0 ? 0 : bar);
          tester.view
            ..devicePixelRatio = 1
            ..physicalSize = const Size(320, 568);
          insets(0);
          tester.platformDispatcher.textScaleFactorTestValue = 2;
          addTearDown(tester.view.reset);
          addTearDown(tester.platformDispatcher.clearAllTestValues);
          final limit = 568 - (keyboard > 0 ? keyboard : bar);

          repo
            ..detail = testDetail()
            ..onTeammates = () async => [
              ..._team(9),
              const Teammate(
                id: 'dai',
                email: 'mot.dia.chi.email.rat.dai@example.com',
                fullName: longName,
              ),
            ];
          await openScreen(tester, theme: theme);
          await openSheet(tester);
          insets(keyboard);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          final people = find.descendant(
            of: sheet,
            matching: find.byType(ListView),
          );
          for (var i = 0; i < 3; i++) {
            await tester.drag(people, const Offset(0, -2000));
            await tester.pumpAndSettle();
          }
          expect(
            tester.getRect(tile(longName)).bottom,
            lessThanOrEqualTo(limit),
          );
          await tester.tap(tile(longName));
          insets(0);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(tester.getRect(confirm).bottom, lessThanOrEqualTo(568 - bar));
          await tester.tap(confirm);
          await tester.pumpAndSettle();
          expect(find.text(AppStrings.assigned(longName)), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }

      testWidgets('lỗi tải ở 320x568 chữ 200%, nền $name', (tester) async {
        tester.view
          ..devicePixelRatio = 1
          ..physicalSize = const Size(320, 568)
          ..padding = const FakeViewPadding(bottom: 48);
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        repo.onTeammates = () async => throw const ServerFailure(500);
        await openScreen(tester, theme: theme);
        await openSheet(tester);
        expect(tester.takeException(), isNull);
        final retry = find.widgetWithText(FilledButton, AppStrings.retry);
        expect(tester.getRect(retry).bottom, lessThanOrEqualTo(568 - 48));
        repo.onTeammates = () async => _team(1);
        await tester.tap(retry);
        await tester.pumpAndSettle();
        expect(tile('Người số 1.'), findsOneWidget);
      });
    }
  });

  testWidgets('trình đọc màn hình và vùng chạm trong bảng chọn', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    repo.onTeammates = () async => _team(9);
    await openScreen(tester);
    await openSheet(tester);
    expect(
      find.semantics.byLabel(RegExp(r'Người số 3\.\nĐang trực')),
      findsOne,
    );
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
  });
}
