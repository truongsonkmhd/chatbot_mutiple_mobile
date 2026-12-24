import 'package:flutter/material.dart';

import '../../app/strings.dart';
import '../../app/theme.dart';
import '../../models/conversation.dart';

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
    final nameStyle = theme.textTheme.titleMedium;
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
    final channel = AppStrings.channelLabel(c.channel);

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
                _Avatar(name: name, seed: c.sessionId, channel: c.channel),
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
                            color: muted,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      Wrap(
                        spacing: AppSpacing.xs,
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
        ? Material(color: AppColors.of(context).aiBubble, child: tile)
        : tile;
  }

  List<_Chip> _chips(BuildContext context) {
    final colors = AppColors.of(context);
    final c = conversation;
    return [
      _statusChip(colors),
      if (c.sentimentLabel == 'negative')
        const _Chip(
          AppStrings.chipNegative,
          icon: Icons.sentiment_dissatisfied_outlined,
        ),
      if (c.snoozedUntil case final until? when until.isAfter(now))
        _Chip(AppStrings.chipSnoozed(until, now)),
      if (c.importedAt != null) const _Chip(AppStrings.chipImported),
    ];
  }

  _Chip _statusChip(AppColors colors) {
    final c = conversation;
    switch (c.handlerFor(myUserId, now)) {
      case ConversationHandler.closed:
        return const _Chip(AppStrings.chipClosed);
      case ConversationHandler.me:
        return _Chip(AppStrings.you, dot: colors.coral);
      case ConversationHandler.colleague:
        final name = c.userName?.trim() ?? '';
        return _Chip(
          name.isEmpty ? AppStrings.chipSomeoneElse : name,
          dot: colors.coral,
        );
      case ConversationHandler.aiPaused:
        return const _Chip(AppStrings.chipPaused);
      case ConversationHandler.waiting:
        final since = c.handedOverAt ?? c.updatedAt;
        final late =
            AppStrings.minutesSince(since, now) >=
            AppStrings.waitingLateMinutes;
        return _Chip(
          AppStrings.chipWaiting(since, now),
          background: late
              ? colors.waitingLateBackground
              : colors.waitingBackground,
          border: colors.waitingBorder,
        );
      case ConversationHandler.ai:
        final agent = c.agent.label.trim();
        return _Chip(
          AppStrings.chipAi(agent.isEmpty ? AppStrings.aiAgent : agent),
          background: colors.aiBubble,
          border: colors.aiBubbleBorder,
        );
      case ConversationHandler.unknown:
        return const _Chip(AppStrings.chipUnknown);
    }
  }
}

class _Chip extends StatelessWidget {
  const _Chip(this.label, {this.icon, this.dot, this.background, this.border});

  final String label;
  final IconData? icon;
  final Color? dot;
  final Color? background;
  final Color? border;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background ?? AppColors.of(context).customerBubble,
        border: Border.all(color: border ?? theme.colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(AppSpacing.sm),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: 2,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: AppSpacing.xs,
          children: [
            if (dot case final dot?)
              DecoratedBox(
                decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
                child: const SizedBox.square(dimension: 6),
              ),
            if (icon case final icon?) Icon(icon, size: 14),
            Flexible(child: Text(label, style: theme.textTheme.labelMedium)),
          ],
        ),
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({
    required this.name,
    required this.seed,
    required this.channel,
  });

  final String name;
  final String seed;
  final String channel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: 44,
      height: 44,
      child: Stack(
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: AppColors.of(context).avatarFor(seed),
            foregroundColor: theme.colorScheme.onSurface,
            child: Text(
              name.characters.first.toUpperCase(),
              style: theme.textTheme.titleMedium,
              // Chỉ để trang trí; tên đầy đủ nằm bên cạnh và phóng to được.
              textScaler: TextScaler.noScaling,
            ),
          ),
          Positioned(
            right: 0,
            bottom: 0,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.channel(channel),
                shape: BoxShape.circle,
              ),
              child: SizedBox.square(
                dimension: 18,
                child: Icon(_channelIcon, size: 11, color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }

  IconData get _channelIcon => switch (channel) {
    'whatsapp' => Icons.chat,
    'messenger' => Icons.messenger,
    'instagram' => Icons.camera_alt,
    'telegram' => Icons.telegram,
    'slack' => Icons.tag,
    'email' => Icons.email,
    'sms' => Icons.sms,
    'line' => Icons.chat_bubble,
    'shopify' => Icons.shopify,
    'api' => Icons.api,
    'zalo_personal' => Icons.forum,
    _ => Icons.language,
  };
}
