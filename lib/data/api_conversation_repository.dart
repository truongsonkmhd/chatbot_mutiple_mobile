import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show listEquals;

import '../app/config.dart';
import '../core/failure.dart';
import '../models/conversation.dart';
import '../models/message.dart';
import '../models/outgoing_attachment.dart';
import '../models/user.dart';
import '../repositories/conversation_repository.dart';
import 'api_client.dart';
import 'heavy_work.dart';
import 'json_mappers.dart';
import 'reply_body.dart';

typedef _Read = ({String sessionId, Uint8List body, ConversationDetail detail});

final class ApiConversationRepository implements ConversationRepository {
  ApiConversationRepository(this._api) {
    _api.onSessionChanged(() {
      _session++;
      _last = null;
    });
  }

  final ApiClient _api;

  /// Tăng mỗi khi phiên đổi.
  int _session = 0;

  /// Hội thoại đọc gần nhất. Phần lớn lượt làm mới nhận lại đúng nội dung cũ,
  /// khi đó dùng lại, khỏi giải mã.
  _Read? _last;

  @override
  Future<ConversationDetail> fetch(String sessionId) async {
    final body = await _api.getBytes(
      '/chats/${Uri.encodeComponent(sessionId)}',
    );
    final last = _last;
    if (last != null &&
        last.sessionId == sessionId &&
        listEquals(last.body, body)) {
      return last.detail;
    }
    final detail = await _decode(body);
    _last = (sessionId: sessionId, body: body, detail: detail);
    return detail;
  }

  @override
  Future<ConversationDetail> takeOver(
    String sessionId, {
    required String currentUserId,
  }) => _change(
    sessionId,
    'takeover',
    achieved: (detail) => _isHeldBy(detail, currentUserId),
  );

  @override
  Future<ConversationDetail> release(String sessionId) => _change(
    sessionId,
    'release',
    // Chỉ coi là xong khi AI thật sự đang trả lời.
    achieved: (detail) =>
        detail.status == ConversationStatus.open &&
        detail.userId == null &&
        detail.groupId == null &&
        detail.aiPausedUntil == null &&
        detail.aiAvailable,
  );

  @override
  Future<ConversationDetail> close(
    String sessionId, {
    bool requestRating = true,
  }) => _change(
    sessionId,
    'close',
    json: {'request_rating': requestRating},
    timeout: ApiClient.customerSendTimeout,
    achieved: (detail) => detail.status == ConversationStatus.closed,
  );

  @override
  Future<ConversationDetail> reopen(
    String sessionId, {
    required String currentUserId,
  }) => _change(
    sessionId,
    'reopen',
    achieved: (detail) => _isHeldBy(detail, currentUserId),
  );

  @override
  Future<List<Teammate>> teammates() async => [
    for (final item in jsonList(await _api.get('/users/teammates')))
      ?teammateOrNull(item),
  ];

  @override
  Future<void> reassign(
    String sessionId, {
    required String toUserId,
    required bool canViewAll,
  }) async {
    try {
      await _api.post(
        _action(sessionId, 'reassign'),
        query: {'to_user_id': toUserId},
        // Khách có thể được báo người tiếp nhận.
        timeout: ApiClient.customerSendTimeout,
      );
    } on AppFailure catch (failure) {
      if (!failure.outcomeUnknown) rethrow;
      final bool done;
      try {
        done = (await fetch(sessionId)).userId == toUserId;
      } on SessionChangedFailure {
        rethrow;
      } on NotFoundFailure {
        if (canViewAll) throw failure;
        return;
      } on AppFailure {
        throw failure;
      }
      if (!done) rethrow;
    }
  }

  @override
  Future<ConversationDetail> addNote(
    String sessionId, {
    required String body,
    required String currentUserId,
    required Set<int> knownNoteIds,
  }) async {
    final newestKnown = knownNoteIds.fold(0, max);
    final before = _last;
    final Object? saved;
    final ConversationNote note;
    try {
      saved = await _api.post(
        _action(sessionId, 'notes'),
        json: {'body': body, 'mentions': const <String>[]},
      );
      note = noteFromJson(saved);
    } on AppFailure catch (failure) {
      if (!failure.outcomeUnknown) rethrow;
      final current = await _fetchForCheck(sessionId);
      final found =
          current?.notes.any(
            (note) =>
                note.id > newestKnown &&
                note.userId == currentUserId &&
                note.agentName == null &&
                note.body.trim() == body.trim(),
          ) ??
          false;
      if (!found) rethrow;
      return current!;
    }

    // Từ đây ghi chú đã lưu: không báo lỗi khiến người dùng lưu lần nữa.
    final current = await _fetchForCheck(sessionId);
    if (current != null && current.notes.any((other) => other.id == note.id)) {
      return current;
    }
    for (final read in [_last, before].nonNulls) {
      if (read.sessionId == sessionId) return _withNote(read, note.id, saved);
    }
    // Chưa từng đọc hội thoại này: lỗi "chưa rõ kết quả", không phải "hỏng".
    throw const UnexpectedResponseFailure();
  }

  @override
  Future<ReplyResult> sendMessage(
    String sessionId, {
    required String clientId,
    required String text,
    List<OutgoingAttachment> attachments = const [],
  }) async => replyResultFromJson(
    await _api.postEncoded(
      _action(sessionId, 'messages'),
      encode: () =>
          encodeReply(text: text, clientId: clientId, attachments: attachments),
      timeout: attachments.isEmpty
          ? ApiClient.customerSendTimeout
          : ApiClient.attachmentSendTimeout,
    ),
    resolveFile: _api.config.resolveFile,
  );

  /// Không tự gửi lại lệnh. Khi không rõ kết quả thì đọc lại hội thoại và hỏi
  /// [achieved]. Không đạt thì ném lỗi gốc.
  Future<ConversationDetail> _change(
    String sessionId,
    String action, {
    required bool Function(ConversationDetail detail) achieved,
    Object? json,
    Duration timeout = ApiClient.defaultTimeout,
  }) async {
    try {
      return await _decode(
        await _api.postBytes(
          _action(sessionId, action),
          json: json,
          timeout: timeout,
        ),
      );
    } on AppFailure catch (failure) {
      final needsCheck =
          failure.outcomeUnknown ||
          failure is BadRequestFailure ||
          failure is ConflictFailure;
      if (!needsCheck) rethrow;
      final current = await _fetchForCheck(sessionId);
      if (current == null || !achieved(current)) rethrow;
      return current;
    }
  }

  /// null khi không đọc lại được; riêng phiên đã đổi thì báo thẳng.
  Future<ConversationDetail?> _fetchForCheck(String sessionId) async {
    try {
      return await fetch(sessionId);
    } on SessionChangedFailure {
      rethrow;
    } on AppFailure {
      return null;
    }
  }

  /// Bản đã đọc, thêm ghi chú vừa lưu.
  Future<ConversationDetail> _withNote(
    _Read read,
    int id,
    Object? saved,
  ) async => read.detail.notes.any((note) => note.id == id)
      ? read.detail
      : await _decode(read.body, extraNote: saved);

  /// Hội thoại dài giải mã ở isolate riêng; phiên có thể đổi trong lúc đó.
  Future<ConversationDetail> _decode(
    Uint8List body, {
    Object? extraNote,
  }) async {
    final session = _session;
    final detail = await runBySize(_detailFrom, (
      body: body,
      extraNote: extraNote,
      config: _api.config,
    ), size: body.length);
    if (session != _session) throw const SessionChangedFailure();
    return detail;
  }

  static ConversationDetail _detailFrom(
    ({Uint8List body, Object? extraNote, AppConfig config}) input,
  ) {
    var json = ApiTransport.decodeBytes(input.body);
    if (input.extraNote case final extra?) {
      final before = jsonObject(json);
      final notes = before['notes'];
      json = {
        ...before,
        'notes': [if (notes is List<Object?>) ...notes, extra],
      };
    }
    return detailFromJson(json, resolveFile: input.config.resolveFile);
  }

  static bool _isHeldBy(ConversationDetail detail, String userId) =>
      detail.status != ConversationStatus.closed && detail.userId == userId;

  static String _action(String sessionId, String action) =>
      '/sessions/${Uri.encodeComponent(sessionId)}/$action';
}
