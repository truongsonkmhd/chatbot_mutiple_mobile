import '../models/analytics.dart';

abstract interface class AnalyticsRepository {
  Future<AnalyticsOverview> fetchOverview(AnalyticsRange range);
  Future<TeamPerformance> fetchTeam(AnalyticsRange range);
  Future<SentimentReport> fetchSentiment(AnalyticsRange range);
}
