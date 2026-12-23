import '../models/conversation.dart';
import '../models/message.dart';
import '../models/outgoing_attachment.dart';
import '../models/user.dart';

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

  /// Người trong tổ chức, gồm cả mình.
  Future<List<Teammate>> teammates();

  /// Giao hội thoại cho đồng nghiệp. Xong thì mình có thể không xem được nữa.
  ///
  /// Không tự gửi lại. Khi không rõ kết quả thì đọc lại: người nhận đang giữ
  /// là xong; không thấy hội thoại cũng là xong, trừ khi [canViewAll].
  Future<void> reassign(
    String sessionId, {
    required String toUserId,
    required bool canViewAll,
  });

  /// Lưu ghi chú nội bộ rồi trả hội thoại đã có ghi chú đó.
  ///
  /// Không tự gửi lại. Khi không rõ kết quả thì đọc lại và tìm ghi chú của
  /// [currentUserId] cùng nội dung, không nằm trong [knownNoteIds]; không thấy
  /// thì ném lỗi gốc.
  Future<ConversationDetail> addNote(
    String sessionId, {
    required String body,
    required String currentUserId,
    required Set<int> knownNoteIds,
  });
  Future<ReplyResult> sendMessage(
    String sessionId, {
    required String clientId,
    required String text,
    List<OutgoingAttachment> attachments = const [],
  });
}
