import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../app/strings.dart';
import '../../core/clock.dart';
import '../../core/failure.dart';
import '../../core/poller.dart';
import '../../models/conversation.dart';
import '../../models/message.dart';
import '../../models/outgoing_attachment.dart';
import '../../models/outgoing_message.dart';
import '../../models/user.dart';
import '../../repositories/auth_repository.dart';
import '../../repositories/conversation_repository.dart';
import '../../repositories/outbox.dart';
import '../../repositories/zalo_repository.dart';
import '../common/failure_text.dart';
import 'zalo_thread_controller.dart';

enum ThreadAction { takeOver, release, close, reopen, assign }

typedef ActionResult = ({bool succeeded, String message});

/// [unsure]: server có thể đã lưu. [error] null mà chưa lưu: không gửi gì, hoặc
/// phiên đã đổi.
typedef NoteResult = ({bool saved, bool unsure, String? error});

/// [attempt] tăng mỗi lần phải tải lại ảnh, để widget bỏ kết quả lỗi cũ.
typedef ThreadImage = ({Uri url, int attempt, bool reloading});

class ConversationViewModel extends ChangeNotifier {
  ConversationViewModel({
    required this.sessionId,
    required this._auth,
    required this._conversations,
    required this._outbox,
    required this._clock,
    this.onNotice,
    ZaloChannel? zalo,
  }) {
    _poller = Poller(
      interval: pollInterval,
      clock: _clock,
      load: _load,
      onData: _onData,
      onError: _onError,
    );
    _outgoing = _outbox.messagesFor(sessionId);
    _outbox.addListener(_onOutboxChanged);
    _auth.addListener(_notify);
    if (zalo != null) {
      _zalo = ZaloThreadController(
        sessionId: sessionId,
        channel: zalo,
        auth: _auth,
        clock: _clock,
        pollInterval: pollInterval,
        onSendTrouble: reload,
      )..addListener(_notify);
    }
  }

  static const pollInterval = Duration(seconds: 5);

  final String sessionId;

  /// Báo việc xảy ra ngoài thao tác của người dùng.
  final ValueChanged<String>? onNotice;

  final AuthRepository _auth;
  final ConversationRepository _conversations;
  final Outbox _outbox;
  final Clock _clock;
  late final Poller<ConversationDetail> _poller;
  ZaloThreadController? _zalo;

  /// Mốc của lượt tải đang chạy, xem [ZaloThreadController.mark].
  int _zaloMark = 0;
  bool _disposed = false;
  bool _visible = true;

  /// Còn nợ một lượt tải: chưa bắt đầu, hoặc bị dừng giữa chừng.
  bool _due = true;

  ConversationDetail? _detail;
  String? _fingerprint;
  DateTime? _loadedAt;
  AppFailure? _failure;
  ThreadAction? _running;
  bool _savingNote = false;
  List<OutgoingMessage> _outgoing = const [];
  Set<String> _rejected = const {};

  /// Đã báo lý do bị từ chối đóng; lượt tải kế không báo mất quyền giữ nữa.
  bool _holderNoticeMuted = false;

  /// Người nhận của lần giao chưa rõ kết quả, tới lượt tải kế.
  Teammate? _unsureAssignee;

  /// Link ký đổi theo từng lượt poll; giữ link đầu để ảnh không nháy.
  final Map<int, ThreadImage> _images = {};

  ConversationDetail? get detail => _detail;
  DateTime? get loadedAt => _loadedAt;
  DateTime get now => _clock.now();

  /// Lỗi của lượt tải gần nhất; [detail] có thể vẫn còn dữ liệu cũ.
  AppFailure? get failure => _failure;

  /// Không còn, hoặc không được xem.
  bool get gone => switch (_failure) {
    ForbiddenFailure() || NotFoundFailure() || BadRequestFailure() => true,
    _ => false,
  };

  /// Lần giao chưa rõ kết quả hoá ra đã xong: mình không còn được xem.
  Teammate? get handedOverTo =>
      _failure is NotFoundFailure && !(user?.canViewAllChats ?? false)
      ? _unsureAssignee
      : null;

  /// Khác null khi đây là hội thoại Zalo cá nhân và app có phần gửi Zalo.
  ZaloThreadController? get zalo =>
      (_detail?.isReadOnlyChannel ?? false) ? _zalo : null;

  /// Duyệt hoặc bỏ nháp được khi chưa ai giữ hoặc mình đang giữ.
  bool get canHandleDrafts {
    final detail = _detail;
    final user = this.user;
    return detail != null &&
        user != null &&
        user.canManageChats &&
        detail.status != ConversationStatus.closed &&
        (detail.userId == null || detail.userId == user.id);
  }

  /// Lời nhắc riêng của kênh trên banner.
  String? get channelNote {
    final detail = _detail;
    final user = this.user;
    if (detail == null || user == null || !detail.isReadOnlyChannel) {
      return null;
    }
    final zalo = _zalo;
    if (zalo == null) return AppStrings.bannerZaloPersonal;
    return zalo.note(
      holding: actions.reply,
      aiAnswers: detail.handlerFor(user.id, now) == ConversationHandler.ai,
      agent: detail.agentLabel,
    );
  }

  /// Thao tác đang chờ server; khác null thì mọi nút đều khoá.
  ThreadAction? get running => _running;

  AppUser? get user => switch (_auth.state) {
    SignedIn(:final user) => user,
    _ => null,
  };

  ConversationActions get actions => switch ((_detail, user)) {
    (final detail?, final user?) => ConversationActions.of(
      detail,
      user,
      now,
      zaloReady: zalo?.available ?? false,
    ),
    _ => const ConversationActions(
      takeOver: false,
      reply: false,
      release: false,
      close: false,
      reopen: false,
      assign: false,
    ),
  };

  /// Không cần đang giữ, viết được cả khi đã đóng.
  bool get canWriteNote => _detail != null && (user?.canManageChats ?? false);

  List<ThreadEntry> get entries => mergeThread(
    _detail?.messages ?? const [],
    _outgoing,
    notes: _detail?.notes ?? const [],
  );

  ThreadImage image(Attachment attachment) =>
      _images[attachment.id] ??
      (url: attachment.fileUrl, attempt: 0, reloading: false);

  /// Link mới nhất server đã trả, cho lần mở ảnh mới.
  Uri latestUrl(Attachment attachment) {
    for (final message in _detail?.messages ?? const <Message>[]) {
      for (final current in message.attachments) {
        if (current.id == attachment.id) return current.fileUrl;
      }
    }
    return attachment.fileUrl;
  }

  /// Vì sao chưa làm được [action]; null là làm được.
  ///
  /// Thôi giữ hội thoại khi còn tin chưa gửi thì tin đó không gửi được nữa.
  String? blockedReason(ThreadAction action) {
    if (action == ThreadAction.takeOver || action == ThreadAction.reopen) {
      return null;
    }
    final unsent = _outgoing.where(
      (message) =>
          message.status == OutgoingStatus.sending ||
          message.status == OutgoingStatus.notSent,
    );
    final count = unsent.length + (zalo?.unsentCount ?? 0);
    return count == 0 ? null : AppStrings.errorUnsent(count);
  }

  void start() => _syncPolling();

  /// App ra nền.
  void hide() {
    _visible = false;
    _syncPolling();
  }

  /// App hiện lại: tải ngay.
  void show() {
    _visible = true;
    reload();
  }

  /// Bỏ lượt đang chạy (có thể đã cũ) và tải lại ngay.
  void reload() {
    if (_disposed) return;
    _poller.stop();
    _due = true;
    _zalo?.reload();
    _syncPolling();
  }

  void retry() {
    _failure = null;
    reload();
    _notify();
  }

  /// Tải lại chi tiết để lấy link ảnh mới.
  void reloadImage(Attachment attachment) {
    final image = this.image(attachment);
    _images[attachment.id] = (
      url: image.url,
      attempt: image.attempt,
      reloading: true,
    );
    reload();
    _notify();
  }

  /// true nếu tin đã vào hàng gửi.
  bool send(String text, {List<OutgoingAttachment> attachments = const []}) {
    final trimmed = text.trim();
    final detail = _detail;
    if (_disposed ||
        detail == null ||
        _running != null ||
        !actions.reply ||
        // Zalo cá nhân đi đường riêng, xem [sendZalo].
        detail.isReadOnlyChannel ||
        (trimmed.isEmpty && attachments.isEmpty) ||
        attachments.length > OutgoingAttachment.maxPerMessage ||
        !attachments.every(detail.attachmentSupport.accepts) ||
        trimmed.runes.length > AppStrings.messageMaxLength) {
      return false;
    }
    _outbox.send(
      sessionId,
      trimmed,
      attachments: attachments,
      textApart: detail.sendsTextApart,
    );
    return true;
  }

  /// true nếu tin Zalo cá nhân đã vào hàng gửi.
  bool sendZalo(String text) =>
      !_disposed &&
      _running == null &&
      actions.reply &&
      (zalo?.send(text) ?? false);

  void resend(OutgoingMessage message) {
    if (_running == null) _outbox.retry(message.clientId);
  }

  /// Chỉ bỏ tin chưa gửi; tin vừa gửi xong trong lúc hỏi lại thì giữ.
  void discard(OutgoingMessage message) {
    final waiting = _outgoing.any(
      (current) =>
          current.clientId == message.clientId &&
          current.status == OutgoingStatus.notSent,
    );
    if (waiting) _outbox.discard(message.clientId);
  }

  /// Người giao được, người đang trực đứng trước.
  Future<List<Teammate>> assignableTeammates() async {
    final all = await _conversations.teammates();
    final excluded = {user?.id, _detail?.userId};
    final others = all.where((teammate) => !excluded.contains(teammate.id));
    return [
      ...others.where((teammate) => teammate.isOnline),
      ...others.where((teammate) => !teammate.isOnline),
    ];
  }

  /// null khi không có gì để báo. [assignee] chỉ dùng cho
  /// [ThreadAction.assign]; giao xong thì màn này khoá luôn, chờ đóng.
  Future<ActionResult?> perform(
    ThreadAction action, {
    Teammate? assignee,
  }) async {
    assert((action == ThreadAction.assign) == (assignee != null));
    final before = _detail;
    final user = this.user;
    if (_disposed || _running != null || before == null || user == null) {
      return null;
    }
    if (blockedReason(action) case final reason?) {
      return (succeeded: false, message: reason);
    }
    _running = action;
    _syncPolling();
    _notify();
    var handedOver = false;
    try {
      if (assignee != null) {
        await _conversations.reassign(
          sessionId,
          toUserId: assignee.id,
          canViewAll: user.canViewAllChats,
        );
        handedOver = true;
        return (succeeded: true, message: AppStrings.assigned(assignee.label));
      }
      final after = await switch (action) {
        ThreadAction.takeOver => _conversations.takeOver(
          sessionId,
          currentUserId: user.id,
        ),
        ThreadAction.release => _conversations.release(sessionId),
        ThreadAction.close => _conversations.close(
          sessionId,
          requestRating: before.channel == 'web',
        ),
        ThreadAction.reopen => _conversations.reopen(
          sessionId,
          currentUserId: user.id,
        ),
        ThreadAction.assign => throw StateError('Thiếu người nhận'),
      };
      if (!_disposed) _accept(after);
      return (succeeded: true, message: _successText(action, before));
    } on SessionChangedFailure {
      return null;
    } catch (error) {
      _due = true;
      _holderNoticeMuted =
          error is ForbiddenFailure &&
          (action == ThreadAction.close || action == ThreadAction.assign);
      if (error is! AppFailure || error.outcomeUnknown) {
        _unsureAssignee = assignee;
      }
      return (succeeded: false, message: _failureText(action, error));
    } finally {
      // Tải lại lúc này chỉ ra 404, vì hội thoại đã thuộc người khác.
      if (!handedOver) _running = null;
      _zalo?.reload();
      _syncPolling();
      _notify();
    }
  }

  int get newestNoteId => (_detail?.notes ?? const <ConversationNote>[]).fold(
    0,
    (newest, note) => note.id > newest ? note.id : newest,
  );

  /// Hội thoại đã có ghi chú của mình đúng nội dung này, mới hơn [afterId].
  bool hasMyNote(String text, {required int afterId}) {
    final body = text.trim();
    final myId = user?.id;
    return (_detail?.notes ?? const <ConversationNote>[]).any(
      (note) =>
          note.id > afterId &&
          note.userId == myId &&
          note.agentName == null &&
          note.body.trim() == body,
    );
  }

  /// Lưu ghi chú nội bộ. Không đi qua hàng gửi cho khách.
  ///
  /// [unsureAfter] khác null: lần lưu trước chưa rõ kết quả, nên đọc lại hội
  /// thoại trước. Đã có ghi chú đó thì không lưu lần hai, không đọc được thì
  /// chưa lưu.
  Future<NoteResult> saveNote(String text, {int? unsureAfter}) async {
    final body = text.trim();
    final user = this.user;
    if (_disposed ||
        _savingNote ||
        user == null ||
        body.isEmpty ||
        body.runes.length > AppStrings.noteMaxLength) {
      return (saved: false, unsure: false, error: null);
    }
    if (_detail == null) {
      return (saved: false, unsure: false, error: AppStrings.conversationGone);
    }
    _savingNote = true;
    // Bỏ lượt tải đang bay: nó có thể chưa có ghi chú này.
    _syncPolling();
    try {
      if (unsureAfter != null) {
        final fresh = await _conversations.fetch(sessionId);
        if (_disposed) return (saved: false, unsure: true, error: null);
        _onData(fresh);
        if (hasMyNote(body, afterId: unsureAfter)) {
          return (saved: true, unsure: false, error: null);
        }
      }
      final after = await _conversations.addNote(
        sessionId,
        body: body,
        currentUserId: user.id,
        knownNoteIds: {
          for (final note in _detail?.notes ?? const <ConversationNote>[])
            note.id,
        },
      );
      // Như một lượt tải: vẫn báo nếu vừa mất quyền giữ.
      if (!_disposed) _onData(after);
      return (saved: true, unsure: false, error: null);
    } on SessionChangedFailure {
      return (saved: false, unsure: true, error: null);
    } catch (error) {
      _due = true;
      return (
        saved: false,
        unsure: error is! AppFailure || error.outcomeUnknown,
        error: _noteFailureText(error),
      );
    } finally {
      _savingNote = false;
      _syncPolling();
      _notify();
    }
  }

  static String _noteFailureText(Object error) => switch (error) {
    ForbiddenFailure() => AppStrings.errorNoteForbidden,
    NotFoundFailure() => AppStrings.conversationGone,
    AppFailure(outcomeUnknown: false) => failureText(error),
    // Lỗi lạ cũng có thể xảy ra sau khi server đã lưu.
    _ => AppStrings.noteOutcomeUnknown,
  };

  static String _successText(ThreadAction action, Conversation before) =>
      switch (action) {
        ThreadAction.takeOver => AppStrings.takenOver,
        ThreadAction.release => AppStrings.released(before.agentLabel),
        ThreadAction.close => AppStrings.closed,
        ThreadAction.reopen => AppStrings.reopened,
        ThreadAction.assign => AppStrings.errorUnknown,
      };

  // Repository đã đối chiếu 400/409 với server: tới đây là chưa đạt thật.
  static String _failureText(ThreadAction action, Object error) => switch ((
    action,
    error,
  )) {
    (ThreadAction.takeOver, ConflictFailure()) => AppStrings.errorTaken,
    (ThreadAction.close, ForbiddenFailure()) => AppStrings.errorCloseNotHolder,
    (ThreadAction.close, _) => AppStrings.errorCloseFailed,
    (
      ThreadAction.release,
      final RejectedFailure failure &&
          (BadRequestFailure() || ConflictFailure()),
    ) =>
      vietnameseDetail(failure) ?? AppStrings.errorReleaseFailed,
    (
      ThreadAction.reopen,
      final RejectedFailure failure &&
          (BadRequestFailure() || ConflictFailure()),
    ) =>
      vietnameseDetail(failure) ?? AppStrings.errorReopenFailed,
    (ThreadAction.assign, ForbiddenFailure()) =>
      AppStrings.errorAssignForbidden,
    (ThreadAction.assign, NotFoundFailure()) => AppStrings.errorAssignNotFound,
    (ThreadAction.assign, final BadRequestFailure failure) =>
      vietnameseDetail(failure) ?? AppStrings.errorAlreadyClosed,
    // Lỗi lạ cũng có thể xảy ra sau khi server đã giao.
    (ThreadAction.assign, final failure)
        when failure is! AppFailure || failure.outcomeUnknown =>
      AppStrings.assignOutcomeUnknown,
    (_, final AppFailure failure) => failureText(failure),
    _ => AppStrings.errorUnknown,
  };

  void _syncPolling() {
    if (_disposed) return;
    if (_visible && _running == null && !_savingNote) {
      _poller.start(immediately: _due);
    } else {
      _poller.stop();
    }
    _syncZalo();
  }

  void _syncZalo() {
    if (zalo case final zalo?) {
      zalo.setActive(_visible && _running == null);
    } else {
      _zalo?.setActive(false);
    }
  }

  Future<ConversationDetail> _load() {
    _due = true;
    _zaloMark = _zalo?.mark ?? 0;
    return _conversations.fetch(sessionId);
  }

  void _onData(ConversationDetail data) {
    final before = _detail;
    final recovered = _failure != null;
    final imagesChanged = _images.values.any((image) => image.reloading);
    final fingerprint = _fingerprint;
    _accept(data);
    if (recovered || imagesChanged || fingerprint != _fingerprint) _notify();

    final muted = _holderNoticeMuted;
    _holderNoticeMuted = false;
    final assignee = _unsureAssignee;
    _unsureAssignee = null;
    if (assignee != null && data.userId == assignee.id) {
      onNotice?.call(AppStrings.assigned(assignee.label));
      return;
    }
    final myId = user?.id;
    if (!muted &&
        before?.userId == myId &&
        data.userId != myId &&
        myId != null &&
        data.status != ConversationStatus.closed) {
      onNotice?.call(AppStrings.errorNotHolder);
    }
  }

  void _accept(ConversationDetail data) {
    _due = false;
    _detail = data;
    _loadedAt = now;
    _failure = null;
    _fingerprint = _fingerprintOf(data);
    for (final message in data.messages) {
      for (final attachment in message.attachments) {
        final image = _images[attachment.id];
        if (image != null && !image.reloading) continue;
        _images[attachment.id] = (
          url: attachment.fileUrl,
          attempt: image == null ? 0 : image.attempt + 1,
          reloading: false,
        );
      }
    }
    _outbox.reconcile(sessionId, data.messages);
    if (zalo case final zalo?) {
      zalo.onDetail(data, mark: _zaloMark);
      _syncZalo();
    }
  }

  void _onError(Object error) {
    _due = false;
    if (error is SessionChangedFailure) return;
    final failure = error is AppFailure
        ? error
        : const UnexpectedResponseFailure();
    var changed = failure.runtimeType != _failure.runtimeType;
    _failure = failure;
    for (final MapEntry(:key, value: image) in _images.entries.toList()) {
      if (!image.reloading) continue;
      _images[key] = (url: image.url, attempt: image.attempt, reloading: false);
      changed = true;
    }
    if (gone) {
      // Hỏi lại mỗi 5 giây cũng vô ích; app hiện lại thì thử một lần.
      _poller.stop();
      _detail = null;
      _fingerprint = null;
      _images.clear();
      _syncZalo();
    }
    if (changed) _notify();
  }

  void _onOutboxChanged() {
    if (_disposed) return;
    final outgoing = _outbox.messagesFor(sessionId);
    if (listEquals(outgoing, _outgoing)) return;
    _outgoing = outgoing;
    final rejected = {
      for (final message in outgoing)
        if (message.failure
            case ForbiddenFailure() || ConflictFailure() || NotFoundFailure())
          message.clientId,
    };
    // Bị từ chối vì hội thoại đã đổi trạng thái: tải lại để thấy lý do.
    final refused = !_rejected.containsAll(rejected);
    _rejected = rejected;
    if (refused) reload();
    _notify();
  }

  /// Mọi thứ có hiện trên màn, trừ link ảnh vì link ký đổi mỗi lượt.
  String _fingerprintOf(ConversationDetail c) {
    final now = this.now;
    final handler = c.handlerFor(user?.id ?? '', now);
    return [
      handler,
      if (handler == ConversationHandler.waiting)
        AppStrings.minutesSince(c.handedOverAt ?? c.updatedAt, now),
      c.customer.fullName,
      c.customer.email,
      c.customer.phone,
      c.agent.id,
      c.agent.label,
      c.agent.aiRepliesEnabled,
      c.channel,
      c.channelPageName,
      c.channelAiEnabled,
      c.title,
      c.userName,
      c.handedOverAt,
      c.aiPausedUntil,
      c.transferReason,
      c.transferDescription,
      for (final note in c.notes) ...[
        note.id,
        note.body,
        note.userName,
        note.agentName,
        note.createdAt,
      ],
      for (final m in c.messages) ...[
        m.id,
        m.clientId,
        m.messageType,
        m.message,
        m.createdAt,
        m.attributes,
        m.channelStatus,
        m.agentName,
        m.userId,
        m.userName,
        for (final a in m.attachments) ...[
          a.id,
          a.filename,
          a.contentType,
          a.fileSize,
          a.caption,
        ],
        for (final p in m.products) ...[p.title, p.price],
      ],
    ].join('\u0000');
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _poller.dispose();
    _zalo?.dispose();
    _outbox.removeListener(_onOutboxChanged);
    _auth.removeListener(_notify);
    super.dispose();
  }
}

extension ConversationNames on Conversation {
  String get customerLabel => AppStrings.customerName(customer);
  String get agentLabel {
    final label = agent.label.trim();
    return label.isEmpty ? AppStrings.aiAgent : label;
  }
}
