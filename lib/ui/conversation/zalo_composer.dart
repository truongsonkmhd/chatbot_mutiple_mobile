import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/strings.dart';
import '../../app/theme.dart';

/// Ô soạn Zalo cá nhân: chỉ chữ. Khi khoá vẫn gõ được, chỉ không gửi được.
class ZaloComposer extends StatelessWidget {
  const ZaloComposer({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.enabled,
    required this.lockReason,
    required this.maxHeight,
    required this.onSend,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool enabled;

  /// Khác null thì không gửi được, và đây là lý do.
  final String? lockReason;
  final double maxHeight;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = AppColors.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final smallLine = scaler.scale(12) * 1.5;
    final line = scaler.scale(16) * 1.45;
    return ValueListenableBuilder(
      valueListenable: controller,
      builder: (context, value, _) {
        final length = value.text.trim().runes.length;
        final tooLong = length > AppStrings.messageMaxLength;
        final canSend = enabled && lockReason == null && length > 0 && !tooLong;
        final showCounter = length >= AppStrings.messageCounterFrom;
        // Lề quanh ô, lề trong ô, rồi tới dòng đếm và lý do khoá.
        var room =
            maxHeight - 42 - (showCounter ? smallLine + AppSpacing.xs : 0);
        if (lockReason != null) room -= smallLine * 2 + AppSpacing.xs;
        final lines = (room / line).floor().clamp(
          1,
          scaler.scale(10) >= 13 ? 3 : 5,
        );
        void submit() {
          if (canSend) onSend();
        }

        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              spacing: AppSpacing.xs,
              children: [
                if (lockReason case final reason?)
                  Flexible(
                    child: SingleChildScrollView(
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          reason,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.warn,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  spacing: AppSpacing.sm,
                  children: [
                    Expanded(
                      child: CallbackShortcuts(
                        bindings: {
                          for (final key in [
                            LogicalKeyboardKey.enter,
                            LogicalKeyboardKey.numpadEnter,
                          ]) ...{
                            SingleActivator(key, control: true): submit,
                            SingleActivator(key, meta: true): submit,
                          },
                        },
                        child: Semantics(
                          label: AppStrings.composerLabel,
                          child: TextField(
                            controller: controller,
                            focusNode: focusNode,
                            minLines: 1,
                            maxLines: lines,
                            keyboardType: TextInputType.multiline,
                            textInputAction: TextInputAction.newline,
                            textCapitalization: TextCapitalization.sentences,
                            decoration: const InputDecoration(
                              hintText: AppStrings.composerHint,
                              isDense: true,
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: AppSpacing.md,
                                vertical: 13,
                              ),
                              constraints: BoxConstraints(
                                minHeight: AppSizes.minTouch,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    IconButton.filled(
                      // Khoá thì nhãn nói luôn lý do.
                      tooltip: lockReason ?? AppStrings.send,
                      style: IconButton.styleFrom(
                        minimumSize: const Size.square(AppSizes.minTouch),
                        backgroundColor: colors.accentSolid,
                        foregroundColor: colors.onAccentSolid,
                      ),
                      onPressed: canSend ? onSend : null,
                      icon: const Icon(Icons.send),
                    ),
                  ],
                ),
                if (showCounter)
                  Text(
                    '$length/${AppStrings.messageMaxLength}',
                    textAlign: TextAlign.end,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: tooLong
                          ? theme.colorScheme.error
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
