import 'package:flutter/foundation.dart';

import '../models/message.dart';
import '../models/outgoing_attachment.dart';
import '../models/zalo.dart';

/// Phần riêng của Zalo cá nhân. Tiếp nhận, trả lại, đóng, giao vẫn dùng lệnh
/// chung của hội thoại. Kênh tắt thì mọi lệnh ném `NotFoundFailure`.
abstract interface class ZaloRepository {
  Future<ZaloState> fetchState(String sessionId);

  /// Trả lệnh gửi, chưa chắc đã tới khách. Cùng [clientId] trong cùng hội
  /// thoại thì nhận lại lệnh cũ, không gửi lần hai, kể cả khi nội dung khác.
  Future<ZaloCommand> sendMessage(
    String sessionId, {
    required String clientId,
    required String text,
    List<OutgoingAttachment> images = const [],
  });

  /// Gửi nháp với đúng [text].
  Future<ZaloCommand> approveDraft(String draftId, {required String text});
  Future<void> discardDraft(String draftId);
}

/// Tin Zalo đang gửi, sống cùng app như `Outbox` nên rời màn vẫn gửi tiếp.
abstract interface class ZaloOutbox implements Listenable {
  List<ZaloOutgoing> messagesFor(String sessionId);

  /// Số tin server chưa nhận của phiên hiện tại, tính mọi hội thoại.
  int get unsentCount;

  /// Lệnh do máy này gửi trong phiên hiện tại.
  bool isMine(String commandId);

  /// Ảnh của lệnh do máy này gửi, để soạn lại khi không tới khách. Rỗng khi
  /// không còn giữ.
  List<OutgoingAttachment> imagesOf(String commandId);

  /// Sinh client_id đúng một lần rồi gửi nền. [knownCommandIds] là các lệnh đã
  /// thấy, để đối chiếu khi mất phản hồi.
  void send(
    String sessionId,
    String text, {
    List<OutgoingAttachment> images = const [],
    required Set<String> knownCommandIds,
  });

  /// Chỉ cho tin chưa gửi; giữ nguyên client_id.
  void retry(String clientId);
  void discard(String clientId);

  /// Bỏ các tin đã thấy trên server. [settled] là các tin đã có kết quả lỗi
  /// trước khi hỏi trạng thái: không thấy thì đánh dấu đã kiểm.
  void reconcile(
    String sessionId, {
    required List<ZaloSend> sends,
    required List<Message> messages,
    Set<String> settled = const {},
  });
  void dispose();
}

final class ZaloChannel {
  const ZaloChannel({required this.repository, required this.outbox});
  final ZaloRepository repository;
  final ZaloOutbox outbox;
}
