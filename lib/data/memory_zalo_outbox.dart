import 'dart:async';
import 'dart:collection';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../core/clock.dart';
import '../core/failure.dart';
import '../models/message.dart';
import '../models/outgoing_attachment.dart';
import '../models/zalo.dart';
import '../repositories/auth_repository.dart';
import '../repositories/zalo_repository.dart';

/// Chỉ giữ trong bộ nhớ, cùng vòng đời với `MemoryOutbox`: hết phiên thì cất
/// tin chưa gửi cho đúng người, đăng xuất hoặc đổi người thì xóa.
final class MemoryZaloOutbox extends ChangeNotifier implements ZaloOutbox {
  MemoryZaloOutbox({
    required this._repository,
    required this._auth,
    required this._clock,
  }) : _epoch = _auth.epoch,
       _userId = _signedInUserId(_auth) {
    _auth.addListener(_onAuthChanged);
  }

  final ZaloRepository _repository;
  final AuthRepository _auth;
  final Clock _clock;

  int _epoch;

  /// Chủ của [_messages], hoặc của [_kept] khi phiên đã hết hạn.
  String? _userId;
  bool _disposed = false;

  /// Theo clientId, đúng thứ tự soạn.
  final Map<String, ZaloOutgoing> _messages = {};

  /// Tin chưa gửi của phiên vừa hết hạn; không hiện, không gửi.
  List<ZaloOutgoing> _kept = [];
  final Set<String> _mine = {};

  /// Ảnh theo commandId, cũ trước. Tin tới khách rồi thì thôi giữ.
  final Map<String, List<OutgoingAttachment>> _images = {};
  static const _maxHeld = 5;

  /// Mỗi hội thoại một hàng clientId chờ gửi; có hàng nghĩa là đang chạy.
  Map<String, Queue<String>> _queues = {};

  @override
  List<ZaloOutgoing> messagesFor(String sessionId) => [
    for (final message in _messages.values)
      if (message.sessionId == sessionId) message,
  ];

  @override
  int get unsentCount => _messages.values.where((m) => m.isUnsent).length;

  @override
  bool isMine(String commandId) => _mine.contains(commandId);

  @override
  List<OutgoingAttachment> imagesOf(String commandId) =>
      _images[commandId] ?? const [];

  @override
  void send(
    String sessionId,
    String text, {
    List<OutgoingAttachment> images = const [],
    required Set<String> knownCommandIds,
  }) {
    if (_disposed || (text.trim().isEmpty && images.isEmpty)) return;
    _start(
      ZaloOutgoing(
        clientId: _newClientId(),
        sessionId: sessionId,
        text: text,
        images: List.unmodifiable(images),
        createdAt: _clock.now(),
        knownCommandIds: Set.unmodifiable(knownCommandIds),
      ),
    );
  }

  @override
  void retry(String clientId) {
    final message = _messages[clientId];
    if (_disposed || message?.status != ZaloOutgoingStatus.notSent) return;
    _start(
      message!.copyWith(
        status: ZaloOutgoingStatus.sending,
        maybeDelivered: message.outcomeUnknown,
      ),
    );
  }

  @override
  void discard(String clientId) {
    if (_disposed) return;
    if (_messages.remove(clientId) != null) notifyListeners();
  }

  @override
  void reconcile(
    String sessionId, {
    required List<ZaloSend> sends,
    required List<Message> messages,
    Set<String> settled = const {},
  }) {
    if (_disposed) return;
    final onServer = {
      for (final send in sends) send.commandId,
      for (final message in messages) ?message.zaloCommandId,
    };
    var changed = false;
    final local = messagesFor(sessionId);
    for (final message in local) {
      if (message.command case final command?
          when onServer.contains(command.commandId)) {
        _messages.remove(message.clientId);
        changed = true;
      }
    }
    for (final send in sends) {
      if (send.status == ZaloSendStatus.sent) _images.remove(send.commandId);
    }
    for (final message in local) {
      if (!message.outcomeUnknown) continue;
      final found = message.candidates(
        sends: sends,
        messages: messages,
        claimed: isMine,
      );
      // Hai tin giống nhau thì không biết lệnh là của tin nào: để người dùng gửi
      // lại, cùng client_id nên khách không nhận thêm.
      final alone = !local.any(
        (other) =>
            other.isUnsent &&
            other.clientId != message.clientId &&
            other.looksLike(message),
      );
      if (found.length == 1 && alone) {
        _mine.add(found.single);
        if (!sends.any(
          (send) =>
              send.commandId == found.single &&
              send.status == ZaloSendStatus.sent,
        )) {
          _hold(found.single, message.images);
        }
        _messages.remove(message.clientId);
        changed = true;
      } else if (found.isEmpty &&
          !message.checked &&
          // Server có thể chỉnh chữ: còn lệnh lạ của nhân viên thì chưa chắc.
          !sends.any(
            (send) =>
                !send.fromAi &&
                !isMine(send.commandId) &&
                !message.knownCommandIds.contains(send.commandId),
          ) &&
          settled.contains(message.clientId)) {
        _messages[message.clientId] = message.copyWith(
          status: message.status,
          failure: message.failure,
          checked: true,
        );
        changed = true;
      }
    }
    if (changed) notifyListeners();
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
          if (message.isUnsent) _interrupted(message),
      ],
      SignedIn(:final user) when user.id == _userId => _kept,
      _ => <ZaloOutgoing>[],
    };
    final keepMine = switch (_auth.state) {
      SignedOut(reason: SignedOutReason.expired) => true,
      SignedIn(:final user) => user.id == _userId,
      _ => false,
    };
    if (!keepMine) {
      _mine.clear();
      _images.clear();
    }
    _reset();
    if (_signedInUserId(_auth) case final userId?) {
      _userId = userId;
      _messages.addAll({for (final message in kept) message.clientId: message});
    } else {
      _kept = kept;
    }
    if (before > 0 || _messages.isNotEmpty) notifyListeners();
  }

  static String? _signedInUserId(AuthRepository auth) => switch (auth.state) {
    SignedIn(:final user) => user.id,
    _ => null,
  };

  /// Bản mới nên kết quả về muộn của lần gửi cũ không khớp nữa. Lần đó có thể
  /// đã tới nơi: gửi lại phải cùng clientId.
  static ZaloOutgoing _interrupted(ZaloOutgoing message) =>
      message.status == ZaloOutgoingStatus.notSent
      ? message
      : message.copyWith(
          status: ZaloOutgoingStatus.notSent,
          failure: const UnexpectedResponseFailure(),
          maybeDelivered: true,
        );

  void _reset() {
    _messages.clear();
    _kept = [];
    for (final queue in _queues.values) {
      queue.clear();
    }
    // Bản đồ mới: lượt gửi của phiên cũ không giữ chỗ của phiên mới.
    _queues = {};
  }

  void _hold(String commandId, List<OutgoingAttachment> images) {
    if (images.isEmpty) return;
    _images[commandId] = images;
    if (_images.length > _maxHeld) _images.remove(_images.keys.first);
  }

  void _start(ZaloOutgoing message) {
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
      final message = _messages[queue.removeFirst()];
      if (message == null) continue;
      final result = await _attempt(message);
      // Đăng xuất, đổi phiên hoặc dispose trong lúc gửi: không thêm lại.
      if (!identical(_messages[message.clientId], message)) continue;
      if (result.command case final command?) {
        _mine.add(command.commandId);
        if (command.status != ZaloSendStatus.sent) {
          _hold(command.commandId, message.images);
        }
      }
      _messages[message.clientId] = result;
      notifyListeners();
    }
    if (identical(_queues[sessionId], queue)) _queues.remove(sessionId);
  }

  Future<ZaloOutgoing> _attempt(ZaloOutgoing message) async {
    try {
      return message.copyWith(
        status: ZaloOutgoingStatus.accepted,
        command: await _repository.sendMessage(
          message.sessionId,
          clientId: message.clientId,
          text: message.text,
          images: message.images,
        ),
      );
    } catch (error) {
      return message.copyWith(
        status: ZaloOutgoingStatus.notSent,
        failure: error is AppFailure
            ? error
            : const UnexpectedResponseFailure(),
      );
    }
  }

  static final _random = Random.secure();

  static String _newClientId() => [
    'app-',
    for (var i = 0; i < 16; i++)
      _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();
}
