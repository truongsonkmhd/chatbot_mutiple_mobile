/// Đổi JSON của Zalo cá nhân sang model. Trường lạ được bỏ qua; nháp hay lệnh
/// hỏng thì bỏ riêng dòng đó.
library;

import '../core/failure.dart';
import '../models/zalo.dart';
import 'json_mappers.dart';

ZaloState zaloStateFromJson(Object? value) {
  final json = jsonObject(value);
  final rows = jsonList(json['sends']);
  final sends = rows.map(_sendOrNull).nonNulls.toList();
  final blocked = _code(json, 'send_blocked');
  return ZaloState(
    // Thiếu hoặc mâu thuẫn thì coi như chưa gửi được.
    maySend: json['may_send'] == true && blocked == null,
    sendBlocked: blocked,
    sends: sends,
    complete: sends.length == rows.length,
    drafts: [
      for (final item
          in optionalField<List<Object?>>(json, 'drafts') ?? const [])
        ?_draftOrNull(item),
    ],
    humanOwns: json['owner'] == 'human',
    mode: _code(json, 'mode') ?? '',
    attention: _code(json, 'attention'),
  );
}

ZaloCommand zaloCommandFromJson(Object? value) {
  final json = jsonObject(value);
  return ZaloCommand(
    commandId: requiredId(json, 'command_id'),
    status: ZaloSendStatus.fromWire(json['status']),
    draftId: _code(json, 'draft_id'),
    fromAi: json['author'] == 'ai',
    lastError: _code(json, 'last_error'),
    createdAt: optionalTime(json, 'created_at'),
    sentAt: optionalTime(json, 'sent_at'),
  );
}

ZaloSend? _sendOrNull(Object? value) {
  final ZaloCommand command;
  final JsonMap json;
  try {
    json = jsonObject(value);
    command = zaloCommandFromJson(json);
  } on UnexpectedResponseFailure {
    return null;
  }
  return ZaloSend(
    commandId: command.commandId,
    status: command.status,
    draftId: command.draftId,
    fromAi: command.fromAi,
    lastError: command.lastError,
    createdAt: command.createdAt,
    sentAt: command.sentAt,
    text: optionalField<String>(json, 'text') ?? '',
    imageCount: optionalField<int>(json, 'image_count') ?? 0,
    chatMessageId: optionalField<int>(json, 'chat_message_id'),
  );
}

/// null khi không còn chờ duyệt hoặc không rõ sẽ gửi gì.
ZaloDraft? _draftOrNull(Object? value) {
  if (value is! JsonMap || value['status'] != 'pending') return null;
  final id = _code(value, 'id');
  final revision = optionalField<int>(value, 'revision');
  // Có trường sửa mà đọc không ra thì không biết bản nào sẽ gửi.
  final edited = value['edited_text'];
  if (edited is! String?) return null;
  final text = edited == null || edited.isEmpty ? value['text'] : edited;
  if (id == null ||
      revision == null ||
      text is! String ||
      text.trim().isEmpty) {
    return null;
  }
  return ZaloDraft(
    id: id,
    text: text,
    revision: revision,
    fromAi: value['author'] != 'human',
    intent: _code(value, 'intent'),
  );
}

String? _code(JsonMap json, String key) {
  final code = optionalField<String>(json, key)?.trim() ?? '';
  return code.isEmpty ? null : code;
}
