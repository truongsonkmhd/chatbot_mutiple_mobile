import '../models/ticket.dart';

/// Nhóm trạng thái trong bộ lọc.
enum TicketGroup { open, awaiting, done, all }

enum TicketOwner { anyone, mine, nobody }

typedef TicketQuery = ({
  TicketGroup group,

  /// null là mọi mức.
  TicketPriority? priority,
  TicketOwner owner,
  String search,
});

/// Phiếu sắp tạo. Có [sessionId] thì khách lấy theo hội thoại đó.
typedef TicketDraft = ({
  String title,
  String description,
  TicketPriority priority,
  String? sessionId,
  String? customerEmail,
  String? customerName,
});

/// Bình luận sắp gửi; [internal] false là tin khách nhận được.
typedef TicketComment = ({String body, bool internal});

/// Một trang danh sách. Dòng không đọc được bị bỏ khỏi [rows].
final class TicketPage {
  const TicketPage({
    required this.rows,
    required this.total,
    required this.hasMore,
  });
  final List<TicketSummary> rows;
  final int total;
  final bool hasMore;
}

/// Lệnh ghi không bao giờ tự gửi lại. Khi không rõ kết quả thì đọc lại phiếu;
/// vẫn không thấy thay đổi thì ném lỗi gốc.
abstract interface class TicketRepository {
  static const pageSize = 25;

  /// [page] tính từ 1. [currentUserId] dùng cho [TicketOwner.mine].
  Future<TicketPage> fetchPage(
    TicketQuery query, {
    required String currentUserId,
    int page = 1,
  });
  Future<TicketStats> fetchStats();
  Future<TicketDetail> fetch(String ticketId);
  Future<TicketFindings> fetchFindings(String ticketId);

  Future<Ticket> setStatus(String ticketId, TicketStatus status);
  Future<Ticket> setPriority(String ticketId, TicketPriority priority);

  /// null là bỏ người phụ trách.
  Future<Ticket> assign(String ticketId, String? userId);

  /// Khách nhận tin báo nếu phiếu có đường gửi, kể cả khi [customerMessage]
  /// trống.
  Future<Ticket> resolve(
    String ticketId, {
    required TicketOutcome outcome,
    required String customerMessage,
  });
  Future<Ticket> reopen(String ticketId);

  /// [knownIds]: các hoạt động đã có trước khi gửi, để nhận ra bình luận mới.
  Future<TicketActivity> addComment(
    String ticketId,
    TicketComment comment, {
    required String currentUserId,
    required Set<String> knownIds,
  });

  /// Bình luận đã gửi mà chưa rõ kết quả; null khi không thấy.
  Future<TicketActivity?> findComment(
    String ticketId,
    TicketComment comment, {
    required String currentUserId,
    required Set<String> knownIds,
  });

  /// Phiếu của hội thoại; null khi chưa có.
  Future<Ticket?> fetchBySession(String sessionId);

  /// Tiêu đề và mô tả soạn sẵn từ hội thoại.
  Future<({String title, String description})> draftFromSession(
    String sessionId,
  );

  /// Số của phiếu mới nhất, 0 khi chưa có phiếu nào. Lấy trước khi tạo để
  /// nhận ra phiếu vừa tạo.
  Future<int> newestNumber();

  /// Khách nhận tin báo nếu phiếu có đường gửi.
  Future<Ticket> create(
    TicketDraft draft, {
    required String currentUserId,
    required int after,
  });

  /// Phiếu đã tạo mà chưa rõ kết quả; null khi không thấy.
  Future<Ticket?> findCreated(
    TicketDraft draft, {
    required String currentUserId,
    required int after,
  });
}
