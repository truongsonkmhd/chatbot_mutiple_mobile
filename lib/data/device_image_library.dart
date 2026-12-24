import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../models/outgoing_attachment.dart';
import '../repositories/image_library.dart';
import 'android_documents.dart';
import 'document_format.dart';
import 'image_format.dart';
import 'image_metadata.dart';
import 'image_shrinker.dart';
import 'temporary_copy.dart';

/// Thư viện ảnh, máy ảnh và trình chọn tệp của điện thoại.
final class DeviceImageLibrary implements ImageLibrary {
  const DeviceImageLibrary([this._picker, this._openFiles = _openDocuments]);

  /// null thì dùng trình chọn ảnh của hệ điều hành.
  final ImagePicker? _picker;
  final Future<List<XFile>> Function() _openFiles;

  @override
  Future<PickedImages> pick({
    required int limit,
    ImageLimits fit = ImageLimits.standard,
  }) async {
    if (limit < 1) return const PickedImages([]);
    return _pick(
      (picker) => picker.pickMultiImage(
        maxWidth: fit.maxSide.toDouble(),
        maxHeight: fit.maxSide.toDouble(),
        imageQuality: fit.quality,
        limit: limit,
        requestFullMetadata: false,
      ),
      (files) => _read(files, limit, fit),
    );
  }

  @override
  Future<PickedImages> capture({ImageLimits fit = ImageLimits.standard}) =>
      _pick((picker) async {
        final file = await picker.pickImage(
          source: ImageSource.camera,
          maxWidth: fit.maxSide.toDouble(),
          maxHeight: fit.maxSide.toDouble(),
          imageQuality: fit.quality,
          requestFullMetadata: false,
        );
        return [?file];
      }, (files) => _read(files, 1, fit));

  @override
  Future<PickedFiles> pickFiles({required int limit}) async {
    if (limit < 1) return const PickedFiles([]);
    return _pick((_) => _openFiles(), (files) => _readFiles(files, limit));
  }

  static Future<List<XFile>> _openDocuments() {
    if (defaultTargetPlatform == TargetPlatform.android) {
      return openAndroidDocuments([
        for (final format in DocumentFormat.values) format.contentType,
        // Tên khác của CSV trên một số máy.
        'text/comma-separated-values',
      ]);
    }
    return openFiles(
      acceptedTypeGroups: [
        XTypeGroup(
          uniformTypeIdentifiers: [
            for (final format in DocumentFormat.values) format.appleType,
          ],
        ),
      ],
    );
  }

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
        _ => ImagePickError.unavailable,
      };

  /// Máy có thể trả nhiều hơn [limit]: phần dư tính là bị bỏ.
  static Future<PickedImages> _read(
    List<XFile> files,
    int limit,
    ImageLimits fit,
  ) async {
    final images = <OutgoingAttachment>[];
    final problems = <FileProblem>[];
    for (final file in files) {
      if (images.length == limit) {
        problems.add(FileProblem.overLimit);
        continue;
      }
      final (image, problem) = await _load(file, images.length + 1, fit);
      if (image != null) images.add(image);
      if (problem != null) problems.add(problem);
    }
    return PickedImages(images, rejected: problems.length, problems: problems);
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

  static Future<(OutgoingAttachment?, FileProblem?)> _load(
    XFile file,
    int number,
    ImageLimits fit,
  ) async {
    final Uint8List source;
    try {
      // Hỏi cỡ trước để không nạp tệp quá lớn vào bộ nhớ.
      if (await file.length() > fit.maxSourceBytes) {
        return (null, FileProblem.tooLarge);
      }
      source = await file.readAsBytes();
    } on Exception {
      return (null, FileProblem.unreadable);
    }
    if (source.isEmpty) return (null, FileProblem.empty);
    var format = ImageFormat.detect(source);
    if (format == null || !fit.acceptsType(format.contentType)) {
      return (null, FileProblem.wrongType);
    }
    // Trình chọn ảnh có thể để lại nơi chụp trong ảnh.
    var bytes = stripImageMetadata(format, source);
    if (bytes == null) return (null, FileProblem.unreadable);
    if (bytes.length > fit.maxBytes) {
      // GIF, WebP có thể là ảnh động: thu nhỏ là mất chuyển động.
      final still = format == ImageFormat.jpeg || format == ImageFormat.png;
      if (!still || fit.maxSourceBytes <= fit.maxBytes) {
        return (null, FileProblem.tooLarge);
      }
      bytes = await shrinkImage(bytes, maxBytes: fit.maxBytes);
      if (bytes == null) return (null, FileProblem.tooLarge);
      format = ImageFormat.png;
    }
    return (
      OutgoingAttachment(
        bytes: bytes,
        filename: format.fileName(number),
        contentType: format.contentType,
      ),
      null,
    );
  }
}
