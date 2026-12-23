import 'dart:typed_data';

const _zip = [0x50, 0x4b, 0x03, 0x04];
const _ole = [0xd0, 0xcf, 0x11, 0xe0, 0xa1, 0xb1, 0x1a, 0xe1];

/// Loại tệp tài liệu gửi được, nhận theo đuôi tên tệp.
enum DocumentFormat {
  pdf('application/pdf', 'com.adobe.pdf', [0x25, 0x50, 0x44, 0x46, 0x2d]),
  doc('application/msword', 'com.microsoft.word.doc', _ole),
  docx(
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'org.openxmlformats.wordprocessingml.document',
    _zip,
  ),
  xls('application/vnd.ms-excel', 'com.microsoft.excel.xls', _ole),
  xlsx(
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'org.openxmlformats.spreadsheetml.sheet',
    _zip,
  ),
  txt('text/plain', 'public.plain-text', []),
  csv('text/csv', 'public.comma-separated-values-text', []);

  const DocumentFormat(this.contentType, this.appleType, this._signature);

  final String contentType;

  /// Tên loại trong trình chọn tệp của iOS.
  final String appleType;

  /// Các byte đầu tệp; rỗng khi loại này không có dấu nhận.
  final List<int> _signature;

  /// null khi đuôi không gửi được.
  static DocumentFormat? ofName(String filename) {
    final dot = filename.lastIndexOf('.');
    return dot < 0
        ? null
        : values.asNameMap()[filename.substring(dot + 1).trim().toLowerCase()];
  }

  bool matches(Uint8List bytes) {
    if (bytes.length < _signature.length) return false;
    for (final (index, byte) in _signature.indexed) {
      if (bytes[index] != byte) return false;
    }
    return true;
  }

  /// Tên gửi cho khách: giữ tên gốc và đuôi, bỏ ký tự không an toàn.
  String safeName(String filename) {
    final extension = '.$name';
    final dot = filename.lastIndexOf('.');
    final base = cleanName(
      dot < 0 ? filename : filename.substring(0, dot),
      maxLength: maxNameLength - extension.length,
    );
    return '${base.isEmpty ? 'tep' : base}$extension';
  }

  static const maxNameLength = 120;

  /// Bỏ dấu phân cách đường dẫn, ký tự điều khiển và ký tự đảo chiều chữ.
  static String cleanName(String text, {int maxLength = maxNameLength}) =>
      String.fromCharCodes(
        text.replaceAll(_unsafe, '').trim().runes.take(maxLength),
      ).trim();

  static final _unsafe = RegExp(
    r'[/\\\u0000-\u001f\u007f-\u009f\u200e\u200f\u2028-\u202e\u2066-\u2069]',
  );
}
