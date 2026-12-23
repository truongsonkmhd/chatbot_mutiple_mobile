import 'package:flutter/foundation.dart';

import '../models/message.dart';
import '../models/outgoing_image.dart';
import '../models/outgoing_message.dart';

abstract interface class Outbox implements Listenable {
  List<OutgoingMessage> messagesFor(String sessionId);

  /// Sinh client_id đúng một lần, hiện ngay, gửi nền.
  /// Bỏ qua khi không có cả chữ lẫn ảnh.
  void send(
    String sessionId,
    String text, {
    List<OutgoingImage> images = const [],
  });

  /// Số tin sending và notSent của phiên hiện tại, tính mọi hội thoại.
  int get unsentCount;

  /// Ảnh của tin đã gửi từ máy này, để soạn lại; rỗng khi không còn giữ.
  List<OutgoingImage> imagesOf(String clientId);

  /// Chỉ cho notSent; giữ nguyên client_id.
  void retry(String clientId);
  void discard(String clientId);

  /// Gọi sau mỗi detail mới: bỏ các tin đã có trong đó.
  void reconcile(String sessionId, List<Message> serverMessages);
  void dispose();
}
