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
