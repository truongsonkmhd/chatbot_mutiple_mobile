import 'dart:typed_data';

/// Bỏ siêu dữ liệu (nơi chụp, máy chụp, giờ chụp, ghi chú) khỏi ảnh JPEG, chỉ
/// giữ chiều xoay để ảnh không bị nằm ngang. Không nén lại ảnh.
///
/// Dừng ở cuối ảnh đầu tiên: máy có thể nối thêm ảnh khác hay video phía sau.
/// null khi cấu trúc tệp hỏng.
Uint8List? stripJpegMetadata(Uint8List jpeg) {
  final kept = BytesBuilder(copy: false);
  var orientation = 1;
  int? firstMarker;
  var hasScan = false;
  var position = 2;
  while (true) {
    if (position >= jpeg.length || jpeg[position] != 0xff) return null;
    // Trước mã đoạn có thể có nhiều byte đệm 0xff.
    while (position < jpeg.length && jpeg[position] == 0xff) {
      position++;
    }
    if (position >= jpeg.length) return null;
    final marker = jpeg[position++];
    if (marker == _endOfImage) break;
    // Mã đứng một mình không được nằm giữa các đoạn.
    if (marker < 0xc0 || marker >= 0xd0 && marker <= 0xd8) return null;
    if (position + 2 > jpeg.length) return null;
    final length = jpeg[position] << 8 | jpeg[position + 1];
    var end = position + length;
    if (length < 2 || end > jpeg.length) return null;
    final body = Uint8List.sublistView(jpeg, position + 2, end);
    if (marker == _app1) orientation = _orientation(body) ?? orientation;
    if (marker == _startOfScan) {
      hasScan = true;
      end = _scanEnd(jpeg, end);
    }
    if (_isNeeded(marker, body)) {
      firstMarker ??= marker;
      kept
        ..add([0xff, marker])
        ..add(Uint8List.sublistView(jpeg, position, end));
    }
    position = end;
  }
  if (!hasScan) return null;
  return (BytesBuilder(copy: false)
        ..add(const [0xff, 0xd8])
        ..add(
          orientation != 1
              ? _orientationSegment(orientation)
              : _openingMarkers.contains(firstMarker)
              ? const []
              : _jfifSegment,
        )
        ..add(kept.takeBytes())
        ..add(const [0xff, _endOfImage]))
      .takeBytes();
}

const _app0 = 0xe0; // JFIF
const _app1 = 0xe1; // EXIF, XMP
const _app2 = 0xe2; // Hồ sơ màu, hoặc mục lục nhiều ảnh
const _app14 = 0xee; // Cách mã hóa màu
const _app15 = 0xef;
const _comment = 0xfe;
const _quantization = 0xdb;
const _startOfScan = 0xda;
const _endOfImage = 0xd9;
const _exifHeader = [0x45, 0x78, 0x69, 0x66, 0, 0];

/// Đoạn mở đầu mà mọi nơi nhận đều coi là JPEG.
const _openingMarkers = {_app0, _app2, _app14, _quantization};

const _jfifSegment = [
  ...[0xff, _app0, 0, 16, 0x4a, 0x46, 0x49, 0x46, 0],
  ...[1, 1, 0, 0, 1, 0, 1, 0, 0],
];

/// Trong các đoạn phụ chỉ giữ thứ ảnh hưởng tới màu.
bool _isNeeded(int marker, Uint8List body) => switch (marker) {
  _app0 || _app14 => true,
  _app2 => _startsWith(body, 'ICC_PROFILE\x00'.codeUnits),
  >= _app1 && <= _app15 || _comment => false,
  _ => true,
};

/// Chỗ hết dữ liệu nén bắt đầu từ [position]: ngay trước mã đoạn kế tiếp.
int _scanEnd(Uint8List jpeg, int position) {
  while (position < jpeg.length) {
    if (jpeg[position] != 0xff) {
      position++;
      continue;
    }
    var next = position + 1;
    while (next < jpeg.length && jpeg[next] == 0xff) {
      next++;
    }
    if (next == jpeg.length) return position;
    final byte = jpeg[next];
    // ff00 là dữ liệu, ffd0-ffd7 là mốc đồng bộ: vẫn trong ảnh.
    if (byte != 0 && (byte < 0xd0 || byte > 0xd7)) return position;
    position = next + 1;
  }
  return position;
}

bool _startsWith(Uint8List bytes, List<int> prefix) {
  if (bytes.length < prefix.length) return false;
  for (final (index, byte) in prefix.indexed) {
    if (bytes[index] != byte) return false;
  }
  return true;
}

/// Chiều xoay 1-8 trong đoạn EXIF; null khi không có.
int? _orientation(Uint8List segment) {
  if (segment.length < 14 || !_startsWith(segment, _exifHeader)) return null;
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
