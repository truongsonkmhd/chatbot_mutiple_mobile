import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

/// Thu nhỏ ảnh tới khi vừa [maxBytes] rồi trả về dạng PNG, loại duy nhất
/// Flutter tự mã hóa được. null khi không đọc được hoặc không vừa nổi.
///
/// Chỉ dùng khi trình chọn ảnh đã nén mà vẫn quá nặng: ảnh chụp ở dạng PNG
/// nặng hơn JPEG nhiều.
Future<Uint8List?> shrinkImage(Uint8List bytes, {required int maxBytes}) async {
  // Dung lượng gần tỉ lệ với diện tích.
  var scale = _margin * sqrt(maxBytes / bytes.length);
  try {
    for (var attempt = 0; attempt < _attempts; attempt++) {
      final png = await _encode(bytes, min(scale, 1));
      if (png == null) return null;
      if (png.length <= maxBytes) return png;
      scale = min(scale, 1) * _margin * sqrt(maxBytes / png.length);
    }
  } catch (_) {
    // Tệp hỏng hoặc máy không giải mã được.
  }
  return null;
}

const _attempts = 4;
const _margin = .9;

Future<Uint8List?> _encode(Uint8List bytes, double scale) async {
  final codec = await ui.instantiateImageCodecWithSize(
    await ui.ImmutableBuffer.fromUint8List(bytes),
    // Chỉ đặt một cạnh thì cạnh kia tự theo tỉ lệ.
    getTargetSize: (width, _) =>
        ui.TargetImageSize(width: max(1, (width * scale).floor())),
  );
  try {
    final image = (await codec.getNextFrame()).image;
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      return data == null ? null : Uint8List.sublistView(data);
    } finally {
      image.dispose();
    }
  } finally {
    codec.dispose();
  }
}
