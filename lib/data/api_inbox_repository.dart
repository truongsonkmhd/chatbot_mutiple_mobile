import '../core/failure.dart';
import '../models/conversation.dart';
import '../repositories/inbox_repository.dart';
import 'api_client.dart';
import 'json_mappers.dart';

final class ApiInboxRepository implements InboxRepository {
  const ApiInboxRepository(this._api);

  static const _maxSearchLength = 100;

  final ApiClient _api;

  @override
  Future<InboxPage> fetchPage(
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
    final raw = jsonList(json);
    final rows = [for (final row in raw) ?summaryOrNull(row)];
    // Không đọc được dòng nào thì báo lỗi, đừng để trông như hộp thư trống.
    if (skip == 0 && raw.isNotEmpty && rows.isEmpty) {
      throw const UnexpectedResponseFailure();
    }
    return InboxPage(rows: rows, rawCount: raw.length);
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
