import '../models/zalo.dart';
import '../repositories/zalo_repository.dart';
import 'api_client.dart';
import 'zalo_mappers.dart';

final class ApiZaloRepository implements ZaloRepository {
  const ApiZaloRepository(this._api);

  final ApiClient _api;

  static const _root = '/channels/zalo-personal';

  @override
  Future<ZaloState> fetchState(String sessionId) async => zaloStateFromJson(
    await _api.get('$_root/sessions/${Uri.encodeComponent(sessionId)}/state'),
  );

  @override
  Future<ZaloCommand> sendMessage(
    String sessionId, {
    required String clientId,
    required String text,
  }) async => zaloCommandFromJson(
    await _api.post(
      '$_root/sessions/${Uri.encodeComponent(sessionId)}/messages',
      json: {'text': text, 'client_id': clientId},
      timeout: ApiClient.customerSendTimeout,
    ),
  );

  @override
  Future<ZaloCommand> approveDraft(
    String draftId, {
    required String text,
  }) async => zaloCommandFromJson(
    await _api.post(
      '$_root/drafts/${Uri.encodeComponent(draftId)}/approve',
      json: {'text': text},
      timeout: ApiClient.customerSendTimeout,
    ),
  );

  @override
  Future<void> discardDraft(String draftId) async {
    await _api.post('$_root/drafts/${Uri.encodeComponent(draftId)}/discard');
  }
}
