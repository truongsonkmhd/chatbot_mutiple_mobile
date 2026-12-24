import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/analytics_strings.dart';
import '../../app/strings.dart';
import '../../app/theme.dart';
import '../../core/clock.dart';
import '../../core/failure.dart';
import '../../models/analytics.dart';
import '../../repositories/analytics_repository.dart';
import '../common/section_views.dart';
import 'analytics_view_model.dart';
import 'line_chart.dart';
import 'report_cards.dart';

class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({
    super.key,
    required this.analytics,
    required this.clock,
  });

  final AnalyticsRepository analytics;
  final Clock clock;

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  late final _viewModel = AnalyticsViewModel(
    analytics: widget.analytics,
    clock: widget.clock,
  );

  @override
  void initState() {
    super.initState();
    unawaited(_viewModel.load());
  }

  @override
  void dispose() {
    _viewModel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text(AnalyticsStrings.title)),
    body: SafeArea(
      child: ContentWidth(
        child: ListenableBuilder(
          listenable: _viewModel,
          builder: (context, _) => _viewModel.denied
              ? MessageView(
                  AnalyticsStrings.denied,
                  action: AppStrings.retry,
                  onAction: _viewModel.reload,
                )
              : Column(
                  children: [
                    _ranges(),
                    const Divider(),
                    Expanded(child: _report()),
                  ],
                ),
        ),
      ),
    ),
  );

  Widget _ranges() => Semantics(
    container: true,
    explicitChildNodes: true,
    label: AnalyticsStrings.rangeLabel,
    child: SizedBox(
      width: double.infinity,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.sm,
        ),
        child: Row(
          spacing: AppSpacing.sm,
          children: [
            for (final range in AnalyticsRange.values)
              ChoiceChip(
                label: Text(AnalyticsStrings.range(range)),
                selected: range == _viewModel.range,
                onSelected: (_) => _viewModel.selectRange(range),
              ),
          ],
        ),
      ),
    ),
  );

  Widget _report() => RefreshIndicator(
    onRefresh: _viewModel.load,
    child: SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionHeading(AnalyticsStrings.overview),
          _block(
            _viewModel.overview,
            loading: AnalyticsStrings.overviewLoading,
            failed: AnalyticsStrings.overviewFailed,
            children: _overview,
          ),
          const SectionHeading(AnalyticsStrings.sentiment),
          _block(
            _viewModel.sentiment,
            loading: AnalyticsStrings.sentimentLoading,
            failed: AnalyticsStrings.sentimentFailed,
            children: _sentiment,
          ),
          const SectionHeading(AnalyticsStrings.performance),
          _block(
            _viewModel.team,
            loading: AnalyticsStrings.teamLoading,
            failed: AnalyticsStrings.teamFailed,
            children: _team,
          ),
        ],
      ),
    ),
  );

  Widget _block<T extends Object>(
    AnalyticsBlock<T> block, {
    required String loading,
    required String failed,
    required List<Widget> Function(T data) children,
  }) {
    final data = block.data;
    final failure = block.failure;
    final offline = failure is NetworkFailure || failure is TimeoutFailure;
    if (data == null) {
      return failure == null
          ? Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Column(
                spacing: AppSpacing.lg,
                children: [
                  const CircularProgressIndicator(),
                  Text(loading, textAlign: TextAlign.center),
                ],
              ),
            )
          : MessageBody(
              offline ? AppStrings.errorNetwork : failed,
              action: AppStrings.retry,
              onAction: () => _viewModel.retry(block),
            );
    }
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          if (failure != null)
            _Stale(
              text: offline
                  ? AppStrings.offlineSince(block.loadedAt!)
                  : AnalyticsStrings.staleSince(failed, block.loadedAt!),
              onRetry: () => _viewModel.retry(block),
            ),
          ...children(data),
        ],
      ),
    );
  }

  List<Widget> _overview(AnalyticsOverview data) {
    final range = _viewModel.range;
    final colors = AppColors.of(context);
    String count(double value) => AnalyticsStrings.count(value);
    return [
      if (_timeNote(data.timezone) case final note?) Text(note),
      TileGrid(
        minWidth: 150,
        maxColumns: 3,
        children: [
          MetricTile(
            title: AnalyticsStrings.conversations,
            value: AnalyticsStrings.count(data.conversations.total),
            delta: MetricDelta(data.conversations.change),
            hint: AnalyticsStrings.conversationsHint,
          ),
          MetricTile(
            title: AnalyticsStrings.aiClosures,
            value: AnalyticsStrings.count(data.aiClosures.total),
            delta: MetricDelta(data.aiClosures.change),
            hint: AnalyticsStrings.aiClosuresHint,
          ),
          MetricTile(
            title: AnalyticsStrings.transfers,
            value: AnalyticsStrings.count(data.transfers.total),
            delta: MetricDelta(
              data.transfers.change,
              polarity: MetricPolarity.lowerIsBetter,
            ),
            hint: AnalyticsStrings.transfersHint,
          ),
          if (data.hasRatings) ...[
            _ratingTile(AnalyticsStrings.aiRating, data.aiRating),
            _ratingTile(AnalyticsStrings.staffRating, data.staffRating),
          ],
        ],
      ),
      if (!data.hasRatings) const Text(AnalyticsStrings.noRatings),
      ReportCard(
        title: AnalyticsStrings.conversationsChart,
        child: LineChart(
          title: AnalyticsStrings.conversationsChart,
          range: range,
          format: count,
          scale: _countScale([data.conversations]),
          series: [
            ChartSeries(
              name: AnalyticsStrings.conversations,
              color: colors.accentSolid,
              points: data.conversations.points,
            ),
          ],
        ),
      ),
      ReportCard(
        title: AnalyticsStrings.handlingChart,
        child: LineChart(
          title: AnalyticsStrings.handlingChart,
          range: range,
          format: count,
          scale: _countScale([data.aiClosures, data.transfers]),
          series: [
            ChartSeries(
              name: AnalyticsStrings.aiClosures,
              color: colors.aiInk,
              points: data.aiClosures.points,
            ),
            ChartSeries(
              name: AnalyticsStrings.transfers,
              color: colors.accentSolid,
              stroke: ChartStroke.dashed,
              points: data.transfers.points,
            ),
          ],
        ),
      ),
      if (data.hasRatings) _ratingChart(data),
    ];
  }

  static ChartScale _countScale(List<CountMetric> metrics) =>
      ChartScale.counts([
        for (final metric in metrics)
          for (final point in metric.points) point.value,
      ]);

  /// null khi máy chủ không nói múi giờ.
  String? _timeNote(String? timezone) {
    if (_viewModel.range == AnalyticsRange.day) {
      return AnalyticsStrings.deviceTime;
    }
    if (timezone == null) return null;
    final here = widget.clock.now().toLocal().timeZoneOffset;
    return timezone == 'UTC' && here != Duration.zero
        ? AnalyticsStrings.timezoneUnset
        : AnalyticsStrings.organizationTime(timezone);
  }

  Widget _ratingTile(String title, RatingMetric rating) {
    final average = rating.average;
    return MetricTile(
      title: title,
      value: average == null
          ? AnalyticsStrings.none
          : AnalyticsStrings.decimal(average),
      delta: average == null
          ? Text(
              AnalyticsStrings.notRatedInRange,
              style: Theme.of(context).textTheme.bodySmall,
            )
          : MetricDelta(rating.change),
      hint: AnalyticsStrings.ratingTotal(rating.count),
    );
  }

  Widget _ratingChart(AnalyticsOverview data) {
    final colors = AppColors.of(context);
    final rated =
        data.aiRating.points.isNotEmpty || data.staffRating.points.isNotEmpty;
    return ReportCard(
      title: AnalyticsStrings.ratingChart,
      child: LineChart(
        title: AnalyticsStrings.ratingChart,
        range: _viewModel.range,
        format: AnalyticsStrings.decimal,
        scale: ChartScale.rating,
        axis: rated ? data.conversations.points : const [],
        series: [
          ChartSeries(
            name: AnalyticsStrings.bots,
            color: colors.aiInk,
            points: data.aiRating.points,
          ),
          ChartSeries(
            name: AnalyticsStrings.staff,
            color: colors.accentSolid,
            stroke: ChartStroke.dashed,
            points: data.staffRating.points,
          ),
        ],
      ),
    );
  }

  List<Widget> _sentiment(SentimentReport data) {
    if (data.total == 0) return const [Text(AnalyticsStrings.sentimentEmpty)];
    final colors = AppColors.of(context);
    String score(double value) => AnalyticsStrings.decimal(value, 2);
    return [
      TileGrid(
        minWidth: 150,
        maxColumns: 2,
        children: [
          MetricTile(
            title: AnalyticsStrings.averageSentiment,
            value: score(data.average),
            delta: MetricDelta(data.change),
            hint: AnalyticsStrings.moodHint(data.average),
          ),
          MetricTile(
            title: AnalyticsStrings.analyzed,
            value: AnalyticsStrings.count(data.total),
          ),
        ],
      ),
      ReportCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.md,
          children: [
            for (final (label, part, color) in [
              (AnalyticsStrings.positive, data.positive, colors.positive),
              (
                AnalyticsStrings.neutral,
                data.neutral,
                Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              (AnalyticsStrings.negative, data.negative, colors.coral),
            ])
              ShareBar(
                label: label,
                part: part,
                total: data.total,
                color: color,
              ),
          ],
        ),
      ),
      ReportCard(
        title: AnalyticsStrings.sentimentChart,
        child: LineChart(
          title: AnalyticsStrings.sentimentChart,
          range: _viewModel.range,
          format: score,
          scale: ChartScale.sentiment,
          series: [
            ChartSeries(
              name: AnalyticsStrings.averageSentiment,
              color: colors.accentSolid,
              points: data.points,
            ),
          ],
        ),
      ),
    ];
  }

  List<Widget> _team(TeamPerformance data) => [
    AgentTable(
      title: AnalyticsStrings.bots,
      agents: data.bots,
      empty: AnalyticsStrings.noBots,
    ),
    AgentTable(
      title: AnalyticsStrings.staff,
      agents: data.staff,
      empty: AnalyticsStrings.noStaff,
    ),
  ];
}

/// Lượt làm mới lỗi nhưng khối còn số cũ.
class _Stale extends StatelessWidget {
  const _Stale({required this.text, required this.onRetry});

  final String text;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: AppColors.of(context).waitingBackground,
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(container: true, liveRegion: true, child: Text(text)),
          TextButton(onPressed: onRetry, child: const Text(AppStrings.retry)),
        ],
      ),
    ),
  );
}
