import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';

import '../models/outgoing_attachment.dart';

const _channel = MethodChannel('chatbotmulti/documents');

/// Mở trình chọn tệp Android qua phần Kotlin của app. Chưa đọc tệp nào.
Future<List<XFile>> openAndroidDocuments(List<String> mimeTypes) async {
  final chosen = await _channel.invokeListMethod<Map<Object?, Object?>>(
    'open',
    mimeTypes,
  );
  return [
    for (final file in chosen ?? const <Map<Object?, Object?>>[])
      _AndroidDocument(
        file['uri']! as String,
        file['name']! as String,
        file['size'] as int?,
      ),
  ];
}

/// Tệp nằm ở app khác nên không có đường dẫn.
final class _AndroidDocument extends XFile {
  _AndroidDocument(this._uri, this.name, this._size) : super('');

  final String _uri;
  final int? _size;

  @override
  final String name;

  /// Cỡ nơi giữ tệp khai. Không khai, hoặc khai 0 vì chưa tải về, thì trả 1 để
  /// người gọi đọc thử và xét số byte thật.
  @override
  Future<int> length() async => switch (_size) {
    final size? when size > 0 => size,
    _ => 1,
  };

  /// Dừng ở một byte quá mức cho phép: đủ để biết là quá lớn.
  @override
  Future<Uint8List> readAsBytes() async {
    final bytes = await _channel.invokeMethod<Uint8List>('read', {
      'uri': _uri,
      'limit': OutgoingAttachment.maxFileBytes + 1,
    });
    return bytes!;
  }
}
