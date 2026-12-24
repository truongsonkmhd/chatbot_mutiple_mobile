import '../models/outgoing_attachment.dart';

/// Ảnh và tệp từ máy. Người dùng bỏ qua thì trả danh sách rỗng.
///
/// Ném [ImagePickException] khi không lấy được gì.
abstract interface class ImageLibrary {
  /// Ảnh không dùng được bị bỏ và đếm vào [PickedImages.rejected].
  /// [fit]: ảnh được thu nhỏ cho vừa, không vừa được thì bị bỏ.
  Future<PickedImages> pick({
    required int limit,
    ImageLimits fit = ImageLimits.standard,
  });
  Future<PickedImages> capture({ImageLimits fit = ImageLimits.standard});

  /// Tệp không gửi được nằm trong [PickedFiles.rejected], tệp khác vẫn giữ.
  Future<PickedFiles> pickFiles({required int limit});
}

final class PickedImages {
  const PickedImages(
    this.images, {
    this.rejected = 0,
    this.problems = const [],
  });
  final List<OutgoingAttachment> images;
  final int rejected;

  /// Vì sao từng ảnh bị bỏ; có thể thiếu.
  final List<FileProblem> problems;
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
