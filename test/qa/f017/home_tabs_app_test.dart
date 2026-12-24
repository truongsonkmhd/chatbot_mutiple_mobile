/// F017: thanh dưới. App thật, server giả.
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/qa_people.dart';
import '../support/qa_server.dart';

void main() {
  setUpAll(loadRealFont);

  late QaApp app;

  Finder tab(String label) => find.widgetWithText(NavigationDestination, label);

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await app.settle();
  }

  Future<void> start(WidgetTester tester, {Size? size}) async {
    app = QaApp(tester);
    if (size != null) app.screen(size);
    app.server.an.rows = [qaRow(1, clock: app.clock)];
    QaPeople(app.server).add(1, name: 'Khách Lan', phone: '+84900000001');
    await app.launchSignedIn();
  }

  int selected(WidgetTester tester) =>
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex;

  testWidgets('F017 đổi phần ở thanh dưới; back về hộp thư', (tester) async {
    await start(tester);
    expect(selected(tester), 0);
    await tap(tester, tab('Khách hàng'));
    expect(selected(tester), 1);
    expect(find.text('Khách Lan'), findsOneWidget);
    expect(find.byTooltip('Tài khoản'), findsNothing);
    await tester.binding.handlePopRoute();
    await app.settle();
    expect(selected(tester), 0);
    expect(find.byTooltip('Tài khoản'), findsOneWidget);
  });

  testWidgets('F017 hộp thư giữ chữ đang tìm khi đi phần khác rồi về', (
    tester,
  ) async {
    await start(tester);
    await tester.enterText(find.byType(TextField), 'Khách số 1');
    await app.settle();
    await tap(tester, tab('Khách hàng'));
    await tap(tester, tab('Hộp thư'));
    expect(find.widgetWithText(TextField, 'Khách số 1'), findsOneWidget);
  });

  testWidgets('F017 màn rộng: phần khác mở cả màn, back về hộp thư', (
    tester,
  ) async {
    await start(tester, size: const Size(1200, 900));
    await tap(tester, tab('Khách hàng'));
    expect(find.text('Khách Lan'), findsOneWidget);
    expect(find.byType(BackButton), findsOneWidget);
    await tap(tester, find.byType(BackButton));
    expect(find.byTooltip('Tài khoản'), findsOneWidget);
    expect(selected(tester), 0);
  });

  testWidgets('F017 điện thoại nằm ngang: thanh dưới chỉ còn biểu tượng', (
    tester,
  ) async {
    await start(tester, size: const Size(740, 360));
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).labelBehavior,
      NavigationDestinationLabelBehavior.alwaysHide,
    );
    expect(tester.takeException(), isNull);
  });
}
