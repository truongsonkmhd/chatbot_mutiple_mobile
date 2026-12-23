import 'dart:typed_data';

import 'package:chatbot_mutiple_mobile/data/device_image_library.dart';
import 'package:chatbot_mutiple_mobile/data/image_format.dart';
import 'package:chatbot_mutiple_mobile/data/jpeg_metadata.dart';
import 'package:chatbot_mutiple_mobile/models/outgoing_image.dart';
import 'package:chatbot_mutiple_mobile/repositories/image_library.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';

/// Ảnh JPEG tối thiểu: đoạn JFIF rồi tới dữ liệu ảnh.
const jfif = [0xff, 0xe0, 0, 4, 1, 2];
const scan = [0xff, 0xda, 0, 2, 9, 9, 0xff, 0xd9];
final jpeg = Uint8List.fromList([0xff, 0xd8, ...jfif, ...scan]);
final png = Uint8List.fromList([0x89, 0x50, 0x4e, 0x47, 13, 10, 26, 10]);
final gif = Uint8List.fromList('GIF89a'.codeUnits);
final webp = Uint8List.fromList('RIFF\x01\x02\x03\x04WEBPVP8 '.codeUnits);
final heic = Uint8List.fromList('\x00\x00\x00\x18ftypheic'.codeUnits);

Uint8List sized(int length) => Uint8List(length)..setAll(0, jpeg);

final class TestFile extends Fake implements XFile {
  TestFile(this.bytes, {this.error});
  final Uint8List bytes;
  final Object? error;
  bool wasRead = false;

  @override
  Future<int> length() async => bytes.length;

  @override
  Future<Uint8List> readAsBytes() async {
    wasRead = true;
    if (error case final error?) throw error;
    return bytes;
  }
}

final class TestPicker extends Fake implements ImagePicker {
  List<XFile> files = [];
  Object? error;
  final List<Map<String, Object?>> calls = [];

  @override
  Future<List<XFile>> pickMultiImage({
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    int? limit,
    bool requestFullMetadata = true,
  }) async {
    calls.add({
      'size': (maxWidth, maxHeight),
      'quality': imageQuality,
      'limit': limit,
      'metadata': requestFullMetadata,
    });
    if (error case final error?) throw error;
    return files;
  }

  @override
  Future<XFile?> pickImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    bool requestFullMetadata = true,
  }) async {
    calls.add({
      'source': source,
      'size': (maxWidth, maxHeight),
      'quality': imageQuality,
      'metadata': requestFullMetadata,
    });
    if (error case final error?) throw error;
    return files.firstOrNull;
  }
}

void main() {
  late TestPicker picker;
  late DeviceImageLibrary library;

  setUp(() {
    picker = TestPicker();
    library = DeviceImageLibrary(picker);
  });

  test('nhận loại ảnh theo nội dung', () {
    expect(ImageFormat.detect(jpeg), ImageFormat.jpeg);
    expect(ImageFormat.detect(png), ImageFormat.png);
    expect(ImageFormat.detect(gif), ImageFormat.gif);
    expect(
      ImageFormat.detect(Uint8List.fromList('GIF87a'.codeUnits)),
      ImageFormat.gif,
    );
    expect(ImageFormat.detect(webp), ImageFormat.webp);
    for (final bytes in [
      heic,
      Uint8List(0),
      Uint8List.sublistView(jpeg, 0, 2),
      Uint8List.sublistView(png, 0, 7),
      Uint8List.sublistView(webp, 0, 11),
      Uint8List.fromList('RIFF\x01\x02\x03\x04WAVEfmt '.codeUnits),
      Uint8List.fromList('GIF88a'.codeUnits),
      Uint8List.fromList('%PDF-1.7'.codeUnits),
      Uint8List.fromList('<svg xmlns'.codeUnits),
    ]) {
      expect(ImageFormat.detect(bytes), isNull, reason: '$bytes');
    }
  });

  group('bỏ siêu dữ liệu JPEG', () {
    List<int> segment(int marker, List<int> body) => [
      ...[0xff, marker, (body.length + 2) >> 8, (body.length + 2) & 0xff],
      ...body,
    ];

    /// EXIF có mục GPS và chiều xoay.
    List<int> exif(int orientation, Endian endian) {
      final tiff = ByteData(8 + 2 + 24 + 4)
        ..setUint16(0, endian == Endian.little ? 0x4949 : 0x4d4d)
        ..setUint16(2, 42, endian)
        ..setUint32(4, 8, endian)
        ..setUint16(8, 2, endian)
        ..setUint16(10, 0x8825, endian)
        ..setUint32(18, 0x77777777, endian)
        ..setUint16(22, 0x0112, endian)
        ..setUint16(24, 3, endian)
        ..setUint32(26, 1, endian)
        ..setUint16(30, orientation, endian);
      return segment(0xe1, [
        ...'Exif\x00\x00'.codeUnits,
        ...tiff.buffer.asUint8List(),
      ]);
    }

    Uint8List photo(List<int> metadata) =>
        Uint8List.fromList([0xff, 0xd8, ...jfif, ...metadata, ...scan]);

    test('bỏ EXIF, XMP, IPTC, ghi chú; giữ nguyên phần ảnh', () {
      final source = photo([
        ...exif(1, Endian.big),
        ...segment(0xe1, 'http://ns.adobe.com/xap/1.0/ GPS'.codeUnits),
        ...segment(0xed, [1, 2]),
        ...segment(0xfe, 'nhà riêng'.codeUnits.map((c) => c & 0xff).toList()),
      ]);
      expect(stripJpegMetadata(source), jpeg);
      expect(stripJpegMetadata(jpeg), jpeg);
    });

    test('giữ chiều xoay, bỏ vị trí', () {
      for (final endian in [Endian.big, Endian.little]) {
        final result = stripJpegMetadata(photo(exif(6, endian)))!;
        expect(result.length, jpeg.length + 36);
        expect(result, isNot(contains(0x77)));
        // Đọc lại được đúng chiều xoay nên lọc lần nữa không đổi gì.
        expect(stripJpegMetadata(result), result);
        expect(result.sublist(result.length - scan.length), scan);
      }
    });

    test('tệp cụt hoặc hỏng thì null, không ném lỗi', () {
      final source = photo(exif(6, Endian.little));
      final scanStart = source.length - scan.length;
      for (var length = 2; length < scanStart + 2; length++) {
        expect(
          stripJpegMetadata(Uint8List.sublistView(source, 0, length)),
          isNull,
          reason: '$length',
        );
      }
      // EXIF nói dối về vị trí mục: bỏ qua, ảnh vẫn dùng được.
      final lying = photo(
        segment(0xe1, [
          ...'Exif\x00\x00MM\x00*'.codeUnits,
          ...[0xff, 0xff, 0xff, 0xff],
        ]),
      );
      expect(stripJpegMetadata(lying), jpeg);
    });

    test('áp dụng cho ảnh chọn từ máy', () async {
      picker.files = [
        TestFile(photo(exif(1, Endian.big))),
        TestFile(Uint8List.fromList([0xff, 0xd8, 0xff, 0])),
      ];
      final picked = await library.pick(limit: 3);
      expect(picked.images.single.bytes, jpeg);
      expect(picked.rejected, 1);
    });
  });

  test('thư viện: thu nhỏ, không xin siêu dữ liệu, tên trung tính', () async {
    picker.files = [TestFile(jpeg), TestFile(png)];
    final picked = await library.pick(limit: 3);
    expect(picker.calls.single, {
      'size': (2048.0, 2048.0),
      'quality': 85,
      'limit': 3,
      'metadata': false,
    });
    expect(
      [for (final i in picked.images) (i.filename, i.contentType)],
      [('anh-1.jpg', 'image/jpeg'), ('anh-2.png', 'image/png')],
    );
    expect([for (final i in picked.images) i.bytes], [jpeg, png]);
    expect(picked.rejected, 0);
  });

  test('máy trả quá số cho phép: tự cắt, không đọc phần dư', () async {
    final files = [for (var i = 0; i < 4; i++) TestFile(jpeg)];
    picker.files = files;
    final picked = await library.pick(limit: 1);
    expect(picker.calls.single['limit'], 1);
    expect(picked.images, hasLength(1));
    expect(picked.rejected, 3);
    expect([for (final f in files) f.wasRead], [true, false, false, false]);
  });

  test('bỏ ảnh quá lớn, loại lạ, không đọc được; không tốn chỗ', () async {
    final tooBig = TestFile(sized(OutgoingImage.maxBytes + 1));
    picker.files = [
      TestFile(heic),
      tooBig,
      TestFile(jpeg, error: PlatformException(code: 'x')),
      TestFile(sized(OutgoingImage.maxBytes)),
      TestFile(gif),
    ];
    final picked = await library.pick(limit: 2);
    expect(
      [for (final i in picked.images) i.filename],
      ['anh-1.jpg', 'anh-2.gif'],
    );
    expect(picked.rejected, 3);
    expect(tooBig.wasRead, isFalse);
  });

  test('người dùng bỏ qua, hoặc hết chỗ', () async {
    expect((await library.pick(limit: 3)).images, isEmpty);
    expect((await library.capture()).images, isEmpty);
    picker.calls.clear();
    expect((await library.pick(limit: 0)).images, isEmpty);
    expect(picker.calls, isEmpty);
  });

  test('máy ảnh', () async {
    picker.files = [TestFile(jpeg)];
    final picked = await library.capture();
    expect(picker.calls.single, {
      'source': ImageSource.camera,
      'size': (2048.0, 2048.0),
      'quality': 85,
      'metadata': false,
    });
    expect(picked.images.single.filename, 'anh-1.jpg');

    picker.files = [TestFile(heic)];
    expect((await library.capture()).rejected, 1);
  });

  test('lỗi: từ chối quyền tách khỏi lỗi khác', () async {
    final cases = <Object, ImagePickError>{
      for (final code in [
        'camera_access_denied',
        'camera_access_restricted',
        'photo_access_denied',
      ])
        PlatformException(code: code): ImagePickError.permissionDenied,
      PlatformException(code: 'no_available_camera'):
          ImagePickError.unavailable,
      PlatformException(code: 'already_active'): ImagePickError.unavailable,
      MissingPluginException(): ImagePickError.unavailable,
      StateError('không có máy ảnh'): ImagePickError.unavailable,
    };
    for (final MapEntry(key: error, value: expected) in cases.entries) {
      picker.error = error;
      final failure = throwsA(
        isA<ImagePickException>().having((e) => e.error, 'lỗi', expected),
      );
      await expectLater(library.pick(limit: 3), failure);
      await expectLater(library.capture(), failure);
    }
  });
}
