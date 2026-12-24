import 'dart:convert';

import 'package:chatbot_mutiple_mobile/app/analytics_strings.dart';
import 'package:chatbot_mutiple_mobile/app/theme.dart';
import 'package:chatbot_mutiple_mobile/data/analytics_mappers.dart';
import 'package:chatbot_mutiple_mobile/models/analytics.dart';
import 'package:chatbot_mutiple_mobile/ui/analytics/analytics_screen.dart';
import 'package:chatbot_mutiple_mobile/ui/analytics/line_chart.dart';
import 'package:chatbot_mutiple_mobile/ui/analytics/report_cards.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../qa/support/qa_analytics.dart';
import '../../qa/support/qa_server.dart' show loadRealFont;
import '../../support/fake_analytics.dart';
import '../../support/fake_clock.dart';

/// Qua JSON để kiểu danh sách giống dữ liệu thật.
Object? _json(Object? body) => jsonDecode(jsonEncode(body));

/// Chữ hiện ngắn, trình đọc màn hình nghe cả câu.
Finder _delta(String sentence) => find.byWidgetPredicate(
  (widget) => widget is Text && widget.semanticsLabel == sentence,
);

void main() {
  setUpAll(loadRealFont);

  late FakeAnalyticsRepository repo;

  setUp(() => repo = FakeAnalyticsRepository());

  void fill() => repo
    ..onOverview = ((range) async =>
        overviewFromJson(_json(QaAnalytics.overview(range.wire))))
    ..onTeam = ((range) async =>
        teamFromJson(_json(QaAnalytics.team(range.wire))))
    ..onSentiment = (range) async =>
        sentimentFromJson(_json(QaAnalytics.sentiment(range.wire)));

  void screen(WidgetTester tester, Size size) {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = size;
    addTearDown(tester.view.reset);
  }

  Future<void> show(WidgetTester tester, Widget home) async {
    await tester.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        home: home,
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> pump(WidgetTester tester) =>
      show(tester, AnalyticsScreen(analytics: repo, clock: FakeClock()));

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  group('chữ và số', () {
    test('số kiểu Việt', () {
      expect(AnalyticsStrings.count(999), '999');
      expect(AnalyticsStrings.count(1234567), '1.234.567');
      expect(AnalyticsStrings.decimal(4.46), '4,5');
      expect(AnalyticsStrings.decimal(-.5, 2), '-0,50');
      expect(AnalyticsStrings.decimal(-.001, 2), '0,00');
      expect(AnalyticsStrings.percent(1234.5), '1.234,5%');
    });

    test('thang đếm: vạch nguyên, chứa đủ, toàn 0 vẫn có thang', () {
      expect(ChartScale.counts([0, 0]).ticks, [0, 1]);
      expect(ChartScale.counts(const []).ticks, [0, 1]);
      expect(ChartScale.counts([3]).ticks, [0, 1, 2, 3]);
      for (final top in [1.0, 7.0, 10.0, 41.0, 99.0, 1000.0, 12345.0]) {
        final scale = ChartScale.counts([top]);
        expect(scale.max, greaterThanOrEqualTo(top));
        expect(scale.step, scale.step.roundToDouble());
        expect(scale.ticks.length, inInclusiveRange(2, 6), reason: '$top');
      }
    });
  });

  testWidgets('tăng giảm: chữ, mũi tên, chiều tốt xấu', (tester) async {
    Future<void> delta(double? change, [MetricPolarity? polarity]) => show(
      tester,
      Scaffold(
        body: MetricDelta(
          change,
          polarity: polarity ?? MetricPolarity.higherIsBetter,
        ),
      ),
    );
    await delta(10);
    expect(_delta('Tăng 10,0%, tốt hơn kỳ trước'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_upward), findsOneWidget);
    await delta(-10);
    expect(_delta('Giảm 10,0%, kém hơn kỳ trước'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_downward), findsOneWidget);
    await delta(10, MetricPolarity.lowerIsBetter);
    expect(_delta('Tăng 10,0%, kém hơn kỳ trước'), findsOneWidget);
    await delta(-10, MetricPolarity.lowerIsBetter);
    expect(_delta('Giảm 10,0%, tốt hơn kỳ trước'), findsOneWidget);
    await delta(-.04);
    expect(find.text(AnalyticsStrings.unchanged), findsOneWidget);
    await delta(null);
    expect(find.text(AnalyticsStrings.noPrevious), findsOneWidget);
    expect(find.byType(Icon), findsNothing);
  });

  group('biểu đồ', () {
    LineChart chart(List<double> values, {List<SeriesPoint>? other}) =>
        LineChart(
          title: 'Thử',
          range: AnalyticsRange.week,
          format: AnalyticsStrings.count,
          scale: ChartScale.counts(values),
          series: [
            ChartSeries(
              name: 'Đường A',
              color: Colors.green,
              points: testDays(values),
            ),
            if (other != null)
              ChartSeries(
                name: 'Đường B',
                color: Colors.purple,
                stroke: ChartStroke.dashed,
                points: other,
              ),
          ],
        );
    Finder plot() => find.descendant(
      of: find.byType(GestureDetector),
      matching: find.byWidgetPredicate(
        (widget) => widget is CustomPaint && widget.size.height > 100,
      ),
    );

    testWidgets('chạm, kéo, bấm mũi tên để xem từng mốc', (tester) async {
      await show(tester, Scaffold(body: chart([5, 0, 1200, 7])));
      expect(find.text('Ngày 04/12'), findsOneWidget);
      expect(find.text('Đường A: 7'), findsOneWidget);
      final box = tester.getRect(plot());
      await tester.tapAt(box.centerLeft + const Offset(50, 0));
      await tester.pump();
      expect(find.text('Ngày 01/12'), findsOneWidget);
      expect(find.text('Đường A: 5'), findsOneWidget);
      await tester.dragFrom(
        box.centerLeft + const Offset(50, 0),
        Offset(box.width * .62, 0),
      );
      await tester.pump();
      expect(find.text('Đường A: 1.200'), findsOneWidget);
      await tester.tap(find.byTooltip(AnalyticsStrings.previousMoment));
      await tester.pump();
      expect(find.text('Đường A: 0'), findsOneWidget);
      // Làm mới vẫn giữ mốc đang xem; mốc không còn thì về mốc cuối.
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(body: chart([9])),
        ),
      );
      expect(find.text('Ngày 01/12'), findsOneWidget);
      for (final button in tester.widgetList<IconButton>(
        find.byType(IconButton),
      )) {
        expect(button.onPressed, isNull);
      }
    });

    testWidgets('mô tả cho trình đọc màn hình', (tester) async {
      final semantics = tester.ensureSemantics();
      await show(
        tester,
        Scaffold(body: chart([5, 0, 12], other: testDays([2, 2]))),
      );
      expect(
        find.bySemanticsLabel(
          'Biểu đồ: Thử. '
          'Đường A: cao nhất 12 (Ngày 03/12), thấp nhất 0 (Ngày 02/12), '
          'gần nhất 12. '
          'Đường B: mọi mốc đều 2',
        ),
        findsOneWidget,
      );
      expect(find.text('Đường B: chưa có'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('không mốc, một mốc, toàn 0', (tester) async {
      await show(tester, Scaffold(body: chart(const [])));
      expect(find.text(AnalyticsStrings.chartEmpty), findsOneWidget);
      for (final values in [
        [0.0],
        [0.0, 0.0, 0.0],
        List.filled(31, 0.0),
      ]) {
        await show(tester, Scaffold(body: chart(values)));
        expect(find.text('Đường A: 0'), findsOneWidget);
        expect(plot(), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    });
  });

  testWidgets('điểm chấm: mở ở mốc cuối có người chấm', (tester) async {
    fill();
    await pump(tester);
    expect(find.text('Trợ lý AI: 4,5'), findsOneWidget);
    expect(find.text('Nhân viên: chưa có'), findsOneWidget);
  });

  testWidgets('múi giờ và đánh giá', (tester) async {
    screen(tester, const Size(400, 3000));
    repo.onOverview = (_) async => testOverview(timezone: 'Asia/Ho_Chi_Minh');
    await pump(tester);
    expect(
      find.text(AnalyticsStrings.organizationTime('Asia/Ho_Chi_Minh')),
      findsOneWidget,
    );
    expect(find.text(AnalyticsStrings.noRatings), findsOneWidget);
    expect(find.text(AnalyticsStrings.unchanged), findsOneWidget);
    expect(_delta('Giảm 8,0%, tốt hơn kỳ trước'), findsOneWidget);
    expect(find.text(AnalyticsStrings.sentimentEmpty), findsOneWidget);
    expect(find.text(AnalyticsStrings.noBots), findsOneWidget);

    repo.onOverview = (_) async =>
        testOverview(timezone: 'UTC', aiRating: const RatingMetric(count: 7));
    await pump(tester);
    final here = FakeClock().now().toLocal().timeZoneOffset;
    expect(
      find.text(
        here == Duration.zero
            ? AnalyticsStrings.organizationTime('UTC')
            : AnalyticsStrings.timezoneUnset,
      ),
      findsOneWidget,
    );
    expect(find.text(AnalyticsStrings.notRatedInRange), findsNWidgets(2));
    expect(find.text('Từ trước tới nay: 7 lượt'), findsOneWidget);
    expect(find.text(AnalyticsStrings.chartEmpty), findsOneWidget);
    await tap(tester, find.text('24 giờ'));
    expect(find.text(AnalyticsStrings.deviceTime), findsOneWidget);
  });

  testWidgets('bảng dài: mười dòng đầu rồi xem tất cả', (tester) async {
    repo.onTeam = (_) async => TeamPerformance(
      staff: [
        for (var n = 1; n <= 12; n++)
          AgentPerformance(id: '$n', name: 'Người $n.', total: 2, closed: 1),
      ],
    );
    await pump(tester);
    expect(find.text('Người 10.'), findsOneWidget);
    expect(find.text('Người 11.'), findsNothing);
    await tap(tester, find.text('Xem tất cả (12)'));
    expect(find.text('Người 12.'), findsOneWidget);
  });

  testWidgets('màn rộng: không quá 720', (tester) async {
    screen(tester, const Size(1200, 800));
    fill();
    await pump(tester);
    expect(tester.getSize(find.byType(RefreshIndicator)).width, 720);
  });

  for (final brightness in Brightness.values) {
    testWidgets(
      'chữ 200% ${brightness.name}: không tràn, đủ nhãn, đủ vùng chạm',
      (tester) async {
        final semantics = tester.ensureSemantics();
        tester.platformDispatcher
          ..textScaleFactorTestValue = 2
          ..platformBrightnessTestValue = brightness;
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        fill();
        // Màn thật rồi màn đủ cao: nút bị mép khung cuộn cắt không tính là nhỏ.
        for (final size in const [Size(320, 568), Size(320, 9000)]) {
          screen(tester, size);
          await pump(tester);
          expect(tester.takeException(), isNull);
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(textContrastGuideline));
        }
        expect(find.text('Nhân viên Bình').hitTestable(), findsOneWidget);
        semantics.dispose();
      },
    );
  }
}
