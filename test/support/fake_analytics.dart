import 'package:chatbot_mutiple_mobile/models/analytics.dart';
import 'package:chatbot_mutiple_mobile/repositories/analytics_repository.dart';

/// Mỗi `on...` thay được để ném lỗi hoặc giữ lại.
class FakeAnalyticsRepository implements AnalyticsRepository {
  final List<String> calls = [];

  Future<AnalyticsOverview> Function(AnalyticsRange range) onOverview = (
    _,
  ) async => testOverview();
  Future<TeamPerformance> Function(AnalyticsRange range) onTeam = (_) async =>
      const TeamPerformance();
  Future<SentimentReport> Function(AnalyticsRange range) onSentiment = (
    _,
  ) async => const SentimentReport(positive: 0, neutral: 0, negative: 0);

  @override
  Future<AnalyticsOverview> fetchOverview(AnalyticsRange range) {
    calls.add('overview ${range.wire}');
    return onOverview(range);
  }

  @override
  Future<TeamPerformance> fetchTeam(AnalyticsRange range) {
    calls.add('team ${range.wire}');
    return onTeam(range);
  }

  @override
  Future<SentimentReport> fetchSentiment(AnalyticsRange range) {
    calls.add('sentiment ${range.wire}');
    return onSentiment(range);
  }
}

/// Mỗi giá trị là một ngày, từ 01/12.
List<SeriesPoint> testDays(List<double> values) => [
  for (final (i, value) in values.indexed)
    (at: DateTime(2025, 12, 1 + i), value: value),
];

AnalyticsOverview testOverview({
  int total = 6,
  List<double> values = const [1, 2, 3],
  RatingMetric aiRating = const RatingMetric(),
  String? timezone,
}) => AnalyticsOverview(
  conversations: CountMetric(total: total, points: testDays(values)),
  aiClosures: CountMetric(total: 0, change: 0.04, points: testDays(values)),
  transfers: CountMetric(total: 0, change: -8, points: testDays(values)),
  aiRating: aiRating,
  timezone: timezone,
);
