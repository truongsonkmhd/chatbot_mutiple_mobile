import '../models/conversation.dart';
import '../repositories/inbox_repository.dart';
import 'api_client.dart';
import 'json_mappers.dart';

final class ApiInboxRepository implements InboxRepository {
  const ApiInboxRepository(this._api);

  static const _maxSearchLength = 100;

  final ApiClient _api;

  @override
  Future<List<ConversationSummary>> fetchPage(
    InboxQuery query, {
    int skip = 0,
    int limit = InboxRepository.pageSize,
  }) async {
    final search = String.fromCharCodes(
      query.search.trim().runes.take(_maxSearchLength),
    );
    final json = await _api.get(
      '/chats/recent',
      query: {
        'view': query.view.wire,
        'sort': query.sort.wire,
        'skip': '$skip',
        'limit': '${limit.clamp(1, InboxRepository.maxLimit)}',
        if (search.isNotEmpty) 'q': search,
        'channel': ?query.channel,
      },
    );
    return [for (final row in jsonList(json)) summaryFromJson(row)];
  }

  @override
  Future<InboxCounts> fetchCounts({required DateTime todayStart}) async =>
      countsFromJson(
        await _api.get(
          '/chats/counts',
          query: {'today_start': todayStart.toUtc().toIso8601String()},
        ),
      );
}
