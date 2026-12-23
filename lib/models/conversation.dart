import 'message.dart';
import 'outgoing_attachment.dart';
import 'user.dart';

enum ConversationStatus {
  open('open'),
  transferred('transferred'),
  closed('closed'),
  unknown('');

  const ConversationStatus(this.wire);
  final String wire;
  static ConversationStatus fromWire(Object? value) =>
      values.firstWhere((e) => e.wire == value, orElse: () => unknown);
}

/// Những gì nhân viên đính kèm được cho khách ở một kênh.
enum AttachmentSupport {
  none,
  images,
  imagesAndFiles;

  /// Kênh lạ thì coi như không nhận.
  static AttachmentSupport of(String channel) => switch (channel) {
    'web' || 'messenger' => imagesAndFiles,
    'instagram' => images,
    _ => none,
  };

  bool accepts(OutgoingAttachment attachment) => switch (this) {
    none => false,
    images => attachment.isImage,
    imagesAndFiles => true,
  };
}

enum ConversationHandler {
  closed,
  me,
  colleague,
  aiPaused,
  waiting,
  ai,
  unknown,
}

final class Customer {
  const Customer({required this.id, this.email, this.fullName, this.phone});
  final String id;
  final String? email;
  final String? fullName;
  final String? phone;
}

final class ConversationAgent {
  const ConversationAgent({
    required this.name,
    required this.aiRepliesEnabled,
    this.id,
    this.displayName,
  });
  final String? id;
  final String name;
  final String? displayName;
  final bool aiRepliesEnabled;

  /// Tên để hiển thị.
  String get label {
    final shown = displayName?.trim() ?? '';
    return shown.isEmpty ? name : shown;
  }
}

/// Ghi chú nội bộ: chỉ đọc, khách không thấy.
final class ConversationNote {
  const ConversationNote({
    required this.id,
    required this.body,
    required this.createdAt,
    this.userId,
    this.userName,
    this.agentName,
  });
  final int id;
  final String body;
  final String? userId;
  final String? userName;

  /// Có giá trị khi trợ lý AI viết ghi chú.
  final String? agentName;
  final DateTime createdAt;
}

abstract base class Conversation {
  const Conversation({
    required this.sessionId,
    required this.customer,
    required this.agent,
    required this.status,
    required this.updatedAt,
    this.channel = 'web',
    this.groupId,
    this.userId,
    this.userName,
    this.handedOverAt,
    this.channelPageId,
    this.channelPageName,
    this.channelAiEnabled,
    this.title,
    this.sentimentLabel,
    this.snoozedUntil,
    this.aiPausedUntil,
    this.importedAt,
  });

  final String sessionId;
  final Customer customer;
  final ConversationAgent agent;
  final ConversationStatus status;
  final DateTime updatedAt;
  final String channel;
  final String? groupId;

  /// Người đang giữ hội thoại.
  final String? userId;
  final String? userName;
  final DateTime? handedOverAt;
  final String? channelPageId;
  final String? channelPageName;
  final bool? channelAiEnabled;
  final String? title;
  final String? sentimentLabel;
  final DateTime? snoozedUntil;
  final DateTime? aiPausedUntil;
  final DateTime? importedAt;

  /// AI tạm dừng tới khi có người bấm trả lại (server dùng năm 9999).
  bool get aiPauseHasNoEnd => (aiPausedUntil?.toUtc().year ?? 0) >= 9999;

  bool get isReadOnlyChannel => channel == 'zalo_personal';
  AttachmentSupport get attachmentSupport => AttachmentSupport.of(channel);

  /// Kênh gửi đính kèm và chữ thành hai tin riêng.
  bool get sendsTextApart => channel == 'messenger' || channel == 'instagram';
  bool get aiAvailable =>
      agent.id != null && agent.aiRepliesEnabled && channelAiEnabled != false;

  ConversationHandler handlerFor(String myUserId, DateTime now) {
    if (status == ConversationStatus.closed) return ConversationHandler.closed;
    if (status == ConversationStatus.unknown) {
      return ConversationHandler.unknown;
    }
    if (userId != null) {
      return userId == myUserId
          ? ConversationHandler.me
          : ConversationHandler.colleague;
    }
    if (aiPausedUntil?.isAfter(now) ?? false) {
      return ConversationHandler.aiPaused;
    }
    if (status == ConversationStatus.transferred ||
        groupId != null ||
        !aiAvailable) {
      return ConversationHandler.waiting;
    }
    return ConversationHandler.ai;
  }
}

final class ConversationSummary extends Conversation {
  const ConversationSummary({
    required super.sessionId,
    required super.customer,
    required super.agent,
    required super.status,
    required super.updatedAt,
    required this.messageCount,
    this.lastMessage,
    super.channel,
    super.groupId,
    super.userId,
    super.userName,
    super.handedOverAt,
    super.channelPageId,
    super.channelPageName,
    super.channelAiEnabled,
    super.title,
    super.sentimentLabel,
    super.snoozedUntil,
    super.aiPausedUntil,
    super.importedAt,
  });
  final int messageCount;
  final String? lastMessage;
}

final class ConversationDetail extends Conversation {
  const ConversationDetail({
    required super.sessionId,
    required super.customer,
    required super.agent,
    required super.status,
    required super.updatedAt,
    required this.createdAt,
    required this.messages,
    this.notes = const [],
    this.channelAccountId,
    this.transferReason,
    this.transferDescription,
    super.channel,
    super.groupId,
    super.userId,
    super.userName,
    super.handedOverAt,
    super.channelPageId,
    super.channelPageName,
    super.channelAiEnabled,
    super.title,
    super.sentimentLabel,
    super.snoozedUntil,
    super.aiPausedUntil,
    super.importedAt,
  });
  final DateTime createdAt;

  /// Cũ trước, đúng thứ tự server.
  final List<Message> messages;
  final List<ConversationNote> notes;
  final String? channelAccountId;
  final String? transferReason;
  final String? transferDescription;
}

/// Chỉ để ẩn/hiện nút. Server vẫn là nơi quyết định.
final class ConversationActions {
  const ConversationActions({
    required this.takeOver,
    required this.reply,
    required this.release,
    required this.close,
    required this.reopen,
    required this.assign,
  });

  /// [zaloReady]: kênh Zalo cá nhân đang dùng được trên server.
  factory ConversationActions.of(
    Conversation c,
    AppUser user,
    DateTime now, {
    bool zaloReady = false,
  }) {
    final handler = c.handlerFor(user.id, now);
    final allowed =
        user.canManageChats &&
        (zaloReady || !c.isReadOnlyChannel) &&
        handler != ConversationHandler.unknown;
    final closed = handler == ConversationHandler.closed;
    final mine = handler == ConversationHandler.me;
    final mayRelease =
        mine ||
        handler == ConversationHandler.waiting ||
        handler == ConversationHandler.aiPaused ||
        (handler == ConversationHandler.colleague && user.canManageAllChats);
    return ConversationActions(
      takeOver: allowed && !closed && c.userId == null,
      reply: allowed && mine,
      release: allowed && c.aiAvailable && mayRelease,
      close: allowed && mine,
      reopen: allowed && closed,
      // Zalo cá nhân cũng giao được: chỉ đổi người giữ, không gửi gì.
      assign:
          user.canManageChats &&
          !closed &&
          handler != ConversationHandler.unknown &&
          (mine || c.userId == null || user.canManageAllChats),
    );
  }

  final bool takeOver;
  final bool reply;
  final bool release;
  final bool close;
  final bool reopen;
  final bool assign;
}

enum InboxView {
  mine('mine'),
  mentions('mentions'),
  waiting('waiting'),
  open('open'),
  ai('ai'),
  resolvedByAi('resolved_by_ai'),
  closed('closed'),
  negative('negative'),
  snoozed('snoozed');

  const InboxView(this.wire);
  final String wire;
}

enum InboxSort {
  newest('newest'),
  waitingLongest('waiting_longest');

  const InboxSort(this.wire);
  final String wire;
}

final class InboxQuery {
  const InboxQuery({
    this.view = InboxView.waiting,
    this.sort = InboxSort.waitingLongest,
    this.search = '',
    this.channel,
  });
  final InboxView view;
  final InboxSort sort;
  final String search;
  final String? channel;
}

final class InboxCounts {
  const InboxCounts({
    required this.open,
    required this.waitingForHuman,
    required this.assignedToMe,
    required this.aiHandling,
    required this.negative,
    required this.resolvedByAiToday,
    required this.mentions,
    required this.snoozed,
    this.channels = const {},
  });
  final int open;
  final int waitingForHuman;
  final int assignedToMe;
  final int aiHandling;
  final int negative;
  final int resolvedByAiToday;
  final int mentions;
  final int snoozed;
  final Map<String, int> channels;
}
