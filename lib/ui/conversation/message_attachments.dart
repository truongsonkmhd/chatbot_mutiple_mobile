import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/strings.dart';
import '../../app/theme.dart';
import '../../models/message.dart';
import 'conversation_view_model.dart';

/// Ảnh trong khung cố định để cuộn không nhảy. Link ký tự mang quyền xem nên
/// không gửi kèm header nào.
class AttachmentImage extends StatelessWidget {
  const AttachmentImage({
    super.key,
    required this.attachment,
    required this.image,
    required this.onReload,
  });

  static const size = Size(220, 165);

  final Attachment attachment;
  final ThreadImage image;
  final VoidCallback onReload;

  @override
  Widget build(BuildContext context) {
    final url = image.url.toString();
    final label = _labelOf(attachment);
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.bubble),
      child: SizedBox.fromSize(
        size: size,
        child: ColoredBox(
          color: AppColors.of(context).customerBubble,
          child: Image.network(
            url,
            key: ValueKey((url, image.attempt)),
            fit: BoxFit.cover,
            cacheWidth:
                (size.width * 2 * MediaQuery.devicePixelRatioOf(context))
                    .round(),
            excludeFromSemantics: true,
            frameBuilder: (context, child, frame, _) => frame == null
                ? const Center(child: Icon(Icons.image_outlined))
                : Semantics(
                    button: true,
                    image: true,
                    label: label,
                    child: GestureDetector(
                      onTap: () => _openViewer(context, url, label),
                      child: child,
                    ),
                  ),
            errorBuilder: (context, _, _) =>
                _ImageError(onReload: image.reloading ? null : onReload),
          ),
        ),
      ),
    );
  }

  static void _openViewer(BuildContext context, String url, String label) =>
      unawaited(
        Navigator.of(context).push<void>(
          MaterialPageRoute(
            fullscreenDialog: true,
            builder: (_) => ImageViewer(url: url, label: label),
          ),
        ),
      );
}

String _labelOf(Attachment attachment) {
  final caption = attachment.caption?.trim() ?? '';
  return caption.isEmpty ? attachment.filename : caption;
}

class _ImageError extends StatelessWidget {
  const _ImageError({required this.onReload});

  final VoidCallback? onReload;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            onReload == null ? AppStrings.loading : AppStrings.imageLoadFailed,
            textAlign: TextAlign.center,
          ),
          TextButton(onPressed: onReload, child: const Text(AppStrings.retry)),
        ],
      ),
    ),
  );
}

/// Xem ảnh toàn màn, phóng được.
class ImageViewer extends StatelessWidget {
  const ImageViewer({super.key, required this.url, required this.label});

  final String url;
  final String label;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(
      backgroundColor: Colors.black,
      foregroundColor: Colors.white,
      leading: IconButton(
        tooltip: AppStrings.close,
        onPressed: () => Navigator.of(context).pop(),
        icon: const Icon(Icons.close),
      ),
    ),
    body: InteractiveViewer(
      maxScale: 5,
      child: SizedBox.expand(
        child: Image.network(
          url,
          fit: BoxFit.contain,
          semanticLabel: label,
          errorBuilder: (_, _, _) => const Center(
            child: Text(
              AppStrings.imageLoadFailed,
              style: TextStyle(color: Colors.white),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Tệp khác ảnh: chỉ hiện tên, không mở được.
class AttachmentFile extends StatelessWidget {
  const AttachmentFile(this.attachment, {super.key});

  final Attachment attachment;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: AppSpacing.sm,
    children: [
      const Icon(Icons.insert_drive_file_outlined, size: 20),
      Flexible(child: Text(fileLabel(attachment))),
    ],
  );
}

String fileLabel(Attachment attachment) =>
    '${attachment.filename} (${AppStrings.fileSize(attachment.fileSize)})';
