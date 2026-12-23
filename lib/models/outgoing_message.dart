import '../core/failure.dart';
import 'conversation.dart';
import 'message.dart';
import 'outgoing_attachment.dart';

enum OutgoingStatus { sending, notSent, sent, undelivered }

final class OutgoingMessage {
  const OutgoingMessage({
    required this.clientId,
    required this.sessionId,
    required this.text,
    required this.createdAt,
    this.attachments = const [],
    this.status = OutgoingStatus.sending,
    this.failure,
    this.serverMessage,
    this.deliveryError,
    this.maybeDelivered = false,
    this.after,
  });
  final String clientId;
  final String sessionId;
  final String text;
  final DateTime createdAt;
  final List<OutgoingAttachment> attachments;
  final OutgoingStatus status;
  final AppFailure? failure;
  final Message? serverMessage;
  final String? deliveryError;

  /// Một lần gửi trước không rõ kết quả nên tin có thể đã tới nơi, dù lần gửi
  /// lại sau đó bị từ chối. Khi đó không được soạn lại thành tin mới.
  final bool maybeDelivered;

  /// client_id của tin đính kèm phải tới khách trước tin chữ này.
  final String? after;

  /// Chưa gửi lần nào vì tin [after] không tới được khách.
  bool get isHeldBack =>
      status == OutgoingStatus.notSent && failure == null && after != null;
}

sealed class ThreadEntry {
  const ThreadEntry();
}

final class ServerEntry extends ThreadEntry {
  const ServerEntry(this.message);
  final Message message;
}

final class OutgoingEntry extends ThreadEntry {
  const OutgoingEntry(this.outgoing);
  final OutgoingMessage outgoing;
}

final class NoteEntry extends ThreadEntry {
  const NoteEntry(this.note);
  final ConversationNote note;
}

/// Bản server thắng khi trùng client_id; tin chưa có trên server nằm cuối.
///
/// Tin server giữ nguyên thứ tự. Ghi chú xen theo `createdAt`: đứng trước
/// tin server đầu tiên mới hơn nó, trùng giờ thì đứng sau tin đã có trước.
List<ThreadEntry> mergeThread(
  List<Message> server,
  List<OutgoingMessage> outgoing, {
  List<ConversationNote> notes = const [],
}) {
  final known = {for (final m in server) ?m.clientId};
  final pending = [...notes]
    ..sort((a, b) {
      final byTime = a.createdAt.compareTo(b.createdAt);
      return byTime != 0 ? byTime : a.id.compareTo(b.id);
    });
  final entries = <ThreadEntry>[];
  var next = 0;
  for (final message in server) {
    while (next < pending.length &&
        pending[next].createdAt.isBefore(message.createdAt)) {
      entries.add(NoteEntry(pending[next++]));
    }
    entries.add(ServerEntry(message));
  }
  entries.addAll(pending.skip(next).map(NoteEntry.new));
  entries.addAll([
    for (final o in outgoing)
      if (!known.contains(o.clientId)) OutgoingEntry(o),
  ]);
  return entries;
}
