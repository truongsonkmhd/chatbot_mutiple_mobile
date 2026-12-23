import 'package:flutter/material.dart';

import '../../app/strings.dart';
import '../../app/theme.dart';
import '../../models/message.dart';
import '../../models/outgoing_image.dart';
import 'conversation_view_model.dart';

/// Ảnh trong khung cố định để cuộn không nhảy. Link ký tự mang quyền xem nên
/// không gửi kèm header nào.
class AttachmentImage extends StatelessWidget {
  const AttachmentImage({
    super.key,
    required this.attachment,
    required this.image,
    required this.onOpen,
    required this.onReload,
  });

  static const size = Size(220, 165);

  final Attachment attachment;
  final ThreadImage image;
  final VoidCallback onOpen;
  final VoidCallback onReload;

  @override
  Widget build(BuildContext context) {
    final url = image.url.toString();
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
                    label: _labelOf(attachment),
                    child: GestureDetector(onTap: onOpen, child: child),
                  ),
            errorBuilder: (context, _, _) =>
                _ImageError(onReload: image.reloading ? null : onReload),
          ),
        ),
      ),
    );
  }
}

/// Ảnh còn trong máy, chưa có bản trên server. Người gọi lo nhãn đọc.
///
/// Cùng [OutgoingImage.bytes] thì dùng lại bản đã giải mã.
class MemoryPhoto extends StatelessWidget {
  const MemoryPhoto({super.key, required this.image, required this.size});

  final OutgoingImage image;
  final Size size;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(
      size.width < AttachmentImage.size.width
          ? AppRadius.bubbleTail
          : AppRadius.bubble,
    ),
    child: SizedBox.fromSize(
      size: size,
      child: ColoredBox(
        color: AppColors.of(context).teamBubble,
        child: Image.memory(
          image.bytes,
          fit: BoxFit.cover,
          cacheWidth: (size.width * 2 * MediaQuery.devicePixelRatioOf(context))
              .round(),
          gaplessPlayback: true,
          excludeFromSemantics: true,
          errorBuilder: (_, _, _) =>
              const Center(child: Icon(Icons.image_outlined)),
        ),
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

/// Xem ảnh toàn màn, phóng được. Mở bằng link mới nhất, vì link của ảnh nhỏ
/// có thể đã hết hạn.
class ImageViewer extends StatefulWidget {
  const ImageViewer({
    super.key,
    required this.attachment,
    required this.viewModel,
  });

  final Attachment attachment;
  final ConversationViewModel viewModel;

  @override
  State<ImageViewer> createState() => _ImageViewerState();
}

class _ImageViewerState extends State<ImageViewer> {
  late Uri _url = widget.viewModel.latestUrl(widget.attachment);
  late ThreadImage _image = widget.viewModel.image(widget.attachment);

  @override
  void initState() {
    super.initState();
    widget.viewModel.addListener(_onChanged);
  }

  @override
  void dispose() {
    widget.viewModel.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    final image = widget.viewModel.image(widget.attachment);
    if (image == _image) return;
    setState(() {
      // Vừa bấm Thử lại và đã có link mới.
      if (image.attempt != _image.attempt) _url = image.url;
      _image = image;
    });
  }

  @override
  Widget build(BuildContext context) {
    final url = _url.toString();
    return Theme(
      data: AppTheme.dark,
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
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
              key: ValueKey((url, _image.attempt)),
              fit: BoxFit.contain,
              semanticLabel: _labelOf(widget.attachment),
              errorBuilder: (_, _, _) => _ImageError(
                onReload: _image.reloading
                    ? null
                    : () => widget.viewModel.reloadImage(widget.attachment),
              ),
            ),
          ),
        ),
      ),
    );
  }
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
