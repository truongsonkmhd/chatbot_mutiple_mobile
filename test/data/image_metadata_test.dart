import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:chatbot_mutiple_mobile/data/image_format.dart';
import 'package:chatbot_mutiple_mobile/data/image_metadata.dart';
import 'package:flutter_test/flutter_test.dart';

const secret = 'GPS 20.95,107.08';

final png = base64.decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA'
  '60e6kgAAAABJRU5ErkJggg==',
);
final webp = base64.decode('UklGRhoAAABXRUJQVlA4TA0AAAAvAAAAEAcQERGIiP4HAA==');
final gif = base64.decode(
  'R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7',
);

/// Đoạn JPEG có độ dài.
List<int> segment(int marker, List<int> body) => [
  ...[0xff, marker, (body.length + 2) >> 8, (body.length + 2) & 0xff],
  ...body,
];

/// Bảng Huffman: [counts] là số mã dài 1, 2, 3 bit...
List<int> huffman(int id, List<int> counts, List<int> symbols) => segment(
  0xc4,
  [id, ...counts, ...List.filled(16 - counts.length, 0), ...symbols],
);
final quantization = segment(0xdb, [0, ...List.filled(64, 1)]);
final exif = segment(0xe1, 'Exif\x00\x00$secret'.codeUnits);

/// Ảnh xám 16x8, hai khối, có mốc đồng bộ và byte ff00 trong dữ liệu.
final baseline = <int>[
  ...quantization,
  ...segment(0xc0, [8, 0, 8, 0, 16, 1, 1, 0x11, 0]),
  ...huffman(0x00, [1], [0]),
  ...huffman(0x10, [1, 1], [0, 10]),
  ...segment(0xdd, [0, 1]),
  ...segment(0xda, [1, 1, 0, 0, 63, 0]),
  ...[0x5f, 0xfd, 0xff, 0x00, 0xbf, 0xff, 0xd0, 0x3f],
];

/// Ảnh xám 8x8 nén nhiều lượt; giữa hai lượt có bảng mã và EXIF.
final progressive = <int>[
  ...quantization,
  ...segment(0xc2, [8, 0, 8, 0, 8, 1, 1, 0x11, 0]),
  ...huffman(0x00, [1], [0]),
  ...segment(0xda, [1, 1, 0, 0, 0, 0]),
  0x7f,
  ...exif,
  ...huffman(0x10, [1], [0]),
  ...segment(0xda, [1, 1, 0, 1, 63, 0]),
  0x7f,
];

Uint8List jpeg(List<int> body, {List<int> after = const []}) =>
    Uint8List.fromList([0xff, 0xd8, ...body, 0xff, 0xd9, ...after]);

List<int> pngChunk(String type, List<int> body) => [
  ...[0, 0, body.length >> 8, body.length & 0xff],
  ...type.codeUnits,
  ...body,
  ...[0, 0, 0, 0],
];

List<int> webpChunk(String type, List<int> body) => [
  ...type.codeUnits,
  ...[body.length & 0xff, body.length >> 8, 0, 0],
  ...body,
  if (body.length.isOdd) 0,
];

Uint8List riff(List<int> chunks) => Uint8List.fromList([
  ...'RIFF'.codeUnits,
  ...[(chunks.length + 4) & 0xff, (chunks.length + 4) >> 8, 0, 0],
  ...'WEBP'.codeUnits,
  ...chunks,
]);

Uint8List insert(Uint8List bytes, int at, List<int> extra) =>
    Uint8List.fromList([...bytes.take(at), ...extra, ...bytes.skip(at)]);

Uint8List strip(ImageFormat format, Uint8List bytes) {
  final result = stripImageMetadata(format, bytes);
  expect(result, isNotNull);
  expect(latin1.decode(result!), isNot(contains('GPS')));
  expect(ImageFormat.detect(result), format);
  // Lọc lần nữa không đổi gì.
  expect(stripImageMetadata(format, result), result);
  return result;
}

Future<(int, int)> decode(Uint8List bytes) async {
  final codec = await instantiateImageCodec(bytes);
  final image = (await codec.getNextFrame()).image;
  final size = (image.width, image.height);
  image.dispose();
  codec.dispose();
  return size;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('ảnh thật không có siêu dữ liệu: giữ nguyên và vẫn mở được', () async {
    for (final (format, bytes) in [
      (ImageFormat.png, png),
      (ImageFormat.webp, webp),
      (ImageFormat.gif, gif),
    ]) {
      expect(strip(format, bytes), bytes);
      expect(await decode(bytes), (1, 1));
    }
  });

  group('JPEG', () {
    test('một lượt, có ff00 và mốc đồng bộ: nguyên vẹn, mở được', () async {
      final source = jpeg(baseline);
      expect(await decode(source), (16, 8));
      final result = strip(ImageFormat.jpeg, jpeg([...exif, ...baseline]));
      expect(result, source);
    });

    test('nhiều lượt: giữ đủ các lượt, bỏ EXIF nằm giữa', () async {
      final source = jpeg(progressive);
      expect(await decode(source), (8, 8));
      final result = strip(ImageFormat.jpeg, source);
      expect(result.length, source.length - exif.length);
      expect(await decode(result), (8, 8));
    });

    test('cắt mọi thứ sau ảnh đầu tiên', () async {
      for (final body in [baseline, progressive]) {
        final result = strip(
          ImageFormat.jpeg,
          jpeg(body, after: [...jpeg(exif), ...'ftypmp4 $secret'.codeUnits]),
        );
        expect(result, strip(ImageFormat.jpeg, jpeg(body)));
        expect(await decode(result), isNotNull);
      }
    });

    test('bỏ byte đệm, kể cả trước EOI', () async {
      final result = strip(
        ImageFormat.jpeg,
        jpeg([0xff, 0xff, ...exif, 0xff, ...baseline, 0xff, 0xff]),
      );
      expect(result, jpeg(baseline));
    });

    test('mở đầu bằng đoạn lạ: chèn JFIF, vẫn mở được', () async {
      // Bảng Huffman đứng đầu, sau khi EXIF bị bỏ.
      final result = strip(
        ImageFormat.jpeg,
        jpeg([
          ...exif,
          ...huffman(0x01, [1], [0]),
          ...baseline,
        ]),
      );
      expect(result.sublist(0, 4), [0xff, 0xd8, 0xff, 0xe0]);
      expect(latin1.decode(result.sublist(6, 10)), 'JFIF');
      expect(await decode(result), (16, 8));
    });

    test('đoạn phụ: giữ hồ sơ màu, bỏ mục lục nhiều ảnh và đoạn riêng', () {
      final profile = segment(0xe2, 'ICC_PROFILE\x00\x01\x01'.codeUnits);
      final adobe = segment(0xee, 'Adobe'.codeUnits);
      final result = strip(
        ImageFormat.jpeg,
        jpeg([
          ...profile,
          ...segment(0xe2, 'MPF\x00$secret'.codeUnits),
          for (var marker = 0xe3; marker <= 0xed; marker++)
            ...segment(marker, secret.codeUnits),
          ...segment(0xef, secret.codeUnits),
          ...adobe,
          ...baseline,
        ]),
      );
      expect(result, jpeg([...profile, ...adobe, ...baseline]));
    });

    test('cụt ở bất kỳ đâu, thiếu lượt nén, rác giữa các đoạn: null', () {
      final whole = jpeg(progressive);
      for (var length = 3; length < whole.length; length++) {
        expect(
          stripImageMetadata(
            ImageFormat.jpeg,
            Uint8List.sublistView(whole, 0, length),
          ),
          isNull,
          reason: '$length',
        );
      }
      for (final body in [
        quantization,
        [...quantization, 1, 2, ...baseline],
      ]) {
        expect(stripImageMetadata(ImageFormat.jpeg, jpeg(body)), isNull);
      }
    });
  });

  test('PNG: bỏ siêu dữ liệu và phần nối đuôi, giữ khối về màu', () async {
    const afterHeader = 33;
    final gamma = [
      ...[0, 0, 0, 4, ...'gAMA'.codeUnits],
      ...[0, 0, 0xb1, 0x8f, 0x0b, 0xfc, 0x61, 0x05],
    ];
    final source = insert(png, afterHeader, [
      for (final type in ['eXIf', 'tEXt', 'zTXt', 'iTXt', 'tIME', 'prVt'])
        ...pngChunk(type, secret.codeUnits),
      ...gamma,
    ]);
    final result = strip(
      ImageFormat.png,
      Uint8List.fromList([...source, ...secret.codeUnits]),
    );
    expect(result, insert(png, afterHeader, gamma));
    expect(await decode(result), (1, 1));
  });

  test('WebP: bỏ EXIF và XMP, sửa cờ và cỡ', () async {
    final image = webp.sublist(12);
    List<int> header(int flags) =>
        webpChunk('VP8X', [flags, 0, 0, 0, 0, 0, 0, 0, 0, 0]);
    final source = riff([
      ...header(0x1c),
      ...image,
      ...webpChunk('EXIF', '$secret!'.codeUnits),
      ...webpChunk('XMP ', secret.codeUnits),
      ...webpChunk('LA  ', secret.codeUnits),
    ]);
    final result = strip(
      ImageFormat.webp,
      Uint8List.fromList([...source, ...secret.codeUnits]),
    );
    // Cờ độ trong 0x10 còn, EXIF 0x08 và XMP 0x04 tắt.
    expect(result, riff([...header(0x10), ...image]));
    expect(await decode(result), (1, 1));
    expect(
      stripImageMetadata(ImageFormat.webp, riff(webpChunk('EXIF', [1]))),
      isNull,
      reason: 'không có ảnh',
    );
  });

  test('GIF: bỏ ghi chú và XMP, giữ số lần lặp', () async {
    const afterColors = 19;
    final loop = [
      ...[0x21, 0xff, 11, ...'NETSCAPE2.0'.codeUnits],
      ...[3, 1, 0, 0, 0],
    ];
    final source = insert(gif, afterColors, [
      ...[0x21, 0xfe, secret.length, ...secret.codeUnits, 0],
      ...loop,
      ...[0x21, 0xff, 11, ...'XMP DataXMP'.codeUnits],
      ...[secret.length, ...secret.codeUnits, 0],
    ]);
    final result = strip(
      ImageFormat.gif,
      Uint8List.fromList([...source, ...secret.codeUnits]),
    );
    expect(result, insert(gif, afterColors, loop));
    expect(await decode(result), (1, 1));
  });

  test('GIF kết thúc bằng khối mở rộng ngắn vẫn nhận', () async {
    final end = gif.length - 1;
    for (final tail in [
      [0x21, 0xfe, 0],
      [0x21, 0xfe, 2, 72, 105, 0],
    ]) {
      expect(strip(ImageFormat.gif, insert(gif, end, tail)), gif);
    }
    // Khối ứng dụng cụt thì vẫn là hỏng.
    expect(
      stripImageMetadata(
        ImageFormat.gif,
        insert(gif, end, [0x21, 0xff, 1, 65, 0]),
      ),
      isNull,
    );
  });

  test('tệp cụt: không ném lỗi', () {
    for (final (format, bytes) in [
      (ImageFormat.webp, webp),
      (ImageFormat.gif, gif),
    ]) {
      final smallest = format == ImageFormat.webp ? 12 : 6;
      for (var length = smallest; length < bytes.length; length++) {
        expect(
          stripImageMetadata(format, Uint8List.sublistView(bytes, 0, length)),
          isNull,
          reason: '$format $length',
        );
      }
    }
    // Cắt giữa một khối.
    for (final length in [20, 32, 50, png.length - 1]) {
      expect(
        stripImageMetadata(
          ImageFormat.png,
          Uint8List.sublistView(png, 0, length),
        ),
        isNull,
        reason: '$length',
      );
    }
  });
}
