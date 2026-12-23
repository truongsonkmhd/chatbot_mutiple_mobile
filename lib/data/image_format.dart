import 'dart:typed_data';

/// Loại ảnh gửi được, nhận theo nội dung chứ không theo đuôi tệp.
enum ImageFormat {
  jpeg('image/jpeg', 'jpg'),
  png('image/png', 'png'),
  gif('image/gif', 'gif'),
  webp('image/webp', 'webp');

  const ImageFormat(this.contentType, this.extension);
  final String contentType;
  final String extension;

  /// null khi không phải loại nào ở trên, kể cả HEIC.
  static ImageFormat? detect(Uint8List bytes) {
    bool has(List<int> signature, [int offset = 0]) {
      if (bytes.length < offset + signature.length) return false;
      for (final (index, byte) in signature.indexed) {
        if (bytes[offset + index] != byte) return false;
      }
      return true;
    }

    if (has(const [0xff, 0xd8, 0xff])) return jpeg;
    if (has(const [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a])) return png;
    if (has('GIF87a'.codeUnits) || has('GIF89a'.codeUnits)) return gif;
    if (has('RIFF'.codeUnits) && has('WEBP'.codeUnits, 8)) return webp;
    return null;
  }

  static ImageFormat? fromContentType(String contentType) {
    for (final format in values) {
      if (format.contentType == contentType) return format;
    }
    return null;
  }

  /// Tên gửi đi, không để lộ tên tệp gốc. [number] đếm từ 1.
  String fileName(int number) => 'anh-$number.$extension';
}
