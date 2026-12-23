import 'dart:async';
import 'dart:collection';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../core/clock.dart';
import '../core/failure.dart';
import '../models/message.dart';
import '../models/outgoing_image.dart';
import '../models/outgoing_message.dart';
import '../repositories/auth_repository.dart';
import '../repositories/conversation_repository.dart';
import '../repositories/outbox.dart';

/// [undelivered] là đã chắc tin không tới khách.
typedef _Held = ({List<OutgoingImage> images, bool undelivered});
typedef _HeldImages = Map<String, _Held>;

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

  /// Ảnh của tin [reconcile] đã gỡ mà không tới khách, hoặc chưa biết có tới
  /// không, để còn soạn lại. Cũ trước.
  final _HeldImages _held = {};

  /// [_held] của phiên vừa hết hạn; chưa ai được xem.
  _HeldImages _keptHeld = {};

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
    List<OutgoingImage> images = const [],
  }) {
    if (images.length > OutgoingImage.maxPerMessage) {
      throw ArgumentError.value(images.length, 'images', 'quá nhiều ảnh');
    }
    final blank = text.trim().isEmpty;
    if (_disposed || blank && images.isEmpty) return;
    _start(
      OutgoingMessage(
        clientId: _uuidV4(),
        sessionId: sessionId,
        text: blank ? '' : text,
        createdAt: _clock.now(),
        images: List.unmodifiable(images),
      ),
    );
  }

  @override
  List<OutgoingImage> imagesOf(String clientId) =>
      _messages[clientId]?.images ?? _held[clientId]?.images ?? const [];

  @override
  void retry(String clientId) {
    final message = _messages[clientId];
    if (_disposed || message?.status != OutgoingStatus.notSent) return;
    _start(
      OutgoingMessage(
        clientId: clientId,
        sessionId: message!.sessionId,
        text: message.text,
        createdAt: message.createdAt,
        images: message.images,
        maybeDelivered:
            message.maybeDelivered || message.failure is! RejectedFailure,
      ),
    );
  }

  @override
  void discard(String clientId) {
    if (_disposed) return;
    final images = _held.remove(clientId);
    if (_messages.remove(clientId) != null || images != null) {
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
      // Chữ đã có trên server, máy chỉ còn giữ ảnh.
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
          images: message.images,
          status: OutgoingStatus.notSent,
          failure: const UnexpectedResponseFailure(),
          maybeDelivered: true,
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
    if (message.images.isEmpty) return;
    _held[message.clientId] = (
      images: message.images,
      undelivered: undelivered,
    );
    if (_held.length > _maxHeld) _held.remove(_held.keys.first);
  }

  void _confirmUndelivered(String? clientId) {
    if (_held[clientId] case final held?) {
      _held[clientId!] = (images: held.images, undelivered: true);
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

  void _start(OutgoingMessage message) {
    _messages[message.clientId] = message;
    final running = _queues[message.sessionId];
    if (running != null) {
      running.add(message.clientId);
    } else {
      final queue = Queue.of([message.clientId]);
      _queues[message.sessionId] = queue;
      unawaited(_drain(message.sessionId, queue));
    }
    notifyListeners();
  }

  Future<void> _drain(String sessionId, Queue<String> queue) async {
    // Để người nghe thấy tin trước khi có kết quả.
    await Future<void>.value();
    while (queue.isNotEmpty) {
      // Đã bị gỡ trong lúc chờ thì bỏ qua.
      final message = _messages[queue.removeFirst()];
      if (message == null) continue;
      final epoch = _epoch;
      final result = await _attempt(message);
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
      images: message.images,
      status: status,
      failure: failure,
      serverMessage: reply?.message,
      deliveryError: reply?.deliveryError,
      maybeDelivered: message.maybeDelivered,
    );

    try {
      final reply = await _conversations.sendMessage(
        message.sessionId,
        clientId: message.clientId,
        text: message.text,
        images: message.images,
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
