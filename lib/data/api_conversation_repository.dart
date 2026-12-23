import 'dart:typed_data';

import 'package:flutter/foundation.dart' show listEquals;

import '../core/failure.dart';
import '../models/conversation.dart';
import '../models/message.dart';
import '../models/outgoing_image.dart';
import '../repositories/conversation_repository.dart';
import 'api_client.dart';
import 'json_mappers.dart';
import 'reply_body.dart';

final class ApiConversationRepository implements ConversationRepository {
  ApiConversationRepository(this._api) {
    _api.onSessionChanged(() => _last = null);
  }

  final ApiClient _api;

  /// Hội thoại đọc gần nhất. Phần lớn lượt làm mới nhận lại đúng nội dung cũ,
  /// khi đó dùng lại, khỏi giải mã.
  ({String sessionId, Uint8List body, ConversationDetail detail})? _last;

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
    final detail = _detail(ApiTransport.decodeBytes(body));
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
  Future<ConversationDetail> addNote(
    String sessionId, {
    required String body,
    required String currentUserId,
    required Set<int> knownNoteIds,
  }) => throw UnimplementedError();

  @override
  Future<ReplyResult> sendMessage(
    String sessionId, {
    required String clientId,
    required String text,
    List<OutgoingImage> images = const [],
  }) async => replyResultFromJson(
    await _api.postEncoded(
      _action(sessionId, 'messages'),
      encode: () => encodeReply(text: text, clientId: clientId, images: images),
      timeout: images.isEmpty
          ? ApiClient.customerSendTimeout
          : ApiClient.imageSendTimeout,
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
      return _detail(
        await _api.post(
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

  ConversationDetail _detail(Object? json) =>
      detailFromJson(json, resolveFile: _api.config.resolveFile);

  static bool _isHeldBy(ConversationDetail detail, String userId) =>
      detail.status != ConversationStatus.closed && detail.userId == userId;

  static String _action(String sessionId, String action) =>
      '/sessions/${Uri.encodeComponent(sessionId)}/$action';
}
