import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/analytics_strings.dart';
import '../../app/theme.dart';
import '../../models/analytics.dart';

/// Hai đường phân biệt bằng cả nét và hình chấm, không chỉ bằng màu.
enum ChartStroke { solid, dashed }

final class ChartSeries {
  const ChartSeries({
    required this.name,
    required this.color,
    required this.points,
    this.stroke = ChartStroke.solid,
  });

  final String name;
  final Color color;
  final List<SeriesPoint> points;
  final ChartStroke stroke;
}

/// Trục đứng: các vạch cách đều từ [min] đến [max].
@immutable
final class ChartScale {
  const ChartScale(this.min, this.max, this.step);

  /// Đếm từ 0, vạch là số nguyên tròn.
  factory ChartScale.counts(Iterable<double> values) {
    final top = values.fold(0.0, math.max);
    if (top == 0) return const ChartScale(0, 1, 1);
    final rough = top / 4;
    final unit = math.pow(10, (math.log(rough) / math.ln10).floor());
    final step = math.max(
      1.0,
      [1, 2, 5, 10].firstWhere((n) => n * unit >= rough) * unit.toDouble(),
    );
    return ChartScale(0, (top / step).ceil() * step, step);
  }

  static const rating = ChartScale(0, 5, 1);
  static const sentiment = ChartScale(-1, 1, .5);

  final double min;
  final double max;
  final double step;

  List<double> get ticks => [
    for (var i = 0; i <= ((max - min) / step).round(); i++) min + i * step,
  ];

  double fraction(double value) =>
      ((value - min) / (max - min)).clamp(0, 1).toDouble();

  @override
  bool operator ==(Object other) =>
      other is ChartScale &&
      other.min == min &&
      other.max == max &&
      other.step == step;

  @override
  int get hashCode => Object.hash(min, max, step);
}

/// Biểu đồ đường. Chạm, kéo ngang hoặc bấm hai nút mũi tên để xem từng mốc.
class LineChart extends StatefulWidget {
  const LineChart({
    super.key,
    required this.title,
    required this.range,
    required this.series,
    required this.scale,
    required this.format,
    this.axis = const [],
  });

  final String title;
  final AnalyticsRange range;
  final List<ChartSeries> series;
  final ChartScale scale;
  final String Function(double value) format;

  /// Các mốc phải có mặt trên trục dù không đường nào có giá trị.
  final List<SeriesPoint> axis;

  @override
  State<LineChart> createState() => _LineChartState();
}

class _LineChartState extends State<LineChart> {
  late List<DateTime> _moments = _readMoments();

  /// null là mốc cuối có giá trị.
  DateTime? _picked;

  List<DateTime> _readMoments() => {
    for (final point in widget.axis) point.at,
    for (final series in widget.series)
      for (final point in series.points) point.at,
  }.toList()..sort();

  @override
  void didUpdateWidget(LineChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    _moments = _readMoments();
    if (!_moments.contains(_picked)) _picked = null;
  }

  int get _index {
    if (_picked case final picked?) return _moments.indexOf(picked);
    final last = [
      for (final series in widget.series)
        if (series.points.isNotEmpty) _moments.indexOf(series.points.last.at),
    ];
    return last.isEmpty ? _moments.length - 1 : last.reduce(math.max);
  }

  void _pick(int index) => setState(() => _picked = _moments[index]);

  @override
  Widget build(BuildContext context) {
    if (_moments.isEmpty) return const Text(AnalyticsStrings.chartEmpty);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [_readout(context), _plot(context)],
    );
  }

  /// Giá trị ở mốc đang chọn, kiêm chú giải.
  Widget _readout(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final index = _index;
    final at = _moments[index];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            IconButton(
              tooltip: AnalyticsStrings.previousMoment,
              onPressed: index == 0 ? null : () => _pick(index - 1),
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: Text(
                AnalyticsStrings.moment(at, widget.range),
                style: text.bodyMedium,
                textAlign: TextAlign.center,
              ),
            ),
            IconButton(
              tooltip: AnalyticsStrings.nextMoment,
              onPressed: index == _moments.length - 1
                  ? null
                  : () => _pick(index + 1),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        Semantics(
          container: true,
          liveRegion: _picked != null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final series in widget.series)
                Row(
                  spacing: AppSpacing.sm,
                  children: [
                    CustomPaint(
                      size: const Size(24, 12),
                      painter: _KeyPainter(series.color, series.stroke),
                    ),
                    Expanded(
                      child: Text('${series.name}: ${_valueAt(series, at)}'),
                    ),
                  ],
                ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
      ],
    );
  }

  String _valueAt(ChartSeries series, DateTime at) {
    for (final point in series.points) {
      if (point.at == at) return widget.format(point.value);
    }
    return AnalyticsStrings.noValue;
  }

  Widget _plot(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodySmall!.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final layout = _ChartLayout(
          width: constraints.maxWidth,
          moments: _moments,
          yLabels: [
            for (final tick in widget.scale.ticks)
              _label(context, widget.format(tick), style),
          ],
          xLabels: [
            for (final at in _moments)
              _label(
                context,
                AnalyticsStrings.axisMoment(at, widget.range),
                style,
              ),
          ],
        );
        void pickAt(Offset position) => _pick(layout.nearest(position.dx));
        return Semantics(
          container: true,
          image: true,
          label: _description(),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTapUp: (details) => pickAt(details.localPosition),
            onHorizontalDragStart: (details) => pickAt(details.localPosition),
            onHorizontalDragUpdate: (details) => pickAt(details.localPosition),
            child: CustomPaint(
              size: Size(constraints.maxWidth, layout.height),
              painter: _ChartPainter(
                layout: layout,
                series: widget.series,
                scale: widget.scale,
                selected: _index,
                grid: theme.colorScheme.outlineVariant,
                cursor: theme.colorScheme.onSurfaceVariant,
                surface: theme.colorScheme.surface,
              ),
            ),
          ),
        );
      },
    );
  }

  static TextPainter _label(
    BuildContext context,
    String text,
    TextStyle style,
  ) => TextPainter(
    text: TextSpan(
      text: text,
      style: DefaultTextStyle.of(context).style.merge(style),
    ),
    textDirection: TextDirection.ltr,
    textScaler: MediaQuery.textScalerOf(context),
  )..layout();

  String _description() => AnalyticsStrings.chartLabel(widget.title, [
    for (final series in widget.series)
      if (series.points.isNotEmpty) _describe(series),
  ]);

  String _describe(ChartSeries series) {
    final points = series.points;
    final high = points.reduce((a, b) => b.value > a.value ? b : a);
    final low = points.reduce((a, b) => b.value < a.value ? b : a);
    if (high.value == low.value) {
      return AnalyticsStrings.seriesFlat(
        series.name,
        widget.format(high.value),
      );
    }
    String when(SeriesPoint point) =>
        AnalyticsStrings.moment(point.at, widget.range);
    return AnalyticsStrings.seriesPeaks(
      name: series.name,
      high: widget.format(high.value),
      highAt: when(high),
      low: widget.format(low.value),
      lowAt: when(low),
      last: widget.format(points.last.value),
    );
  }
}

/// Vị trí mọi thứ trong khung vẽ, dùng chung cho vẽ và chạm.
final class _ChartLayout {
  _ChartLayout({
    required double width,
    required this.moments,
    required this.yLabels,
    required this.xLabels,
  }) {
    final gutter = yLabels.map((label) => label.width).reduce(math.max);
    final line = yLabels.first.height;
    final halfLine = line / 2;
    // Chữ lớn thì khung cao thêm, để nhãn trục đứng không đè nhau.
    final plotHeight = math.max(160.0, line * 1.2 * (yLabels.length - 1));
    plot = Rect.fromLTRB(
      gutter + AppSpacing.md,
      halfLine,
      math.max(gutter + AppSpacing.md + 1, width - AppSpacing.sm),
      halfLine + plotHeight,
    );
    // Chừa nửa dòng cho nhãn thấp nhất của trục đứng.
    xLabelTop = plot.bottom + halfLine + 2;
    height = xLabelTop + xLabels.first.height;
    final first = moments.first.millisecondsSinceEpoch;
    final span = moments.last.millisecondsSinceEpoch - first;
    xs = [
      for (final at in moments)
        span == 0
            ? plot.center.dx
            : plot.left +
                  plot.width * (at.millisecondsSinceEpoch - first) / span,
    ];
  }

  final List<DateTime> moments;
  final List<TextPainter> yLabels;
  final List<TextPainter> xLabels;
  late final Rect plot;
  late final double xLabelTop;
  late final double height;
  late final List<double> xs;

  int nearest(double x) {
    var best = 0;
    for (var i = 1; i < xs.length; i++) {
      if ((xs[i] - x).abs() < (xs[best] - x).abs()) best = i;
    }
    return best;
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter({
    required this.layout,
    required this.series,
    required this.scale,
    required this.selected,
    required this.grid,
    required this.cursor,
    required this.surface,
  });

  final _ChartLayout layout;
  final List<ChartSeries> series;
  final ChartScale scale;
  final int selected;
  final Color grid;
  final Color cursor;
  final Color surface;

  /// Dày hơn mức này thì chỉ vẽ đường, không vẽ chấm.
  static const _minMarkerGap = 12;

  @override
  void paint(Canvas canvas, Size size) {
    final plot = layout.plot;
    final line = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (final (i, tick) in scale.ticks.indexed) {
      final y = _y(tick);
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), line);
      final label = layout.yLabels[i];
      label.paint(
        canvas,
        Offset(plot.left - AppSpacing.sm - label.width, y - label.height / 2),
      );
    }
    _paintMoments(canvas, size);

    final x = layout.xs[selected];
    canvas.drawLine(
      Offset(x, plot.top),
      Offset(x, plot.bottom),
      Paint()
        ..color = cursor
        ..strokeWidth = 1,
    );
    for (final item in series) {
      _paintSeries(canvas, item);
    }
  }

  double _y(double value) =>
      layout.plot.bottom - layout.plot.height * scale.fraction(value);

  /// Bỏ bớt nhãn để không đè lên nhau.
  void _paintMoments(Canvas canvas, Size size) {
    var free = double.negativeInfinity;
    for (final (i, label) in layout.xLabels.indexed) {
      final left = math.max(
        0.0,
        math.min(layout.xs[i] - label.width / 2, size.width - label.width),
      );
      if (left < free) continue;
      label.paint(canvas, Offset(left, layout.xLabelTop));
      free = left + label.width + AppSpacing.sm;
    }
  }

  void _paintSeries(Canvas canvas, ChartSeries item) {
    if (item.points.isEmpty) return;
    final at = {for (final (i, moment) in layout.moments.indexed) moment: i};
    final spots = [
      for (final point in item.points)
        (index: at[point.at]!, y: _y(point.value)),
    ];
    final path = Path()..moveTo(layout.xs[spots.first.index], spots.first.y);
    for (final spot in spots.skip(1)) {
      path.lineTo(layout.xs[spot.index], spot.y);
    }
    canvas.drawPath(
      item.stroke == ChartStroke.dashed ? _dashed(path) : path,
      Paint()
        ..color = item.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round,
    );
    final showAll = layout.plot.width / spots.length >= _minMarkerGap;
    for (final spot in spots) {
      final picked = spot.index == selected;
      if (!showAll && !picked) continue;
      final center = Offset(layout.xs[spot.index], spot.y);
      _marker(canvas, center, item.stroke, picked ? 7 : 5, surface);
      _marker(canvas, center, item.stroke, picked ? 5 : 3, item.color);
    }
  }

  static Path _dashed(Path source) {
    final result = Path();
    for (final metric in source.computeMetrics()) {
      for (var at = 0.0; at < metric.length; at += 10) {
        result.addPath(metric.extractPath(at, at + 6), Offset.zero);
      }
    }
    return result;
  }

  static void _marker(
    Canvas canvas,
    Offset center,
    ChartStroke stroke,
    double radius,
    Color color,
  ) {
    final paint = Paint()..color = color;
    if (stroke == ChartStroke.solid) {
      canvas.drawCircle(center, radius, paint);
    } else {
      canvas.drawRect(Rect.fromCircle(center: center, radius: radius), paint);
    }
  }

  @override
  bool shouldRepaint(_ChartPainter oldDelegate) => true;
}

/// Mẫu nét của một đường trong chú giải.
class _KeyPainter extends CustomPainter {
  const _KeyPainter(this.color, this.stroke);

  final Color color;
  final ChartStroke stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, size.height / 2)
      ..lineTo(size.width, size.height / 2);
    canvas.drawPath(
      stroke == ChartStroke.dashed ? _ChartPainter._dashed(path) : path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    _ChartPainter._marker(canvas, size.center(Offset.zero), stroke, 4, color);
  }

  @override
  bool shouldRepaint(_KeyPainter oldDelegate) =>
      color != oldDelegate.color || stroke != oldDelegate.stroke;
}
