import '../models/analytics.dart';
import '../repositories/analytics_repository.dart';
import 'analytics_mappers.dart';
import 'api_client.dart';

final class ApiAnalyticsRepository implements AnalyticsRepository {
  const ApiAnalyticsRepository(this._api);

  final ApiClient _api;

  @override
  Future<AnalyticsOverview> fetchOverview(AnalyticsRange range) async =>
      overviewFromJson(await _get('/analytics', range));

  @override
  Future<TeamPerformance> fetchTeam(AnalyticsRange range) async =>
      teamFromJson(await _get('/analytics/agent-performance', range));

  @override
  Future<SentimentReport> fetchSentiment(AnalyticsRange range) async =>
      sentimentFromJson(await _get('/analytics/sentiment', range));

  Future<Object?> _get(String path, AnalyticsRange range) =>
      _api.get(path, query: {'time_range': range.wire});
}
