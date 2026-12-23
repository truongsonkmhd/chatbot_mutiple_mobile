import 'package:flutter/foundation.dart';

import '../models/message.dart';
import '../models/outgoing_attachment.dart';
import '../models/outgoing_message.dart';

abstract interface class Outbox implements Listenable {
  List<OutgoingMessage> messagesFor(String sessionId);

  /// Sinh client_id đúng một lần, hiện ngay, gửi nền.
  /// Bỏ qua khi không có cả chữ lẫn đính kèm.
  ///
  /// [textApart]: có cả hai thì tách thành hai tin, đính kèm trước. Đính kèm
  /// không tới khách thì tin chữ dừng lại chờ người dùng.
  void send(
    String sessionId,
    String text, {
    List<OutgoingAttachment> attachments = const [],
    bool textApart = false,
  });

  /// Số tin sending và notSent của phiên hiện tại, tính mọi hội thoại.
  int get unsentCount;

  /// Đính kèm của tin đã gửi từ máy này, để soạn lại; rỗng khi không còn giữ.
  List<OutgoingAttachment> attachmentsOf(String clientId);

  /// Chỉ cho notSent; giữ nguyên client_id. Hai tin đã tách thì đi cùng nhau
  /// khi tin đính kèm vẫn gửi lại được.
  void retry(String clientId);
  void discard(String clientId);

  /// Gọi sau mỗi detail mới: bỏ các tin đã có trong đó.
  void reconcile(String sessionId, List<Message> serverMessages);
  void dispose();
}
