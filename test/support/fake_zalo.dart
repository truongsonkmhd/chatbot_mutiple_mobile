/// Kho Zalo giả và dữ liệu bịa cho test Zalo cá nhân.
library;

import 'package:chatbot_mutiple_mobile/models/message.dart';
import 'package:chatbot_mutiple_mobile/models/outgoing_attachment.dart';
import 'package:chatbot_mutiple_mobile/models/zalo.dart';
import 'package:chatbot_mutiple_mobile/repositories/zalo_repository.dart';

import 'fixtures.dart';

typedef ZaloSendCall = ({
  String sessionId,
  String clientId,
  String text,
  List<OutgoingAttachment> images,
});

class FakeZaloRepository implements ZaloRepository {
  ZaloState state = zaloState();
  int fetches = 0;
  final List<ZaloSendCall> sendCalls = [];
  final List<({String id, String text})> approveCalls = [];
  final List<String> discardCalls = [];

  late Future<ZaloState> Function() onFetch = () async => state;
  Future<ZaloCommand> Function(ZaloSendCall call) onSend = (call) async =>
      const ZaloCommand(commandId: 'lenh-moi', status: ZaloSendStatus.sent);
  Future<ZaloCommand> Function(String id) onApprove = (id) async => ZaloCommand(
    commandId: 'lenh-duyet',
    status: ZaloSendStatus.sent,
    draftId: id,
    fromAi: true,
  );
  Future<void> Function(String id) onDiscard = (_) async {};

  @override
  Future<ZaloState> fetchState(String sessionId) {
    fetches++;
    return onFetch();
  }

  @override
  Future<ZaloCommand> sendMessage(
    String sessionId, {
    required String clientId,
    required String text,
    List<OutgoingAttachment> images = const [],
  }) {
    final call = (
      sessionId: sessionId,
      clientId: clientId,
      text: text,
      images: images,
    );
    sendCalls.add(call);
    return onSend(call);
  }

  @override
  Future<ZaloCommand> approveDraft(String draftId, {required String text}) {
    approveCalls.add((id: draftId, text: text));
    return onApprove(draftId);
  }

  @override
  Future<void> discardDraft(String draftId) {
    discardCalls.add(draftId);
    return onDiscard(draftId);
  }
}

ZaloState zaloState({
  bool maySend = true,
  String? blocked,
  String? attention,
  String mode = 'draft',
  bool humanOwns = false,
  List<ZaloDraft> drafts = const [],
  List<ZaloSend> sends = const [],
  bool complete = true,
}) => ZaloState(
  maySend: maySend && blocked == null,
  sendBlocked: blocked,
  attention: attention,
  mode: mode,
  humanOwns: humanOwns,
  drafts: drafts,
  sends: sends,
  complete: complete,
);

ZaloSend zaloSend(
  String id, {
  ZaloSendStatus status = ZaloSendStatus.sent,
  String text = 'Dạ còn phòng ạ',
  bool fromAi = false,
  String? draftId,
  String? lastError,
  DateTime? createdAt,
  int? chatMessageId,
  int imageCount = 0,
}) => ZaloSend(
  commandId: id,
  status: status,
  text: text,
  fromAi: fromAi,
  draftId: draftId,
  lastError: lastError,
  createdAt: createdAt ?? testNow,
  chatMessageId: chatMessageId,
  imageCount: imageCount,
);

ZaloDraft zaloDraft({
  String id = 'nhap-1',
  String text = 'Dạ bên em còn phòng ạ',
  int revision = 3,
  String? intent = 'reply',
}) => ZaloDraft(id: id, text: text, revision: revision, intent: intent);

/// Tin đã vào khung hội thoại, do lệnh [commandId] sinh ra.
Message zaloMessage(
  String commandId, {
  int id = 500,
  String text = 'Dạ còn phòng ạ',
  String? userId = myUserId,
  int imageCount = 0,
}) => testMessage(
  id: id,
  text: text,
  type: MessageType.agent,
  userId: userId,
  createdAt: testNow,
  attributes: {
    'zalo_command_id': commandId,
    if (imageCount > 0) 'zalo_images': imageCount,
  },
);
