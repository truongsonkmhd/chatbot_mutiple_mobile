import '../models/outgoing_image.dart';

/// Ảnh từ máy. Người dùng bỏ qua thì trả danh sách rỗng.
///
/// Ném [ImagePickException] khi không lấy được ảnh.
abstract interface class ImageLibrary {
  /// Ảnh không dùng được bị bỏ và đếm vào [PickedImages.rejected].
  Future<PickedImages> pick({required int limit});
  Future<PickedImages> capture();
}

final class PickedImages {
  const PickedImages(this.images, {this.rejected = 0});
  final List<OutgoingImage> images;
  final int rejected;
}

enum ImagePickError {
  permissionDenied,

  /// Có ảnh trong lượt chọn không đọc được nên mất cả lượt.
  unreadable,
  unavailable,
}

final class ImagePickException implements Exception {
  const ImagePickException(this.error);
  final ImagePickError error;
}
