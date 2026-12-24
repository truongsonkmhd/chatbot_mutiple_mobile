/// Trạng thái phiếu. Phiếu chờ khách xác nhận vẫn tính là đang mở.
enum TicketStatus {
  open('open'),
  triaging('triaging'),
  investigating('investigating'),
  awaitingApproval('awaiting_approval'),
  inProgress('in_progress'),
  pendingConfirmation('resolved_pending_confirmation'),
  resolved('resolved'),
  closed('closed'),
  reopened('reopened'),
  unknown('');

  const TicketStatus(this.wire);
  final String wire;
  static TicketStatus fromWire(Object? value) =>
      values.firstWhere((e) => e.wire == value, orElse: () => unknown);

  /// Đã giải quyết xong phần của nhóm: mở lại được, không giải quyết nữa.
  bool get settled => switch (this) {
    pendingConfirmation || resolved || closed => true,
    _ => false,
  };

  /// Các trạng thái chọn tay được. Giải quyết và mở lại có nút riêng.
  List<TicketStatus> get choices => switch (this) {
    open => const [inProgress, awaitingApproval],
    triaging || investigating => const [open, inProgress, awaitingApproval],
    awaitingApproval => const [open, inProgress],
    inProgress => const [open, awaitingApproval],
    reopened => const [inProgress, awaitingApproval],
    pendingConfirmation || resolved => const [closed],
    closed || unknown => const [],
  };
}

/// Xếp từ gấp nhất.
enum TicketPriority {
  urgent('urgent'),
  high('high'),
  medium('medium'),
  low('low'),
  unknown('');

  const TicketPriority(this.wire);
  final String wire;
  static const choices = [urgent, high, medium, low];
  static TicketPriority fromWire(Object? value) =>
      values.firstWhere((e) => e.wire == value, orElse: () => unknown);
}

/// Ai đang lo phiếu.
enum TicketAiState {
  investigating('investigating'),
  awaiting('awaiting'),
  human('human'),
  resolved('resolved');

  const TicketAiState(this.wire);
  final String wire;
  static TicketAiState? fromWire(Object? value) =>
      values.where((e) => e.wire == value).firstOrNull;
}

/// Theo thứ tự hay dùng.
enum TicketOutcome {
  fixed('fixed'),
  workaround('workaround'),
  escalated('escalated_external'),
  unresponsive('customer_unresponsive'),
  duplicate('duplicate'),
  notABug('not_a_bug'),
  cannotReproduce('cannot_reproduce');

  const TicketOutcome(this.wire);
  final String wire;
  static TicketOutcome? fromWire(Object? value) =>
      values.where((e) => e.wire == value).firstOrNull;
}

/// Một dòng trong danh sách phiếu.
final class TicketSummary {
  const TicketSummary({
    required this.id,
    required this.number,
    required this.code,
    required this.title,
    required this.status,
    required this.priority,
    this.assigneeId,
    this.assigneeName,
    this.aiState,
    this.dueAt,
    this.updatedAt,
  });

  final String id;

  /// Tăng dần trong tổ chức.
  final int number;

  /// Mã để hiển thị, như "TKT-12".
  final String code;
  final String title;
  final TicketStatus status;
  final TicketPriority priority;
  final String? assigneeId;
  final String? assigneeName;
  final TicketAiState? aiState;

  /// Hạn giải quyết; null khi không có hoặc phiếu đã xong.
  final DateTime? dueAt;
  final DateTime? updatedAt;
}

final class Ticket extends TicketSummary {
  const Ticket({
    required super.id,
    required super.number,
    required super.code,
    required super.title,
    required super.status,
    required super.priority,
    super.assigneeId,
    super.assigneeName,
    super.aiState,
    super.dueAt,
    super.updatedAt,
    this.originalTitle,
    this.description,
    this.aiSummary,
    this.tags = const [],
    this.customerName,
    this.customerEmail,
    this.outcome,
    this.customerMessage,
    this.createdById,
    this.createdAt,
  });

  /// Tiêu đề lúc tạo, khi AI đã viết lại.
  final String? originalTitle;
  final String? description;
  final String? aiSummary;
  final List<String> tags;
  final String? customerName;
  final String? customerEmail;
  final TicketOutcome? outcome;

  /// Lời nhắn khách kèm lúc giải quyết.
  final String? customerMessage;
  final String? createdById;
  final DateTime? createdAt;
}

enum TicketActivityKind {
  comment('comment'),
  statusChange('status_change'),
  assignment('assignment'),
  priorityChange('priority_change'),
  aiTriage('ai_triage'),
  aiStarted('ai_investigation_started'),
  aiCompleted('ai_investigation_completed'),
  aiProposed('ai_resolution_proposed'),
  aiApproved('ai_resolution_approved'),
  aiRejected('ai_resolution_rejected'),
  customerNotified('customer_notified'),
  customerReplied('customer_replied'),
  customerLinked('customer_linked'),
  ratingRequested('csat_requested'),
  ratingReceived('csat_received'),
  reopened('reopened'),
  escalated('jira_escalated'),
  unknown('');

  const TicketActivityKind(this.wire);
  final String wire;
  static TicketActivityKind fromWire(Object? value) =>
      values.firstWhere((e) => e.wire == value, orElse: () => unknown);
}

enum TicketActor {
  user('user'),
  ai('ai'),
  customer('customer'),
  system('system');

  const TicketActor(this.wire);
  final String wire;
  static TicketActor fromWire(Object? value) =>
      values.firstWhere((e) => e.wire == value, orElse: () => system);
}

final class TicketActivity {
  const TicketActivity({
    required this.id,
    required this.kind,
    required this.actor,
    this.actorId,
    this.actorName,
    this.body,
    this.internal = true,
    this.metadata = const {},
    this.createdAt,
  });

  final String id;
  final TicketActivityKind kind;
  final TicketActor actor;
  final String? actorId;
  final String? actorName;
  final String? body;

  /// Chỉ đáng tin với bình luận; việc khác xem [sentToCustomer].
  final bool internal;

  /// Giá trị giữ nguyên kiểu JSON.
  final Map<String, Object?> metadata;
  final DateTime? createdAt;

  /// Lời của nhóm hoặc hệ thống mà khách nhận.
  bool get sentToCustomer => switch (kind) {
    TicketActivityKind.comment => !internal,
    TicketActivityKind.customerNotified => true,
    _ => false,
  };
}

enum TicketRunStatus {
  pending('pending'),
  running('running'),
  completed('completed'),
  failed('failed'),
  cancelled('cancelled'),
  partial('budget_exceeded'),
  unknown('');

  const TicketRunStatus(this.wire);
  final String wire;
  static TicketRunStatus fromWire(Object? value) =>
      values.firstWhere((e) => e.wire == value, orElse: () => unknown);
}

/// Một lượt AI chạy trên phiếu: phân loại hoặc điều tra.
final class TicketRun {
  const TicketRun({
    required this.investigation,
    required this.status,
    this.createdAt,
  });

  /// false là phân loại.
  final bool investigation;
  final TicketRunStatus status;
  final DateTime? createdAt;
}

enum TicketProposalStatus {
  pending('pending'),
  approved('approved'),
  rejected('rejected'),
  superseded('superseded'),
  unknown('');

  const TicketProposalStatus(this.wire);
  final String wire;
  static TicketProposalStatus fromWire(Object? value) =>
      values.firstWhere((e) => e.wire == value, orElse: () => unknown);
}

/// Kết quả điều tra, chỉ phần trạng thái.
final class TicketFindings {
  const TicketFindings({
    this.proposal,
    this.hasCause = false,
    this.causeReviewed = false,
  });

  /// null khi chưa có đề xuất.
  final TicketProposalStatus? proposal;

  /// Đã có tài liệu nguyên nhân.
  final bool hasCause;
  final bool causeReviewed;
}

final class TicketDetail {
  const TicketDetail({
    required this.ticket,
    this.activities = const [],
    this.runs = const [],
    this.sessionIds = const [],
    this.canNotifyCustomer = false,
  });

  final Ticket ticket;

  /// Cũ trước, mới sau.
  final List<TicketActivity> activities;
  final List<TicketRun> runs;

  /// Hội thoại gắn với phiếu, cũ trước, mới sau.
  final List<String> sessionIds;

  /// Có đường gửi tới khách: hội thoại hoặc email.
  final bool canNotifyCustomer;

  TicketDetail withTicket(Ticket ticket) =>
      _copy(ticket: ticket, activities: activities);

  /// Thêm [activity] nếu chưa có.
  TicketDetail withActivity(TicketActivity activity) =>
      activities.any((other) => other.id == activity.id)
      ? this
      : _copy(ticket: ticket, activities: [...activities, activity]);

  TicketDetail _copy({
    required Ticket ticket,
    required List<TicketActivity> activities,
  }) => TicketDetail(
    ticket: ticket,
    activities: activities,
    runs: runs,
    sessionIds: sessionIds,
    canNotifyCustomer: canNotifyCustomer,
  );
}

final class TicketStats {
  const TicketStats({
    required this.open,
    required this.awaitingApproval,
    required this.dueSoon,
  });

  final int open;
  final int awaitingApproval;

  /// Đang mở mà quá hạn hoặc sắp quá hạn.
  final int dueSoon;
}
