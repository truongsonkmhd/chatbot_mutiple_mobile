/// Đổi JSON sang model. Trường bắt buộc thiếu hoặc sai kiểu thì ném
/// [UnexpectedResponseFailure]; trường tùy chọn thiếu, null hoặc sai kiểu đều
/// thành null; trường lạ được bỏ qua. Riêng dòng hộp thư, đồng nghiệp, tin và
/// ghi chú hỏng không làm hỏng cả danh sách.
library;

import '../core/failure.dart';
import '../models/conversation.dart';
import '../models/message.dart';
import '../models/user.dart';
import '../repositories/session_store.dart';

typedef JsonMap = Map<String, Object?>;

JsonMap jsonObject(Object? value) =>
    value is JsonMap ? value : throw const UnexpectedResponseFailure();

T requiredField<T extends Object>(JsonMap json, String key) {
  final value = json[key];
  return value is T ? value : throw const UnexpectedResponseFailure();
}

T? optionalField<T extends Object>(JsonMap json, String key) {
  final value = json[key];
  return value is T ? value : null;
}

String requiredId(JsonMap json, String key) {
  final value = requiredField<String>(json, key);
  return value.trim().isEmpty ? throw const UnexpectedResponseFailure() : value;
}

AppUser userFromJson(Object? value) {
  final json = jsonObject(value);
  final role = optionalField<JsonMap>(json, 'role') ?? const {};
  final permissions =
      optionalField<List<Object?>>(role, 'permissions') ?? const [];
  return AppUser(
    id: requiredId(json, 'id'),
    email: requiredField<String>(json, 'email'),
    fullName: requiredField<String>(json, 'full_name'),
    organizationId: optionalField<String>(json, 'organization_id'),
    profilePic: optionalField<String>(json, 'profile_pic'),
    isActive: optionalField<bool>(json, 'is_active'),
    isOnline: optionalField<bool>(json, 'is_online'),
    roleName: optionalField<String>(role, 'name'),
    permissions: Set.unmodifiable({
      for (final permission in permissions)
        if (permission case {'name': final String name}) name,
    }),
  );
}

/// Cùng dạng với server để đọc lại bằng [userFromJson].
JsonMap userToJson(AppUser user) => {
  'id': user.id,
  'email': user.email,
  'full_name': user.fullName,
  'organization_id': user.organizationId,
  'profile_pic': user.profilePic,
  'is_active': user.isActive,
  'is_online': user.isOnline,
  'role': {
    'name': user.roleName,
    'permissions': [
      for (final name in user.permissions) {'name': name},
    ],
  },
};

/// null khi dòng hỏng.
Teammate? teammateOrNull(Object? value) => _orNull(() {
  final json = jsonObject(value);
  return Teammate(
    id: requiredId(json, 'id'),
    email: requiredField<String>(json, 'email'),
    fullName: _text(json, 'full_name'),
    isOnline: optionalField<bool>(json, 'is_online') ?? false,
  );
});

/// Phản hồi đăng nhập và làm mới; cũng đọc được bản đã lưu trên máy.
StoredSession sessionFromJson(Object? value, {DateTime? accessExpiresAt}) {
  final json = jsonObject(value);
  return StoredSession(
    accessToken: _token(json, 'access_token'),
    refreshToken: _token(json, 'refresh_token'),
    user: userFromJson(json['user']),
    accessExpiresAt:
        accessExpiresAt ??
        DateTime.tryParse(
          optionalField<String>(json, 'access_expires_at') ?? '',
        ),
  );
}

JsonMap sessionToJson(StoredSession session) => {
  'access_token': session.accessToken,
  'refresh_token': session.refreshToken,
  'access_expires_at': session.accessExpiresAt?.toUtc().toIso8601String(),
  'user': userToJson(session.user),
};

/// Token nằm trong header nên không được có khoảng trắng hay dấu ngăn cách.
final _tokenPattern = RegExp(r'^[\x21-\x7E]+$');

String _token(JsonMap json, String key) {
  final value = requiredField<String>(json, key);
  return _tokenPattern.hasMatch(value) &&
          !value.contains(';') &&
          !value.contains(',')
      ? value
      : throw const UnexpectedResponseFailure();
}

List<Object?> jsonList(Object? value) =>
    value is List<Object?> ? value : throw const UnexpectedResponseFailure();

List<T> _optionalList<T>(
  JsonMap json,
  String key,
  T Function(Object? item) read,
) => [
  for (final item in optionalField<List<Object?>>(json, key) ?? const [])
    read(item),
];

/// Trả giờ UTC; chuỗi thiếu múi giờ cũng hiểu là UTC.
DateTime? _parseTime(Object? value) {
  if (value is! String) return null;
  final time = DateTime.tryParse(value);
  if (time == null || time.isUtc) return time;
  return DateTime.utc(
    time.year,
    time.month,
    time.day,
    time.hour,
    time.minute,
    time.second,
    time.millisecond,
    time.microsecond,
  );
}

DateTime? optionalTime(JsonMap json, String key) => _parseTime(json[key]);

DateTime _requiredTime(JsonMap json, String key) =>
    _parseTime(json[key]) ?? (throw const UnexpectedResponseFailure());

Customer _customerFromJson(Object? value) {
  final json = jsonObject(value);
  return Customer(
    id: requiredId(json, 'id'),
    email: optionalField<String>(json, 'email'),
    fullName: optionalField<String>(json, 'full_name'),
    phone: optionalField<String>(json, 'phone'),
  );
}

ConversationAgent _agentFromJson(Object? value) {
  final json = jsonObject(value);
  return ConversationAgent(
    id: optionalField<String>(json, 'id'),
    name: requiredField<String>(json, 'name'),
    displayName: optionalField<String>(json, 'display_name'),
    aiRepliesEnabled: optionalField<bool>(json, 'ai_replies_enabled') ?? true,
  );
}

T? _orNull<T extends Object>(T Function() read) {
  try {
    return read();
  } on UnexpectedResponseFailure {
    return null;
  }
}

/// null khi dòng hỏng.
ConversationSummary? summaryOrNull(Object? value) =>
    _orNull(() => summaryFromJson(value));

ConversationSummary summaryFromJson(Object? value) {
  final json = jsonObject(value);
  return ConversationSummary(
    sessionId: requiredId(json, 'session_id'),
    customer: _customerFromJson(json['customer']),
    agent: _agentFromJson(json['agent']),
    status: ConversationStatus.fromWire(requiredField<String>(json, 'status')),
    updatedAt: _requiredTime(json, 'updated_at'),
    messageCount: requiredField<int>(json, 'message_count'),
    lastMessage: optionalField<String>(json, 'last_message'),
    channel: optionalField<String>(json, 'channel') ?? 'web',
    groupId: optionalField<String>(json, 'group_id'),
    userId: optionalField<String>(json, 'user_id'),
    userName: optionalField<String>(json, 'user_name'),
    handedOverAt: _parseTime(json['handed_over_at']),
    channelPageId: optionalField<String>(json, 'channel_page_id'),
    channelPageName: optionalField<String>(json, 'channel_page_name'),
    channelAiEnabled: optionalField<bool>(json, 'channel_ai_enabled'),
    title: optionalField<String>(json, 'title'),
    sentimentLabel: optionalField<String>(json, 'sentiment_label'),
    snoozedUntil: _parseTime(json['snoozed_until']),
    aiPausedUntil: _parseTime(json['ai_paused_until']),
    importedAt: _parseTime(json['imported_at']),
  );
}

InboxCounts countsFromJson(Object? value) {
  final json = jsonObject(value);
  int optionalCount(String key) => optionalField<int>(json, key) ?? 0;
  final channels = optionalField<JsonMap>(json, 'channels') ?? const {};
  return InboxCounts(
    open: requiredField<int>(json, 'open'),
    waitingForHuman: requiredField<int>(json, 'waiting_for_human'),
    assignedToMe: requiredField<int>(json, 'assigned_to_me'),
    aiHandling: optionalCount('ai_handling'),
    negative: optionalCount('negative'),
    resolvedByAiToday: optionalCount('resolved_by_ai_today'),
    mentions: optionalCount('mentions'),
    snoozed: optionalCount('snoozed'),
    channels: {
      for (final MapEntry(:key, :value) in channels.entries)
        if (value is int) key: value,
    },
  );
}

/// Ghép link tệp tương đối với origin của server.
typedef FileResolver = Uri Function(String url);

ConversationDetail detailFromJson(
  Object? value, {
  required FileResolver resolveFile,
}) {
  final json = jsonObject(value);
  final createdAt = _requiredTime(json, 'created_at');
  return ConversationDetail(
    sessionId: requiredId(json, 'session_id'),
    customer: _customerFromJson(json['customer']),
    agent: _agentFromJson(json['agent']),
    status: ConversationStatus.fromWire(requiredField<String>(json, 'status')),
    createdAt: createdAt,
    updatedAt: _requiredTime(json, 'updated_at'),
    messages: _threadFromJson(
      jsonList(json['messages']),
      startedAt: createdAt,
      resolveFile: resolveFile,
    ),
    notes: _optionalList(
      json,
      'notes',
      (item) => _orNull(() => noteFromJson(item)),
    ).nonNulls.toList(),
    channelAccountId: optionalField<String>(json, 'channel_account_id'),
    transferReason: optionalField<String>(json, 'transfer_reason'),
    transferDescription: optionalField<String>(json, 'transfer_description'),
    channel: optionalField<String>(json, 'channel') ?? 'web',
    groupId: optionalField<String>(json, 'group_id'),
    userId: optionalField<String>(json, 'user_id'),
    userName: optionalField<String>(json, 'user_name'),
    handedOverAt: _parseTime(json['handed_over_at']),
    channelPageId: optionalField<String>(json, 'channel_page_id'),
    channelPageName: optionalField<String>(json, 'channel_page_name'),
    channelAiEnabled: optionalField<bool>(json, 'channel_ai_enabled'),
    title: optionalField<String>(json, 'title'),
    sentimentLabel: optionalField<String>(json, 'sentiment_label'),
    snoozedUntil: _parseTime(json['snoozed_until']),
    aiPausedUntil: _parseTime(json['ai_paused_until']),
    importedAt: _parseTime(json['imported_at']),
  );
}

/// Tin hỏng vẫn giữ chỗ, thành loại lạ với những gì còn đọc được; thiếu giờ
/// thì lấy giờ tin liền trước.
List<Message> _threadFromJson(
  List<Object?> items, {
  required DateTime startedAt,
  required FileResolver resolveFile,
}) {
  final messages = <Message>[];
  var time = startedAt;
  for (final item in items) {
    final message =
        _orNull(() => messageFromJson(item, resolveFile: resolveFile)) ??
        _brokenMessage(item, time, resolveFile);
    time = message.createdAt;
    messages.add(message);
  }
  return messages;
}

Message _brokenMessage(Object? value, DateTime time, FileResolver resolveFile) {
  final json = value is JsonMap ? value : const <String, Object?>{};
  return Message(
    id: optionalField<int>(json, 'id'),
    message: optionalField<String>(json, 'message'),
    messageType: MessageType.unknown,
    createdAt: _parseTime(json['created_at']) ?? time,
    attachments: _attachmentsFromJson(json, resolveFile),
    clientId: optionalField<String>(json, 'client_id'),
  );
}

ConversationNote noteFromJson(Object? value) {
  final json = jsonObject(value);
  return ConversationNote(
    id: requiredField<int>(json, 'id'),
    body: requiredField<String>(json, 'body'),
    createdAt: _requiredTime(json, 'created_at'),
    userId: optionalField<String>(json, 'user_id'),
    userName: optionalField<String>(json, 'user_name'),
    agentName: optionalField<String>(json, 'agent_name'),
  );
}

Message messageFromJson(Object? value, {required FileResolver resolveFile}) {
  final json = jsonObject(value);
  final channelStatus = optionalField<String>(json, 'channel_status');
  return Message(
    id: optionalField<int>(json, 'id'),
    message: optionalField<String>(json, 'message'),
    messageType: MessageType.fromWire(
      requiredField<String>(json, 'message_type'),
    ),
    createdAt: _requiredTime(json, 'created_at'),
    attributes: optionalField<JsonMap>(json, 'attributes') ?? const {},
    channelStatus: channelStatus == null
        ? null
        : ChannelStatus.fromWire(channelStatus),
    agentName: optionalField<String>(json, 'agent_name'),
    userId: optionalField<String>(json, 'user_id'),
    userName: optionalField<String>(json, 'user_name'),
    attachments: _attachmentsFromJson(json, resolveFile),
    products: _productsFromJson(json['shopify_output']),
    clientId: optionalField<String>(json, 'client_id'),
  );
}

List<Attachment> _attachmentsFromJson(JsonMap json, FileResolver resolveFile) =>
    _optionalList(
      json,
      'attachments',
      (item) => _attachmentFromJson(item, resolveFile),
    ).nonNulls.toList();

/// Tệp không mở được (thiếu id hay link, link không phải web) thì bỏ, để một
/// tệp hỏng không làm mất cả hội thoại.
Attachment? _attachmentFromJson(Object? value, FileResolver resolveFile) {
  if (value is! JsonMap) return null;
  final id = optionalField<int>(value, 'id');
  final url = optionalField<String>(value, 'file_url')?.trim() ?? '';
  if (id == null || url.isEmpty) return null;
  final Uri fileUrl;
  try {
    fileUrl = resolveFile(url);
  } on FormatException {
    return null;
  }
  if (!fileUrl.isScheme('https') && !fileUrl.isScheme('http')) return null;
  return Attachment(
    id: id,
    filename: optionalField<String>(value, 'filename') ?? '',
    fileUrl: fileUrl,
    contentType: optionalField<String>(value, 'content_type') ?? '',
    fileSize: optionalField<int>(value, 'file_size') ?? 0,
    caption: optionalField<String>(value, 'caption'),
  );
}

List<ProductLine> _productsFromJson(Object? value) {
  if (value is! JsonMap) return const [];
  return _optionalList(value, 'products', (item) {
    if (item is! JsonMap) return null;
    final title = _text(item, 'title');
    if (title == null) return null;
    final price = _text(item, 'price');
    final currency = _text(item, 'currency');
    return ProductLine(
      title: title,
      price:
          _text(item, 'price_formatted') ??
          (price == null || currency == null ? price : '$price $currency'),
    );
  }).nonNulls.toList();
}

/// Chuỗi đã cắt khoảng trắng; rỗng thì null.
String? _text(JsonMap json, String key) {
  final text = optionalField<String>(json, key)?.trim() ?? '';
  return text.isEmpty ? null : text;
}

ReplyResult replyResultFromJson(
  Object? value, {
  required FileResolver resolveFile,
}) {
  final json = jsonObject(value);
  return ReplyResult(
    message: messageFromJson(json['message'], resolveFile: resolveFile),
    deliveryError: _text(json, 'delivery_error'),
    canTemplate: optionalField<bool>(json, 'can_template') ?? false,
  );
}
