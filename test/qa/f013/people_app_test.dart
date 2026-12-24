/// F013: khách hàng. App, repository, kho lưu thật; server giả.
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import '../support/qa_people.dart';
import '../support/qa_server.dart';

void main() {
  setUpAll(loadRealFont);

  late QaApp app;
  late QaPeople people;

  Future<void> setUpApp(WidgetTester tester) async {
    app = QaApp(tester);
    people = QaPeople(app.server);
    app.server.an.rows = [
      for (final n in [1, 2])
        qaRow(n, clock: app.clock, userId: 'user-an', userName: 'An'),
    ];
    for (final n in [1, 2]) {
      app.server.messages['hoi-thoai-$n'] = [
        app.server.message('user', 'Khách hỏi $n'),
      ];
    }
    people
      ..add(1, name: 'Khách Lan', phone: '+84900000001', conversations: [2, 1])
      ..add(2, name: 'Khách Minh', phone: '+84900000002', stage: 'lead')
      ..add(3);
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

  Future<void> openPeople(WidgetTester tester) async {
    await app.launch(realConversation: true);
    await app.submitLogin();
    await tap(tester, find.widgetWithText(NavigationDestination, 'Khách hàng'));
  }

  Finder row(String name) => find.text(name);

  testWidgets('F013 lọc, tìm kiểu số trong nước', (tester) async {
    await setUpApp(tester);
    await openPeople(tester);
    expect(row('Khách Lan'), findsOneWidget);
    expect(find.text('Đã biết (2)'), findsOneWidget);
    await pick(tester, 'Mọi giai đoạn', 'Tiềm năng');
    expect(row('Khách Lan'), findsNothing);
    expect(row('Khách Minh'), findsOneWidget);
    await pick(tester, 'Tiềm năng', 'Mọi giai đoạn');
    await tap(tester, find.text('Ẩn danh (1)'));
    expect(find.text('Khách ẩn danh'), findsOneWidget);
    await tap(tester, find.text('Đã biết (2)'));
    await app.search('0900 000 002');
    expect(row('Khách Lan'), findsNothing);
    expect(row('Khách Minh'), findsOneWidget);
  });

  testWidgets('F013 mở đúng hội thoại rồi quay lại hồ sơ', (tester) async {
    await setUpApp(tester);
    app.screen(const Size(400, 1400));
    await openPeople(tester);
    await tap(tester, row('Khách Lan'));
    await tap(tester, find.text('Tin cuối 1.').last);
    expect(app.bubbles(), ['Khách hỏi 1']);
    await app.back();
    expect(find.text('Thông tin khách'), findsOneWidget);
    await tap(tester, find.text('Tin cuối 2.').last);
    expect(app.bubbles(), ['Khách hỏi 2']);
  });

  testWidgets('F013 sửa số trùng, sửa tên, đánh dấu; danh sách theo kịp', (
    tester,
  ) async {
    await setUpApp(tester);
    await openPeople(tester);
    await tap(tester, row('Khách Lan'));
    await tap(tester, find.byTooltip('Sửa tên, số điện thoại'));
    await tester.enterText(find.byType(TextField).at(1), '+84 900 000 002');
    await app.press('Lưu');
    expect(find.text('Số này đang là của một khách khác.'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(0), 'Khách Lan Anh');
    await tester.enterText(find.byType(TextField).at(1), '+84 900 000 009');
    await app.press('Lưu');
    expect(find.text('Đã lưu thông tin khách.'), findsOneWidget);
    expect(people.people.first['phone'], '+84900000009');
    await app.press('Đánh dấu là khách');
    await tap(tester, find.widgetWithText(FilledButton, 'Đánh dấu là khách'));
    expect(people.people.first['lead_stage'], 'customer');
    await tester.tap(find.byType(BackButton).last);
    await app.settle();
    expect(row('Khách Lan Anh'), findsOneWidget);
    expect(find.textContaining('Khách hàng: 1.'), findsOneWidget);
  });

  testWidgets('F013 mất phản hồi khi sửa: đọc lại, không gửi hai lần', (
    tester,
  ) async {
    await setUpApp(tester);
    await openPeople(tester);
    await tap(tester, row('Khách Lan'));
    await tap(tester, find.byTooltip('Sửa tên, số điện thoại'));
    const path = '$qaPeople/khach-1';
    app.server.intercepts[path] = (request) async {
      if (request.method == 'GET') return null;
      app.server.answer(request);
      return http.Response('', 502);
    };
    await tester.enterText(find.byType(TextField).at(0), 'Khách Hoa');
    await app.press('Lưu');
    expect(find.text('Đã lưu thông tin khách.'), findsOneWidget);
    expect(
      app.server.to(path).where((request) => request.method == 'PATCH'),
      hasLength(1),
    );
  });

  testWidgets('F013 hết phiên thì về đăng nhập; gói không có thì nói rõ', (
    tester,
  ) async {
    await setUpApp(tester);
    await openPeople(tester);
    people.allowed = false;
    await pick(tester, 'Mọi giai đoạn', 'Tiềm năng');
    expect(find.textContaining('chưa được dùng phần này'), findsOneWidget);
    expect(row('Khách Lan'), findsNothing);
    app.server
      ..expireAccess()
      ..expireRefresh();
    await app.press('Thử lại');
    expect(find.text(signInTitle), findsOneWidget);
    expect(find.text('Khách hàng'), findsNothing);
  });
}
