/// Đổi JSON của phiếu hỗ trợ sang model, cùng luật với `json_mappers.dart`:
/// dòng, hoạt động hay lượt AI hỏng thì bỏ, không làm hỏng cả màn.
library;

import '../core/failure.dart';
import '../models/ticket.dart';
import 'json_mappers.dart';

/// null khi dòng hỏng.
TicketSummary? ticketSummaryOrNull(Object? value) => _orNull(() {
  final json = jsonObject(value);
  return TicketSummary(
    id: requiredId(json, 'id'),
    number: requiredField<int>(json, 'ticket_number'),
    code: requiredField<String>(json, 'display_number'),
    title: requiredField<String>(json, 'title'),
    status: TicketStatus.fromWire(json['status']),
    priority: TicketPriority.fromWire(json['priority']),
    assigneeId: _text(json, 'assignee_user_id'),
    assigneeName: _text(json, 'assignee_name'),
    aiState: TicketAiState.fromWire(json['ai_state']),
    dueAt: optionalTime(json, 'sla_due_at'),
    updatedAt: optionalTime(json, 'updated_at'),
  );
});

Ticket ticketFromJson(Object? value) {
  final json = jsonObject(value);
  final assignee = optionalField<JsonMap>(json, 'assignee') ?? const {};
  final customer = optionalField<JsonMap>(json, 'customer') ?? const {};
  return Ticket(
    id: requiredId(json, 'id'),
    number: requiredField<int>(json, 'ticket_number'),
    code: requiredField<String>(json, 'display_number'),
    title: requiredField<String>(json, 'title'),
    status: TicketStatus.fromWire(json['status']),
    priority: TicketPriority.fromWire(json['priority']),
    assigneeId: _text(json, 'assignee_user_id'),
    assigneeName: _text(assignee, 'full_name') ?? _text(assignee, 'email'),
    aiState: TicketAiState.fromWire(json['ai_state']),
    dueAt: optionalTime(json, 'sla_due_at'),
    updatedAt: optionalTime(json, 'updated_at'),
    originalTitle: _text(json, 'original_title'),
    description: _text(json, 'description'),
    aiSummary: _text(json, 'ai_summary'),
    tags: [
      for (final tag in optionalField<List<Object?>>(json, 'tags') ?? const [])
        if (tag is String && tag.trim().isNotEmpty) tag.trim(),
    ],
    customerName: _text(customer, 'full_name'),
    customerEmail: _text(customer, 'email'),
    outcome: TicketOutcome.fromWire(json['resolution_outcome']),
    customerMessage: _text(json, 'customer_resolution_message'),
    createdById: _text(json, 'created_by_user_id'),
    createdAt: optionalTime(json, 'created_at'),
  );
}

TicketDetail ticketDetailFromJson(Object? value) {
  final json = jsonObject(value);
  return TicketDetail(
    ticket: ticketFromJson(json['ticket']),
    activities: _list(json, 'activities', ticketActivityFromJson),
    runs: _list(json, 'runs', (item) {
      final run = jsonObject(item);
      return TicketRun(
        investigation: run['run_type'] == 'investigation',
        status: TicketRunStatus.fromWire(run['status']),
        createdAt: optionalTime(run, 'created_at'),
      );
    }),
    sessionIds: [
      for (final id
          in optionalField<List<Object?>>(json, 'linked_session_ids') ??
              const [])
        if (id is String && id.isNotEmpty) id,
    ],
    canNotifyCustomer:
        optionalField<bool>(json, 'can_notify_customer') ?? false,
  );
}

TicketActivity ticketActivityFromJson(Object? value) {
  final json = jsonObject(value);
  return TicketActivity(
    id: requiredId(json, 'id'),
    kind: TicketActivityKind.fromWire(json['activity_type']),
    actor: TicketActor.fromWire(json['actor_type']),
    actorId: _text(json, 'actor_user_id'),
    actorName: _text(json, 'actor_name'),
    body: _text(json, 'body'),
    internal: optionalField<bool>(json, 'is_internal') ?? true,
    metadata: optionalField<JsonMap>(json, 'activity_metadata') ?? const {},
    createdAt: optionalTime(json, 'created_at'),
  );
}

TicketFindings ticketFindingsFromJson(Object? value) {
  final json = jsonObject(value);
  final proposal = optionalField<JsonMap>(json, 'proposal');
  final cause = optionalField<JsonMap>(json, 'rca');
  return TicketFindings(
    proposal: proposal == null
        ? null
        : TicketProposalStatus.fromWire(proposal['status']),
    hasCause: cause != null,
    causeReviewed: cause != null && optionalTime(cause, 'reviewed_at') != null,
  );
}

TicketStats ticketStatsFromJson(Object? value) {
  final json = jsonObject(value);
  return TicketStats(
    open: requiredField<int>(json, 'open'),
    awaitingApproval: optionalField<int>(json, 'awaiting_approval') ?? 0,
    dueSoon: optionalField<int>(json, 'sla_breaching') ?? 0,
  );
}

List<T> _list<T extends Object>(
  JsonMap json,
  String key,
  T Function(Object? item) read,
) => [
  for (final item in optionalField<List<Object?>>(json, key) ?? const [])
    ?_orNull(() => read(item)),
];

T? _orNull<T extends Object>(T Function() read) {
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
