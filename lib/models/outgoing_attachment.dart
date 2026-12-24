import 'dart:typed_data';

/// Ảnh hoặc tệp nhân viên chọn để gửi, đã kiểm loại và dung lượng.
final class OutgoingAttachment {
  const OutgoingAttachment({
    required this.bytes,
    required this.filename,
    required this.contentType,
  });

  /// Tính chung ảnh và tệp.
  static const maxPerMessage = 3;
  static const maxImageBytes = 5 * 1024 * 1024;
  static const maxFileBytes = 10 * 1024 * 1024;

  final Uint8List bytes;
  final String filename;
  final String contentType;

  bool get isImage => contentType.startsWith('image/');
}

/// Ảnh của một tin phải vừa những mức này.
final class ImageLimits {
  const ImageLimits._({
    required this.maxCount,
    required this.maxBytes,
    required this.maxSourceBytes,
    required this.maxSide,
    required this.quality,
    this.contentTypes,
  });

  static const standard = ImageLimits._(
    maxCount: OutgoingAttachment.maxPerMessage,
    maxBytes: OutgoingAttachment.maxImageBytes,
    maxSourceBytes: OutgoingAttachment.maxImageBytes,
    maxSide: 2048,
    quality: 85,
  );

  /// Zalo cá nhân. Cạnh ngắn hơn để ảnh chụp gần như luôn vừa dung lượng.
  static const zalo = ImageLimits._(
    maxCount: 5,
    maxBytes: 2 * 1024 * 1024,
    maxSourceBytes: 20 * 1024 * 1024,
    maxSide: 1600,
    quality: 80,
    contentTypes: {'image/jpeg', 'image/png'},
  );

  final int maxCount;
  final int maxBytes;

  /// Trình chọn ảnh trả ảnh nặng tới mức này thì app còn tự thu nhỏ.
  final int maxSourceBytes;
  final int maxSide;
  final int quality;

  /// null là mọi loại ảnh app đọc được.
  final Set<String>? contentTypes;

  bool acceptsType(String contentType) =>
      contentTypes?.contains(contentType) ?? contentType.startsWith('image/');

  bool accepts(OutgoingAttachment attachment) =>
      attachment.bytes.length <= maxBytes &&
      acceptsType(attachment.contentType);
}

/// Tệp người dùng chọn nhưng không thêm được.
typedef RejectedFile = ({String name, FileProblem problem});

enum FileProblem {
  wrongType,
  tooLarge,
  empty,

  /// Không đọc được, hoặc nội dung không khớp đuôi tệp.
  unreadable,

  /// Tệp dùng được nhưng tin đã đủ số đính kèm.
  overLimit,
}
