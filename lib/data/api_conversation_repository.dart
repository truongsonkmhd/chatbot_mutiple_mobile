import '../core/failure.dart';
import '../models/conversation.dart';
import '../models/message.dart';
import '../repositories/conversation_repository.dart';
import 'api_client.dart';
import 'json_mappers.dart';

final class ApiConversationRepository implements ConversationRepository {
  const ApiConversationRepository(this._api);

  final ApiClient _api;

  @override
  Future<ConversationDetail> fetch(String sessionId) async =>
      _detail(await _api.get('/chats/${Uri.encodeComponent(sessionId)}'));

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
    // Không ai giữ vẫn có thể là đang chờ nhân viên hoặc AI còn tạm dừng.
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
  Future<ReplyResult> sendMessage(
    String sessionId, {
    required String clientId,
    required String text,
  }) async => replyResultFromJson(
    await _api.post(
      _action(sessionId, 'messages'),
      json: {'message': text, 'client_id': clientId, 'files': const []},
      timeout: ApiClient.customerSendTimeout,
    ),
    resolveFile: _api.config.resolveFile,
  );

  /// Lệnh gửi lại không an toàn, nên khi không rõ kết quả thì đọc lại hội
  /// thoại và hỏi [achieved]. Không đạt thì ném lỗi gốc.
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
