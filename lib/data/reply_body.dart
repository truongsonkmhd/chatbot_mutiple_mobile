import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../models/outgoing_image.dart';
import 'image_format.dart';

typedef _Reply = ({String text, String clientId, List<OutgoingImage> images});

/// Từ cỡ này mã hóa ở isolate riêng để giao diện không khựng.
const _isolateThreshold = 128 * 1024;

/// Thân JSON của một tin trả lời.
Future<Uint8List> encodeReply({
  required String text,
  required String clientId,
  required List<OutgoingImage> images,
}) async {
  final reply = (text: text, clientId: clientId, images: images);
  final size = images.fold(0, (sum, image) => sum + image.bytes.length);
  return size < _isolateThreshold ? _encode(reply) : compute(_encode, reply);
}

Uint8List _encode(_Reply reply) => utf8.encode(
  jsonEncode({
    'message': reply.text,
    'client_id': reply.clientId,
    'files': [
      for (final (index, image) in reply.images.indexed)
        {
          'content': base64Encode(image.bytes),
          'filename':
              (ImageFormat.fromContentType(image.contentType) ??
                      ImageFormat.jpeg)
                  .fileName(index + 1),
          'content_type': image.contentType,
          'size': image.bytes.length,
        },
    ],
  }),
);
