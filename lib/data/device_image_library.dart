import '../repositories/image_library.dart';

/// Thư viện ảnh và máy ảnh của điện thoại.
final class DeviceImageLibrary implements ImageLibrary {
  const DeviceImageLibrary();

  @override
  Future<PickedImages> pick({required int limit}) =>
      throw const ImagePickException(ImagePickError.unavailable);

  @override
  Future<PickedImages> capture() =>
      throw const ImagePickException(ImagePickError.unavailable);
}
