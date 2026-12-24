import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../app/strings.dart';
import '../../app/zalo_strings.dart';
import '../../core/clock.dart';
import '../../core/failure.dart';
import '../../core/poller.dart';
import '../../models/conversation.dart';
import '../../models/message.dart';
import '../../models/outgoing_attachment.dart';
import '../../models/zalo.dart';
import '../../repositories/auth_repository.dart';
import '../../repositories/zalo_repository.dart';
import '../common/failure_text.dart';

enum ZaloAccess {
  loading,
  ready,

  /// Lượt tải gần nhất lỗi: chưa biết còn gửi được không.
  failed,

  /// Kênh tắt, hoặc hội thoại không còn thuộc kênh.
  off,
  forbidden,
}

/// Trạng thái Zalo của hội thoại đang mở: nháp, tin đang gửi và có gửi được
/// không. `ConversationViewModel` điều khiển nhịp tải.
class ZaloThreadController extends ChangeNotifier {
  ZaloThreadController({
    required this.sessionId,
    required ZaloChannel channel,
    required this._auth,
    required Clock clock,
    required Duration pollInterval,
    required this.onSendTrouble,
  }) : _repository = channel.repository,
       _outbox = channel.outbox {
    _poller = Poller(
      interval: pollInterval,
      clock: clock,
      load: _load,
      onData: _onLoaded,
      onError: _onError,
    );
    _outgoing = _outbox.messagesFor(sessionId);
    _outbox.addListener(_onOutboxChanged);
  }

  final String sessionId;

  /// Có tin vừa gửi không xong: cần tải lại cả hội thoại.
  final VoidCallback onSendTrouble;

  final ZaloRepository _repository;
  final ZaloOutbox _outbox;
  final AuthRepository _auth;
  late final Poller<({ZaloState state, Set<String> settled})> _poller;

  bool _disposed = false;
  bool _active = false;
  bool _due = true;
  ZaloAccess _access = ZaloAccess.loading;
  ZaloState? _state;
  String _fingerprint = '';
  List<ZaloOutgoing> _outgoing = const [];
  List<Message> _messages = const [];
  DateTime? _startedAt;
  String? _workingDraft;

  /// Số lượt đã tải được trạng thái, để biết hội thoại hay trạng thái mới hơn.
  int _loads = 0;

  /// Lượt đầu tiên thấy lệnh đã vào khung hội thoại.
  final Map<String, int> _joinedAt = {};
  int _detailMark = 0;

  ZaloAccess get access => _access;

  /// false thì cả hội thoại chỉ xem.
  bool get available =>
      _access != ZaloAccess.off && _access != ZaloAccess.forbidden;
  bool get canSend => _access == ZaloAccess.ready && (_state?.maySend ?? false);

  /// Vì sao ô soạn đang khoá; null khi gửi được.
  String? get lockReason => switch (_access) {
    ZaloAccess.loading => ZaloStrings.loading,
    ZaloAccess.failed => ZaloStrings.loadFailed,
    ZaloAccess.off => ZaloStrings.off,
    ZaloAccess.forbidden => AppStrings.bannerViewOnly,
    ZaloAccess.ready => canSend ? null : ZaloStrings.blocked(_blockedCode),
  };

  String? get _blockedCode => _state?.sendBlocked;

  /// Lời nhắc trên banner. [holding]: ô soạn đang hiện và tự nói lý do khoá.
  String? note({
    required bool holding,
    required bool aiAnswers,
    required String agent,
  }) {
    final state = _state;
    if (_access != ZaloAccess.ready || state == null) {
      return holding && available ? null : lockReason;
    }
    // Banner đã nói hội thoại đóng hoặc đồng nghiệp đang giữ.
    final obvious =
        _blockedCode == 'chat_closed' || _blockedCode == 'not_the_holder';
    final lines = [
      if (aiAnswers && !state.humanOwns && state.mode != 'auto')
        ZaloStrings.draftsOnly(agent),
      ?ZaloStrings.attention(state.attention),
      if (!holding && !canSend && !obvious) ?lockReason,
    ];
    return lines.isEmpty ? null : lines.join('\n');
  }

  List<ZaloDraft> get drafts =>
      _access == ZaloAccess.ready ? _state?.drafts ?? const [] : const [];

  /// Nháp đang duyệt hoặc đang bỏ.
  String? get workingDraft => _workingDraft;

  Set<String> get _inThread => {
    for (final message in _messages) ?message.zaloCommandId,
  };

  bool isMine(String commandId) => _outbox.isMine(commandId);

  /// Ảnh của lệnh do máy này gửi, rỗng khi không còn giữ.
  List<OutgoingAttachment> imagesOf(String commandId) =>
      _outbox.imagesOf(commandId);

  /// Tin của máy này mà trạng thái chưa cho thấy.
  List<ZaloOutgoing> get outgoing {
    final joined = _inThread;
    return [
      for (final message in _outgoing)
        if (message.status != ZaloOutgoingStatus.sending ||
            !_candidates(message).any(joined.contains))
          message,
    ];
  }

  /// Lệnh server đang có mà khung hội thoại chưa có tin, cũ trước.
  List<ZaloSend> get sends {
    final hidden = {
      ..._inThread,
      // Phản hồi còn đang bay mà trạng thái đã thấy lệnh: chỉ hiện một.
      for (final message in _outgoing)
        if (message.status == ZaloOutgoingStatus.sending)
          ?_candidates(message).firstOrNull,
    };
    return [
      for (final send in _state?.sends ?? const <ZaloSend>[])
        if (!hidden.contains(send.commandId) && !_belongsElsewhere(send)) send,
    ];
  }

  Set<String> _candidates(ZaloOutgoing message) => message.candidates(
    sends: _state?.sends ?? const [],
    messages: _messages,
    claimed: _outbox.isMine,
  );

  /// Đã thành tin nhưng không nằm trong hội thoại này: của lần trò chuyện
  /// trước. Phải chờ một lượt tải hội thoại bắt đầu sau khi biết điều đó.
  bool _belongsElsewhere(ZaloSend send) {
    if (send.status != ZaloSendStatus.sent || send.chatMessageId == null) {
      return false;
    }
    final startedAt = _startedAt;
    final createdAt = send.createdAt;
    if (startedAt != null &&
        createdAt != null &&
        createdAt.isBefore(startedAt)) {
      return true;
    }
    final joinedAt = _joinedAt[send.commandId];
    return joinedAt != null && joinedAt <= _detailMark;
  }

  /// Tin server chưa nhận: thôi giữ hội thoại lúc này là mất tin.
  int get unsentCount => _outgoing.where((m) => m.isUnsent).length;

  /// Tin server đã nhận nhưng chưa tới khách.
  int get waitingCount =>
      sends.where((send) => send.status.isWaiting).length +
      _outgoing.where((m) => m.command?.status.isWaiting ?? false).length;

  // Tải

  /// [active] false khi app ẩn hoặc đang chờ một thao tác.
  void setActive(bool active) {
    if (_disposed) return;
    if (!_canManage) {
      _poller.stop();
      _active = false;
      _setAccess(ZaloAccess.forbidden);
      return;
    }
    if (active == _active) return;
    _active = active;
    if (active) {
      _poller.start(immediately: _due);
    } else {
      _poller.stop();
    }
  }

  bool get _canManage => switch (_auth.state) {
    SignedIn(:final user) => user.canManageChats,
    _ => false,
  };

  /// Bỏ lượt đang chạy và tải lại ngay, hoặc ngay khi hoạt động trở lại.
  void reload() {
    if (_disposed) return;
    _due = true;
    if (!_active) return;
    _poller
      ..stop()
      ..start();
  }

  /// Gọi trước khi tải hội thoại, rồi đưa lại cho [onDetail].
  int get mark => _loads;

  void onDetail(ConversationDetail detail, {int mark = 0}) {
    if (_disposed) return;
    final before = [for (final send in sends) send.commandId];
    _messages = detail.messages;
    _startedAt = detail.createdAt;
    if (mark > _detailMark) _detailMark = mark;
    _reconcile();
    final after = [for (final send in sends) send.commandId];
    if (!listEquals(before, after)) _notify();
  }

  Future<({ZaloState state, Set<String> settled})> _load() async {
    _due = true;
    final settled = {
      for (final message in _outgoing)
        if (message.status == ZaloOutgoingStatus.notSent) message.clientId,
    };
    return (state: await _repository.fetchState(sessionId), settled: settled);
  }

  void _onLoaded(({ZaloState state, Set<String> settled}) loaded) {
    _due = false;
    _accept(loaded.state, settled: loaded.settled);
  }

  void _accept(ZaloState state, {Set<String> settled = const {}}) {
    _loads++;
    for (final send in state.sends) {
      if (send.status == ZaloSendStatus.sent && send.chatMessageId != null) {
        _joinedAt.putIfAbsent(send.commandId, () => _loads);
      }
    }
    final fingerprint = _fingerprintOf(state);
    final changed = fingerprint != _fingerprint || _access != ZaloAccess.ready;
    _state = state;
    _fingerprint = fingerprint;
    _access = ZaloAccess.ready;
    _reconcile(settled: state.complete ? settled : const {});
    if (changed) _notify();
  }

  void _onError(Object error) {
    _due = false;
    if (error is SessionChangedFailure) return;
    final access = switch (error) {
      NotFoundFailure() => ZaloAccess.off,
      ForbiddenFailure() => ZaloAccess.forbidden,
      _ => ZaloAccess.failed,
    };
    if (access != ZaloAccess.failed) {
      _state = null;
      _fingerprint = '';
    }
    _setAccess(access);
  }

  void _setAccess(ZaloAccess access) {
    if (_access == access) return;
    _access = access;
    _notify();
  }

  void _reconcile({Set<String> settled = const {}}) => _outbox.reconcile(
    sessionId,
    sends: _state?.sends ?? const [],
    messages: _messages,
    settled: settled,
  );

  static String _fingerprintOf(ZaloState state) => [
    state.maySend,
    state.sendBlocked,
    state.attention,
    state.mode,
    state.humanOwns,
    for (final draft in state.drafts) ...[
      draft.id,
      draft.revision,
      draft.text,
      draft.intent,
    ],
    for (final send in state.sends) ...[
      send.commandId,
      send.status,
      send.lastError,
      send.text,
      send.imageCount,
      send.chatMessageId,
    ],
  ].join('\u0000');

  // Gửi

  /// true nếu tin đã vào hàng gửi.
  bool send(String text, {List<OutgoingAttachment> images = const []}) {
    final trimmed = text.trim();
    if (_disposed ||
        !canSend ||
        (trimmed.isEmpty && images.isEmpty) ||
        images.length > ImageLimits.zalo.maxCount ||
        !images.every(ImageLimits.zalo.accepts) ||
        trimmed.runes.length > AppStrings.messageMaxLength) {
      return false;
    }
    _outbox.send(
      sessionId,
      trimmed,
      images: images,
      knownCommandIds: {
        for (final send in _state?.sends ?? const <ZaloSend>[]) send.commandId,
        ..._inThread,
      },
    );
    return true;
  }

  void resend(ZaloOutgoing message) {
    if (canSend) _outbox.retry(message.clientId);
  }

  /// Chỉ bỏ tin chưa gửi; tin vừa gửi xong trong lúc hỏi lại thì giữ.
  void discard(ZaloOutgoing message) {
    final waiting = _outgoing.any(
      (current) =>
          current.clientId == message.clientId &&
          current.status == ZaloOutgoingStatus.notSent,
    );
    if (waiting) _outbox.discard(message.clientId);
  }

  void _onOutboxChanged() {
    if (_disposed) return;
    final before = {
      for (final message in _outgoing)
        if (message.status == ZaloOutgoingStatus.notSent) message.clientId,
    };
    final outgoing = _outbox.messagesFor(sessionId);
    if (listEquals(outgoing, _outgoing)) return;
    _outgoing = outgoing;
    final trouble = outgoing.any(
      (message) =>
          message.status == ZaloOutgoingStatus.notSent &&
          !before.contains(message.clientId),
    );
    if (trouble) onSendTrouble();
    _notify();
  }

  // Nháp

  /// Gửi đúng bản [shown] người dùng đã xem. Trả câu để báo, null khi không có
  /// gì để báo. Nháp đổi trong lúc hỏi thì không gửi.
  Future<String?> approve(ZaloDraft shown) => _onDraft(shown, () async {
    final epoch = _auth.epoch;
    final before = await _repository.fetchState(sessionId);
    if (_auth.epoch != epoch) return null;
    if (!_disposed) _accept(before);
    if (!before.maySend) return ZaloStrings.blocked(before.sendBlocked);
    final current = before.drafts.where((d) => d.id == shown.id).firstOrNull;
    if (current == null) return ZaloStrings.draftGone;
    if (!current.sameAs(shown)) return ZaloStrings.draftChanged;
    final ZaloCommand command;
    try {
      command = await _repository.approveDraft(shown.id, text: shown.text);
    } on SessionChangedFailure {
      return null;
    } catch (error) {
      if (error is AppFailure && !error.outcomeUnknown) rethrow;
      return _checkApproved(shown);
    }
    if (!_disposed) _showApproved(shown, command);
    return _approvedText(command.status);
  });

  /// Mất phản hồi: chỉ đọc lại, không tự duyệt lần hai.
  Future<String?> _checkApproved(ZaloDraft shown) async {
    try {
      final after = await _repository.fetchState(sessionId);
      if (!_disposed) _accept(after);
      final send = after.sends.where((s) => s.draftId == shown.id).firstOrNull;
      return send == null
          ? ZaloStrings.approveUnsure
          : _approvedText(send.status);
    } on SessionChangedFailure {
      return null;
    } catch (_) {
      return ZaloStrings.approveUnsure;
    }
  }

  static String _approvedText(ZaloSendStatus status) => switch (status) {
    ZaloSendStatus.sent => ZaloStrings.approved,
    ZaloSendStatus.pending || ZaloSendStatus.sending => ZaloStrings.queued,
    ZaloSendStatus.failed ||
    ZaloSendStatus.cancelled => ZaloStrings.approvedNotSent,
    ZaloSendStatus.unknown => ZaloStrings.approvedUnknown,
  };

  /// Thẻ nháp thành tin đang gửi ngay, không chờ lượt tải sau.
  void _showApproved(ZaloDraft draft, ZaloCommand command) {
    final state = _state;
    if (state == null) return;
    _state = ZaloState(
      maySend: state.maySend,
      sendBlocked: state.sendBlocked,
      humanOwns: state.humanOwns,
      mode: state.mode,
      attention: state.attention,
      complete: state.complete,
      drafts: [
        for (final other in state.drafts)
          if (other.id != draft.id) other,
      ],
      sends: [
        for (final send in state.sends)
          if (send.commandId != command.commandId) send,
        ZaloSend(
          commandId: command.commandId,
          status: command.status,
          text: draft.text,
          draftId: draft.id,
          fromAi: draft.fromAi,
          lastError: command.lastError,
          createdAt: command.createdAt,
          sentAt: command.sentAt,
        ),
      ],
    );
    _fingerprint = '';
    _notify();
  }

  Future<String?> discardDraft(ZaloDraft draft) => _onDraft(draft, () async {
    await _repository.discardDraft(draft.id);
    return ZaloStrings.draftDiscarded;
  });

  Future<String?> _onDraft(
    ZaloDraft draft,
    Future<String?> Function() act,
  ) async {
    if (_disposed || _workingDraft != null) return null;
    _workingDraft = draft.id;
    // Lượt tải đang bay có thể trả lại nháp vừa xử lý.
    if (_active) _poller.stop();
    _notify();
    try {
      return await act();
    } on SessionChangedFailure {
      return null;
    } on ConflictFailure {
      return ZaloStrings.draftGone;
    } on NotFoundFailure {
      return ZaloStrings.draftGone;
    } on ForbiddenFailure {
      return AppStrings.errorNotHolder;
    } on ValidationFailure catch (failure) {
      return vietnameseDetail(failure) ?? AppStrings.errorMessageRejected;
    } catch (_) {
      return ZaloStrings.actionFailed;
    } finally {
      _workingDraft = null;
      reload();
      _notify();
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _poller.dispose();
    _outbox.removeListener(_onOutboxChanged);
    super.dispose();
  }
}
