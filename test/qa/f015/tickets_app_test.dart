/// F015: phiếu hỗ trợ. App, repository, kho lưu thật; server giả.
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import '../support/qa_server.dart';
import '../support/qa_tickets.dart';

void main() {
  setUpAll(loadRealFont);

  late QaApp app;
  late QaTickets tickets;

  Future<void> setUpApp(WidgetTester tester) async {
    app = QaApp(tester)..screen(const Size(450, 2200));
    tickets = QaTickets(app.server);
    app.server.an
      ..permissions = {
        ...app.server.an.permissions,
        'view_tickets',
        'manage_tickets',
      }
      ..rows = [qaRow(1, clock: app.clock, userId: 'user-an', userName: 'An')];
    app.server.messages['hoi-thoai-1'] = [
      app.server.message('user', 'Khách hỏi 1'),
    ];
    tickets
      ..add(
        title: 'Máy lạnh hỏng',
        priority: 'urgent',
        conversations: ['hoi-thoai-1'],
      )
      ..add(title: 'Mất nước', assigneeId: app.server.an.id)
      ..add(title: 'Đã xong từ lâu', status: 'closed');
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await app.settle();
  }

  /// Mở nút lọc đang hiện [current] rồi chọn [choice].
  Future<void> pick(WidgetTester tester, String current, String choice) async {
    await tap(tester, find.widgetWithText(TextButton, current));
    await tap(tester, find.widgetWithText(ListTile, choice));
  }

  Future<void> openTickets(WidgetTester tester) async {
    await app.launch(realConversation: true);
    await app.submitLogin();
    await tap(tester, find.widgetWithText(NavigationDestination, 'Phiếu'));
  }

  Finder tab(String text) => find.widgetWithText(TextButton, text);
  Finder filled(String text) => find.widgetWithText(FilledButton, text);

  testWidgets('F015 lọc theo trạng thái, người phụ trách, tìm', (tester) async {
    await setUpApp(tester);
    await openTickets(tester);
    expect(find.text('Đang mở (2)'), findsOneWidget);
    expect(find.text('Máy lạnh hỏng'), findsOneWidget);
    expect(find.text('Đã xong từ lâu'), findsNothing);
    await pick(tester, 'Mọi người', 'Của tôi');
    expect(find.text('Máy lạnh hỏng'), findsNothing);
    expect(find.text('Mất nước'), findsOneWidget);
    await pick(tester, 'Của tôi', 'Chưa giao');
    expect(find.text('Mất nước'), findsNothing);
    await pick(tester, 'Chưa giao', 'Mọi người');
    await tap(tester, tab('Đã xong'));
    expect(find.text('Đã xong từ lâu'), findsOneWidget);
    await tap(tester, tab('Tất cả'));
    await app.search('tkt-2');
    expect(find.text('Mất nước'), findsOneWidget);
    expect(find.text('1 phiếu.'), findsOneWidget);
  });

  testWidgets('F015 mở hội thoại gốc rồi quay lại phiếu', (tester) async {
    await setUpApp(tester);
    await openTickets(tester);
    await tap(tester, find.text('Máy lạnh hỏng'));
    await tap(tester, find.text('Mở cuộc trò chuyện'));
    expect(app.bubbles(), ['Khách hỏi 1']);
    await app.back();
    expect(find.text('Hoạt động'), findsOneWidget);
  });

  testWidgets('F015 từ hội thoại: mở phiếu đã có, rồi về lại hội thoại', (
    tester,
  ) async {
    await setUpApp(tester);
    await app.launch(realConversation: true);
    await app.submitLogin();
    await app.open(1);
    await tap(tester, find.byTooltip('Thêm thao tác'));
    await tap(tester, find.text('Tạo phiếu'));
    await tap(tester, filled('Mở phiếu'));
    expect(find.text('Hoạt động'), findsOneWidget);
    expect(find.text('Mở cuộc trò chuyện'), findsNothing);
    await tester.tap(find.byType(BackButton).last);
    await app.settle();
    expect(app.bubbles(), ['Khách hỏi 1']);
  });

  testWidgets('F015 không có quyền quản lý thì hội thoại không có nút tạo', (
    tester,
  ) async {
    await setUpApp(tester);
    app.server.an.permissions = {...app.server.an.permissions}
      ..remove('manage_tickets');
    await app.launch(realConversation: true);
    await app.submitLogin();
    await app.open(1);
    await tap(tester, find.byTooltip('Thêm thao tác'));
    expect(find.text('Tạo phiếu'), findsNothing);
  });

  testWidgets('F015 giao việc, đổi trạng thái; danh sách theo kịp', (
    tester,
  ) async {
    await setUpApp(tester);
    await openTickets(tester);
    await tap(tester, find.text('Máy lạnh hỏng'));
    await tap(tester, find.byTooltip('Đổi trạng thái'));
    await tap(tester, find.text('Đang xử lý'));
    await tap(tester, find.byTooltip('Đổi người phụ trách'));
    await tap(tester, find.text('Chọn đồng nghiệp…'));
    await tap(tester, find.text(app.server.binh.name));
    expect(tickets.tickets.first['status'], 'in_progress');
    expect(tickets.tickets.first['assignee_user_id'], app.server.binh.id);
    expect(
      find.text('Đổi trạng thái từ Đang mở sang Đang xử lý'),
      findsOneWidget,
    );
    await tester.tap(find.byType(BackButton).last);
    await app.settle();
    expect(find.text('Đang xử lý'), findsOneWidget);
    expect(find.textContaining(app.server.binh.name), findsOneWidget);
  });

  testWidgets('F015 ghi chú nội bộ không tới khách, tin cho khách phải hỏi', (
    tester,
  ) async {
    await setUpApp(tester);
    await openTickets(tester);
    await tap(tester, find.text('Máy lạnh hỏng'));
    await tap(tester, find.text('Viết ghi chú nội bộ'));
    await tester.enterText(find.byType(TextField), 'Gọi thợ quen');
    await app.press('Lưu ghi chú');
    expect(find.text('Gọi thợ quen'), findsOneWidget);
    expect(find.text('Ghi chú nội bộ · Khách không thấy'), findsOneWidget);
    expect(tickets.toCustomer, isEmpty);
    await tap(tester, find.text('Nhắn khách'));
    await tester.enterText(find.byType(TextField), 'Thợ tới lúc 3h');
    await app.press('Gửi cho khách');
    expect(tickets.toCustomer, isEmpty);
    await tap(tester, filled('Gửi cho khách').last);
    expect(tickets.toCustomer, ['Thợ tới lúc 3h']);
    expect(find.text('Tin cho khách · Khách đọc được'), findsOneWidget);
  });

  testWidgets('F015 mất phản hồi khi nhắn khách: khách chỉ nhận một tin', (
    tester,
  ) async {
    await setUpApp(tester);
    await openTickets(tester);
    await tap(tester, find.text('Máy lạnh hỏng'));
    const path = '$qaTickets/phieu-1/comments';
    app.server.intercepts[path] = (request) async {
      app.server.answer(request);
      return http.Response('', 502);
    };
    await tap(tester, find.text('Nhắn khách'));
    await tester.enterText(find.byType(TextField), 'Chào anh');
    await app.press('Gửi cho khách');
    await tap(tester, filled('Gửi cho khách').last);
    expect(tickets.toCustomer, ['Chào anh']);
    expect(app.server.to(path), hasLength(1));
    expect(find.textContaining('Máy chủ đã nhận tin'), findsOneWidget);
  });

  testWidgets('F015 giải quyết báo khách, rồi mở lại', (tester) async {
    await setUpApp(tester);
    await openTickets(tester);
    await tap(tester, find.text('Máy lạnh hỏng'));
    await app.press('Giải quyết');
    await tester.enterText(find.byType(TextField), 'Đã thay máy');
    await app.press('Giải quyết và báo khách');
    await tap(tester, filled('Giải quyết và báo khách').last);
    expect(tickets.toCustomer, ['Đã thay máy']);
    expect(find.text('Chờ khách xác nhận'), findsWidgets);
    await app.press('Mở lại phiếu');
    await tap(tester, filled('Mở lại phiếu'));
    expect(tickets.tickets.first['status'], 'reopened');
    expect(find.text('Giải quyết'), findsOneWidget);
  });

  testWidgets('F015 tạo phiếu mất phản hồi: không tạo hai', (tester) async {
    await setUpApp(tester);
    await openTickets(tester);
    app.server.intercepts[qaTickets] = (request) async {
      if (request.method == 'GET') return null;
      app.server.answer(request);
      return http.Response('', 502);
    };
    await tap(tester, find.byTooltip('Tạo phiếu'));
    await tester.enterText(find.byType(TextField).at(0), 'Khoá cửa kẹt');
    await tester.enterText(find.byType(TextField).at(1), 'Phòng số 5');
    await tap(tester, filled('Tạo phiếu'));
    expect(find.text('Đã tạo phiếu TKT-4.'), findsOneWidget);
    expect(find.text('Phòng số 5'), findsOneWidget);
    expect(tickets.tickets, hasLength(4));
    await tester.tap(find.byType(BackButton).last);
    await app.settle();
    expect(find.text('Khoá cửa kẹt'), findsOneWidget);
  });

  testWidgets('F015 AI chỉ hiện trạng thái, duyệt trên web', (tester) async {
    await setUpApp(tester);
    tickets.tickets.first['status'] = 'awaiting_approval';
    tickets.runs['phieu-1'] = [
      {'run_type': 'investigation', 'status': 'completed'},
    ];
    await openTickets(tester);
    await tap(tester, find.text('Máy lạnh hỏng'));
    expect(find.text('Đề xuất xử lý'), findsOneWidget);
    expect(find.text('Xem và duyệt trên bản web.'), findsOneWidget);
  });

  testWidgets('F015 không có quyền thì không có mục; chỉ xem thì không ghi', (
    tester,
  ) async {
    await setUpApp(tester);
    app.server.an.permissions = {'view_assigned_chats', 'view_tickets'};
    await openTickets(tester);
    expect(find.byTooltip('Tạo phiếu'), findsNothing);
    await tap(tester, find.text('Máy lạnh hỏng'));
    expect(find.text('Giải quyết'), findsNothing);
    expect(find.text('Nhắn khách'), findsNothing);
    await tap(tester, find.text('Viết ghi chú nội bộ'));
    await tester.enterText(find.byType(TextField), 'Đã xem');
    await app.press('Lưu ghi chú');
    expect(find.text('Đã xem'), findsOneWidget);
  });

  testWidgets('F015 vai trò không có quyền phiếu thì không thấy mục', (
    tester,
  ) async {
    await setUpApp(tester);
    app.server.an.permissions = {'view_assigned_chats'};
    await app.launch(realConversation: true);
    await app.submitLogin();
    expect(find.widgetWithText(NavigationDestination, 'Phiếu'), findsNothing);
    await tap(tester, find.byTooltip('Tài khoản'));
    expect(find.text('Phiếu hỗ trợ'), findsNothing);
    expect(app.server.to(qaTickets), isEmpty);
  });

  testWidgets('F015 gói không có phần phiếu thì nói rõ', (tester) async {
    await setUpApp(tester);
    tickets.allowed = false;
    await openTickets(tester);
    expect(find.textContaining('gói dịch vụ chưa có'), findsOneWidget);
    expect(find.byTooltip('Tạo phiếu'), findsNothing);
  });
}
