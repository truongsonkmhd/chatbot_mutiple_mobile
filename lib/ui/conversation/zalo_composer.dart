import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/strings.dart';
import '../../app/theme.dart';
import '../../app/zalo_image_strings.dart';
import '../../models/outgoing_attachment.dart';
import 'attachment_strip.dart';

/// Ô soạn Zalo cá nhân: chữ và ảnh. Khi khoá vẫn soạn được, chỉ không gửi được.
class ZaloComposer extends StatelessWidget {
  const ZaloComposer({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.enabled,
    required this.lockReason,
    required this.maxHeight,
    required this.onSend,
    required this.images,
    required this.processing,
    required this.onAdd,
    required this.onRemove,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool enabled;

  /// Khác null thì không gửi được, và đây là lý do.
  final String? lockReason;
  final double maxHeight;
  final VoidCallback onSend;

  /// Ảnh sẽ đi cùng tin; chữ là chú thích và có thể trống.
  final List<OutgoingAttachment> images;

  /// Khác null khi đang chờ ảnh từ máy: chưa gửi và chưa thêm tiếp được.
  final String? processing;
  final VoidCallback onAdd;
  final ValueChanged<OutgoingAttachment> onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = AppColors.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final smallLine = scaler.scale(12) * 1.5;
    final line = scaler.scale(16) * 1.45;
    final addLocked =
        processing ??
        (images.length >= ImageLimits.zalo.maxCount
            ? ZaloImageStrings.limitReached
            : null);
    // Hai câu cùng lúc thì chật: lý do khoá gửi quan trọng hơn. Nút thêm vẫn nói
    // lý do của nó.
    final note = lockReason ?? addLocked;
    return ValueListenableBuilder(
      valueListenable: controller,
      builder: (context, value, _) {
        final length = value.text.trim().runes.length;
        final tooLong = length > AppStrings.messageMaxLength;
        final canSend =
            enabled &&
            lockReason == null &&
            processing == null &&
            (length > 0 || images.isNotEmpty) &&
            !tooLong;
        final showCounter = length >= AppStrings.messageCounterFrom;
        // Lề quanh ô, lề trong ô, rồi tới dòng đếm và câu báo.
        var room =
            maxHeight - 42 - (showCounter ? smallLine + AppSpacing.xs : 0);
        if (note != null) room -= smallLine * 2 + AppSpacing.xs;
        // Thiếu chiều cao thì ảnh nằm cùng hàng với ô chữ.
        const stripHeight = AttachmentStrip.photoSize + AppSpacing.xs;
        final stripAbove = images.isNotEmpty && room - stripHeight >= line;
        if (stripAbove) room -= stripHeight;
        final strip = AttachmentStrip(attachments: images, onRemove: onRemove);
        final lines = (room / line).floor().clamp(
          1,
          scaler.scale(10) >= 13 ? 3 : 5,
        );
        void submit() {
          if (canSend) onSend();
        }

        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: Container(
            color: theme.colorScheme.surface,
            padding: const EdgeInsets.all(AppSpacing.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              spacing: AppSpacing.xs,
              children: [
                if (stripAbove) strip,
                if (note != null)
                  Flexible(
                    child: SingleChildScrollView(
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          note,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: lockReason == null
                                ? theme.colorScheme.onSurfaceVariant
                                : colors.warn,
                            fontWeight: lockReason == null
                                ? null
                                : FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  spacing: AppSpacing.sm,
                  children: [
                    IconButton(
                      // Khoá thì nhãn nói luôn lý do.
                      tooltip: addLocked ?? AppStrings.addImage,
                      style: IconButton.styleFrom(
                        minimumSize: const Size.square(AppSizes.minTouch),
                      ),
                      onPressed: addLocked == null ? onAdd : null,
                      icon: Icon(
                        processing != null
                            ? Icons.hourglass_top
                            : Icons.add_photo_alternate_outlined,
                      ),
                    ),
                    if (images.isNotEmpty && !stripAbove)
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: MediaQuery.sizeOf(context).width * .3,
                        ),
                        child: strip,
                      ),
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
                              filled: false,
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: AppSpacing.xs,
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
                    IconButton(
                      // Khoá thì nhãn nói luôn lý do.
                      tooltip: lockReason ?? AppStrings.send,
                      style: IconButton.styleFrom(
                        minimumSize: const Size.square(AppSizes.minTouch),
                        iconSize: 28,
                        foregroundColor: theme.colorScheme.primary,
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
