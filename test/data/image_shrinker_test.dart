import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:chatbot_mutiple_mobile/data/device_image_library.dart';
import 'package:chatbot_mutiple_mobile/data/image_format.dart';
import 'package:chatbot_mutiple_mobile/data/image_shrinker.dart';
import 'package:chatbot_mutiple_mobile/models/outgoing_attachment.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';

/// Ảnh nhiễu, gần như không nén được: trường hợp nặng nhất.
Future<Uint8List> noise(int width, int height) async {
  final random = Random(7);
  final pixels = Uint8List(width * height * 4);
  for (var i = 0; i < pixels.length; i++) {
    pixels[i] = i % 4 == 3 ? 255 : random.nextInt(256);
  }
  final buffer = await ui.ImmutableBuffer.fromUint8List(pixels);
  final descriptor = ui.ImageDescriptor.raw(
    buffer,
    width: width,
    height: height,
    pixelFormat: ui.PixelFormat.rgba8888,
  );
  final codec = await descriptor.instantiateCodec();
  final image = (await codec.getNextFrame()).image;
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return Uint8List.sublistView(data!);
}

Future<(int, int)> sizeOf(Uint8List bytes) async {
  final descriptor = await ui.ImageDescriptor.encoded(
    await ui.ImmutableBuffer.fromUint8List(bytes),
  );
  return (descriptor.width, descriptor.height);
}

final class _Picker extends Fake implements ImagePicker {
  _Picker(this.files);
  final List<Uint8List> files;
  final List<Object?> calls = [];

  @override
  Future<List<XFile>> pickMultiImage({
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    int? limit,
    bool requestFullMetadata = true,
  }) async {
    calls.add((maxWidth, maxHeight, imageQuality, limit));
    return [
      for (final bytes in files) XFile.fromData(bytes, path: 'anh', name: 'x'),
    ];
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const most = 2 * 1024 * 1024;

  late Uint8List heavy;
  setUpAll(() async => heavy = await noise(1200, 900));

  test('ảnh quá nặng được thu nhỏ vừa mức, giữ tỉ lệ', () async {
    expect(heavy.length, greaterThan(most));
    final small = (await shrinkImage(heavy, maxBytes: most))!;
    expect(small.length, inInclusiveRange(most ~/ 4, most));
    expect(ImageFormat.detect(small), ImageFormat.png);
    final (width, height) = await sizeOf(small);
    expect(width / height, closeTo(1200 / 900, .01));
  });

  test('tệp hỏng: bỏ, không ném lỗi', () async {
    expect(await shrinkImage(Uint8List(3000), maxBytes: 1000), isNull);
  });

  test('chọn ảnh cho Zalo: thu nhỏ ảnh nặng, bỏ thứ không đổi được', () async {
    final broken = Uint8List(most + 100)
      ..setAll(0, [0xff, 0xd8, 0xff, 0xda, 0, 2])
      ..setAll(most + 98, [0xff, 0xd9]);
    final picker = _Picker([
      heavy,
      broken,
      Uint8List(ImageLimits.zalo.maxSourceBytes + 1),
      Uint8List.fromList('GIF89a'.codeUnits),
      Uint8List(0),
    ]);
    final picked = await DeviceImageLibrary(picker)
        .pick(limit: 5, fit: ImageLimits.zalo);
    expect(picker.calls.single, (1600.0, 1600.0, 80, 5));
    final image = picked.images.single;
    expect((image.filename, image.contentType), ('anh-1.png', 'image/png'));
    expect(ImageLimits.zalo.accepts(image), isTrue);
    expect(picked.rejected, 4);
    expect(picked.problems, [
      FileProblem.tooLarge,
      FileProblem.tooLarge,
      FileProblem.wrongType,
      FileProblem.empty,
    ]);
  });

  test('kênh khác vẫn bỏ ảnh quá 5 MB, không tự thu nhỏ', () async {
    final big = Uint8List(OutgoingAttachment.maxImageBytes + 1);
    final picked = await DeviceImageLibrary(_Picker([big])).pick(limit: 1);
    expect(picked.images, isEmpty);
    expect(picked.problems, [FileProblem.tooLarge]);
  });
}
