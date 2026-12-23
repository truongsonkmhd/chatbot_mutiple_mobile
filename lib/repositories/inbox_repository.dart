import '../models/conversation.dart';

abstract interface class InboxRepository {
  static const pageSize = 25;
  static const maxLimit = 100;

  Future<List<ConversationSummary>> fetchPage(
    InboxQuery query, {
    int skip = 0,
    int limit = pageSize,
  });
  Future<InboxCounts> fetchCounts({required DateTime todayStart});
}
