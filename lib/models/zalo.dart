import '../core/failure.dart';
import 'message.dart';
import 'outgoing_attachment.dart';

/// Trạng thái một lệnh gửi qua Zalo cá nhân.
///
/// [failed] và [cancelled]: chắc chắn chưa đi. [unknown]: có thể đã đi, không
/// bao giờ gửi lại.
enum ZaloSendStatus {
  pending('pending'),
  sending('sending'),
  sent('sent'),
  failed('failed'),
  cancelled('cancelled'),
  unknown('unknown');

  const ZaloSendStatus(this.wire);
  final String wire;

  /// Trạng thái lạ cũng là chưa rõ, để không ai gửi lại nhầm.
  static ZaloSendStatus fromWire(Object? value) =>
      values.firstWhere((e) => e.wire == value, orElse: () => unknown);

  bool get isWaiting => this == pending || this == sending;
}

base class ZaloCommand {
  const ZaloCommand({
    required this.commandId,
    required this.status,
    this.draftId,
    this.fromAi = false,
    this.lastError,
    this.createdAt,
    this.sentAt,
  });

  final String commandId;
  final ZaloSendStatus status;
  final String? draftId;
  final bool fromAi;

  /// Mã lý do của server, không phải câu để hiện.
  final String? lastError;
  final DateTime? createdAt;
  final DateTime? sentAt;
}

/// Lệnh gửi trong trạng thái hội thoại, kèm nội dung.
final class ZaloSend extends ZaloCommand {
  const ZaloSend({
    required super.commandId,
    required super.status,
    required this.text,
    super.draftId,
    super.fromAi,
    super.lastError,
    super.createdAt,
    super.sentAt,
    this.imageCount = 0,
    this.chatMessageId,
  });

  final String text;
  final int imageCount;

  /// Có giá trị khi tin đã vào khung hội thoại.
  final int? chatMessageId;
}

/// Bản nháp chờ duyệt; khách chưa nhận gì.
final class ZaloDraft {
  const ZaloDraft({
    required this.id,
    required this.text,
    required this.revision,
    this.fromAi = true,
    this.intent,
  });

  final String id;

  /// Đúng chữ sẽ gửi khi duyệt.
  final String text;
  final int revision;
  final bool fromAi;
  final String? intent;

  bool sameAs(ZaloDraft other) =>
      id == other.id && text == other.text && revision == other.revision;
}

final class ZaloState {
  const ZaloState({
    required this.maySend,
    required this.sends,
    this.drafts = const [],
    this.humanOwns = false,
    this.mode = '',
    this.attention,
    this.sendBlocked,
    this.complete = true,
  });

  final bool maySend;

  /// 20 lệnh mới nhất, cũ trước.
  final List<ZaloSend> sends;
  final List<ZaloDraft> drafts;
  final bool humanOwns;
  final String mode;
  final String? attention;
  final String? sendBlocked;

  /// false khi có lệnh không đọc được: không dùng để kết luận tin chưa tới.
  final bool complete;
}

enum ZaloOutgoingStatus {
  sending,

  /// Chưa có trả lời dùng được của server.
  notSent,

  /// Server đã nhận lệnh; kết quả nằm ở [ZaloOutgoing.command].
  accepted,
}

/// Tin soạn trên máy này, chờ thấy trong trạng thái hội thoại.
final class ZaloOutgoing {
  const ZaloOutgoing({
    required this.clientId,
    required this.sessionId,
    required this.text,
    required this.createdAt,
    this.images = const [],
    this.knownCommandIds = const {},
    this.status = ZaloOutgoingStatus.sending,
    this.failure,
    this.command,
    this.maybeDelivered = false,
    this.checked = false,
  });

  final String clientId;
  final String sessionId;

  /// Chú thích khi có [images]; lúc đó có thể trống.
  final String text;
  final List<OutgoingAttachment> images;
  final DateTime createdAt;

  /// Lệnh đã thấy trước khi gửi: không thể là của tin này.
  final Set<String> knownCommandIds;
  final ZaloOutgoingStatus status;
  final AppFailure? failure;
  final ZaloCommand? command;

  /// Một lần gửi trước không rõ kết quả nên server có thể đã nhận.
  final bool maybeDelivered;

  /// Đã đọc lại trạng thái sau lần lỗi và không thấy tin này.
  final bool checked;

  bool get isUnsent => status != ZaloOutgoingStatus.accepted;

  /// Không được soạn lại thành tin mới: khách có thể nhận hai lần.
  bool get outcomeUnknown =>
      status == ZaloOutgoingStatus.notSent &&
      (maybeDelivered || failure is! RejectedFailure);

  ZaloOutgoing copyWith({
    required ZaloOutgoingStatus status,
    AppFailure? failure,
    ZaloCommand? command,
    bool? maybeDelivered,
    bool checked = false,
  }) => ZaloOutgoing(
    clientId: clientId,
    sessionId: sessionId,
    text: text,
    images: images,
    createdAt: createdAt,
    knownCommandIds: knownCommandIds,
    status: status,
    failure: failure,
    command: command,
    maybeDelivered: maybeDelivered ?? this.maybeDelivered,
    checked: checked,
  );

  /// Các lệnh có thể là của tin này: của nhân viên, cùng chữ và số ảnh, chưa
  /// biết trước khi gửi. [claimed] cho biết lệnh đã chắc là của tin khác.
  Set<String> candidates({
    required Iterable<ZaloSend> sends,
    required Iterable<Message> messages,
    required bool Function(String commandId) claimed,
  }) {
    final wanted = _normalized(text);
    bool free(String id) => !knownCommandIds.contains(id) && !claimed(id);
    return {
      for (final send in sends)
        if (!send.fromAi &&
            send.imageCount == images.length &&
            free(send.commandId) &&
            _normalized(send.text) == wanted)
          send.commandId,
      for (final message in messages)
        if (message.zaloCommandId case final id?
            when message.messageType == MessageType.agent &&
                free(id) &&
                message.zaloImageCount == images.length &&
                _normalized(message.message ?? '') == wanted)
          id,
    };
  }

  /// Hai tin mà nhìn lệnh trên server thì không phân biệt được.
  bool looksLike(ZaloOutgoing other) =>
      images.length == other.images.length &&
      _normalized(text) == _normalized(other.text);

  static String _normalized(String text) =>
      text.replaceAll('\r\n', '\n').trim();
}
