import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../app/ticket_strings.dart';
import '../../models/ticket.dart';
import 'ticket_widgets.dart';

/// Một dòng trong danh sách phiếu.
class TicketTile extends StatelessWidget {
  const TicketTile({
    super.key,
    required this.ticket,
    required this.now,
    required this.onTap,
  });

  final TicketSummary ticket;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = ticket;
    final muted = theme.colorScheme.onSurfaceVariant;
    final facts = [
      t.assigneeName ??
          (t.assigneeId == null
              ? TicketStrings.unassigned
              : TicketStrings.assignee),
      if (t.dueAt case final at?) TicketStrings.due(at, now),
      ?TicketStrings.aiLabel(t.aiState),
    ];
    final updated = switch (t.updatedAt) {
      null => null,
      final at => TicketStrings.updated(at, now),
    };
    return Semantics(
      button: true,
      label: TicketStrings.rowLabel([
        t.title,
        t.code,
        TicketStrings.statusLabel(t.status),
        TicketStrings.priorityFact(t.priority),
        ...facts,
        ?updated,
      ]),
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.md,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.xs,
            children: [
              Text(
                [t.code, ?updated].join(' · '),
                style: theme.textTheme.bodySmall?.copyWith(color: muted),
              ),
              Text(
                t.title,
                style: theme.textTheme.titleMedium,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              TicketBadges(t),
              Text(
                facts.join(' · '),
                style: theme.textTheme.bodySmall?.copyWith(color: muted),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
