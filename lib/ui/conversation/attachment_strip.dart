import 'package:flutter/material.dart';

import '../../app/strings.dart';
import '../../app/theme.dart';
import '../../models/outgoing_attachment.dart';
import 'message_attachments.dart';

/// Hàng ảnh và tệp sẽ đi cùng tin, cuộn ngang; chạm vào là bỏ.
class AttachmentStrip extends StatelessWidget {
  const AttachmentStrip({
    super.key,
    required this.attachments,
    required this.onRemove,
    this.fileHeight = photoSize,
    this.showFileInfo = false,
  });

  static const photoSize = 56.0;

  final List<OutgoingAttachment> attachments;
  final ValueChanged<OutgoingAttachment> onRemove;
  final double fileHeight;
  final bool showFileInfo;

  @override
  Widget build(BuildContext context) {
    var photos = 0;
    return SingleChildScrollView(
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
                height: fileHeight,
                showInfo: showFileInfo,
                onRemove: () => onRemove(attachment),
              ),
        ],
      ),
    );
  }
}

class _Thumbnail extends StatelessWidget {
  const _Thumbnail({
    super.key,
    required this.image,
    required this.number,
    required this.onRemove,
  });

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
            MemoryPhoto(
              image: image,
              size: const Size.square(AttachmentStrip.photoSize),
            ),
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
