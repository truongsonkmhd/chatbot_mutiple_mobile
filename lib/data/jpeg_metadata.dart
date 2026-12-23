import 'dart:typed_data';

/// Bỏ siêu dữ liệu (nơi chụp, máy chụp, giờ chụp, ghi chú) khỏi ảnh JPEG, chỉ
/// giữ chiều xoay để ảnh không bị nằm ngang. Không nén lại ảnh.
///
/// null khi cấu trúc tệp hỏng.
Uint8List? stripJpegMetadata(Uint8List jpeg) {
  final kept = BytesBuilder(copy: false);
  var orientation = 1;
  var position = 2;
  while (true) {
    final start = position;
    if (position >= jpeg.length || jpeg[position] != 0xff) return null;
    // Trước mã đoạn có thể có nhiều byte đệm 0xff.
    while (position < jpeg.length && jpeg[position] == 0xff) {
      position++;
    }
    if (position + 2 >= jpeg.length) return null;
    final marker = jpeg[position++];
    if (marker == _startOfScan) {
      kept.add(Uint8List.sublistView(jpeg, start));
      break;
    }
    final length = jpeg[position] << 8 | jpeg[position + 1];
    final end = position + length;
    if (length < 2 || end > jpeg.length) return null;
    if (marker == _app1) {
      orientation =
          _orientation(Uint8List.sublistView(jpeg, position + 2, end)) ??
          orientation;
    } else if (marker != _app13 && marker != _comment) {
      kept.add(Uint8List.sublistView(jpeg, start, end));
    }
    position = end;
  }
  return (BytesBuilder(copy: false)
        ..add(const [0xff, 0xd8])
        ..add(orientation == 1 ? const [] : _orientationSegment(orientation))
        ..add(kept.takeBytes()))
      .takeBytes();
}

const _app1 = 0xe1; // EXIF, XMP
const _app13 = 0xed; // IPTC
const _comment = 0xfe;
const _startOfScan = 0xda;
const _exifHeader = [0x45, 0x78, 0x69, 0x66, 0, 0];

/// Chiều xoay 1-8 trong đoạn EXIF; null khi không có.
int? _orientation(Uint8List segment) {
  if (segment.length < 14) return null;
  for (final (index, byte) in _exifHeader.indexed) {
    if (segment[index] != byte) return null;
  }
  final tiff = ByteData.sublistView(segment, _exifHeader.length);
  final endian = tiff.getUint8(0) == 0x49 ? Endian.little : Endian.big;
  final directory = tiff.getUint32(4, endian);
  if (directory + 2 > tiff.lengthInBytes) return null;
  final count = tiff.getUint16(directory, endian);
  for (var i = 0; i < count; i++) {
    final entry = directory + 2 + i * 12;
    if (entry + 12 > tiff.lengthInBytes) return null;
    if (tiff.getUint16(entry, endian) != 0x0112) continue;
    final value = tiff.getUint16(entry + 8, endian);
    return value >= 1 && value <= 8 ? value : null;
  }
  return null;
}

/// Đoạn EXIF chỉ có đúng một mục: chiều xoay.
List<int> _orientationSegment(int orientation) => [
  ...[0xff, _app1, 0, 34],
  ..._exifHeader,
  ...[0x4d, 0x4d, 0, 0x2a, 0, 0, 0, 8],
  ...[0, 1],
  ...[0x01, 0x12, 0, 3, 0, 0, 0, 1, 0, orientation, 0, 0],
  ...[0, 0, 0, 0],
];
