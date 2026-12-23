import 'package:flutter/foundation.dart';

import '../models/message.dart';
import '../models/outgoing_message.dart';

abstract interface class Outbox implements Listenable {
  List<OutgoingMessage> messagesFor(String sessionId);

  /// Sinh client_id đúng một lần, hiện ngay, gửi nền.
  void send(String sessionId, String text);

  /// Số tin sending và notSent của phiên hiện tại, tính mọi hội thoại.
  int get unsentCount;

  /// Chỉ cho notSent; giữ nguyên client_id.
  void retry(String clientId);
  void discard(String clientId);

  /// Gọi sau mỗi detail mới: bỏ các tin đã có trong đó.
  void reconcile(String sessionId, List<Message> serverMessages);
  void dispose();
}
