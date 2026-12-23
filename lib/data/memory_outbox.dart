import 'dart:async';
import 'dart:collection';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../core/clock.dart';
import '../core/failure.dart';
import '../models/message.dart';
import '../models/outgoing_attachment.dart';
import '../models/outgoing_message.dart';
import '../repositories/auth_repository.dart';
import '../repositories/conversation_repository.dart';
import '../repositories/outbox.dart';

/// [undelivered] là đã chắc tin không tới khách.
typedef _Held = ({List<OutgoingAttachment> attachments, bool undelivered});
typedef _HeldAttachments = Map<String, _Held>;

/// Tin đang gửi, chỉ giữ trong bộ nhớ.
///
/// Phiên hết hạn thì tin chưa gửi được cất lại, đúng người đó đăng nhập mới
/// hiện ra và chờ bấm gửi lại. Đăng xuất hoặc đổi người thì xóa.
final class MemoryOutbox extends ChangeNotifier implements Outbox {
  MemoryOutbox({
    required this._conversations,
    required this._auth,
    required this._clock,
  }) : _epoch = _auth.epoch,
       _userId = _signedInUserId(_auth) {
    _auth.addListener(_onAuthChanged);
  }

  final ConversationRepository _conversations;
  final AuthRepository _auth;
  final Clock _clock;

  int _epoch;

  /// Chủ của [_messages], hoặc của [_kept] khi phiên đã hết hạn.
  String? _userId;
  bool _disposed = false;

  /// Theo clientId, đúng thứ tự soạn.
  final Map<String, OutgoingMessage> _messages = {};

  /// Tin chưa gửi của phiên vừa hết hạn; không hiện, không gửi.
  List<OutgoingMessage> _kept = [];

  /// Đính kèm của tin [reconcile] đã gỡ mà không tới khách, hoặc chưa biết có
  /// tới không, để còn soạn lại. Cũ trước.
  final _HeldAttachments _held = {};

  /// [_held] của phiên vừa hết hạn; chưa ai được xem.
  _HeldAttachments _keptHeld = {};

  static const _maxHeld = 10;

  /// Mỗi hội thoại một hàng clientId chờ gửi; có hàng nghĩa là đang chạy.
  Map<String, Queue<String>> _queues = {};

  @override
  List<OutgoingMessage> messagesFor(String sessionId) => [
    for (final message in _messages.values)
      if (message.sessionId == sessionId) message,
  ];

  @override
  int get unsentCount => _messages.values.where(_isUnsent).length;

  static bool _isUnsent(OutgoingMessage message) =>
      message.status == OutgoingStatus.sending ||
      message.status == OutgoingStatus.notSent;

  @override
  void send(
    String sessionId,
    String text, {
    List<OutgoingAttachment> attachments = const [],
    bool textApart = false,
  }) {
    if (attachments.length > OutgoingAttachment.maxPerMessage) {
      throw ArgumentError.value(
        attachments.length,
        'attachments',
        'quá nhiều đính kèm',
      );
    }
    final blank = text.trim().isEmpty;
    if (_disposed || blank && attachments.isEmpty) return;
    final now = _clock.now();
    OutgoingMessage create(
      String text, {
      List<OutgoingAttachment> attachments = const [],
      String? after,
    }) => OutgoingMessage(
      clientId: _uuidV4(),
      sessionId: sessionId,
      text: text,
      createdAt: now,
      attachments: attachments,
      after: after,
    );
    final files = List<OutgoingAttachment>.unmodifiable(attachments);
    if (!textApart || blank || files.isEmpty) {
      _start([create(blank ? '' : text, attachments: files)]);
      return;
    }
    final first = create('', attachments: files);
    _start([first, create(text, after: first.clientId)]);
  }

  @override
  List<OutgoingAttachment> attachmentsOf(String clientId) =>
      _messages[clientId]?.attachments ??
      _held[clientId]?.attachments ??
      const [];

  @override
  void retry(String clientId) {
    final message = _messages[clientId];
    if (_disposed ||
        message == null ||
        message.status != OutgoingStatus.notSent) {
      return;
    }
    final first = _messages[message.after];
    if (first != null &&
        first.status == OutgoingStatus.notSent &&
        first.failure is! ValidationFailure) {
      retry(first.clientId);
      return;
    }
    _start([
      // Tin đính kèm không gửi lại được nữa thì tin chữ đi một mình.
      _again(message, after: null),
      for (final other in _messages.values)
        if (other.after == clientId && other.status == OutgoingStatus.notSent)
          _again(other, after: clientId),
    ]);
  }

  static OutgoingMessage _again(
    OutgoingMessage message, {
    required String? after,
  }) => OutgoingMessage(
    clientId: message.clientId,
    sessionId: message.sessionId,
    text: message.text,
    createdAt: message.createdAt,
    attachments: message.attachments,
    maybeDelivered:
        message.maybeDelivered ||
        !message.isHeldBack && message.failure is! RejectedFailure,
    after: after,
  );

  @override
  void discard(String clientId) {
    if (_disposed) return;
    final attachments = _held.remove(clientId);
    if (_messages.remove(clientId) != null || attachments != null) {
      notifyListeners();
    }
  }

  @override
  void reconcile(String sessionId, List<Message> serverMessages) {
    if (_disposed) return;
    final before = _messages.length;
    for (final message in serverMessages) {
      final local = _messages[message.clientId];
      if (local == null || local.sessionId != sessionId) {
        if (message.isUndelivered) _confirmUndelivered(message.clientId);
        continue;
      }
      _messages.remove(local.clientId);
      // Server lưu tin trước, có khi lát sau mới ghi là không tới khách.
      if (message.isUndelivered || local.status != OutgoingStatus.sent) {
        _hold(
          local,
          undelivered:
              message.isUndelivered ||
              local.status == OutgoingStatus.undelivered,
        );
      }
    }
    if (_messages.length != before) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _auth.removeListener(_onAuthChanged);
    _reset();
    super.dispose();
  }

  void _onAuthChanged() {
    if (_auth.epoch == _epoch) {
      // Mở lại phiên đã lưu: có người dùng mà epoch không đổi.
      _userId ??= _signedInUserId(_auth);
      return;
    }
    _epoch = _auth.epoch;
    final before = _messages.length;
    final kept = switch (_auth.state) {
      SignedOut(reason: SignedOutReason.expired) => [
        ..._kept,
        for (final message in _messages.values)
          if (_isUnsent(message)) _interrupted(message),
      ],
      SignedIn(:final user) when user.id == _userId => _kept,
      _ => <OutgoingMessage>[],
    };
    if (_auth.state case SignedOut(reason: SignedOutReason.expired)) {
      // Chữ đã có trên server, máy chỉ còn giữ đính kèm.
      for (final message in _messages.values) {
        if (message.status == OutgoingStatus.undelivered) {
          _hold(message, undelivered: true);
        }
      }
    }
    final keptHeld = switch (_auth.state) {
      SignedOut(reason: SignedOutReason.expired) => {..._keptHeld, ..._held},
      SignedIn(:final user) when user.id == _userId => _keptHeld,
      _ => <String, _Held>{},
    };
    _reset();
    if (_signedInUserId(_auth) case final userId?) {
      _userId = userId;
      _messages.addAll({for (final message in kept) message.clientId: message});
      _held.addAll(keptHeld);
    } else {
      _kept = kept;
      _keptHeld = keptHeld;
    }
    if (before > 0 || _messages.isNotEmpty) notifyListeners();
  }

  static String? _signedInUserId(AuthRepository auth) => switch (auth.state) {
    SignedIn(:final user) => user.id,
    _ => null,
  };

  /// Bản mới nên kết quả về muộn của lần gửi cũ không khớp nữa. Lần đó có thể
  /// đã tới nơi: gửi lại phải cùng clientId, còn [reconcile] sẽ tự gỡ.
  static OutgoingMessage _interrupted(OutgoingMessage message) =>
      message.status == OutgoingStatus.notSent
      ? message
      : OutgoingMessage(
          clientId: message.clientId,
          sessionId: message.sessionId,
          text: message.text,
          createdAt: message.createdAt,
          attachments: message.attachments,
          status: OutgoingStatus.notSent,
          failure: const UnexpectedResponseFailure(),
          maybeDelivered: true,
          after: message.after,
        );

  void _reset() {
    _messages.clear();
    _kept = [];
    _held.clear();
    _keptHeld = {};
    for (final queue in _queues.values) {
      queue.clear();
    }
    // Bản đồ mới: lượt gửi của phiên cũ không giữ chỗ của phiên mới.
    _queues = {};
  }

  void _hold(OutgoingMessage message, {required bool undelivered}) {
    if (message.attachments.isEmpty) return;
    _held[message.clientId] = (
      attachments: message.attachments,
      undelivered: undelivered,
    );
    if (_held.length > _maxHeld) _held.remove(_held.keys.first);
  }

  void _confirmUndelivered(String? clientId) {
    if (_held[clientId] case final held?) {
      _held[clientId!] = (attachments: held.attachments, undelivered: true);
    }
  }

  /// Kết quả gửi về sau khi [reconcile] đã gỡ tin.
  void _settleHeld(OutgoingMessage result) {
    if (result.status == OutgoingStatus.undelivered) {
      _confirmUndelivered(result.clientId);
    } else if (result.status == OutgoingStatus.sent &&
        _held[result.clientId]?.undelivered == false) {
      _held.remove(result.clientId);
    }
  }

  /// Các tin của cùng một hội thoại, gửi lần lượt.
  void _start(List<OutgoingMessage> messages) {
    final sessionId = messages.first.sessionId;
    final ids = [for (final message in messages) message.clientId];
    _messages.addAll({
      for (final message in messages) message.clientId: message,
    });
    final running = _queues[sessionId];
    if (running != null) {
      running.addAll(ids);
    } else {
      final queue = Queue.of(ids);
      _queues[sessionId] = queue;
      unawaited(_drain(sessionId, queue));
    }
    notifyListeners();
  }

  Future<void> _drain(String sessionId, Queue<String> queue) async {
    // Để người nghe thấy tin trước khi có kết quả.
    await Future<void>.value();
    // Tin gần nhất không tới được khách.
    String? failedId;
    while (queue.isNotEmpty) {
      // Đã bị gỡ trong lúc chờ thì bỏ qua.
      final message = _messages[queue.removeFirst()];
      if (message == null) continue;
      if (message.after != null && message.after == failedId) {
        _messages[message.clientId] = OutgoingMessage(
          clientId: message.clientId,
          sessionId: message.sessionId,
          text: message.text,
          createdAt: message.createdAt,
          attachments: message.attachments,
          status: OutgoingStatus.notSent,
          maybeDelivered: message.maybeDelivered,
          after: message.after,
        );
        notifyListeners();
        continue;
      }
      final epoch = _epoch;
      final result = await _attempt(message);
      if (result.status != OutgoingStatus.sent ||
          (_held[message.clientId]?.undelivered ?? false)) {
        failedId = message.clientId;
      }
      // Gỡ trong lúc gửi, đăng xuất hoặc dispose: không thêm lại.
      if (!identical(_messages[message.clientId], message)) {
        if (_epoch == epoch) _settleHeld(result);
        continue;
      }
      _messages[message.clientId] = result;
      notifyListeners();
    }
    if (identical(_queues[sessionId], queue)) _queues.remove(sessionId);
  }

  Future<OutgoingMessage> _attempt(OutgoingMessage message) async {
    OutgoingMessage finish(
      OutgoingStatus status, {
      AppFailure? failure,
      ReplyResult? reply,
    }) => OutgoingMessage(
      clientId: message.clientId,
      sessionId: message.sessionId,
      text: message.text,
      createdAt: message.createdAt,
      attachments: message.attachments,
      status: status,
      failure: failure,
      serverMessage: reply?.message,
      deliveryError: reply?.deliveryError,
      maybeDelivered: message.maybeDelivered,
      after: message.after,
    );

    try {
      final reply = await _conversations.sendMessage(
        message.sessionId,
        clientId: message.clientId,
        text: message.text,
        attachments: message.attachments,
      );
      // Xét cả lỗi kèm phản hồi lẫn trạng thái trên chính tin.
      final undelivered =
          reply.deliveryError != null || reply.message.isUndelivered;
      return finish(
        undelivered ? OutgoingStatus.undelivered : OutgoingStatus.sent,
        reply: reply,
      );
    } on AppFailure catch (failure) {
      return finish(OutgoingStatus.notSent, failure: failure);
    } catch (_) {
      return finish(
        OutgoingStatus.notSent,
        failure: const UnexpectedResponseFailure(),
      );
    }
  }

  static final _random = Random.secure();

  static String _uuidV4() {
    final bytes = List.generate(16, (_) => _random.nextInt(256));
    bytes[6] = bytes[6] & 0x0f | 0x40;
    bytes[8] = bytes[8] & 0x3f | 0x80;
    final hex = [
      for (final byte in bytes) byte.toRadixString(16).padLeft(2, '0'),
    ].join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-'
        '${hex.substring(20)}';
  }
}
