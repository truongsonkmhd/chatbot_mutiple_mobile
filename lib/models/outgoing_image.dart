import 'dart:typed_data';

/// Ảnh nhân viên chọn để gửi, đã thu nhỏ và kiểm định dạng.
final class OutgoingImage {
  const OutgoingImage({
    required this.bytes,
    required this.filename,
    required this.contentType,
  });

  static const maxPerMessage = 3;
  static const maxBytes = 5 * 1024 * 1024;

  final Uint8List bytes;
  final String filename;

  /// image/jpeg, image/png, image/gif hoặc image/webp.
  final String contentType;
}
