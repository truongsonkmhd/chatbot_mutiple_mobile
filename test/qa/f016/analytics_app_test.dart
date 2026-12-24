/// F016: báo cáo. App, repository, kho lưu thật; server giả.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import '../support/qa_analytics.dart';
import '../support/qa_server.dart';

/// Chữ hiện ngắn, trình đọc màn hình nghe cả câu.
Finder _delta(String sentence) => find.byWidgetPredicate(
  (widget) => widget is Text && widget.semanticsLabel == sentence,
);

void main() {
  setUpAll(loadRealFont);

  late QaApp app;
  late QaAnalytics analytics;

  Future<void> signIn(WidgetTester tester, {bool allowed = true}) async {
    app = QaApp(tester);
    analytics = QaAnalytics(app.server);
    if (allowed) {
      app.server.an.permissions = {
        ...app.server.an.permissions,
        'view_analytics',
      };
    }
    await app.launchSignedIn();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await app.settle();
  }

  Future<void> openReport(WidgetTester tester) async {
    await signIn(tester);
    await tap(tester, find.widgetWithText(NavigationDestination, 'Báo cáo'));
  }

  List<String?> ranges(String path) => [
    for (final request in app.server.to(path))
      request.url.queryParameters['time_range'],
  ];

  testWidgets('F016 không có quyền thì không có mục', (tester) async {
    await signIn(tester, allowed: false);
    expect(find.text('Khách hàng'), findsOneWidget);
    expect(find.text('Báo cáo'), findsNothing);
  });

  testWidgets('F016 mở ra 7 ngày, đủ ba khối; đổi khoảng', (tester) async {
    await openReport(tester);
    expect(find.text('1.234'), findsOneWidget);
    expect(_delta('Tăng 12,5%, tốt hơn kỳ trước'), findsOneWidget);
    expect(_delta('Tăng 25,0%, kém hơn kỳ trước'), findsOneWidget);
    expect(find.text('Chưa có kỳ trước để so'), findsOneWidget);
    expect(find.textContaining('Asia/Ho_Chi_Minh'), findsOneWidget);
    expect(find.text('Bot Lễ Tân'), findsOneWidget);
    expect(find.text('75,5%'), findsOneWidget);
    expect(find.text('Tích cực, thang từ -1 đến 1'), findsOneWidget);
    for (final (label, wire) in [
      ('24 giờ', '24h'),
      ('30 ngày', '30d'),
      ('90 ngày', '90d'),
    ]) {
      await tap(tester, find.text(label));
      for (final path in [qaAnalytics, qaTeam, qaSentiment]) {
        expect(ranges(path).last, wire);
      }
    }
    expect(find.text('9.000'), findsOneWidget);
    expect(find.text('Tuần từ 01/12'), findsWidgets);
  });

  testWidgets('F016 một nguồn lỗi: khối khác vẫn hiện, thử lại đúng nguồn', (
    tester,
  ) async {
    await signIn(tester);
    app.server.intercepts[qaTeam] = (_) => http.Response('', 500);
    await tap(tester, find.widgetWithText(NavigationDestination, 'Báo cáo'));
    expect(find.text('1.234'), findsOneWidget);
    expect(find.text('Tích cực, thang từ -1 đến 1'), findsOneWidget);
    expect(find.text('Không tải được bảng hiệu suất.'), findsOneWidget);
    app.server.intercepts.clear();
    await app.press('Thử lại');
    expect(find.text('Bot Lễ Tân'), findsOneWidget);
    expect(ranges(qaTeam), hasLength(2));
    expect(ranges(qaAnalytics), hasLength(1));
  });

  testWidgets('F016 đổi khoảng nhanh: kết quả cũ về sau bị bỏ', (tester) async {
    await openReport(tester);
    final slow = Completer<void>();
    app.server.intercepts[qaAnalytics] = (request) async {
      if (request.url.queryParameters['time_range'] == '30d') await slow.future;
      return null;
    };
    await tap(tester, find.text('30 ngày'));
    expect(find.text('1.234'), findsNothing);
    await tap(tester, find.text('90 ngày'));
    expect(find.text('9.000'), findsOneWidget);
    slow.complete();
    await app.settle();
    expect(find.text('9.000'), findsOneWidget);
    expect(find.text('3.000'), findsNothing);
  });

  testWidgets('F016 gói không có thì nói rõ; hết phiên về đăng nhập', (
    tester,
  ) async {
    await openReport(tester);
    analytics.allowed = false;
    await tap(tester, find.text('30 ngày'));
    expect(find.textContaining('chưa được xem báo cáo'), findsOneWidget);
    expect(find.text('Bot Lễ Tân'), findsNothing);
    app.server
      ..expireAccess()
      ..expireRefresh();
    await app.press('Thử lại');
    expect(find.text(signInTitle), findsOneWidget);
  });

  testWidgets('F016 mất mạng khi kéo làm mới: giữ số cũ, nói lúc nào', (
    tester,
  ) async {
    await openReport(tester);
    app.server.online = false;
    await tester.drag(find.byType(RefreshIndicator).last, const Offset(0, 400));
    await app.settle();
    await app.settle();
    expect(find.text('1.234'), findsOneWidget);
    expect(find.textContaining('Đang hiện dữ liệu lúc'), findsNWidgets(3));
  });
}
