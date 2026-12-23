import 'dart:async';
import 'dart:collection';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../core/clock.dart';
import '../core/failure.dart';
import '../models/message.dart';
import '../models/outgoing_message.dart';
import '../repositories/auth_repository.dart';
import '../repositories/conversation_repository.dart';
import '../repositories/outbox.dart';

/// Tin đang gửi, chỉ giữ trong bộ nhớ và chỉ của phiên đăng nhập hiện tại.
final class MemoryOutbox extends ChangeNotifier implements Outbox {
  MemoryOutbox({
    required this._conversations,
    required this._auth,
    required this._clock,
  }) : _epoch = _auth.epoch {
    _auth.addListener(_onAuthChanged);
  }

  final ConversationRepository _conversations;
  final AuthRepository _auth;
  final Clock _clock;

  int _epoch;
  bool _disposed = false;

  /// Theo clientId, đúng thứ tự soạn.
  final Map<String, OutgoingMessage> _messages = {};

  /// Mỗi hội thoại một hàng clientId chờ gửi; có hàng nghĩa là đang chạy.
  Map<String, Queue<String>> _queues = {};

  @override
  List<OutgoingMessage> messagesFor(String sessionId) => [
    for (final message in _messages.values)
      if (message.sessionId == sessionId) message,
  ];

  @override
  void send(String sessionId, String text) {
    if (_disposed || text.trim().isEmpty) return;
    _start(
      OutgoingMessage(
        clientId: _uuidV4(),
        sessionId: sessionId,
        text: text,
        createdAt: _clock.now(),
      ),
    );
  }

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
      ),
    );
  }

  @override
  void discard(String clientId) {
    if (_disposed || _messages.remove(clientId) == null) return;
    notifyListeners();
  }

  @override
  void reconcile(String sessionId, List<Message> serverMessages) {
    if (_disposed) return;
    final before = _messages.length;
    for (final message in serverMessages) {
      final clientId = message.clientId;
      if (_messages[clientId]?.sessionId == sessionId) {
        _messages.remove(clientId);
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
    if (_auth.epoch == _epoch) return;
    _epoch = _auth.epoch;
    final hadMessages = _messages.isNotEmpty;
    _reset();
    if (hadMessages) notifyListeners();
  }

  void _reset() {
    _messages.clear();
    for (final queue in _queues.values) {
      queue.clear();
    }
    // Bản đồ mới: lượt gửi của phiên cũ không giữ chỗ của phiên mới.
    _queues = {};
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
      final result = await _attempt(message);
      // Gỡ trong lúc gửi, đăng xuất hoặc dispose: không thêm lại.
      if (!identical(_messages[message.clientId], message)) continue;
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
      status: status,
      failure: failure,
      serverMessage: reply?.message,
      deliveryError: reply?.deliveryError,
    );

    try {
      final reply = await _conversations.sendMessage(
        message.sessionId,
        clientId: message.clientId,
        text: message.text,
      );
      // Gửi lại cùng client_id thì server không nhắc lại deliveryError;
      // dấu vết chỉ còn trên chính tin đã lưu.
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
