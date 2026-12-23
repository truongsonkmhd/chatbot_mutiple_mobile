import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../models/outgoing_image.dart';
import '../repositories/image_library.dart';
import 'image_format.dart';
import 'image_metadata.dart';
import 'temporary_copy.dart';

/// Thư viện ảnh và máy ảnh của điện thoại.
final class DeviceImageLibrary implements ImageLibrary {
  const DeviceImageLibrary([this._picker]);

  static const _maxSide = 2048.0;
  static const _quality = 85;

  /// null thì dùng trình chọn ảnh của hệ điều hành.
  final ImagePicker? _picker;

  @override
  Future<PickedImages> pick({required int limit}) async {
    if (limit < 1) return const PickedImages([]);
    final files = await _guard(
      (picker) => picker.pickMultiImage(
        maxWidth: _maxSide,
        maxHeight: _maxSide,
        imageQuality: _quality,
        limit: limit,
        requestFullMetadata: false,
      ),
    );
    return _read(files, limit);
  }

  @override
  Future<PickedImages> capture() async {
    final file = await _guard(
      (picker) => picker.pickImage(
        source: ImageSource.camera,
        maxWidth: _maxSide,
        maxHeight: _maxSide,
        imageQuality: _quality,
        requestFullMetadata: false,
      ),
    );
    return _read([?file], 1);
  }

  Future<T> _guard<T>(Future<T> Function(ImagePicker picker) action) async {
    try {
      return await action(_picker ?? ImagePicker());
    } on PlatformException catch (error) {
      throw ImagePickException(switch (error.code) {
        'invalid_image' => ImagePickError.unreadable,
        final code
            when code.endsWith('_access_denied') ||
                code.endsWith('_access_restricted') =>
          ImagePickError.permissionDenied,
        _ => ImagePickError.unavailable,
      });
    } catch (_) {
      throw const ImagePickException(ImagePickError.unavailable);
    }
  }

  /// Máy có thể trả nhiều hơn [limit]: phần dư tính là bị bỏ.
  ///
  /// Đọc xong thì xóa mọi bản sao tạm, vì trong đó còn nơi chụp.
  static Future<PickedImages> _read(List<XFile> files, int limit) async {
    final images = <OutgoingImage>[];
    try {
      for (final file in files) {
        if (images.length == limit) break;
        final image = await _load(file, images.length + 1);
        if (image != null) images.add(image);
      }
    } finally {
      for (final file in files) {
        await deleteTemporaryCopy(file.path);
      }
    }
    return PickedImages(images, rejected: files.length - images.length);
  }

  /// null khi quá lớn, loại không gửi được hoặc không đọc được.
  static Future<OutgoingImage?> _load(XFile file, int number) async {
    final Uint8List source;
    try {
      // Hỏi cỡ trước để không nạp tệp quá lớn vào bộ nhớ.
      if (await file.length() > OutgoingImage.maxBytes) return null;
      source = await file.readAsBytes();
    } on Exception {
      return null;
    }
    final format = ImageFormat.detect(source);
    if (format == null) return null;
    // Trình chọn ảnh có thể để lại nơi chụp trong ảnh.
    final bytes = stripImageMetadata(format, source);
    if (bytes == null || bytes.length > OutgoingImage.maxBytes) return null;
    return OutgoingImage(
      bytes: bytes,
      filename: format.fileName(number),
      contentType: format.contentType,
    );
  }
}
