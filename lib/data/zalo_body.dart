import 'dart:convert';
import 'dart:typed_data';

import '../models/outgoing_attachment.dart';
import 'heavy_work.dart';
import 'image_format.dart';

typedef _ZaloMessage = ({
  String text,
  String clientId,
  List<OutgoingAttachment> images,
});

/// Thân JSON của một tin Zalo có ảnh, mã hóa ở isolate riêng.
Future<Uint8List> encodeZaloMessage({
  required String text,
  required String clientId,
  required List<OutgoingAttachment> images,
}) => runBySize(_encode, (
  text: text,
  clientId: clientId,
  images: images,
), size: images.fold(0, (sum, image) => sum + image.bytes.length));

Uint8List _encode(_ZaloMessage message) => utf8.encode(
  jsonEncode({
    'text': message.text,
    'client_id': message.clientId,
    'images': [
      for (final (index, image) in message.images.indexed)
        {
          'content': base64Encode(image.bytes),
          'filename':
              (ImageFormat.fromContentType(image.contentType) ??
                      ImageFormat.jpeg)
                  .fileName(index + 1),
          'content_type': image.contentType,
        },
    ],
  }),
);
