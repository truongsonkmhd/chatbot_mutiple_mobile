import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/analytics_strings.dart';
import '../../app/theme.dart';
import '../../models/analytics.dart';

/// Khung của một biểu đồ hay một bảng.
class ReportCard extends StatelessWidget {
  const ReportCard({super.key, this.title, required this.child});

  final String? title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          if (title case final title?)
            Semantics(
              header: true,
              child: Text(
                title,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          child,
        ],
      ),
    ),
  );
}

/// Chiều nào là tốt cho một con số.
enum MetricPolarity { higherIsBetter, lowerIsBetter }

class MetricTile extends StatelessWidget {
  const MetricTile({
    super.key,
    required this.title,
    required this.value,
    this.hint,
    this.delta,
  });

  final String title;
  final String value;
  final String? hint;
  final Widget? delta;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: MergeSemantics(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpacing.xs,
            children: [
              Text(
                title,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              Text(value, style: theme.textTheme.headlineSmall),
              ?delta,
              if (hint case final hint?)
                Text(
                  hint,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// So với kỳ trước: mũi tên, chữ tăng giảm và chữ tốt kém; màu chỉ nói thêm.
class MetricDelta extends StatelessWidget {
  const MetricDelta(
    this.change, {
    super.key,
    this.polarity = MetricPolarity.higherIsBetter,
  });

  /// null khi kỳ trước không có gì để so.
  final double? change;
  final MetricPolarity polarity;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final change = this.change;
    // Làm tròn trước, để không có "Tăng 0,0%".
    final rounded = change == null ? null : (change * 10).round() / 10;
    if (rounded == null || rounded == 0) {
      return Text(
        rounded == null
            ? AnalyticsStrings.noPrevious
            : AnalyticsStrings.unchanged,
        style: style?.copyWith(color: muted),
      );
    }
    final rising = rounded > 0;
    final better = rising == (polarity == MetricPolarity.higherIsBetter);
    final colors = AppColors.of(context);
    final color = better ? colors.positive : colors.coral;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpacing.xs,
      children: [
        Icon(
          rising ? Icons.arrow_upward : Icons.arrow_downward,
          size: MediaQuery.textScalerOf(context).scale(14),
          color: color,
        ),
        Expanded(
          child: Text(
            AnalyticsStrings.changedShort(rounded, better: better),
            semanticsLabel: AnalyticsStrings.changed(rounded, better: better),
            style: style?.copyWith(color: color, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}

/// Xếp ô thành cột đều nhau; chữ lớn hay màn hẹp thì ít cột hơn. Số ô
/// không chia hết thì hàng đầu ít ô và ô rộng hơn, để không hụt chỗ ở cuối.
class TileGrid extends StatelessWidget {
  const TileGrid({
    super.key,
    required this.minWidth,
    required this.maxColumns,
    required this.children,
  });

  /// Ở cỡ chữ thường.
  final double minWidth;
  final int maxColumns;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      const gap = AppSpacing.sm;
      final needed = MediaQuery.textScalerOf(context).scale(minWidth) + gap;
      final columns = math.max(
        1,
        math.min(maxColumns, (constraints.maxWidth + gap) ~/ needed),
      );
      final extra = children.length % columns;
      final rows = [
        if (extra > 0) children.sublist(0, extra),
        for (var i = extra; i < children.length; i += columns)
          children.sublist(i, i + columns),
      ];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: gap,
        children: [
          for (final row in rows)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: gap,
                children: [for (final child in row) Expanded(child: child)],
              ),
            ),
        ],
      );
    },
  );
}

/// Bảng hiệu suất; dài thì chỉ hiện những dòng đầu.
class AgentTable extends StatefulWidget {
  const AgentTable({
    super.key,
    required this.title,
    required this.agents,
    required this.empty,
  });

  static const firstRows = 10;

  final String title;
  final List<AgentPerformance> agents;
  final String empty;

  @override
  State<AgentTable> createState() => _AgentTableState();
}

class _AgentTableState extends State<AgentTable> {
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final agents = widget.agents;
    final cut = !_all && agents.length > AgentTable.firstRows;
    return ReportCard(
      title: widget.title,
      child: agents.isEmpty
          ? Text(widget.empty)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.md,
              children: [
                for (final (i, agent)
                    in agents
                        .take(cut ? AgentTable.firstRows : agents.length)
                        .indexed) ...[
                  if (i > 0) const Divider(),
                  _AgentRow(agent),
                ],
                if (cut)
                  TextButton(
                    onPressed: () => setState(() => _all = true),
                    child: Text(AnalyticsStrings.showAll(agents.length)),
                  ),
              ],
            ),
    );
  }
}

class _AgentRow extends StatelessWidget {
  const _AgentRow(this.agent);

  final AgentPerformance agent;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: AnalyticsStrings.agentLabel(agent),
    excludeSemantics: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.xs,
      children: [
        Text(
          agent.name ?? AnalyticsStrings.unnamed,
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(fontWeight: FontWeight.w600),
        ),
        // Bốn ô cùng bề rộng ở mọi dòng nên số thẳng cột như trong bảng.
        TileGrid(
          minWidth: 60,
          maxColumns: 4,
          children: [
            _cell(
              context,
              AnalyticsStrings.chats,
              AnalyticsStrings.count(agent.total),
            ),
            _cell(
              context,
              AnalyticsStrings.closed,
              AnalyticsStrings.count(agent.closed),
            ),
            _cell(
              context,
              AnalyticsStrings.closureRate,
              AnalyticsStrings.percent(agent.closureRate),
            ),
            _cell(context, AnalyticsStrings.rating, switch (agent.rating) {
              null => AnalyticsStrings.none,
              final rating => AnalyticsStrings.rated(rating, agent.ratingCount),
            }),
          ],
        ),
      ],
    ),
  );

  Widget _cell(BuildContext context, String label, String value) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(value, style: theme.textTheme.bodyMedium),
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

/// Một phần trong tổng: chữ, số và thanh dài theo tỷ lệ.
class ShareBar extends StatelessWidget {
  const ShareBar({
    super.key,
    required this.label,
    required this.part,
    required this.total,
    required this.color,
  });

  final String label;
  final int part;
  final int total;
  final Color color;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.xs,
      children: [
        Text('$label: ${AnalyticsStrings.share(part, total)}'),
        SizedBox(
          height: 8,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.outlineVariant,
              borderRadius: BorderRadius.circular(4),
            ),
            child: FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: total == 0 ? 0 : part / total,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}
