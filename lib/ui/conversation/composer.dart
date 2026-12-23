import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/strings.dart';
import '../../app/theme.dart';

/// Ô soạn. Chữ nằm ở [controller] của màn hình nên không mất khi ô bị ẩn.
class Composer extends StatelessWidget {
  const Composer({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.enabled,
    required this.maxHeight,
    required this.onSend,
  });

  final TextEditingController controller;
  final FocusNode focusNode;

  /// false khi đang chờ một thao tác: vẫn soạn được, chưa gửi được.
  final bool enabled;
  final VoidCallback onSend;

  /// Chỗ dành cho ô soạn; thiếu chỗ thì ô thấp lại và cuộn bên trong.
  final double maxHeight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final most = scaler.scale(10) >= 13 ? 3 : 5;
    return ValueListenableBuilder(
      valueListenable: controller,
      builder: (context, value, _) {
        final length = value.text.trim().runes.length;
        final tooLong = length > AppStrings.messageMaxLength;
        final canSend = enabled && length > 0 && !tooLong;
        final showCounter = length >= AppStrings.messageCounterFrom;
        // Lề quanh ô, lề trong ô, rồi tới dòng đếm.
        final room =
            maxHeight - 40 - (showCounter ? scaler.scale(12) * 1.5 + 4 : 0);
        final lines = (room / (scaler.scale(16) * 1.45)).floor();
        return Padding(
          padding: const EdgeInsets.all(AppSpacing.sm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            spacing: AppSpacing.xs,
            children: [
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
                          SingleActivator(key, control: true): () {
                            if (canSend) onSend();
                          },
                          SingleActivator(key, meta: true): () {
                            if (canSend) onSend();
                          },
                        },
                      },
                      child: Semantics(
                        label: AppStrings.composerLabel,
                        child: TextField(
                          controller: controller,
                          focusNode: focusNode,
                          minLines: 1,
                          maxLines: lines.clamp(1, most),
                          keyboardType: TextInputType.multiline,
                          textInputAction: TextInputAction.newline,
                          textCapitalization: TextCapitalization.sentences,
                          decoration: const InputDecoration(
                            hintText: AppStrings.composerHint,
                            isDense: true,
                          ),
                        ),
                      ),
                    ),
                  ),
                  IconButton.filled(
                    tooltip: AppStrings.send,
                    style: IconButton.styleFrom(
                      minimumSize: const Size.square(AppSizes.minTouch),
                      backgroundColor: AppColors.of(context).accentSolid,
                      foregroundColor: AppColors.of(context).onAccentSolid,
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
        );
      },
    );
  }
}
