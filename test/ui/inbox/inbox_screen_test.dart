import 'dart:async';

import 'package:chatbot_mutiple_mobile/app/strings.dart';
import 'package:chatbot_mutiple_mobile/app/theme.dart';
import 'package:chatbot_mutiple_mobile/core/failure.dart';
import 'package:chatbot_mutiple_mobile/models/conversation.dart';
import 'package:chatbot_mutiple_mobile/ui/inbox/conversation_tile.dart';
import 'package:chatbot_mutiple_mobile/ui/inbox/inbox_screen.dart';
import 'package:chatbot_mutiple_mobile/ui/inbox/inbox_view_model.dart';
import 'package:chatbot_mutiple_mobile/ui/inbox/open_conversation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_clock.dart';
import '../../support/fakes.dart';
import '../../support/fixtures.dart';
import 'inbox_fixtures.dart';

void main() {
  late FakeAuthRepository auth;
  late FakeInboxRepository inbox;
  late FakeClock clock;
  late List<String> opened;
  late Future<void> Function(String) onOpen;

  setUp(() {
    auth = FakeAuthRepository.signedIn();
    inbox = FakeInboxRepository();
    clock = FakeClock();
    opened = [];
    onOpen = (id) async => opened.add(id);
  });

  Future<void> pumpInbox(
    WidgetTester tester, {
    ThemeData? theme,
    String? beside,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: theme ?? AppTheme.light,
        home: OpenConversation(
          sessionId: beside,
          child: InboxScreen(
            auth: auth,
            inbox: inbox,
            clock: clock,
            onOpen: (id) => onOpen(id),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  Future<void> poll(WidgetTester tester) async {
    await clock.elapse(InboxViewModel.pollInterval);
    await tester.pump();
  }

  final list = find.byType(ListView);
  final updates = find.text(AppStrings.newUpdates);

  double offset(WidgetTester tester) =>
      tester.widget<ListView>(list).controller!.offset;

  testWidgets('mở app có khách chờ: chọn "Chờ", mở được hội thoại', (
    tester,
  ) async {
    inbox
      ..counts = testCounts(waiting: 1, mine: 2, open: 5)
      ..rows = summaries(2);
    await pumpInbox(tester);

    expect(find.text('Chờ nhân viên (1)'), findsOneWidget);
    expect(find.text('Chờ (1)'), findsOneWidget);
    expect(find.text('Của bạn (2)'), findsOneWidget);
    expect(find.text('Tất cả (5)'), findsOneWidget);

    await tester.tap(find.text('Khách 1'));
    await tester.pump();
    expect(opened, ['s1']);
  });

  testWidgets('lối tắt, sheet Mục, kênh và sắp xếp đổi đúng truy vấn', (
    tester,
  ) async {
    inbox.counts = testCounts(open: 5, channels: {'web': 4, 'messenger': 1});
    await pumpInbox(tester);
    expect(find.text(AppStrings.viewEmpty(InboxView.open)), findsOneWidget);

    await tester.tap(find.text('Của bạn (0)'));
    await tester.pumpAndSettle();
    expect(inbox.pageCalls.last.query.view, InboxView.mine);
    expect(find.text(AppStrings.viewEmpty(InboxView.mine)), findsOneWidget);

    await tester.tap(find.text(AppStrings.views));
    await tester.pumpAndSettle();
    expect(find.text('Đã hoãn (0)'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('Messenger (1)'),
      100,
      scrollable: find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.ensureVisible(find.text('Messenger (1)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Messenger (1)'));
    await tester.pumpAndSettle();
    expect(inbox.pageCalls.last.query.view, InboxView.open);
    expect(inbox.pageCalls.last.query.channel, 'messenger');
    expect(find.text(AppStrings.channelEmpty('messenger')), findsOneWidget);

    await tester.tap(find.byTooltip(AppStrings.sort));
    await tester.pumpAndSettle();
    await tester.tap(
      find.widgetWithText(
        CheckedPopupMenuItem<InboxSort>,
        AppStrings.sortWaitingLongest,
      ),
    );
    await tester.pumpAndSettle();
    expect(inbox.pageCalls.last.query.sort, InboxSort.waitingLongest);
    expect(inbox.pageCalls.last.query.channel, 'messenger');
  });

  testWidgets('tìm không thấy; Back xoá tìm trước khi thoát', (tester) async {
    final pops = <MethodCall>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'SystemNavigator.pop') pops.add(call);
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await pumpInbox(tester);
    await tester.enterText(find.byType(TextField), '0900');
    await clock.elapse(InboxViewModel.searchDelay);
    await tester.pump();
    expect(find.text(AppStrings.searchEmpty('0900')), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.text('0900'), findsNothing);
    expect(inbox.pageCalls.last.query.search, '');
    expect(pops, isEmpty);

    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(pops, hasLength(1));
  });

  testWidgets('đang tải, rồi lỗi, rồi thử lại được', (tester) async {
    final response = Completer<InboxCounts>();
    inbox.onFetchCounts = () => response.future;
    await pumpInbox(tester);
    expect(find.text(AppStrings.conversationsLoading), findsOneWidget);

    response.completeError(const ServerFailure(500));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.inboxLoadFailed), findsOneWidget);

    inbox
      ..onFetchCounts = (() async => inbox.counts)
      ..rows = summaries(1);
    await tester.tap(find.text(AppStrings.retry));
    await tester.pumpAndSettle();
    expect(find.text('Khách 0'), findsOneWidget);
  });

  testWidgets('mất mạng khi chưa có dữ liệu', (tester) async {
    inbox.onFetchPage = (_) async => throw const NetworkFailure();
    await pumpInbox(tester);
    expect(find.text(AppStrings.errorNetwork), findsOneWidget);
    expect(find.text(AppStrings.retry), findsOneWidget);
  });

  testWidgets('mất mạng khi đã có dữ liệu: giữ danh sách, có dải báo', (
    tester,
  ) async {
    inbox.rows = summaries(1);
    await pumpInbox(tester);
    inbox.onFetchPage = (_) async => throw const TimeoutFailure();
    await poll(tester);
    expect(find.text('Khách 0'), findsOneWidget);
    expect(find.text(AppStrings.offlineSince(testNow)), findsOneWidget);
  });

  testWidgets('403: báo không có quyền, đăng xuất được', (tester) async {
    inbox.onFetchPage = (_) async => throw const ForbiddenFailure();
    await pumpInbox(tester);
    expect(find.text(AppStrings.noAccess), findsOneWidget);

    await tester.tap(find.text(AppStrings.signOut));
    await tester.pumpAndSettle();
    await tester.tap(
      find.widgetWithText(FilledButton, AppStrings.signOut).last,
    );
    await tester.pumpAndSettle();
    expect(auth.signOutCalls, 1);
  });

  testWidgets('tài khoản: tên, email, hỏi lại trước khi đăng xuất', (
    tester,
  ) async {
    await pumpInbox(tester);
    Future<void> openSignOut() async {
      await tester.tap(find.byTooltip(AppStrings.account));
      await tester.pumpAndSettle();
      expect(find.text('nhanvien@example.com'), findsOneWidget);
      await tester.tap(find.text(AppStrings.signOut));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.signOutTitle), findsOneWidget);
    }

    await openSignOut();
    await tester.tap(find.text(AppStrings.cancel));
    await tester.pumpAndSettle();
    expect(auth.signOutCalls, 0);

    await openSignOut();
    await tester.tap(find.widgetWithText(FilledButton, AppStrings.signOut));
    await tester.pumpAndSettle();
    expect(auth.signOutCalls, 1);
  });

  testWidgets('bảng chọn không nằm dưới thanh điều hướng của máy', (
    tester,
  ) async {
    const bar = 48.0;
    tester.view.padding = FakeViewPadding(
      bottom: bar * tester.view.devicePixelRatio,
    );
    addTearDown(tester.view.reset);
    inbox.counts = testCounts(waiting: 1, mine: 2, open: 5);
    await pumpInbox(tester);
    final limit =
        tester.view.physicalSize.height / tester.view.devicePixelRatio - bar;
    Finder tile(String text) => find.widgetWithText(ListTile, text);

    await tester.tap(find.byTooltip(AppStrings.account));
    await tester.pumpAndSettle();
    expect(
      tester.getRect(tile(AppStrings.signOut)).bottom,
      lessThanOrEqualTo(limit),
    );
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    await tester.tap(find.text(AppStrings.views));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListTile).first, const Offset(0, -3000));
    await tester.pumpAndSettle();
    expect(
      tester.getRect(find.byType(ListTile).last).bottom,
      lessThanOrEqualTo(limit),
    );
  });

  testWidgets('cuộn gần cuối thì tải thêm', (tester) async {
    inbox.rows = summaries(30);
    await pumpInbox(tester);
    expect(inbox.pageCalls, hasLength(1));
    await tester.drag(list, const Offset(0, -5000));
    await tester.pumpAndSettle();
    expect(inbox.pageCalls.last.skip, 25);
    await tester.drag(list, const Offset(0, -5000));
    await tester.pumpAndSettle();
    expect(find.text('Khách 29'), findsOneWidget);
    expect(find.text(AppStrings.loadingMore), findsNothing);
  });

  testWidgets('màn cao chưa đủ cuộn vẫn tải thêm', (tester) async {
    tester.view.physicalSize = const Size(800, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    inbox.rows = summaries(30);
    await pumpInbox(tester);
    await tester.pumpAndSettle();
    expect(find.text('Khách 29'), findsOneWidget);
  });

  testWidgets('tải thêm lỗi: có nút thử lại, không tự gọi lặp', (tester) async {
    inbox.rows = summaries(30);
    await pumpInbox(tester);
    final load = inbox.onFetchPage;
    inbox.onFetchPage = (_) async => throw const ServerFailure(500);
    await tester.drag(list, const Offset(0, -5000));
    await tester.pumpAndSettle();
    await tester.drag(list, const Offset(0, -5000));
    await tester.pumpAndSettle();
    expect(inbox.pageCalls, hasLength(2));

    inbox.onFetchPage = load;
    await tester.tap(find.text(AppStrings.retry));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.retry), findsNothing);
    expect(inbox.pageCalls.last.skip, 25);
  });

  testWidgets('đã cuộn mà có chat mới: đứng yên, nút đưa lên đầu', (
    tester,
  ) async {
    inbox.rows = summaries(20);
    await pumpInbox(tester);
    await tester.drag(list, const Offset(0, -400));
    await tester.pumpAndSettle();
    final before = offset(tester);
    final anchor = find.text('Khách 6');
    final position = tester.getTopLeft(anchor);

    inbox.rows = [...summaries(1, from: 99), ...inbox.rows];
    await poll(tester);
    expect(offset(tester), before);
    expect(tester.getTopLeft(anchor), position);

    await tester.tap(updates);
    await tester.pumpAndSettle();
    expect(offset(tester), 0);
    expect(find.text('Khách 99'), findsOneWidget);
    expect(updates, findsNothing);
  });

  testWidgets('quay về từ chi tiết: giữ mục, từ khoá, vị trí; làm mới', (
    tester,
  ) async {
    final closed = Completer<void>();
    onOpen = (_) => closed.future;
    inbox.rows = summaries(20);
    await pumpInbox(tester);
    await tester.tap(find.text('Của bạn (0)'));
    await tester.enterText(find.byType(TextField), 'khách');
    await clock.elapse(InboxViewModel.searchDelay);
    await tester.pump();
    await tester.drag(list, const Offset(0, -400));
    await tester.pumpAndSettle();
    final before = offset(tester);
    final calls = inbox.pageCalls.length;

    await tester.tap(find.text('Khách 6'));
    await tester.pump();
    expect(inbox.pageCalls, hasLength(calls));
    closed.complete();
    await tester.pumpAndSettle();

    expect(inbox.pageCalls, hasLength(calls + 1));
    expect(inbox.pageCalls.last.query.view, InboxView.mine);
    expect(inbox.pageCalls.last.query.search, 'khách');
    expect(find.text('khách'), findsOneWidget);
    expect(offset(tester), before);
  });

  testWidgets('rời màn khi chi tiết còn mở: không gọi mạng nữa', (
    tester,
  ) async {
    final closed = Completer<void>();
    onOpen = (_) => closed.future;
    inbox.rows = summaries(1);
    await pumpInbox(tester);
    await tester.tap(find.text('Khách 0'));
    await tester.pumpWidget(const SizedBox());
    closed.complete();
    await clock.elapse(const Duration(minutes: 5));
    expect(inbox.pageCalls, hasLength(1));
    expect(clock.activeTimers, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('app ra nền thì ngừng poll, hiện lại thì tải ngay', (
    tester,
  ) async {
    addTearDown(
      () => tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      ),
    );
    await pumpInbox(tester);
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await clock.elapse(const Duration(minutes: 5));
    expect(inbox.pageCalls, hasLength(1));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(inbox.pageCalls, hasLength(2));
  });

  testWidgets('kéo để làm mới', (tester) async {
    inbox.rows = summaries(2);
    await pumpInbox(tester);
    inbox.rows = summaries(3);
    await tester.fling(list, const Offset(0, 400), 1000);
    await tester.pumpAndSettle();
    expect(find.text('Khách 2'), findsOneWidget);
  });

  testWidgets('số khách chờ tăng thì đọc lên, giữ nguyên thì không', (
    tester,
  ) async {
    inbox.counts = testCounts(waiting: 1);
    await pumpInbox(tester);
    await poll(tester);
    expect(tester.takeAnnouncements(), isEmpty);
    inbox.counts = testCounts(waiting: 3);
    await poll(tester);
    expect(
      tester.takeAnnouncements().single.message,
      AppStrings.waitingAnnounce(3),
    );
  });

  testWidgets('mỗi dòng đọc thành một nút đủ thông tin', (tester) async {
    final semantics = tester.ensureSemantics();
    inbox.rows = [
      testSummary(
        status: ConversationStatus.transferred,
        handedOverAt: testNow.subtract(const Duration(minutes: 12)),
        channel: 'messenger',
        sentimentLabel: 'negative',
        lastMessage: 'Còn hàng\nkhông?',
      ),
    ];
    await pumpInbox(tester);
    expect(
      tester.getSemantics(find.byType(ConversationTile)),
      isSemantics(
        isButton: true,
        hasTapAction: true,
        label: AppStrings.conversationLabel(
          name: 'Khách B',
          channel: 'Messenger',
          status: 'Đang chờ 12 phút · đã lâu, ${AppStrings.chipNegative}',
          time: '5 phút',
          preview: 'Còn hàng không?',
        ),
      ),
    );
    semantics.dispose();
  });

  testWidgets('chip theo người đang giữ', (tester) async {
    tester.view.physicalSize = const Size(400, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    inbox.rows = [
      testSummary(id: 'a', userId: myUserId, userName: 'Nhân Viên A'),
      testSummary(id: 'b', userId: colleagueId, userName: 'Nhân Viên B'),
      testSummary(id: 'c', userId: colleagueId),
      testSummary(id: 'd', status: ConversationStatus.closed),
      testSummary(id: 'e'),
      testSummary(
        id: 'f',
        aiPausedUntil: testNow.add(const Duration(hours: 1)),
      ),
    ];
    await pumpInbox(tester);
    for (final label in [
      AppStrings.you,
      'Nhân Viên B',
      AppStrings.chipSomeoneElse,
      AppStrings.chipClosed,
      'AI · Bot',
      AppStrings.chipPaused,
    ]) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
  });

  for (final (name, theme) in [
    ('sáng', AppTheme.light),
    ('tối', AppTheme.dark),
  ]) {
    testWidgets('dòng đang mở ở cột bên: tô, đọc được, nền $name', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      inbox.rows = summaries(3);
      await pumpInbox(tester, theme: theme, beside: 's1');
      final tiles = find.byType(ConversationTile);
      expect(
        tester.getSemantics(tiles.at(1)),
        isSemantics(isButton: true, isSelected: true),
      );
      expect(
        tester.getSemantics(tiles.at(0)),
        isNot(isSemantics(isSelected: true)),
      );
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      // Vẫn chạm được.
      await tester.tap(find.text('Khách 1'));
      expect(opened, ['s1']);
      semantics.dispose();
    });

    for (final scale in [1.0, 2.0]) {
      testWidgets('360x800, nền $name, chữ x$scale: không tràn', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        const customer = 'Nguyễn Trần Hoàng Phương Thảo Vy';
        const waiting = 'Đang chờ 12 phút · đã lâu';
        inbox
          ..counts = testCounts(waiting: 128, mine: 64, open: 512)
          ..rows = [
            testSummary(
              customer: const Customer(id: customerId, fullName: customer),
              status: ConversationStatus.transferred,
              handedOverAt: testNow.subtract(const Duration(minutes: 12)),
              channel: 'messenger',
              channelPageName: 'Trang bán hàng chính thức miền Bắc',
              title: 'Hỏi giá sỉ và thời gian giao hàng',
              sentimentLabel: 'negative',
              snoozedUntil: testNow.add(const Duration(days: 2)),
              importedAt: testNow,
            ),
            ...summaries(5),
          ];
        await pumpInbox(tester, theme: theme);
        expect(tester.takeException(), isNull);
        expect(find.textContaining(customer), findsOneWidget);
        expect(find.text(waiting).hitTestable(), findsOneWidget);
        expect(find.text(AppStrings.chipNegative), findsOneWidget);
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

        // Dải báo cùng nút nổi, rồi sheet Mục.
        await tester.drag(list, const Offset(0, -200));
        await tester.pumpAndSettle();
        inbox.rows = [...summaries(1, from: 9), ...inbox.rows];
        await poll(tester);
        inbox.onFetchPage = (_) async => throw const NetworkFailure();
        await poll(tester);
        expect(updates, findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.ensureVisible(find.text(AppStrings.views));
        await tester.pumpAndSettle();
        await tester.tap(find.text(AppStrings.views));
        await tester.pumpAndSettle();
        expect(find.text('Nhắc đến bạn (0)'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
