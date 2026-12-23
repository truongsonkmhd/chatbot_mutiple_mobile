import '../models/outgoing_attachment.dart';

/// Ảnh và tệp từ máy. Người dùng bỏ qua thì trả danh sách rỗng.
///
/// Ném [ImagePickException] khi không lấy được gì.
abstract interface class ImageLibrary {
  /// Ảnh không dùng được bị bỏ và đếm vào [PickedImages.rejected].
  Future<PickedImages> pick({required int limit});
  Future<PickedImages> capture();

  /// Tệp không gửi được nằm trong [PickedFiles.rejected], tệp khác vẫn giữ.
  Future<PickedFiles> pickFiles({required int limit});
}

final class PickedImages {
  const PickedImages(this.images, {this.rejected = 0});
  final List<OutgoingAttachment> images;
  final int rejected;
}

final class PickedFiles {
  const PickedFiles(this.files, {this.rejected = const []});
  final List<OutgoingAttachment> files;
  final List<RejectedFile> rejected;
}

enum ImagePickError {
  permissionDenied,

  /// Có mục trong lượt chọn không đọc được nên mất cả lượt.
  unreadable,
  unavailable,
}

final class ImagePickException implements Exception {
  const ImagePickException(this.error);
  final ImagePickError error;
}
