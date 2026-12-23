import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../models/outgoing_attachment.dart';
import 'image_format.dart';

typedef _Reply = ({
  String text,
  String clientId,
  List<OutgoingAttachment> attachments,
});

/// Từ cỡ này mã hóa ở isolate riêng để giao diện không khựng.
const _isolateThreshold = 128 * 1024;

/// Thân JSON của một tin trả lời.
///
/// Ảnh được đặt lại tên theo thứ tự; tệp giữ tên để khách nhận ra.
Future<Uint8List> encodeReply({
  required String text,
  required String clientId,
  required List<OutgoingAttachment> attachments,
}) async {
  final reply = (text: text, clientId: clientId, attachments: attachments);
  final size = attachments.fold(0, (sum, file) => sum + file.bytes.length);
  return size < _isolateThreshold ? _encode(reply) : compute(_encode, reply);
}

Uint8List _encode(_Reply reply) {
  var photos = 0;
  return utf8.encode(
    jsonEncode({
      'message': reply.text,
      'client_id': reply.clientId,
      'files': [
        for (final file in reply.attachments)
          {
            'content': base64Encode(file.bytes),
            'filename': file.isImage
                ? (ImageFormat.fromContentType(file.contentType) ??
                          ImageFormat.jpeg)
                      .fileName(++photos)
                : file.filename,
            'content_type': file.contentType,
            'size': file.bytes.length,
          },
      ],
    }),
  );
}
