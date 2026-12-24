import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../app/ticket_strings.dart';
import '../../models/ticket.dart';

/// Một dòng hoạt động. Ghi chú nội bộ và tin cho khách khác nhau cả ở nền,
/// biểu tượng và chữ.
class TicketActivityTile extends StatelessWidget {
  const TicketActivityTile({
    super.key,
    required this.activity,
    required this.ticket,
    required this.userId,
    required this.now,
  });

  final TicketActivity activity;
  final Ticket ticket;
  final String userId;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = AppColors.of(context);
    final a = activity;
    final reply = a.kind == TicketActivityKind.customerReplied;
    final (background, border) = a.sentToCustomer
        ? (colors.teamBubble, colors.teamBubbleBorder)
        : a.kind == TicketActivityKind.comment
        ? (colors.noteBackground, colors.noteBorder)
        : reply
        ? (colors.customerBubble, theme.colorScheme.outlineVariant)
        : (null, null);
    final text = _text;
    return MergeSemantics(
      child: Container(
        margin: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.xs,
        ),
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: background,
          border: border == null ? null : Border.all(color: border),
          borderRadius: BorderRadius.circular(AppRadius.bubble),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpacing.sm,
          children: [
            Icon(
              a.sentToCustomer
                  ? Icons.send_outlined
                  : a.kind == TicketActivityKind.comment
                  ? Icons.lock_outline
                  : reply
                  ? Icons.chat_bubble_outline
                  : Icons.circle_outlined,
              size: 18,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: AppSpacing.xs,
                children: [
                  Text(
                    TicketStrings.event(a, ticket: ticket, userId: userId),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (text != null)
                    Text(text, style: theme.textTheme.bodyLarge),
                  Text(
                    [
                      TicketStrings.actor(a, userId: userId),
                      if (a.createdAt case final at?) TicketStrings.at(at, now),
                    ].join(' · '),
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Chỉ hiện chữ do người viết; câu máy chủ tự ghi thì bỏ.
  String? get _text {
    final body = activity.body;
    if (body == null) return null;
    return switch (activity.kind) {
      TicketActivityKind.comment || TicketActivityKind.customerNotified => body,
      // Dòng đầu là lời dẫn của máy chủ.
      TicketActivityKind.customerReplied =>
        activity.actor == TicketActor.ai ? _after(body, '\n') : body,
      TicketActivityKind.ratingReceived => _after(body, ' — '),
      TicketActivityKind.reopened when activity.actor == TicketActor.user =>
        body,
      _ => null,
    };
  }

  static String? _after(String body, String mark) {
    final at = body.indexOf(mark);
    final rest = at < 0 ? '' : body.substring(at + mark.length).trim();
    return rest.isEmpty ? null : rest;
  }
}
