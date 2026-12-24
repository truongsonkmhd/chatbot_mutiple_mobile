import 'dart:async';

import 'package:chatbot_mutiple_mobile/app/strings.dart';
import 'package:chatbot_mutiple_mobile/app/theme.dart';
import 'package:chatbot_mutiple_mobile/app/ticket_strings.dart';
import 'package:chatbot_mutiple_mobile/core/failure.dart';
import 'package:chatbot_mutiple_mobile/models/ticket.dart';
import 'package:chatbot_mutiple_mobile/models/user.dart';
import 'package:chatbot_mutiple_mobile/repositories/auth_repository.dart';
import 'package:chatbot_mutiple_mobile/repositories/ticket_repository.dart';
import 'package:chatbot_mutiple_mobile/ui/common/filters.dart';
import 'package:chatbot_mutiple_mobile/ui/tickets/ticket_activity_tile.dart';
import 'package:chatbot_mutiple_mobile/ui/tickets/ticket_create_screen.dart';
import 'package:chatbot_mutiple_mobile/ui/tickets/ticket_tile.dart';
import 'package:chatbot_mutiple_mobile/ui/tickets/tickets_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../qa/support/qa_server.dart' show loadRealFont;
import '../../support/fake_clock.dart';
import '../../support/fake_tickets.dart';
import '../../support/fakes.dart';
import '../../support/fixtures.dart';

const _all = {
  'view_tickets',
  'manage_tickets',
  'view_assigned_chats',
  'manage_assigned_chats',
};

const _binh = Teammate(
  id: 'binh',
  email: 'binh@example.com',
  fullName: 'Bình',
  isOnline: true,
);

TicketActivity _event(
  String id,
  TicketActivityKind kind, {
  TicketActor actor = TicketActor.user,
  String? body,
  Map<String, Object?> metadata = const {},
}) => TicketActivity(
  id: id,
  kind: kind,
  actor: actor,
  actorName: 'Bình',
  body: body,
  metadata: metadata,
  createdAt: testNow,
);

final _full = TicketDetail(
  ticket: Ticket(
    id: 'phieu-1',
    number: 1,
    code: 'TKT-1',
    title: 'Máy lạnh phòng khách không chạy từ hôm qua tới giờ',
    originalTitle: 'Máy lạnh hỏng',
    status: TicketStatus.awaitingApproval,
    priority: TicketPriority.urgent,
    assigneeId: 'binh',
    assigneeName: 'Bình',
    aiState: TicketAiState.awaiting,
    dueAt: testNow.subtract(const Duration(hours: 1)),
    updatedAt: testNow,
    createdAt: testNow,
    description: 'Khách báo không mát.',
    aiSummary: 'Có thể hết ga.',
    tags: const ['may-lanh', 'gap'],
    customerName: 'Khách có cái tên dài',
    customerEmail: 'mot.dia.chi.thu.rat.dai@example.com',
    outcome: TicketOutcome.workaround,
    customerMessage: 'Bên em đang xử lý.',
  ),
  activities: [
    _event('1', TicketActivityKind.statusChange, metadata: {'to': 'open'}),
    _event(
      '2',
      TicketActivityKind.statusChange,
      body: 'Status changed',
      metadata: {'from': 'open', 'to': 'awaiting_approval'},
    ),
    _event(
      '3',
      TicketActivityKind.assignment,
      metadata: {'assignee_user_id': 'binh'},
    ),
    _event(
      '4',
      TicketActivityKind.aiProposed,
      actor: TicketActor.ai,
      body: 'Proposed text',
    ),
    testComment('5', 'Nhớ mang thang'),
    testComment('6', 'Bên em qua lúc 3h', internal: false),
    _event(
      '7',
      TicketActivityKind.customerReplied,
      actor: TicketActor.customer,
      body: 'Vâng ạ',
    ),
  ],
  runs: const [
    TicketRun(investigation: true, status: TicketRunStatus.completed),
  ],
  sessionIds: const ['cu', 'moi'],
  canNotifyCustomer: true,
);

void main() {
  setUpAll(loadRealFont);

  late FakeTicketRepository repo;
  late FakeAuthRepository auth;
  late List<String> opened;

  setUp(() {
    repo = FakeTicketRepository()
      ..rows = [for (var n = 1; n <= 30; n++) testTicket(n)]
      ..findings = const TicketFindings(
        proposal: TicketProposalStatus.pending,
        hasCause: true,
      );
    auth = FakeAuthRepository.signedIn()
      ..emit(SignedIn(testUser(permissions: _all)));
    opened = [];
  });

  void size(WidgetTester tester, Size size) {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = size;
    addTearDown(tester.view.reset);
  }

  Future<void> pump(WidgetTester tester, [Widget? home]) async {
    await tester.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        home:
            home ??
            TicketsScreen(
              auth: auth,
              tickets: repo,
              loadTeammates: () async => const [_binh],
              clock: FakeClock(),
              onOpenConversation: (id) async => opened.add(id),
            ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> openFirst(WidgetTester tester) async {
    size(tester, const Size(500, 2600));
    await pump(tester);
    await tap(tester, find.byType(TicketTile).first);
  }

  Finder filled(String text) => find.widgetWithText(FilledButton, text);

  testWidgets('danh sách: số đếm, lọc, tải thêm', (tester) async {
    await pump(tester);
    expect(find.text('Đang mở (12)'), findsOneWidget);
    expect(find.text('Chờ duyệt (3)'), findsOneWidget);
    expect(find.textContaining('30 phiếu.'), findsOneWidget);
    expect(find.textContaining('sắp quá hạn: 2'), findsOneWidget);
    await tap(tester, find.text('Mọi người'));
    await tap(tester, find.text('Của tôi'));
    await tap(tester, find.text('Mọi mức ưu tiên'));
    await tap(tester, find.widgetWithText(ListTile, 'Khẩn cấp'));
    expect(repo.pageCalls.last.query, (
      group: TicketGroup.open,
      priority: TicketPriority.urgent,
      owner: TicketOwner.mine,
      search: '',
    ));
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -5000));
    await tester.pumpAndSettle();
    expect(repo.pageCalls.last.page, 2);
  });

  testWidgets('danh sách: trống, lỗi, dữ liệu cũ, không có quyền, gói', (
    tester,
  ) async {
    repo.rows = [];
    await pump(tester);
    expect(find.text(TicketStrings.filterEmpty), findsOneWidget);
    final good = repo.onPage;
    repo.onPage = (_) async => throw const NetworkFailure();
    await pump(tester);
    expect(find.text(AppStrings.errorNetwork), findsOneWidget);
    repo
      ..onPage = good
      ..rows = [testTicket(1)];
    await tap(tester, find.text(AppStrings.retry));
    expect(find.byType(TicketTile), findsOneWidget);
    repo.onPage = (_) async => throw const NetworkFailure();
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 400));
    await tester.pumpAndSettle();
    expect(find.byType(TicketTile), findsOneWidget);
    expect(find.text(AppStrings.offlineSince(FakeClock().now())), findsOne);
    for (final (detail, text) in [
      ('permission', TicketStrings.denied),
      ('Not in plan', TicketStrings.notInPlan),
    ]) {
      repo.onPage = (_) async => throw ForbiddenFailure(detail);
      await pump(tester);
      expect(find.text(text), findsOneWidget);
      expect(find.byType(TextTab), findsNothing);
      expect(find.byTooltip(TicketStrings.create), findsNothing);
    }
  });

  testWidgets('dòng đọc được trọn vẹn một lần', (tester) async {
    repo.rows = [_full.ticket];
    await pump(tester);
    final label = tester.getSemantics(find.byType(TicketTile)).label;
    for (final part in [
      'TKT-1',
      'Chờ duyệt',
      'Ưu tiên: khẩn cấp',
      'Bình',
      'Quá hạn',
    ]) {
      expect(label, contains(part));
    }
  });

  testWidgets('chi tiết: đủ phần, phân biệt nội bộ với tin cho khách', (
    tester,
  ) async {
    repo.detail = _full;
    await openFirst(tester);
    for (final text in [
      'Khách báo không mát.',
      'Có thể hết ga.',
      'Đã xử lý tạm',
      'may-lanh, gap',
      TicketStrings.aiOnWeb,
      TicketStrings.causeUnreviewed,
      'Tạo phiếu',
      'Đổi trạng thái từ Đang mở sang Chờ duyệt',
      'Giao cho Bình',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    expect(find.text('Status changed'), findsNothing);
    expect(find.text('Proposed text'), findsNothing);
    Finder inTile(String body, String label) => find.descendant(
      of: find.widgetWithText(TicketActivityTile, body),
      matching: find.text(label),
    );
    expect(inTile('Nhớ mang thang', TicketStrings.internalNote), findsOne);
    expect(inTile('Bên em qua lúc 3h', TicketStrings.sentToCustomer), findsOne);
    expect(inTile('Vâng ạ', TicketStrings.customerReplied), findsOne);
    // Mới nhất ở trên.
    expect(
      tester.getTopLeft(find.text('Vâng ạ')).dy,
      lessThan(tester.getTopLeft(find.text('Nhớ mang thang')).dy),
    );
    await tap(tester, find.text(TicketStrings.openLatestConversation));
    await tap(tester, find.text(TicketStrings.openOlderConversation(1)));
    expect(opened, ['moi', 'cu']);
  });

  testWidgets('đổi trạng thái, ưu tiên, người phụ trách', (tester) async {
    await openFirst(tester);
    repo.onWrite = () async =>
        testTicket(1, assigneeId: 'binh', assigneeName: 'Bình');
    await tap(tester, find.byTooltip(TicketStrings.changeStatus));
    expect(find.text('Đã đóng'), findsNothing);
    await tap(tester, find.text('Đang xử lý'));
    expect(find.text(TicketStrings.saved), findsOneWidget);
    await tap(tester, find.byTooltip(TicketStrings.changePriority));
    await tap(tester, find.text('Thấp'));
    await tap(tester, find.byTooltip(TicketStrings.changeAssignee));
    expect(find.text(TicketStrings.unassign), findsNothing);
    await tap(tester, find.text(TicketStrings.assignColleague));
    await tap(tester, find.text('Bình'));
    repo.detail = TicketDetail(
      ticket: testTicket(1, assigneeId: 'binh', assigneeName: 'Bình'),
    );
    await tap(tester, find.byTooltip(TicketStrings.changeAssignee));
    await tap(tester, find.text(TicketStrings.assignToMe));
    await tap(tester, find.byTooltip(TicketStrings.changeAssignee));
    await tap(tester, find.text(TicketStrings.unassign));
    expect(repo.calls.where((c) => c != 'fetch'), [
      'status in_progress',
      'priority low',
      'assign binh',
      'assign $myUserId',
      'assign null',
    ]);
  });

  testWidgets('chỉ có quyền xem: ghi chú được, không sửa, không nhắn khách', (
    tester,
  ) async {
    auth.emit(SignedIn(testUser(permissions: const {'view_tickets'})));
    repo.detail = _full;
    await openFirst(tester);
    expect(find.byIcon(Icons.edit_outlined), findsNothing);
    expect(filled(TicketStrings.resolve), findsNothing);
    expect(find.text(TicketStrings.writeCustomer), findsNothing);
    expect(find.text(TicketStrings.conversations), findsNothing);
    expect(find.text(TicketStrings.writeNote), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byTooltip(TicketStrings.create), findsNothing);
  });

  testWidgets('không có đường nhắn khách thì không có nút nhắn', (
    tester,
  ) async {
    await openFirst(tester);
    expect(find.text(TicketStrings.writeCustomer), findsNothing);
    await tap(tester, filled(TicketStrings.resolve));
    expect(find.text(TicketStrings.resolveSilent), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    await tap(tester, filled(TicketStrings.resolve));
    expect(repo.calls, contains('resolve fixed ""'));
    expect(find.text(TicketStrings.resolved), findsOneWidget);
  });

  testWidgets('nhắn khách: hỏi trước, huỷ thì giữ chữ', (tester) async {
    repo.detail = _full;
    await openFirst(tester);
    await tap(tester, find.text(TicketStrings.writeCustomer));
    expect(find.text(TicketStrings.customerPublic), findsOneWidget);
    await tap(tester, filled(TicketStrings.sendToCustomer));
    expect(find.text(TicketStrings.commentRequired), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Em chào anh');
    await tap(tester, filled(TicketStrings.sendToCustomer));
    expect(find.text(TicketStrings.confirmSend), findsOneWidget);
    await tap(tester, find.text(AppStrings.cancel));
    expect(repo.calls.where((c) => c.startsWith('customer')), isEmpty);
    expect(find.text('Em chào anh'), findsOneWidget);
    await tap(tester, filled(TicketStrings.sendToCustomer));
    await tap(tester, filled(TicketStrings.sendToCustomer).last);
    expect(repo.calls, contains('customer Em chào anh'));
    expect(find.text(TicketStrings.customerSent), findsOneWidget);
  });

  testWidgets('ghi chú: không hỏi, lỗi giữ chữ, rời phiếu thì hỏi', (
    tester,
  ) async {
    await openFirst(tester);
    await tap(tester, find.text(TicketStrings.writeNote));
    await tester.enterText(find.byType(TextField), 'Gọi thợ');
    repo.onComment = (_) async => throw const NetworkFailure();
    await tap(tester, filled(TicketStrings.saveNote));
    expect(find.text(TicketStrings.noteUnknown), findsOneWidget);
    expect(find.text('Gọi thợ'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text(TicketStrings.discardTitle), findsOneWidget);
    await tap(tester, find.text(TicketStrings.keepEditing));
    await tap(tester, find.text(TicketStrings.writeNote));
    expect(find.text('Gọi thợ'), findsOneWidget);
    repo.onFindComment = (sent) async => testComment('moi', sent.body);
    await tap(tester, filled(TicketStrings.saveNote));
    expect(find.text(TicketStrings.noteSaved), findsOneWidget);
    expect(repo.calls.where((c) => c == 'note Gọi thợ'), hasLength(1));
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(TicketsScreen), findsOneWidget);
  });

  testWidgets('giải quyết có báo khách, đang gửi thì khoá; rồi mở lại', (
    tester,
  ) async {
    repo.detail = _full;
    await openFirst(tester);
    await tap(tester, filled(TicketStrings.resolve));
    await tap(tester, find.text('Trùng phiếu'));
    await tester.enterText(find.byType(TextField), 'Xong ạ');
    await tap(tester, filled(TicketStrings.resolveAndNotify));
    expect(find.text(TicketStrings.confirmResolve), findsOneWidget);
    final answer = Completer<Ticket>();
    repo.onWrite = () => answer.future;
    await tap(tester, filled(TicketStrings.resolveAndNotify).last);
    expect(find.text(TicketStrings.resolving), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text(TicketStrings.resolveTitle), findsOneWidget);
    final done = testTicket(1, status: TicketStatus.pendingConfirmation);
    repo.detail = TicketDetail(ticket: done);
    answer.complete(done);
    await tester.pumpAndSettle();
    expect(repo.calls, contains('resolve duplicate "Xong ạ"'));
    expect(find.text(TicketStrings.resolved), findsOneWidget);
    await tap(tester, find.text(TicketStrings.reopen));
    await tap(tester, filled(TicketStrings.reopen));
    expect(repo.calls, contains('reopen'));
  });

  testWidgets('tạo tay: có email thì hỏi trước, xong thì mở phiếu', (
    tester,
  ) async {
    size(tester, const Size(500, 1400));
    await pump(tester);
    await tap(tester, find.byTooltip(TicketStrings.create));
    await tap(tester, filled(TicketStrings.create));
    expect(find.text(TicketStrings.titleRequired), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(0), 'Mất nước');
    await tester.enterText(find.byType(TextField).at(2), 'a@vidu.com');
    await tap(tester, find.widgetWithText(ChoiceChip, 'Cao'));
    await tap(tester, filled(TicketStrings.create));
    expect(find.text(TicketStrings.emailNotified), findsOneWidget);
    late TicketDraft sent;
    repo.onCreate = (draft) async {
      sent = draft;
      return testTicket(9);
    };
    await tap(tester, filled(TicketStrings.create).last);
    expect((sent.title, sent.customerEmail), ('Mất nước', 'a@vidu.com'));
    expect(sent.priority, TicketPriority.high);
    expect(find.text(TicketStrings.created('TKT-9')), findsOneWidget);
    expect(find.text(TicketStrings.activity), findsOneWidget);
  });

  testWidgets('tạo: rời khi đang gõ thì hỏi', (tester) async {
    await pump(tester);
    await tap(tester, find.byTooltip(TicketStrings.create));
    await tester.enterText(find.byType(TextField).at(0), 'Mất nước');
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tap(tester, find.text(TicketStrings.discard));
    expect(find.byType(TicketsScreen), findsOneWidget);
  });

  testWidgets('tạo từ hội thoại: soạn sẵn; đã có phiếu thì mở phiếu đó', (
    tester,
  ) async {
    TicketCreateScreen screen() =>
        TicketCreateScreen(auth: auth, tickets: repo, sessionId: 's1');
    await pump(tester, screen());
    expect(find.text('Bản nháp'), findsOneWidget);
    expect(find.text('Mô tả nháp'), findsOneWidget);
    expect(find.text(TicketStrings.customerEmail), findsNothing);
    await tap(tester, filled(TicketStrings.create));
    expect(find.text(TicketStrings.confirmCreate), findsOneWidget);
    repo.ofSession = testTicket(3);
    await pump(tester, screen());
    expect(find.text(TicketStrings.existing('TKT-3')), findsOneWidget);
    expect(find.text(TicketStrings.openTicket), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('màn rộng: không quá 720', (tester) async {
    size(tester, const Size(1200, 800));
    await pump(tester);
    expect(tester.getSize(find.byType(TicketTile).first).width, 720);
  });

  for (final brightness in Brightness.values) {
    testWidgets('320x568 chữ 200% ${brightness.name}: không tràn, đủ nhãn', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      size(tester, const Size(320, 568));
      tester.platformDispatcher
        ..textScaleFactorTestValue = 2
        ..platformBrightnessTestValue = brightness;
      addTearDown(tester.platformDispatcher.clearAllTestValues);

      Future<void> check() async {
        expect(tester.takeException(), isNull);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
      }

      Future<void> scroll(int times) async {
        for (var i = 0; i < times; i++) {
          await tester.drag(find.byType(ListView).last, const Offset(0, -350));
          await tester.pumpAndSettle();
          await check();
        }
      }

      repo
        ..detail = _full
        ..rows = [_full.ticket, testTicket(2)];
      await pump(tester);
      await check();
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
      await tester.pumpAndSettle();
      await check();
      await tap(tester, find.byTooltip(TicketStrings.create));
      await check();
      await scroll(4);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tap(tester, find.byType(TicketTile).hitTestable().first);
      await check();
      await tap(tester, filled(TicketStrings.resolve));
      await check();
      await scroll(4);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byTooltip(TicketStrings.changeStatus),
        100,
        scrollable: find.byType(Scrollable).last,
      );
      await tap(tester, find.byTooltip(TicketStrings.changeStatus));
      await check();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await scroll(12);
      await tester.scrollUntilVisible(
        find.text(TicketStrings.writeCustomer),
        -100,
        scrollable: find.byType(Scrollable).last,
      );
      await tap(tester, find.text(TicketStrings.writeCustomer));
      await check();
      semantics.dispose();
    });
  }
}
