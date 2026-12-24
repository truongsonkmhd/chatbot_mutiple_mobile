import 'package:flutter/material.dart';

import '../../app/strings.dart';
import '../../app/theme.dart';
import '../../models/conversation.dart';
import '../../models/user.dart';
import 'conversation_view_model.dart';

/// Ai đang giữ hội thoại, kèm nút chính. Nút phụ nằm trong menu của AppBar.
class ConversationBanner extends StatelessWidget {
  const ConversationBanner({
    super.key,
    required this.conversation,
    required this.user,
    required this.actions,
    required this.running,
    required this.now,
    required this.onAction,
    this.channelNote,
  });

  final Conversation conversation;
  final AppUser user;
  final ConversationActions actions;
  final ThreadAction? running;
  final DateTime now;
  final ValueChanged<ThreadAction> onAction;

  /// Lời nhắc riêng của kênh.
  final String? channelNote;

  /// Có nút "Trả lại cho AI" ngay trên banner; còn lại nằm trong menu.
  static bool showsRelease(ConversationHandler handler) =>
      handler == ConversationHandler.me ||
      handler == ConversationHandler.aiPaused;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = AppColors.of(context);
    final handler = conversation.handlerFor(user.id, now);
    final waiting = handler == ConversationHandler.waiting;
    final (title, detail) = _texts(handler);
    final buttons = [
      if (actions.takeOver)
        _button(ThreadAction.takeOver, AppStrings.takeOver, primary: true),
      if (actions.release && showsRelease(handler))
        _button(ThreadAction.release, AppStrings.release),
      if (actions.reopen)
        _button(ThreadAction.reopen, AppStrings.reopen, primary: true),
    ];
    final largeText = MediaQuery.textScalerOf(context).scale(10) >= 13;

    final inline = !largeText && buttons.length == 1;

    final status = Semantics(
      container: true,
      liveRegion: true,
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: title,
              style: waiting
                  ? const TextStyle(fontWeight: FontWeight.w600)
                  : null,
            ),
            if (detail != null) TextSpan(text: ' $detail'),
            if (_limit case final limit?) TextSpan(text: '\n$limit'),
          ],
        ),
        style: theme.textTheme.bodyMedium,
      ),
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: waiting ? colors.waitingBackground : theme.colorScheme.surface,
        border: Border(
          top: BorderSide(
            color: waiting
                ? colors.waitingBorder
                : theme.colorScheme.outlineVariant,
          ),
        ),
      ),
      // Một nút thì nằm cùng hàng, để dành chỗ cho tin nhắn.
      child: Flex(
        direction: inline ? Axis.horizontal : Axis.vertical,
        crossAxisAlignment: inline
            ? CrossAxisAlignment.center
            : CrossAxisAlignment.stretch,
        spacing: inline ? AppSpacing.md : AppSpacing.sm,
        children: [
          if (inline) Expanded(child: status) else status,
          if (inline)
            buttons.single
          else if (buttons.isNotEmpty)
            largeText
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: AppSpacing.sm,
                    children: buttons,
                  )
                : Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: buttons,
                  ),
        ],
      ),
    );
  }

  /// Lời nhắc của kênh, hoặc vì sao ở đây chỉ xem được.
  String? get _limit {
    if (channelNote case final note?) return note;
    if (!user.canManageChats) return AppStrings.bannerViewOnly;
    return null;
  }

  (String, String?) _texts(ConversationHandler handler) {
    final c = conversation;
    final agent = c.agentLabel;
    return switch (handler) {
      ConversationHandler.closed => (AppStrings.bannerClosed, null),
      ConversationHandler.me => (
        c.aiAvailable
            ? AppStrings.bannerPausedWhileYou(agent)
            : AppStrings.bannerYou,
        null,
      ),
      ConversationHandler.colleague => (
        AppStrings.bannerColleague(switch (c.userName?.trim()) {
          null || '' => AppStrings.chipSomeoneElse,
          final name => name,
        }),
        null,
      ),
      ConversationHandler.aiPaused => (
        AppStrings.bannerTeamAnswering(c.channel),
        c.aiPauseHasNoEnd
            ? AppStrings.bannerPausedNoEnd(agent)
            : AppStrings.bannerPausedUntil(agent, c.aiPausedUntil ?? now, now),
      ),
      ConversationHandler.waiting => (
        AppStrings.bannerWaiting(
          c.customerLabel,
          c.handedOverAt ?? c.updatedAt,
          now,
        ),
        c.aiAvailable
            ? AppStrings.bannerHandedOver(agent)
            : AppStrings.bannerNobody,
      ),
      ConversationHandler.ai => (AppStrings.bannerAi(agent), null),
      ConversationHandler.unknown => (AppStrings.chipUnknown, null),
    };
  }

  Widget _button(ThreadAction action, String label, {bool primary = false}) {
    final onPressed = running == null ? () => onAction(action) : null;
    final child = ActionLabel(label, busy: running == action);
    return primary
        ? FilledButton(onPressed: onPressed, child: child)
        : OutlinedButton(onPressed: onPressed, child: child);
  }
}

/// Chữ trên nút, thêm vòng quay khi chính nút đó đang chạy.
class ActionLabel extends StatelessWidget {
  const ActionLabel(this.label, {super.key, required this.busy});

  final String label;
  final bool busy;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    mainAxisAlignment: MainAxisAlignment.center,
    spacing: AppSpacing.sm,
    children: [
      if (busy)
        const SizedBox.square(
          dimension: 16,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      Flexible(child: Text(label, textAlign: TextAlign.center)),
    ],
  );
}
