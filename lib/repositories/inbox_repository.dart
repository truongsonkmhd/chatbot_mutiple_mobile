import '../models/conversation.dart';

/// Một trang hộp thư. Dòng không đọc được bị bỏ khỏi [rows] nhưng vẫn tính
/// trong [rawCount]: tính `skip` và còn trang hay không theo [rawCount].
final class InboxPage {
  const InboxPage({required this.rows, required this.rawCount});
  final List<ConversationSummary> rows;
  final int rawCount;
}

abstract interface class InboxRepository {
  static const pageSize = 25;
  static const maxLimit = 100;

  Future<InboxPage> fetchPage(
    InboxQuery query, {
    int skip = 0,
    int limit = pageSize,
  });
  Future<InboxCounts> fetchCounts({required DateTime todayStart});
}
