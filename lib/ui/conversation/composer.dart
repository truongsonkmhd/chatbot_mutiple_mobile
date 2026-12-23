import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/strings.dart';
import '../../app/theme.dart';
import '../../models/conversation.dart';
import '../../models/outgoing_attachment.dart';
import 'message_attachments.dart';

/// Ô soạn. Chữ nằm ở [controller], đính kèm ở màn hình, nên không mất khi ô bị ẩn.
class Composer extends StatelessWidget {
  const Composer({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.enabled,
    required this.maxHeight,
    required this.onSend,
    required this.attachments,
    required this.support,
    required this.processing,
    required this.onAdd,
    required this.onRemove,
  });

  final TextEditingController controller;
  final FocusNode focusNode;

  /// false khi đang chờ một thao tác: vẫn soạn được, chưa gửi được.
  final bool enabled;
  final VoidCallback onSend;

  /// Ảnh và tệp sẽ đi cùng tin này.
  final List<OutgoingAttachment> attachments;

  /// Kênh này nhận gì. Không nhận thì không có nút thêm.
  final AttachmentSupport support;

  /// Khác null khi đang chờ ảnh hoặc tệp từ máy: chưa gửi và chưa thêm tiếp
  /// được.
  final String? processing;
  final VoidCallback onAdd;
  final ValueChanged<OutgoingAttachment> onRemove;

  /// Chỗ dành cho ô soạn; thiếu chỗ thì ô thấp lại và cuộn bên trong.
  final double maxHeight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final largeText = scaler.scale(10) >= 13;
    final most = largeText ? 3 : 5;
    final full = attachments.length >= OutgoingAttachment.maxPerMessage;
    final imagesOnly = support == AttachmentSupport.images;
    final locked =
        processing ??
        (full
            ? imagesOnly
                  ? AppStrings.imageLimitReached
                  : AppStrings.attachmentLimitReached
            : null);
    // Nháp có thứ kênh không nhận: để người dùng tự bỏ. Bấm Gửi cũng báo.
    final note =
        processing ?? AppStrings.unsupported(attachments, support) ?? locked;
    return ValueListenableBuilder(
      valueListenable: controller,
      builder: (context, value, _) {
        final length = value.text.trim().runes.length;
        final tooLong = length > AppStrings.messageMaxLength;
        final canSend =
            enabled &&
            processing == null &&
            (length > 0 || attachments.isNotEmpty) &&
            !tooLong;
        final showCounter = length >= AppStrings.messageCounterFrom;
        // Lề quanh ô, lề trong ô, rồi tới dòng đếm.
        final smallLine = scaler.scale(12) * 1.5;
        final line = scaler.scale(16) * 1.45;
        var room =
            maxHeight - 42 - (showCounter ? smallLine + AppSpacing.xs : 0);
        // Chữ đang gõ được ưu tiên: thiếu chiều cao thì đính kèm nằm cùng hàng với
        // ô chữ, rồi mới tới câu báo. Nhãn nút thêm nói luôn vì sao khoá.
        final cardHeight = attachments.every((a) => a.isImage)
            ? _Thumbnail.size
            : max(_Thumbnail.size, smallLine * 2 + AppSpacing.sm);
        final stripHeight = cardHeight + AppSpacing.xs;
        final stripAbove = attachments.isNotEmpty && room - stripHeight >= line;
        if (stripAbove) room -= stripHeight;
        final noteHeight = smallLine * (largeText ? 2 : 1) + AppSpacing.xs;
        final showNote =
            note != null &&
            (attachments.isEmpty || stripAbove) &&
            room - noteHeight >= line;
        if (showNote) room -= noteHeight;
        final lines = (room / line).floor();
        var photos = 0;
        final strip = SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            spacing: AppSpacing.sm,
            children: [
              for (final attachment in attachments)
                if (attachment.isImage)
                  _Thumbnail(
                    key: ObjectKey(attachment),
                    image: attachment,
                    number: ++photos,
                    onRemove: () => onRemove(attachment),
                  )
                else
                  _FileCard(
                    key: ObjectKey(attachment),
                    file: attachment,
                    height: stripAbove ? cardHeight : _Thumbnail.size,
                    showInfo: stripAbove,
                    onRemove: () => onRemove(attachment),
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
                  if (support != AttachmentSupport.none)
                    IconButton(
                      // Khoá thì nhãn nói luôn lý do.
                      tooltip:
                          locked ??
                          (imagesOnly
                              ? AppStrings.addImage
                              : AppStrings.addAttachment),
                      style: IconButton.styleFrom(
                        minimumSize: const Size.square(AppSizes.minTouch),
                      ),
                      onPressed: locked == null ? onAdd : null,
                      icon: Icon(
                        processing != null
                            ? Icons.hourglass_top
                            : imagesOnly
                            ? Icons.add_photo_alternate_outlined
                            : Icons.attach_file,
                      ),
                    ),
                  if (attachments.isNotEmpty && !stripAbove)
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

  final OutgoingAttachment image;
  final int number;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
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
            const Positioned(top: 2, right: 2, child: _RemoveIcon()),
          ],
        ),
      ),
    );
  }
}

/// Thẻ tên và dung lượng tệp; chạm vào là bỏ.
class _FileCard extends StatelessWidget {
  const _FileCard({
    super.key,
    required this.file,
    required this.height,
    required this.showInfo,
    required this.onRemove,
  });

  static const _maxWidth = 220.0;

  final OutgoingAttachment file;
  final double height;

  /// false khi thiếu chiều cao: chỉ hiện tên.
  final bool showInfo;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final style = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: colors.text2);
    return Semantics(
      container: true,
      button: true,
      label: AppStrings.removeFile(file),
      onTap: onRemove,
      excludeSemantics: true,
      child: InkWell(
        onTap: onRemove,
        child: Container(
          height: height,
          constraints: const BoxConstraints(maxWidth: _maxWidth),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
          decoration: BoxDecoration(
            color: colors.teamBubble,
            border: Border.all(color: colors.teamBubbleBorder),
            borderRadius: BorderRadius.circular(AppRadius.bubbleTail),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: AppSpacing.sm,
            children: [
              Icon(
                Icons.insert_drive_file_outlined,
                size: 20,
                color: colors.text2,
              ),
              Flexible(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final line in [
                      file.filename,
                      if (showInfo) AppStrings.fileInfo(file),
                    ])
                      Text(
                        line,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: style,
                      ),
                  ],
                ),
              ),
              const _RemoveIcon(),
            ],
          ),
        ),
      ),
    );
  }
}

class _RemoveIcon extends StatelessWidget {
  const _RemoveIcon();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.inverseSurface,
        shape: BoxShape.circle,
      ),
      child: Icon(Icons.close, size: 20, color: scheme.onInverseSurface),
    );
  }
}
