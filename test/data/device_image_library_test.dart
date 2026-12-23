import 'dart:io';
import 'dart:typed_data';

import 'package:chatbot_mutiple_mobile/data/device_image_library.dart';
import 'package:chatbot_mutiple_mobile/data/image_format.dart';
import 'package:chatbot_mutiple_mobile/data/jpeg_metadata.dart';
import 'package:chatbot_mutiple_mobile/models/outgoing_attachment.dart';
import 'package:chatbot_mutiple_mobile/repositories/image_library.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';

/// Ảnh JPEG tối thiểu: đoạn JFIF rồi tới dữ liệu ảnh.
const jfif = [0xff, 0xe0, 0, 4, 1, 2];
const scan = [0xff, 0xda, 0, 2, 9, 9, 0xff, 0xd9];
final jpeg = Uint8List.fromList([0xff, 0xd8, ...jfif, ...scan]);
final png = Uint8List.fromList([0x89, 0x50, 0x4e, 0x47, 13, 10, 26, 10]);
final gif = Uint8List.fromList([
  ...'GIF89a'.codeUnits,
  ...[1, 0, 1, 0, 0, 0, 0],
  0x3b,
]);
final webp = Uint8List.fromList('RIFF\x01\x02\x03\x04WEBPVP8 '.codeUnits);
final heic = Uint8List.fromList('\x00\x00\x00\x18ftypheic'.codeUnits);

Uint8List sized(int length) => Uint8List(length)..setAll(0, jpeg);

final class TestFile extends Fake implements XFile {
  TestFile(this.bytes, {this.error, this.path = 'anh.jpg'});

  @override
  final String path;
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

  /// Việc trình chọn ảnh làm trên máy trước khi trả kết quả hoặc lỗi.
  void Function()? sideEffect;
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
    sideEffect?.call();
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
    sideEffect?.call();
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
      final scanStart = jpeg.length;
      expect(stripJpegMetadata(source)!.length, greaterThan(scanStart));
      for (var length = 2; length < source.length; length++) {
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
    final tooBig = TestFile(sized(OutgoingAttachment.maxImageBytes + 1));
    picker.files = [
      TestFile(heic),
      tooBig,
      TestFile(jpeg, error: PlatformException(code: 'x')),
      TestFile(sized(OutgoingAttachment.maxImageBytes)),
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

  group('bản sao tạm', () {
    late Directory app;
    late Directory outside;

    setUp(() {
      app = Directory.systemTemp.createTempSync('anh');
      outside = Directory.systemTemp.createTempSync('ngoai');
      for (final name in ['code_cache', 'cache/con', 'cache-khac', 'files']) {
        Directory('${app.path}/$name').createSync(recursive: true);
      }
    });
    tearDown(() {
      app.deleteSync(recursive: true);
      outside.deleteSync(recursive: true);
    });

    TestFile saved(String path, {Uint8List? bytes, Object? error}) {
      File(path).writeAsBytesSync(bytes ?? jpeg);
      return TestFile(bytes ?? jpeg, error: error, path: path);
    }

    /// Chạy như trên máy có thư mục tạm là [temporary].
    Future<PickedImages> pick(List<TestFile> files, String temporary) {
      picker.files = files;
      return IOOverrides.runZoned(
        () => library.pick(limit: 2),
        getSystemTempDirectory: () => Directory('${app.path}/$temporary'),
      );
    }

    test('xóa mọi ảnh, cả ảnh bị loại, đọc lỗi và phần dư', () async {
      final files = [
        saved('${app.path}/cache/scaled_1.jpg'),
        saved('${app.path}/cache/2.heic', bytes: heic),
        saved('${app.path}/cache/3.jpg', error: PlatformException(code: 'x')),
        saved('${app.path}/code_cache/4.jpg'),
        saved('${app.path}/cache/con/5.jpg'),
      ];
      final picked = await pick(files, 'code_cache');
      expect(picked.images, hasLength(2));
      expect(picked.rejected, 3);
      expect(files.last.wasRead, isFalse);
      for (final file in files) {
        expect(File(file.path).existsSync(), isFalse, reason: file.path);
      }
    });

    test('không bao giờ xóa ảnh ngoài thư mục tạm', () async {
      final files = [
        saved('${outside.path}/goc.jpg'),
        saved('${app.path}/files/goc.jpg'),
        saved('${app.path}/cache-khac/goc.jpg'),
        saved('${app.path}/cache/../files/vong.jpg'),
      ];
      await pick(files, 'code_cache');
      // Thư mục tạm không tên code_cache thì `cache` bên cạnh là của ai khác.
      files.add(saved('${app.path}/cache/goc.jpg'));
      await pick([files.last], 'files/tam');
      for (final file in files) {
        expect(File(file.path).existsSync(), isTrue, reason: file.path);
      }
    });

    const oldId = '0a1b2c3d-0000-4000-8000-00000000000a';
    const newId = '0a1b2c3d-0000-4000-8000-00000000000b';
    bool exists(String path) =>
        FileSystemEntity.typeSync('${app.path}/$path', followLinks: false) !=
        FileSystemEntityType.notFound;
    void write(String path) => File('${app.path}/$path')
      ..createSync(recursive: true)
      ..writeAsBytesSync(jpeg);

    test('Android: xóa bản gốc mới chép, cả khi lỗi hoặc máy ảnh', () async {
      write('cache/$oldId/cu.jpg');
      picker.sideEffect = () {
        write('cache/$newId/goc.jpg');
        write('cache/con-moi/x.jpg');
        write('cache/${newId}0/x.jpg');
        write('files/$newId/x.jpg');
      };
      void check() {
        expect(exists('cache/$newId'), isFalse);
        for (final path in [
          'cache/$oldId/cu.jpg',
          'cache/con-moi/x.jpg',
          'cache/${newId}0/x.jpg',
          'files/$newId/x.jpg',
        ]) {
          expect(exists(path), isTrue, reason: path);
        }
      }

      await pick([TestFile(jpeg)], 'code_cache');
      check();
      for (final code in ['invalid_image', 'x']) {
        picker.error = PlatformException(code: code);
        await expectLater(
          pick([], 'code_cache'),
          throwsA(isA<ImagePickException>()),
        );
        check();
      }
      picker.error = null;
      await IOOverrides.runZoned(
        library.capture,
        getSystemTempDirectory: () => Directory('${app.path}/code_cache'),
      );
      check();
    });

    test('Android: ảnh nằm ngay trong thư mục đó vẫn đọc được', () async {
      final path = '${app.path}/cache/$newId/goc.jpg';
      picker.sideEffect = () => write('cache/$newId/goc.jpg');
      picker.files = [XFile(path)];
      final picked = await IOOverrides.runZoned(
        () => library.pick(limit: 1),
        getSystemTempDirectory: () => Directory('${app.path}/code_cache'),
      );
      expect(picked.images.single.bytes, jpeg);
      expect(exists('cache/$newId'), isFalse);
    });

    test('lượt chọn khác đang chạy: không đụng tệp của lượt đó', () async {
      picker
        ..sideEffect = (() => write('cache/$newId/goc.jpg'))
        ..error = PlatformException(code: 'already_active');
      await expectLater(
        pick([], 'code_cache'),
        throwsA(isA<ImagePickException>()),
      );
      expect(exists('cache/$newId/goc.jpg'), isTrue);
    });

    test('liên kết tên UUID: không đi theo', () async {
      File('${outside.path}/goc.jpg').writeAsBytesSync(jpeg);
      void link(String path) {
        final from = '${app.path}/$path';
        if (!Platform.isWindows) return Link(from).createSync(outside.path);
        // Junction: không cần quyền quản trị như liên kết thường.
        Process.runSync('cmd', [
          ...['/c', 'mklink', '/J'],
          for (final path in [from, outside.path]) path.replaceAll('/', r'\'),
        ]);
      }

      picker.sideEffect = () {
        link('cache/$oldId');
        write('cache/$newId/x.jpg');
        link('cache/$newId/trong');
      };
      await pick([], 'code_cache');
      expect(Link('${app.path}/cache/$oldId').existsSync(), isTrue);
      expect(exists('cache/$newId'), isFalse);
      expect(File('${outside.path}/goc.jpg').existsSync(), isTrue);
    });

    test('iOS: lượt chọn hỏng thì xóa đúng tệp mới của trình chọn', () async {
      const serial = '1234-000001A2B3C4D5E6';
      write('tmp/image_picker_${oldId.toUpperCase()}-$serial.jpg');
      final others = [
        'tmp/image_picker_${oldId.toUpperCase()}-$serial.jpg',
        'tmp/image_picker_khac.jpg',
        'tmp/$newId/x.jpg',
        'tmp/khac.jpg',
      ];
      picker
        ..sideEffect = () {
          others.skip(1).forEach(write);
          write('tmp/image_picker_${newId.toUpperCase()}-$serial.jpg');
        }
        ..error = PlatformException(code: 'invalid_image');
      await expectLater(pick([], 'tmp'), throwsA(isA<ImagePickException>()));
      expect(
        exists('tmp/image_picker_${newId.toUpperCase()}-$serial.jpg'),
        isFalse,
      );
      for (final path in others) {
        expect(exists(path), isTrue, reason: path);
      }
    });

    test('không xóa được thì vẫn trả ảnh', () async {
      final picked = await pick([
        TestFile(jpeg, path: '${app.path}/cache/da-mat.jpg'),
        TestFile(jpeg, path: '${app.path}/khong-co/x.jpg'),
      ], 'code_cache');
      expect(picked.images, hasLength(2));
    });
  });

  test('lỗi: từ chối quyền tách khỏi lỗi khác', () async {
    final cases = <Object, ImagePickError>{
      for (final code in [
        'camera_access_denied',
        'camera_access_restricted',
        'photo_access_denied',
      ])
        PlatformException(code: code): ImagePickError.permissionDenied,
      PlatformException(code: 'invalid_image'): ImagePickError.unreadable,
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
