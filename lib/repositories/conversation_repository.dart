import '../models/conversation.dart';
import '../models/message.dart';
import '../models/outgoing_image.dart';

/// Bốn thao tác đổi trạng thái tự đối chiếu bằng GET detail khi kết quả
/// không rõ hoặc bị 400/409. Vẫn không đạt thì ném lỗi gốc.
abstract interface class ConversationRepository {
  Future<ConversationDetail> fetch(String sessionId);
  Future<ConversationDetail> takeOver(
    String sessionId, {
    required String currentUserId,
  });
  Future<ConversationDetail> release(String sessionId);
  Future<ConversationDetail> close(
    String sessionId, {
    bool requestRating = true,
  });
  Future<ConversationDetail> reopen(
    String sessionId, {
    required String currentUserId,
  });
  Future<ReplyResult> sendMessage(
    String sessionId, {
    required String clientId,
    required String text,
    List<OutgoingImage> images = const [],
  });
}
