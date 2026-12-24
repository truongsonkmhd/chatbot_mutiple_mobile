import '../models/outgoing_attachment.dart';
import '../models/zalo.dart';
import '../repositories/zalo_repository.dart';
import 'api_client.dart';
import 'zalo_body.dart';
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
    List<OutgoingAttachment> images = const [],
  }) async {
    final path = '$_root/sessions/${Uri.encodeComponent(sessionId)}/messages';
    return zaloCommandFromJson(
      images.isEmpty
          ? await _api.post(
              path,
              json: {'text': text, 'client_id': clientId},
              timeout: ApiClient.customerSendTimeout,
            )
          : await _api.postEncoded(
              path,
              encode: () => encodeZaloMessage(
                text: text,
                clientId: clientId,
                images: images,
              ),
              timeout: ApiClient.attachmentSendTimeout,
            ),
    );
  }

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
