import 'package:flutter/material.dart';

import '../../app/strings.dart';
import '../../app/theme.dart';
import '../../app/ticket_strings.dart';
import '../../models/ticket.dart';
import 'tickets_view_model.dart';

/// Câu báo khi không xem được phần phiếu.
String ticketProblemText(TicketProblem problem, String other) =>
    switch (problem) {
      TicketProblem.offline => AppStrings.errorNetwork,
      TicketProblem.notInPlan => TicketStrings.notInPlan,
      TicketProblem.denied => TicketStrings.denied,
      TicketProblem.other => other,
    };

IconData ticketStatusIcon(TicketStatus status) => switch (status) {
  TicketStatus.open => Icons.radio_button_unchecked,
  TicketStatus.triaging ||
  TicketStatus.investigating => Icons.auto_awesome_outlined,
  TicketStatus.awaitingApproval => Icons.rule,
  TicketStatus.inProgress => Icons.timelapse,
  TicketStatus.pendingConfirmation => Icons.hourglass_bottom,
  TicketStatus.resolved => Icons.check_circle_outline,
  TicketStatus.closed => Icons.lock_outline,
  TicketStatus.reopened => Icons.replay,
  TicketStatus.unknown => Icons.help_outline,
};

IconData ticketPriorityIcon(TicketPriority priority) => switch (priority) {
  TicketPriority.urgent => Icons.priority_high,
  TicketPriority.high => Icons.arrow_upward,
  TicketPriority.medium => Icons.drag_handle,
  TicketPriority.low => Icons.arrow_downward,
  TicketPriority.unknown => Icons.help_outline,
};

/// Trạng thái và mức ưu tiên: luôn có biểu tượng và chữ đi cùng màu.
class TicketBadges extends StatelessWidget {
  const TicketBadges(this.ticket, {super.key});

  final TicketSummary ticket;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Wrap(
      spacing: AppSpacing.md,
      runSpacing: AppSpacing.xs,
      children: [
        _Badge(
          icon: ticketStatusIcon(ticket.status),
          color: switch (ticket.status) {
            TicketStatus.awaitingApproval => colors.warn,
            TicketStatus.reopened => colors.coral,
            TicketStatus.closed ||
            TicketStatus.unknown => scheme.onSurfaceVariant,
            final status when status.settled => colors.positive,
            _ => colors.teal,
          },
          text: TicketStrings.statusLabel(ticket.status),
        ),
        _Badge(
          icon: ticketPriorityIcon(ticket.priority),
          color: switch (ticket.priority) {
            TicketPriority.urgent => scheme.error,
            TicketPriority.high => colors.coral,
            _ => scheme.onSurfaceVariant,
          },
          text: TicketStrings.priorityFact(ticket.priority),
        ),
      ],
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.icon, required this.color, required this.text});

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: AppSpacing.xs,
    children: [
      Icon(icon, size: 16, color: color),
      Flexible(
        child: Text(text, style: Theme.of(context).textTheme.bodyMedium),
      ),
    ],
  );
}

/// Bảng chọn một mục; null khi đóng mà không chọn.
Future<T?> showChoiceSheet<T extends Object>(
  BuildContext context, {
  required String title,
  required List<({T value, String label, IconData icon})> choices,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (context) => SafeArea(
    top: false,
    child: ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
          child: Semantics(
            header: true,
            child: Text(title, style: Theme.of(context).textTheme.titleMedium),
          ),
        ),
        for (final (:value, :label, :icon) in choices)
          ListTile(
            leading: Icon(icon),
            title: Text(label),
            onTap: () {
              // Chạm nhanh hai lần không được đóng luôn màn bên dưới.
              if (ModalRoute.of(context)?.isCurrent ?? false) {
                Navigator.of(context).pop(value);
              }
            },
          ),
      ],
    ),
  ),
);

/// true khi người dùng đồng ý.
Future<bool> confirmTicket(
  BuildContext context, {
  required String title,
  required String body,
  required String confirm,
  String cancel = AppStrings.cancel,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(confirm),
          ),
        ],
      ),
    ) ??
    false;

/// Hỏi trước khi bỏ chữ chưa gửi.
Future<bool> confirmDiscard(BuildContext context) => confirmTicket(
  context,
  title: TicketStrings.discardTitle,
  body: TicketStrings.discardBody,
  confirm: TicketStrings.discard,
  cancel: TicketStrings.keepEditing,
);
