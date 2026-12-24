import '../core/failure.dart';
import '../models/ticket.dart';
import '../repositories/ticket_repository.dart';
import 'api_client.dart';
import 'json_mappers.dart';
import 'ticket_mappers.dart';

final class ApiTicketRepository implements TicketRepository {
  const ApiTicketRepository(this._api);

  final ApiClient _api;

  static const _tickets = '/tickets';

  /// Số phiếu mới được xem lại khi tìm phiếu vừa tạo.
  static const _createdToCheck = 5;

  static const _openStatuses = [
    TicketStatus.open,
    TicketStatus.triaging,
    TicketStatus.investigating,
    TicketStatus.awaitingApproval,
    TicketStatus.inProgress,
    TicketStatus.reopened,
    TicketStatus.pendingConfirmation,
  ];

  static List<TicketStatus>? _statuses(TicketGroup group) => switch (group) {
    TicketGroup.open => _openStatuses,
    TicketGroup.awaiting => const [TicketStatus.awaitingApproval],
    TicketGroup.done => const [TicketStatus.resolved, TicketStatus.closed],
    TicketGroup.all => null,
  };

  @override
  Future<TicketPage> fetchPage(
    TicketQuery query, {
    required String currentUserId,
    int page = 1,
  }) {
    final search = query.search.trim();
    return _page(page, {
      'status': ?_statuses(query.group)?.map((s) => s.wire).join(','),
      'priority': ?query.priority?.wire,
      ...switch (query.owner) {
        TicketOwner.anyone => const {},
        TicketOwner.mine => {'assignee_id': currentUserId},
        TicketOwner.nobody => const {'unassigned': 'true'},
      },
      if (search.isNotEmpty) 'search': search,
      'sort': 'updated',
    });
  }

  Future<TicketPage> _page(int page, Map<String, String> query) async {
    final json = jsonObject(
      await _api.get(
        _tickets,
        query: {
          ...query,
          'page': '$page',
          'page_size': '${TicketRepository.pageSize}',
        },
      ),
    );
    final raw = jsonList(json['tickets']);
    final rows = [for (final row in raw) ?ticketSummaryOrNull(row)];
    // Không đọc được dòng nào thì báo lỗi, đừng để trông như danh sách trống.
    if (raw.isNotEmpty && rows.isEmpty) throw const UnexpectedResponseFailure();
    final total = requiredField<int>(jsonObject(json['pagination']), 'total');
    return TicketPage(
      rows: rows,
      total: total,
      hasMore: raw.isNotEmpty && page * TicketRepository.pageSize < total,
    );
  }

  @override
  Future<TicketStats> fetchStats() async =>
      ticketStatsFromJson(await _api.get('$_tickets/stats'));

  @override
  Future<TicketDetail> fetch(String ticketId) async =>
      ticketDetailFromJson(await _api.get(_path(ticketId)));

  @override
  Future<TicketFindings> fetchFindings(String ticketId) async =>
      ticketFindingsFromJson(
        await _api.get('${_path(ticketId)}/investigation'),
      );

  @override
  Future<Ticket> setStatus(String ticketId, TicketStatus status) => _patch(
    ticketId,
    {'status': status.wire},
    achieved: (ticket) => ticket.status == status,
  );

  @override
  Future<Ticket> setPriority(String ticketId, TicketPriority priority) =>
      _patch(ticketId, {
        'priority': priority.wire,
      }, achieved: (ticket) => ticket.priority == priority);

  @override
  Future<Ticket> assign(String ticketId, String? userId) => _patch(ticketId, {
    'assignee_user_id': userId,
  }, achieved: (ticket) => ticket.assigneeId == userId);

  Future<Ticket> _patch(
    String ticketId,
    JsonMap change, {
    required bool Function(Ticket ticket) achieved,
  }) => _change(
    ticketId,
    () => _api.patch(_path(ticketId), json: change),
    achieved: achieved,
  );

  @override
  Future<Ticket> resolve(
    String ticketId, {
    required TicketOutcome outcome,
    required String customerMessage,
  }) => _change(
    ticketId,
    () => _api.post(
      '${_path(ticketId)}/resolve',
      json: {
        'outcome': outcome.wire,
        if (customerMessage.isNotEmpty) 'customer_message': customerMessage,
      },
      timeout: ApiClient.customerSendTimeout,
    ),
    // Đồng nghiệp có thể vừa giải quyết với lời nhắn khác.
    achieved: (ticket) =>
        ticket.status.settled &&
        ticket.outcome == outcome &&
        (customerMessage.isEmpty || ticket.customerMessage == customerMessage),
  );

  @override
  Future<Ticket> reopen(String ticketId) => _change(
    ticketId,
    () =>
        _api.post('${_path(ticketId)}/reopen', json: const <String, Object?>{}),
    achieved: (ticket) => ticket.status == TicketStatus.reopened,
  );

  Future<Ticket> _change(
    String ticketId,
    Future<Object?> Function() send, {
    required bool Function(Ticket ticket) achieved,
  }) => _settle(() async => ticketFromJson(await send()), () async {
    final ticket = (await fetch(ticketId)).ticket;
    return achieved(ticket) ? ticket : null;
  });

  @override
  Future<TicketActivity> addComment(
    String ticketId,
    TicketComment comment, {
    required String currentUserId,
    required Set<String> knownIds,
  }) => _settle(
    () async => ticketActivityFromJson(
      await _api.post(
        '${_path(ticketId)}/comments',
        json: {'body': comment.body, 'is_internal': comment.internal},
        timeout: comment.internal
            ? ApiClient.defaultTimeout
            : ApiClient.customerSendTimeout,
      ),
    ),
    () => findComment(
      ticketId,
      comment,
      currentUserId: currentUserId,
      knownIds: knownIds,
    ),
  );

  @override
  Future<TicketActivity?> findComment(
    String ticketId,
    TicketComment comment, {
    required String currentUserId,
    required Set<String> knownIds,
  }) async => (await fetch(ticketId)).activities
      .where(
        (activity) =>
            activity.kind == TicketActivityKind.comment &&
            activity.actorId == currentUserId &&
            activity.internal == comment.internal &&
            activity.body == comment.body.trim() &&
            !knownIds.contains(activity.id),
      )
      .firstOrNull;

  @override
  Future<Ticket?> fetchBySession(String sessionId) async {
    final json = await _api.get(
      '$_tickets/by-session/${Uri.encodeComponent(sessionId)}',
    );
    return json == null ? null : ticketFromJson(json);
  }

  @override
  Future<({String title, String description})> draftFromSession(
    String sessionId,
  ) async {
    final json = jsonObject(
      await _api.get(
        '$_tickets/draft-from-session/${Uri.encodeComponent(sessionId)}',
      ),
    );
    return (
      title: optionalField<String>(json, 'title') ?? '',
      description: optionalField<String>(json, 'description') ?? '',
    );
  }

  Future<List<TicketSummary>> _newest() async =>
      (await _page(1, const {'sort': 'created'})).rows;

  @override
  Future<int> newestNumber() async => (await _newest()).fold<int>(
    0,
    (newest, row) => row.number > newest ? row.number : newest,
  );

  @override
  Future<Ticket> create(
    TicketDraft draft, {
    required String currentUserId,
    required int after,
  }) => _settle(
    () async => ticketDetailFromJson(
      await _api.post(
        _tickets,
        json: {
          'title': draft.title,
          if (draft.description.isNotEmpty) 'description': draft.description,
          'priority': draft.priority.wire,
          'session_id': ?draft.sessionId,
          'customer_email': ?draft.customerEmail,
          'customer_name': ?draft.customerName,
        },
        timeout: ApiClient.customerSendTimeout,
      ),
    ).ticket,
    () => findCreated(draft, currentUserId: currentUserId, after: after),
  );

  @override
  Future<Ticket?> findCreated(
    TicketDraft draft, {
    required String currentUserId,
    required int after,
  }) async {
    final newer = (await _newest()).where((row) => row.number > after);
    for (final row in newer.take(_createdToCheck)) {
      final detail = await fetch(row.id);
      final ticket = detail.ticket;
      final sessionId = draft.sessionId;
      // AI có thể đã viết lại tiêu đề.
      if (ticket.createdById == currentUserId &&
          (ticket.title == draft.title ||
              ticket.originalTitle == draft.title) &&
          (sessionId == null || detail.sessionIds.contains(sessionId))) {
        return ticket;
      }
    }
    return null;
  }

  /// Không rõ kết quả thì hỏi [check] chứ không gửi lại; không thấy hoặc
  /// không hỏi được thì ném lỗi gốc.
  static Future<T> _settle<T extends Object>(
    Future<T> Function() send,
    Future<T?> Function() check,
  ) async {
    try {
      return await send();
    } on AppFailure catch (failure) {
      if (!failure.outcomeUnknown) rethrow;
      final T? found;
      try {
        found = await check();
      } on SessionChangedFailure {
        rethrow;
      } on AppFailure {
        throw failure;
      }
      if (found == null) rethrow;
      return found;
    }
  }

  static String _path(String ticketId) =>
      '$_tickets/${Uri.encodeComponent(ticketId)}';
}
