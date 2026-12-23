import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/strings.dart';
import '../../app/theme.dart';
import '../../models/outgoing_image.dart';
import 'message_attachments.dart';

/// Ô soạn. Chữ nằm ở [controller], ảnh ở màn hình, nên không mất khi ô bị ẩn.
class Composer extends StatelessWidget {
  const Composer({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.enabled,
    required this.maxHeight,
    required this.onSend,
    required this.images,
    required this.processingImages,
    required this.onAddImage,
    required this.onRemoveImage,
  });

  final TextEditingController controller;
  final FocusNode focusNode;

  /// false khi đang chờ một thao tác: vẫn soạn được, chưa gửi được.
  final bool enabled;
  final VoidCallback onSend;

  /// Ảnh sẽ đi cùng tin này.
  final List<OutgoingImage> images;

  /// Đang chờ ảnh từ máy: chưa gửi và chưa thêm tiếp được.
  final bool processingImages;
  final VoidCallback onAddImage;
  final ValueChanged<OutgoingImage> onRemoveImage;

  /// Chỗ dành cho ô soạn; thiếu chỗ thì ô thấp lại và cuộn bên trong.
  final double maxHeight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final largeText = scaler.scale(10) >= 13;
    final most = largeText ? 3 : 5;
    final full = images.length >= OutgoingImage.maxPerMessage;
    final note = processingImages
        ? AppStrings.processingImages
        : full
        ? AppStrings.imageLimitReached
        : null;
    return ValueListenableBuilder(
      valueListenable: controller,
      builder: (context, value, _) {
        final length = value.text.trim().runes.length;
        final tooLong = length > AppStrings.messageMaxLength;
        final canSend =
            enabled &&
            !processingImages &&
            (length > 0 || images.isNotEmpty) &&
            !tooLong;
        final showCounter = length >= AppStrings.messageCounterFrom;
        // Lề quanh ô, lề trong ô, rồi tới dòng đếm.
        final smallLine = scaler.scale(12) * 1.5;
        final line = scaler.scale(16) * 1.45;
        var room =
            maxHeight - 42 - (showCounter ? smallLine + AppSpacing.xs : 0);
        // Chữ đang gõ được ưu tiên: thiếu chiều cao thì ảnh nằm cùng hàng với
        // ô chữ, rồi mới tới câu báo. Nhãn nút thêm luôn có câu đó.
        const stripHeight = _Thumbnail.size + AppSpacing.xs;
        final stripAbove = images.isNotEmpty && room - stripHeight >= line;
        if (stripAbove) room -= stripHeight;
        final noteHeight = smallLine * (largeText ? 2 : 1) + AppSpacing.xs;
        final showNote =
            note != null &&
            (images.isEmpty || stripAbove) &&
            room - noteHeight >= line;
        if (showNote) room -= noteHeight;
        final lines = (room / line).floor();
        final strip = SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            spacing: AppSpacing.sm,
            children: [
              for (final (index, image) in images.indexed)
                _Thumbnail(
                  key: ObjectKey(image),
                  image: image,
                  number: index + 1,
                  onRemove: () => onRemoveImage(image),
                ),
            ],
          ),
        );
        return Padding(
          padding: const EdgeInsets.all(AppSpacing.sm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            spacing: AppSpacing.xs,
            children: [
              if (stripAbove) strip,
              if (showNote)
                Semantics(
                  liveRegion: true,
                  child: Text(
                    note,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                spacing: AppSpacing.sm,
                children: [
                  IconButton(
                    // Khoá thì nhãn nói luôn lý do.
                    tooltip: note ?? AppStrings.addImage,
                    style: IconButton.styleFrom(
                      minimumSize: const Size.square(AppSizes.minTouch),
                    ),
                    onPressed: note == null ? onAddImage : null,
                    icon: Icon(
                      processingImages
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

/// Ảnh nhỏ; chạm vào là bỏ.
class _Thumbnail extends StatelessWidget {
  const _Thumbnail({
    super.key,
    required this.image,
    required this.number,
    required this.onRemove,
  });

  static const size = 56.0;

  final OutgoingImage image;
  final int number;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      container: true,
      button: true,
      label: AppStrings.removeImage(number),
      onTap: onRemove,
      excludeSemantics: true,
      child: InkWell(
        onTap: onRemove,
        child: Stack(
          children: [
            MemoryPhoto(image: image, size: const Size.square(size)),
            Positioned(
              top: 2,
              right: 2,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.inverseSurface,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.close,
                  size: 20,
                  color: scheme.onInverseSurface,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
