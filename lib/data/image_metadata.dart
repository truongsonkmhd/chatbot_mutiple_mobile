import 'dart:typed_data';

import 'image_format.dart';
import 'jpeg_metadata.dart';

/// Bỏ nơi chụp, giờ chụp, ghi chú và mọi thứ nối sau ảnh; không nén lại ảnh.
///
/// null khi cấu trúc tệp hỏng.
Uint8List? stripImageMetadata(ImageFormat format, Uint8List bytes) =>
    switch (format) {
      ImageFormat.jpeg => stripJpegMetadata(bytes),
      ImageFormat.png => _stripPng(bytes),
      ImageFormat.gif => _stripGif(bytes),
      ImageFormat.webp => _stripWebp(bytes),
    };

/// Khối phụ của PNG cần để hiện đúng màu, độ trong và chuyển động.
const _pngExtras = {
  ...{'tRNS', 'gAMA', 'cHRM', 'sRGB', 'iCCP', 'cICP', 'mDCV', 'cLLI'},
  ...{'sBIT', 'bKGD', 'pHYs', 'acTL', 'fcTL', 'fdAT'},
};

Uint8List? _stripPng(Uint8List png) {
  final data = ByteData.sublistView(png);
  final kept = BytesBuilder(copy: false)..add(Uint8List.sublistView(png, 0, 8));
  var position = 8;
  // Mỗi khối: cỡ, tên, nội dung, mã kiểm.
  while (position + 8 <= png.length) {
    final end = position + 12 + data.getUint32(position);
    if (end > png.length) return null;
    final type = _name(png, position + 4);
    // Chữ đầu viết hoa là khối bắt buộc.
    if (png[position + 4] & 0x20 == 0 || _pngExtras.contains(type)) {
      kept.add(Uint8List.sublistView(png, position, end));
    }
    if (type == 'IEND') return kept.takeBytes();
    position = end;
  }
  // Mẩu cuối quá ngắn để là một khối, không chứa được siêu dữ liệu.
  return (kept..add(Uint8List.sublistView(png, position))).takeBytes();
}

const _webpChunks = {'VP8X', 'VP8 ', 'VP8L', 'ALPH', 'ANIM', 'ANMF', 'ICCP'};

Uint8List? _stripWebp(Uint8List webp) {
  final data = ByteData.sublistView(webp);
  final riffEnd = 8 + data.getUint32(4, Endian.little);
  if (riffEnd > webp.length) return null;
  final kept = BytesBuilder()..add(Uint8List.sublistView(webp, 0, 12));
  var hasImage = false;
  var position = 12;
  while (position < riffEnd) {
    if (position + 8 > riffEnd) return null;
    final end = position + 8 + data.getUint32(position + 4, Endian.little);
    if (end > riffEnd) return null;
    final type = _name(webp, position);
    if (_webpChunks.contains(type)) {
      final chunk = webp.sublist(position, end);
      if (type == 'VP8X') {
        if (chunk.length < 18) return null;
        // Tắt cờ báo có EXIF và XMP.
        chunk[8] &= ~0x0c;
      }
      hasImage |= const {'VP8 ', 'VP8L', 'ANMF'}.contains(type);
      kept.add(chunk);
      if (chunk.length.isOdd) kept.addByte(0);
    }
    // Khối cỡ lẻ có thêm một byte đệm.
    position = end + (end - position) % 2;
  }
  if (!hasImage) return null;
  final result = kept.takeBytes();
  ByteData.sublistView(result).setUint32(4, result.length - 8, Endian.little);
  return result;
}

Uint8List? _stripGif(Uint8List gif) {
  if (gif.length < 13) return null;
  final kept = BytesBuilder(copy: false);
  var position = 13 + _gifColors(gif[10]);
  if (position > gif.length) return null;
  kept.add(Uint8List.sublistView(gif, 0, position));
  while (position < gif.length) {
    final start = position;
    var needed = true;
    switch (gif[position]) {
      case 0x3b: // Hết ảnh
        return (kept..addByte(0x3b)).takeBytes();
      case 0x2c: // Khung hình
        if (position + 10 > gif.length) return null;
        position += 11 + _gifColors(gif[position + 9]);
      case 0x21: // Phần mở rộng
        if (position + 2 > gif.length) return null;
        final label = gif[position + 1];
        if (label == 0xff && position + 14 > gif.length) return null;
        needed = switch (label) {
          0xfe => false,
          // Của ứng dụng: chỉ giữ số lần lặp.
          0xff => const {
            'NETSCAPE',
            'ANIMEXTS',
          }.contains(String.fromCharCodes(gif, position + 3, position + 11)),
          _ => true,
        };
        position += 2;
      default:
        return null;
    }
    // Các mẩu dữ liệu, mẩu rỗng là hết.
    while (true) {
      if (position >= gif.length) return null;
      final size = gif[position];
      position += 1 + size;
      if (size == 0) break;
    }
    if (needed) kept.add(Uint8List.sublistView(gif, start, position));
  }
  return null;
}

/// Cỡ bảng màu theo byte cờ.
int _gifColors(int flags) => flags & 0x80 == 0 ? 0 : 3 * (2 << (flags & 7));

String _name(Uint8List bytes, int offset) =>
    String.fromCharCodes(bytes, offset, offset + 4);
