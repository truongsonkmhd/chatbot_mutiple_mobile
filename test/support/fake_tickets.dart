import 'package:chatbot_mutiple_mobile/models/ticket.dart';
import 'package:chatbot_mutiple_mobile/repositories/ticket_repository.dart';

import 'fixtures.dart';

Ticket testTicket(
  int n, {
  TicketStatus status = TicketStatus.open,
  TicketPriority priority = TicketPriority.high,
  String? assigneeId,
  String? assigneeName,
}) => Ticket(
  id: 'phieu-$n',
  number: n,
  code: 'TKT-$n',
  title: 'Phiếu số $n',
  status: status,
  priority: priority,
  assigneeId: assigneeId,
  assigneeName: assigneeName,
  updatedAt: testNow,
);

TicketActivity testComment(String id, String body, {bool internal = true}) =>
    TicketActivity(
      id: id,
      kind: TicketActivityKind.comment,
      actor: TicketActor.user,
      actorId: myUserId,
      body: body,
      internal: internal,
      createdAt: testNow,
    );

/// Ghi lại lệnh vào [calls]; mỗi `on...` thay được để ném lỗi hoặc giữ lại.
class FakeTicketRepository implements TicketRepository {
  /// Cắt theo trang, không lọc theo query.
  List<TicketSummary> rows = [];
  TicketStats stats = const TicketStats(
    open: 12,
    awaitingApproval: 3,
    dueSoon: 2,
  );
  TicketDetail detail = TicketDetail(ticket: testTicket(1));
  TicketFindings findings = const TicketFindings();
  Ticket? ofSession;

  final List<({TicketQuery query, int page})> pageCalls = [];
  final List<String> calls = [];

  late Future<TicketPage> Function(int page) onPage = (page) async {
    const size = TicketRepository.pageSize;
    return TicketPage(
      rows: rows.skip((page - 1) * size).take(size).toList(),
      total: rows.length,
      hasMore: page * size < rows.length,
    );
  };
  late Future<TicketStats> Function() onStats = () async => stats;
  late Future<TicketDetail> Function() onFetch = () async => detail;
  late Future<Ticket> Function() onWrite = () async => detail.ticket;
  Future<TicketActivity> Function(TicketComment comment) onComment = (
    comment,
  ) async => testComment('moi', comment.body, internal: comment.internal);
  Future<TicketActivity?> Function(TicketComment comment) onFindComment = (
    _,
  ) async => null;
  Future<({String title, String description})> Function() onDraft = () async =>
      (title: 'Bản nháp', description: 'Mô tả nháp');
  late Future<Ticket?> Function() onBySession = () async => ofSession;
  Future<Ticket> Function(TicketDraft draft) onCreate = (_) async =>
      testTicket(9);
  Future<Ticket?> Function(TicketDraft draft) onFindCreated = (_) async => null;

  Future<Ticket> _write(String call) {
    calls.add(call);
    return onWrite();
  }

  @override
  Future<TicketPage> fetchPage(
    TicketQuery query, {
    required String currentUserId,
    int page = 1,
  }) {
    pageCalls.add((query: query, page: page));
    return onPage(page);
  }

  @override
  Future<TicketStats> fetchStats() => onStats();

  @override
  Future<TicketDetail> fetch(String ticketId) {
    calls.add('fetch');
    return onFetch();
  }

  @override
  Future<TicketFindings> fetchFindings(String ticketId) async {
    calls.add('findings');
    return findings;
  }

  @override
  Future<Ticket> setStatus(String ticketId, TicketStatus status) =>
      _write('status ${status.wire}');
  @override
  Future<Ticket> setPriority(String ticketId, TicketPriority priority) =>
      _write('priority ${priority.wire}');
  @override
  Future<Ticket> assign(String ticketId, String? userId) =>
      _write('assign $userId');
  @override
  Future<Ticket> resolve(
    String ticketId, {
    required TicketOutcome outcome,
    required String customerMessage,
  }) => _write('resolve ${outcome.wire} "$customerMessage"');
  @override
  Future<Ticket> reopen(String ticketId) => _write('reopen');

  @override
  Future<TicketActivity> addComment(
    String ticketId,
    TicketComment comment, {
    required String currentUserId,
    required Set<String> knownIds,
  }) {
    calls.add('${comment.internal ? 'note' : 'customer'} ${comment.body}');
    return onComment(comment);
  }

  @override
  Future<TicketActivity?> findComment(
    String ticketId,
    TicketComment comment, {
    required String currentUserId,
    required Set<String> knownIds,
  }) {
    calls.add('find ${comment.body}');
    return onFindComment(comment);
  }

  @override
  Future<Ticket?> fetchBySession(String sessionId) => onBySession();
  @override
  Future<({String title, String description})> draftFromSession(
    String sessionId,
  ) => onDraft();

  @override
  Future<int> newestNumber() async {
    calls.add('newest');
    return 8;
  }

  @override
  Future<Ticket> create(
    TicketDraft draft, {
    required String currentUserId,
    required int after,
  }) {
    calls.add('create ${draft.title}');
    return onCreate(draft);
  }

  @override
  Future<Ticket?> findCreated(
    TicketDraft draft, {
    required String currentUserId,
    required int after,
  }) {
    calls.add('findCreated ${draft.title}');
    return onFindCreated(draft);
  }
}
