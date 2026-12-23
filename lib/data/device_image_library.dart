import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../models/outgoing_attachment.dart';
import '../repositories/image_library.dart';
import 'document_format.dart';
import 'image_format.dart';
import 'image_metadata.dart';
import 'temporary_copy.dart';

/// Thư viện ảnh, máy ảnh và trình chọn tệp của điện thoại.
final class DeviceImageLibrary implements ImageLibrary {
  const DeviceImageLibrary([this._picker, this._openFiles = _openDocuments]);

  static const _maxSide = 2048.0;
  static const _quality = 85;

  /// null thì dùng trình chọn ảnh của hệ điều hành.
  final ImagePicker? _picker;
  final Future<List<XFile>> Function() _openFiles;

  @override
  Future<PickedImages> pick({required int limit}) async {
    if (limit < 1) return const PickedImages([]);
    return _pick(
      (picker) => picker.pickMultiImage(
        maxWidth: _maxSide,
        maxHeight: _maxSide,
        imageQuality: _quality,
        limit: limit,
        requestFullMetadata: false,
      ),
      (files) => _read(files, limit),
    );
  }

  @override
  Future<PickedImages> capture() => _pick((picker) async {
    final file = await picker.pickImage(
      source: ImageSource.camera,
      maxWidth: _maxSide,
      maxHeight: _maxSide,
      imageQuality: _quality,
      requestFullMetadata: false,
    );
    return [?file];
  }, (files) => _read(files, 1));

  @override
  Future<PickedFiles> pickFiles({required int limit}) async {
    if (limit < 1) return const PickedFiles([]);
    return _pick((_) => _openFiles(), (files) => _readFiles(files, limit));
  }

  static Future<List<XFile>> _openDocuments() => openFiles(
    acceptedTypeGroups: [
      XTypeGroup(
        mimeTypes: [
          for (final format in DocumentFormat.values) format.contentType,
          // Tên khác của CSV trên một số máy Android.
          'text/comma-separated-values',
        ],
        uniformTypeIdentifiers: [
          for (final format in DocumentFormat.values) format.appleType,
        ],
      ),
    ],
  );

  /// Đọc xong thì xóa mọi bản sao tạm, kể cả của mục bị bỏ.
  Future<T> _pick<T>(
    Future<List<XFile>> Function(ImagePicker picker) action,
    Future<T> Function(List<XFile> files) read,
  ) async {
    final before = listPickerCopies();
    var othersPicking = false;
    try {
      final List<XFile> files;
      try {
        files = await action(_picker ?? ImagePicker());
      } on PlatformException catch (error) {
        othersPicking = error.code == 'already_active';
        throw ImagePickException(_meaningOf(error));
      } catch (_) {
        throw const ImagePickException(ImagePickError.unavailable);
      }
      try {
        return await read(files);
      } finally {
        for (final file in files) {
          await deleteTemporaryCopy(file.path);
        }
      }
    } finally {
      // Lượt khác đang chạy thì tệp mới là của lượt đó.
      if (!othersPicking) deleteNewPickerCopies(before);
    }
  }

  static ImagePickError _meaningOf(PlatformException error) =>
      switch (error.code) {
        'invalid_image' => ImagePickError.unreadable,
        _
            when error.code.endsWith('_access_denied') ||
                error.code.endsWith('_access_restricted') =>
          ImagePickError.permissionDenied,
        // Trình chọn tệp Android bỏ cả lượt khi có một tệp không đọc được.
        _ when error.message?.contains('Failed to read file') ?? false =>
          ImagePickError.unreadable,
        _ => ImagePickError.unavailable,
      };

  /// Máy có thể trả nhiều hơn [limit]: phần dư tính là bị bỏ.
  static Future<PickedImages> _read(List<XFile> files, int limit) async {
    final images = <OutgoingAttachment>[];
    for (final file in files) {
      if (images.length == limit) break;
      final image = await _load(file, images.length + 1);
      if (image != null) images.add(image);
    }
    return PickedImages(images, rejected: files.length - images.length);
  }

  static Future<PickedFiles> _readFiles(List<XFile> files, int limit) async {
    final picked = <OutgoingAttachment>[];
    final rejected = <RejectedFile>[];
    for (final file in files) {
      final (attachment, problem) = await _loadFile(
        file,
        full: picked.length == limit,
      );
      if (attachment != null) picked.add(attachment);
      if (problem != null) {
        rejected.add((
          name: DocumentFormat.cleanName(file.name),
          problem: problem,
        ));
      }
    }
    return PickedFiles(picked, rejected: rejected);
  }

  /// [full]: tin đã đủ đính kèm, chỉ xét tệp có gửi được không rồi thôi.
  static Future<(OutgoingAttachment?, FileProblem?)> _loadFile(
    XFile file, {
    required bool full,
  }) async {
    final format = DocumentFormat.ofName(file.name);
    if (format == null) return (null, FileProblem.wrongType);
    final Uint8List bytes;
    try {
      // Hỏi cỡ trước để không nạp tệp quá lớn vào bộ nhớ.
      final length = await file.length();
      if (length == 0) return (null, FileProblem.empty);
      if (length > OutgoingAttachment.maxFileBytes) {
        return (null, FileProblem.tooLarge);
      }
      if (full) return (null, FileProblem.overLimit);
      bytes = await file.readAsBytes();
    } on Exception {
      return (null, FileProblem.unreadable);
    }
    if (bytes.isEmpty) return (null, FileProblem.empty);
    if (bytes.length > OutgoingAttachment.maxFileBytes) {
      return (null, FileProblem.tooLarge);
    }
    if (!format.matches(bytes)) return (null, FileProblem.unreadable);
    return (
      OutgoingAttachment(
        bytes: bytes,
        filename: format.safeName(file.name),
        contentType: format.contentType,
      ),
      null,
    );
  }

  /// null khi quá lớn, loại không gửi được hoặc không đọc được.
  static Future<OutgoingAttachment?> _load(XFile file, int number) async {
    final Uint8List source;
    try {
      // Hỏi cỡ trước để không nạp tệp quá lớn vào bộ nhớ.
      if (await file.length() > OutgoingAttachment.maxImageBytes) return null;
      source = await file.readAsBytes();
    } on Exception {
      return null;
    }
    final format = ImageFormat.detect(source);
    if (format == null) return null;
    // Trình chọn ảnh có thể để lại nơi chụp trong ảnh.
    final bytes = stripImageMetadata(format, source);
    if (bytes == null || bytes.length > OutgoingAttachment.maxImageBytes) {
      return null;
    }
    return OutgoingAttachment(
      bytes: bytes,
      filename: format.fileName(number),
      contentType: format.contentType,
    );
  }
}
