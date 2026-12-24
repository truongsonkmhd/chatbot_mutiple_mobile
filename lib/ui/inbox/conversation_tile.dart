import 'package:flutter/material.dart';

import '../../app/strings.dart';
import '../../app/theme.dart';
import '../../models/conversation.dart';
import '../common/status_pill.dart';
import 'channel_avatar.dart';

/// Một dòng trong hộp thư.
class ConversationTile extends StatelessWidget {
  const ConversationTile({
    super.key,
    required this.conversation,
    required this.myUserId,
    required this.now,
    required this.onTap,
    this.selected = false,
  });

  /// Mép trái của phần chữ.
  static const textInset = AppSpacing.lg + 54 + AppSpacing.md;

  final ConversationSummary conversation;
  final String myUserId;
  final DateTime now;
  final VoidCallback onTap;

  /// Đang mở ở cột bên cạnh.
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final small = theme.textTheme.bodySmall?.copyWith(color: muted);
    final largeText = MediaQuery.textScalerOf(context).scale(10) >= 13;

    final c = conversation;
    final name = AppStrings.customerName(c.customer);
    final page = c.channelPageName?.trim() ?? '';
    final time = AppStrings.elapsed(c.updatedAt, now);
    final preview = [c.title, c.lastMessage]
        .map((text) => (text ?? '').replaceAll(RegExp(r'\s+'), ' ').trim())
        .where((text) => text.isNotEmpty)
        .join(' · ');
    final chips = _chips(context);
    final waiting = c.handlerFor(myUserId, now) == ConversationHandler.waiting;
    final channel = AppStrings.channelLabel(c.channel);
    // Chỉ khách đang chờ mới đậm, như tin chưa đọc.
    final nameStyle = theme.textTheme.titleMedium?.copyWith(
      fontWeight: waiting ? FontWeight.w700 : FontWeight.w500,
    );

    final tile = Semantics(
      button: true,
      selected: selected ? true : null,
      label: AppStrings.conversationLabel(
        name: name,
        channel: page.isEmpty ? channel : '$channel, $page',
        status: chips.map((chip) => chip.label).join(', '),
        time: time,
        preview: preview,
      ),
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 76),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.md,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpacing.md,
              children: [
                ChannelAvatar(
                  name: name,
                  seed: c.sessionId,
                  channel: c.channel,
                  radius: 26,
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: AppSpacing.xs,
                    children: [
                      if (largeText) ...[
                        Text(
                          name,
                          style: nameStyle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (page.isNotEmpty)
                          Text(
                            page,
                            style: small,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        Text(time, style: small),
                      ] else
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          spacing: AppSpacing.sm,
                          children: [
                            Expanded(
                              // Một dòng chung để tên trang bị cắt trước tên.
                              child: Text.rich(
                                TextSpan(
                                  text: name,
                                  style: nameStyle,
                                  children: [
                                    if (page.isNotEmpty)
                                      TextSpan(text: '  $page', style: small),
                                  ],
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            Text(time, style: small),
                          ],
                        ),
                      if (preview.isNotEmpty)
                        Text(
                          preview,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: waiting ? null : muted,
                            fontWeight: waiting ? FontWeight.w600 : null,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.xs,
                        children: chips,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return selected
        ? Material(color: AppColors.of(context).selectedFill, child: tile)
        : tile;
  }

  List<StatusPill> _chips(BuildContext context) {
    final colors = AppColors.of(context);
    final c = conversation;
    return [
      _statusChip(colors),
      if (c.sentimentLabel == 'negative')
        const StatusPill(
          AppStrings.chipNegative,
          icon: Icons.sentiment_dissatisfied_outlined,
        ),
      if (c.snoozedUntil case final until? when until.isAfter(now))
        StatusPill(AppStrings.chipSnoozed(until, now)),
      if (c.importedAt != null) const StatusPill(AppStrings.chipImported),
    ];
  }

  StatusPill _statusChip(AppColors colors) {
    final c = conversation;
    switch (c.handlerFor(myUserId, now)) {
      case ConversationHandler.closed:
        return const StatusPill(AppStrings.chipClosed, plain: true);
      case ConversationHandler.me:
        return StatusPill(AppStrings.you, dot: colors.accentSolid, plain: true);
      case ConversationHandler.colleague:
        final name = c.userName?.trim() ?? '';
        return StatusPill(
          name.isEmpty ? AppStrings.chipSomeoneElse : name,
          dot: colors.accentSolid,
          plain: true,
        );
      case ConversationHandler.aiPaused:
        return const StatusPill(AppStrings.chipPaused, plain: true);
      case ConversationHandler.waiting:
        final since = c.handedOverAt ?? c.updatedAt;
        final late =
            AppStrings.minutesSince(since, now) >=
            AppStrings.waitingLateMinutes;
        return StatusPill(
          AppStrings.chipWaiting(since, now),
          background: late
              ? colors.waitingLateBackground
              : colors.waitingBackground,
          color: colors.warn,
          icon: Icons.schedule,
        );
      case ConversationHandler.ai:
        final agent = c.agent.label.trim();
        return StatusPill(
          AppStrings.chipAi(agent.isEmpty ? AppStrings.aiAgent : agent),
          icon: Icons.auto_awesome,
          color: colors.aiInk,
          plain: true,
        );
      case ConversationHandler.unknown:
        return const StatusPill(AppStrings.chipUnknown, plain: true);
    }
  }
}
