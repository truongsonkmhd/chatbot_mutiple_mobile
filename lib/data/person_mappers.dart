/// Đổi JSON của danh sách khách sang model, cùng luật với `json_mappers.dart`:
/// dòng, mốc thời gian hay cuộc trò chuyện hỏng thì bỏ, không làm hỏng cả màn.
library;

import '../core/failure.dart';
import '../models/conversation.dart';
import '../models/person.dart';
import 'json_mappers.dart';

/// null khi dòng hỏng.
PersonSummary? personSummaryOrNull(Object? value) => _orNull(() {
  final json = jsonObject(value);
  return PersonSummary(
    id: requiredId(json, 'id'),
    stage: PersonStage.fromWire(json['lead_stage']),
    name: _text(json, 'name'),
    email: _text(json, 'email'),
    phone: _text(json, 'phone'),
    qualified: optionalField<bool>(json, 'qualified') ?? false,
    source: _sourceFromJson(json['source']),
    lastActivity: optionalTime(json, 'last_activity'),
  );
});

PersonDetail personFromJson(Object? value) {
  final json = jsonObject(value);
  return PersonDetail(
    id: requiredId(json, 'id'),
    stage: PersonStage.fromWire(json['lead_stage']),
    name: _text(json, 'name'),
    email: _text(json, 'email'),
    phone: _text(json, 'phone'),
    identified: optionalField<bool>(json, 'identified') ?? false,
    qualified: optionalField<bool>(json, 'qualified') ?? false,
    source: _sourceFromJson(json['source']),
    summary: _text(json, 'summary'),
    attributes: optionalField<JsonMap>(json, 'captured_attributes') ?? const {},
    timeline: _list(json, 'timeline', (item) {
      final at = optionalTime(item, 'at');
      return at == null
          ? null
          : PersonMilestone(stage: PersonStage.fromWire(item['stage']), at: at);
    }),
    conversations: _list(
      json,
      'conversations',
      (item) => PersonConversation(
        sessionId: requiredId(item, 'session_id'),
        status: ConversationStatus.fromWire(item['status']),
        agentName: _text(item, 'agent_name'),
        lastMessage: _text(item, 'last_message'),
        createdAt: optionalTime(item, 'created_at'),
      ),
    ),
  );
}

PeopleStats peopleStatsFromJson(Object? value) {
  final json = jsonObject(value);
  int count(String key) => optionalField<int>(json, key) ?? 0;
  return PeopleStats(
    identified: requiredField<int>(json, 'total_people'),
    anonymous: count('anonymous'),
    signedIn: count('signed_in'),
    newLeads: count('new_leads_7d'),
    customers: count('customers'),
  );
}

PersonSource _sourceFromJson(Object? value) => value is JsonMap
    ? PersonSource(
        channel: _text(value, 'channel'),
        pageUrl: _text(value, 'page_url'),
      )
    : const PersonSource();

List<T> _list<T extends Object>(
  JsonMap json,
  String key,
  T? Function(JsonMap item) read,
) => [
  for (final item in optionalField<List<Object?>>(json, key) ?? const [])
    ?_orNull(() => read(jsonObject(item))),
];

T? _orNull<T extends Object>(T? Function() read) {
  try {
    return read();
  } on UnexpectedResponseFailure {
    return null;
  }
}

String? _text(JsonMap json, String key) {
  final text = optionalField<String>(json, key)?.trim() ?? '';
  return text.isEmpty ? null : text;
}
