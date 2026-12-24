import '../models/ticket.dart';
import '../repositories/ticket_repository.dart';
import 'strings.dart';

/// Chữ của phần phiếu hỗ trợ.
abstract final class TicketStrings {
  static const title = 'Phiếu hỗ trợ';

  /// Trên thanh dưới, chỗ hẹp.
  static const tab = 'Phiếu';

  // Danh sách
  static const searchHint = 'Tìm tiêu đề, mô tả hoặc số phiếu';
  static const searchLabel = 'Tìm phiếu';
  static const loading = 'Đang tải phiếu…';
  static const loadFailed = 'Không tải được danh sách phiếu.';
  static const denied =
      'Bạn không có quyền xem phiếu hỗ trợ. Hãy nhờ quản trị viên.';
  static const notInPlan =
      'Tổ chức chưa dùng được phiếu hỗ trợ: gói dịch vụ chưa có hoặc đã hết '
      'hạn. Hãy nhờ quản trị viên.';
  static const filterGroup = 'Lọc theo trạng thái';
  static const filters = 'Bộ lọc';
  static const filterPriority = 'Lọc theo ưu tiên';
  static const filterOwner = 'Lọc theo người phụ trách';
  static const anyPriority = 'Mọi mức ưu tiên';
  static const unassigned = 'Chưa giao';
  static const filterEmpty = 'Không có phiếu nào ở mục này.';
  static const empty = 'Chưa có phiếu nào.';
  static const create = 'Tạo phiếu';
  static String searchEmpty(String query) => 'Không tìm thấy phiếu "$query".';
  static String total(int count) => '$count phiếu.';
  static String dueSoon(int count) => 'Quá hạn hoặc sắp quá hạn: $count.';

  static String groupLabel(TicketGroup group) => switch (group) {
    TicketGroup.open => 'Đang mở',
    TicketGroup.awaiting => 'Chờ duyệt',
    TicketGroup.done => 'Đã xong',
    TicketGroup.all => 'Tất cả',
  };

  static String ownerLabel(TicketOwner owner) => switch (owner) {
    TicketOwner.anyone => 'Mọi người',
    TicketOwner.mine => 'Của tôi',
    TicketOwner.nobody => unassigned,
  };

  static String statusLabel(TicketStatus status) => switch (status) {
    TicketStatus.open => 'Đang mở',
    TicketStatus.triaging => 'AI đang phân loại',
    TicketStatus.investigating => 'AI đang điều tra',
    TicketStatus.awaitingApproval => 'Chờ duyệt',
    TicketStatus.inProgress => 'Đang xử lý',
    TicketStatus.pendingConfirmation => 'Chờ khách xác nhận',
    TicketStatus.resolved => 'Đã giải quyết',
    TicketStatus.closed => 'Đã đóng',
    TicketStatus.reopened => 'Đã mở lại',
    TicketStatus.unknown => AppStrings.chipUnknown,
  };

  static String priorityLabel(TicketPriority priority) => switch (priority) {
    TicketPriority.urgent => 'Khẩn cấp',
    TicketPriority.high => 'Cao',
    TicketPriority.medium => 'Trung bình',
    TicketPriority.low => 'Thấp',
    TicketPriority.unknown => 'Chưa rõ',
  };

  static String priorityFact(TicketPriority priority) =>
      'Ưu tiên: ${priorityLabel(priority).toLowerCase()}';

  static String? aiLabel(TicketAiState? state) => switch (state) {
    TicketAiState.investigating => 'AI đang làm',
    TicketAiState.awaiting => 'AI chờ duyệt đề xuất',
    TicketAiState.resolved => 'AI đã giải quyết',
    TicketAiState.human || null => null,
  };

  static String due(DateTime at, DateTime now) => at.isAfter(now)
      ? 'Còn ${_remaining(at.difference(now).inMinutes)}'
      : 'Quá hạn';

  static String _remaining(int minutes) {
    final days = minutes ~/ (60 * 24);
    return days > 0 ? '$days ngày' : AppStrings.waitDuration(minutes);
  }

  static String updated(DateTime at, DateTime now) =>
      'Cập nhật ${AppStrings.elapsed(at, now)}';

  static String at(DateTime time, DateTime now) =>
      '${AppStrings.clockTime(time)}, ${AppStrings.dayLabel(time, now)}';

  // Chi tiết
  static const ticketLoading = 'Đang tải phiếu…';
  static const ticketLoadFailed = 'Không tải được phiếu này.';
  static const ticketGone = 'Không còn phiếu này.';
  static String originally(String title) => 'Tiêu đề ban đầu: $title';
  static const status = 'Trạng thái';
  static const priority = 'Mức ưu tiên';
  static const assignee = 'Người phụ trách';
  static const customer = 'Khách hàng';
  static const noCustomer = 'Chưa gắn khách';
  static const deadline = 'Hạn giải quyết';
  static const createdAt = 'Tạo lúc';
  static const tags = 'Nhãn';
  static const description = 'Mô tả';
  static const noDescription = 'Chưa có mô tả.';
  static const aiSummary = 'Tóm tắt của AI';
  static const outcome = 'Kết quả';
  static const customerMessage = 'Lời nhắn khách khi giải quyết';
  static const conversations = 'Cuộc trò chuyện';
  static const openConversation = 'Mở cuộc trò chuyện';
  static const openLatestConversation = 'Mở cuộc trò chuyện mới nhất';
  static String openOlderConversation(int number) =>
      'Mở cuộc trò chuyện cũ hơn, số $number';
  static String you(String name) => '$name (bạn)';

  // AI
  static const ai = 'AI điều tra';
  static const aiOnWeb = 'Xem và duyệt trên bản web.';
  static const proposal = 'Đề xuất xử lý';
  static const cause = 'Tài liệu nguyên nhân';
  static const causeReviewed = 'Đã có, đã duyệt';
  static const causeUnreviewed = 'Đã có, chưa duyệt';

  static String runLabel(TicketRun run) =>
      run.investigation ? 'Lượt điều tra gần nhất' : 'Lượt phân loại gần nhất';

  static String runStatus(TicketRunStatus status) => switch (status) {
    TicketRunStatus.pending => 'Đang chờ chạy',
    TicketRunStatus.running => 'Đang chạy',
    TicketRunStatus.completed => 'Đã xong',
    TicketRunStatus.failed => 'Bị lỗi',
    TicketRunStatus.cancelled => 'Đã huỷ',
    TicketRunStatus.partial => 'Xong một phần, đã hết lượt',
    TicketRunStatus.unknown => AppStrings.chipUnknown,
  };

  static String proposalStatus(TicketProposalStatus status) => switch (status) {
    TicketProposalStatus.pending => 'Chờ duyệt',
    TicketProposalStatus.approved => 'Đã duyệt',
    TicketProposalStatus.rejected => 'Đã từ chối',
    TicketProposalStatus.superseded => 'Đã có đề xuất mới thay',
    TicketProposalStatus.unknown => AppStrings.chipUnknown,
  };

  // Hoạt động
  static const activity = 'Hoạt động';
  static const activityOrder = 'Mới nhất ở trên.';
  static const activityEmpty = 'Chưa có hoạt động nào.';
  static const internalNote = 'Ghi chú nội bộ · Khách không thấy';
  static const sentToCustomer = 'Tin cho khách · Khách đọc được';
  static const customerReplied = 'Khách trả lời';
  static const system = 'Hệ thống';

  static String actor(TicketActivity activity, {required String userId}) =>
      switch (activity.actor) {
        TicketActor.user when activity.actorId == userId => AppStrings.you,
        TicketActor.user => activity.actorName ?? AppStrings.colleague,
        TicketActor.ai => AppStrings.aiAgent,
        TicketActor.customer => AppStrings.visitor,
        TicketActor.system => system,
      };

  /// Chữ kèm theo của máy chủ là tiếng Anh nên câu được dựng lại ở đây.
  static String event(
    TicketActivity activity, {
    required Ticket ticket,
    required String userId,
  }) {
    final from = activity.metadata['from'];
    final to = activity.metadata['to'];
    return switch (activity.kind) {
      TicketActivityKind.comment =>
        activity.internal ? internalNote : sentToCustomer,
      TicketActivityKind.customerNotified => sentToCustomer,
      TicketActivityKind.customerReplied =>
        activity.actor == TicketActor.ai
            ? 'Khách nhắc lại việc này ở cuộc trò chuyện khác'
            : customerReplied,
      TicketActivityKind.statusChange when from == null => 'Tạo phiếu',
      TicketActivityKind.statusChange => _changed(
        'Đổi trạng thái',
        statusLabel(TicketStatus.fromWire(from)),
        statusLabel(TicketStatus.fromWire(to)),
      ),
      TicketActivityKind.priorityChange => _changed(
        'Đổi mức ưu tiên',
        priorityLabel(TicketPriority.fromWire(from)),
        priorityLabel(TicketPriority.fromWire(to)),
      ),
      TicketActivityKind.assignment => _assignment(activity, ticket, userId),
      TicketActivityKind.aiTriage => 'AI đã phân loại phiếu',
      TicketActivityKind.aiStarted => 'AI bắt đầu điều tra',
      TicketActivityKind.aiCompleted => 'AI đã điều tra xong',
      TicketActivityKind.aiProposed => 'AI đề xuất cách xử lý',
      TicketActivityKind.aiApproved => 'Đã duyệt cách xử lý AI đề xuất',
      TicketActivityKind.aiRejected => 'Đã từ chối cách xử lý AI đề xuất',
      TicketActivityKind.customerLinked => 'Đã gắn khách vào phiếu',
      TicketActivityKind.ratingRequested => 'Đã xin khách đánh giá',
      TicketActivityKind.ratingReceived =>
        activity.metadata['score'] is int
            ? 'Khách đánh giá ${activity.metadata['score']}/5'
            : 'Khách đã đánh giá',
      TicketActivityKind.reopened => 'Mở lại phiếu',
      TicketActivityKind.escalated => 'Đã chuyển sang Jira',
      TicketActivityKind.unknown => 'Phiếu được cập nhật',
    };
  }

  static String _changed(String what, String from, String to) =>
      '$what từ $from sang $to';

  static String _assignment(
    TicketActivity activity,
    Ticket ticket,
    String userId,
  ) {
    final id = activity.metadata['assignee_user_id'];
    if (id == null) return 'Bỏ người phụ trách';
    if (id == userId) return 'Giao cho bạn';
    final name = id == ticket.assigneeId ? ticket.assigneeName : null;
    return name == null ? 'Đổi người phụ trách' : 'Giao cho $name';
  }

  // Đổi trạng thái, ưu tiên, người phụ trách
  static const changeStatus = 'Đổi trạng thái';
  static const changePriority = 'Đổi mức ưu tiên';
  static const changeAssignee = 'Đổi người phụ trách';
  static const assignToMe = 'Giao cho tôi';
  static const unassign = 'Bỏ người phụ trách';
  static const assignColleague = 'Chọn đồng nghiệp…';
  static const saving = 'Đang lưu…';
  static const saved = 'Đã lưu.';
  static const saveFailed = 'Chưa lưu được.';
  static const writeDenied = 'Bạn không có quyền sửa phiếu.';
  static const assigneeGone = 'Không còn đồng nghiệp này. Hãy chọn người khác.';
  static const stateMoved =
      'Phiếu vừa đổi trạng thái nên chưa làm được. Hãy xem lại phiếu.';
  static const stillTriaging =
      'AI đang phân loại phiếu này. Chờ một lát rồi giải quyết lại, hoặc đổi '
      'trạng thái trước.';
  static const outcomeUnknown =
      'Chưa rõ máy chủ đã lưu chưa. Hãy xem lại phiếu trước khi thử lại.';

  // Giải quyết, mở lại
  static const resolve = 'Giải quyết';
  static const resolveTitle = 'Giải quyết phiếu';
  static const resolving = 'Đang giải quyết…';
  static const resolved = 'Đã giải quyết phiếu.';
  static const resolveFailed = 'Chưa giải quyết được phiếu.';
  static const resolveAndNotify = 'Giải quyết và báo khách';
  static const resolveNotifies =
      'Khách sẽ nhận tin báo phiếu đã giải quyết, kể cả khi bạn để trống ô '
      'dưới. Phiếu chờ khách xác nhận rồi tự đóng.';
  static const resolveSilent =
      'Phiếu chưa có đường nhắn khách nên khách không nhận tin báo.';
  static const messageToCustomer = 'Lời nhắn thêm cho khách';
  static const messageToCustomerHint =
      'Chuyện gì đã xảy ra, đã xử lý thế nào. Có thể để trống.';
  static const confirmResolve = 'Giải quyết và gửi tin cho khách?';
  static const confirmResolvePlain =
      'Khách sẽ nhận câu báo đã giải quyết theo mẫu của tổ chức.';
  static const reopen = 'Mở lại phiếu';
  static const reopening = 'Đang mở lại…';
  static const reopenTitle = 'Mở lại phiếu này?';
  static const reopenBody = 'Khách không nhận tin báo.';
  static const reopened = 'Đã mở lại phiếu.';
  static const reopenFailed = 'Chưa mở lại được phiếu.';

  static String outcomeLabel(TicketOutcome outcome) => switch (outcome) {
    TicketOutcome.fixed => 'Đã xử lý xong',
    TicketOutcome.workaround => 'Đã xử lý tạm',
    TicketOutcome.escalated => 'Đã chuyển kỹ thuật, sửa chữa',
    TicketOutcome.unresponsive => 'Khách không phản hồi',
    TicketOutcome.duplicate => 'Trùng phiếu',
    TicketOutcome.notABug => 'Không cần xử lý',
    TicketOutcome.cannotReproduce => 'Không kiểm tra được',
  };

  // Bình luận
  static const commentMaxLength = 10000;
  static const writeNote = 'Viết ghi chú nội bộ';
  static const writeCustomer = 'Nhắn khách';
  static const notePrivate = 'Khách không thấy ghi chú này.';
  static const customerPublic = 'Khách sẽ nhận và đọc được tin này.';
  static const noteHint = 'Viết cho đồng nghiệp…';
  static const customerHint = 'Viết cho khách…';
  static const saveNote = 'Lưu ghi chú';
  static const sendToCustomer = 'Gửi cho khách';
  static const confirmSend = 'Gửi tin này cho khách?';
  static const sending = AppStrings.sending;
  static const noteSaved = 'Đã lưu ghi chú.';
  static const customerSent =
      'Máy chủ đã nhận tin cho khách. Xem cuộc trò chuyện để biết tin đã tới '
      'chưa.';
  static const customerSentByEmail =
      'Máy chủ đã nhận tin để gửi vào email của khách.';
  static const noteFailed = 'Chưa lưu được ghi chú.';
  static const customerFailed = 'Chưa gửi được tin cho khách.';
  static const noteDenied = 'Bạn không có quyền ghi chú vào phiếu này.';
  static const customerDenied = 'Bạn không có quyền nhắn khách từ phiếu.';
  static const noteUnknown =
      'Chưa rõ ghi chú đã lưu chưa. Bấm lưu lần nữa thì app kiểm tra trước, có '
      'rồi sẽ không lưu thêm.';
  static const customerUnknown =
      'Chưa rõ tin đã gửi cho khách chưa. Bấm gửi lần nữa thì app kiểm tra '
      'trước, có rồi sẽ không gửi thêm.';
  static const commentAlreadySent =
      'Nội dung ở lần trước đã gửi được. Hãy xem lại trước khi gửi thêm.';
  static const commentRequired = 'Hãy nhập nội dung.';
  static const discardTitle = 'Bỏ nội dung đã nhập?';
  static const discardBody = 'Phần chưa gửi sẽ mất.';
  static const discard = 'Bỏ';
  static const keepEditing = 'Tiếp tục sửa';
  static String tooLong(String what, int max) =>
      '$what dài quá $max ký tự. Hãy rút gọn.';

  // Tạo phiếu
  static const titleMaxLength = 500;
  static const textMaxLength = 20000;
  static const customerNameMaxLength = 200;
  static const drafting = 'Đang soạn từ cuộc trò chuyện…';
  static const drafted =
      'Đã soạn sẵn từ cuộc trò chuyện. Hãy xem và sửa trước khi tạo.';
  static const draftFailed =
      'Chưa soạn sẵn được từ cuộc trò chuyện. Bạn tự điền nhé.';
  static const existingFailed =
      'Chưa kiểm tra được cuộc trò chuyện này đã có phiếu chưa.';
  static String existing(String code) =>
      'Cuộc trò chuyện này đã có phiếu $code.';
  static const openTicket = 'Mở phiếu';
  static const fieldTitle = 'Tiêu đề';
  static const fieldTitleHint = 'Tóm tắt ngắn việc cần làm';
  static const fieldDescriptionHint =
      'Chuyện gì đang xảy ra, ở đâu, từ lúc nào';
  static const customerEmail = 'Email khách (không bắt buộc)';
  static const customerEmailHelp = 'Có email thì khách nhận tin báo về phiếu.';
  static const customerName = 'Tên khách (không bắt buộc)';
  static const titleRequired = 'Hãy nhập tiêu đề.';
  static const emailInvalid = 'Email chưa đúng.';
  static const nameNeedsEmail = 'Hãy nhập email khách, hoặc bỏ trống tên.';
  static const conversationNotified =
      'Khách sẽ nhận tin báo đã ghi nhận phiếu qua cuộc trò chuyện.';
  static const confirmCreate = 'Tạo phiếu và báo cho khách?';
  static const emailNotified = 'Khách sẽ nhận email báo đã ghi nhận phiếu.';
  static const creating = 'Đang tạo…';
  static const createFailed = 'Chưa tạo được phiếu.';
  static const createDenied = 'Bạn không có quyền tạo phiếu.';
  static const createInvalid =
      'Có thông tin chưa hợp lệ. Hãy xem lại các ô đã nhập.';
  static const createUnknown =
      'Chưa rõ phiếu đã tạo chưa. Bấm "Tạo phiếu" lần nữa thì app kiểm tra '
      'trước, có rồi sẽ không tạo thêm.';
  static String alreadyCreated(String code) =>
      'Lần trước đã tạo được phiếu $code với nội dung cũ. Bấm "Tạo phiếu" lần '
      'nữa sẽ tạo thêm một phiếu mới.';
  static String created(String code) => 'Đã tạo phiếu $code.';

  static String rowLabel(List<String?> parts) => [
    for (final part in parts)
      if (part != null && part.isNotEmpty) part,
  ].join(', ');
}
