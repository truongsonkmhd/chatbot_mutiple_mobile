enum AnalyticsRange {
  day('24h'),
  week('7d'),
  month('30d'),
  quarter('90d');

  const AnalyticsRange(this.wire);
  final String wire;
}

/// Một mốc trên biểu đồ, theo giờ máy. Mốc ngày và tuần là 0 giờ của ngày đó,
/// đúng như lịch của tổ chức.
typedef SeriesPoint = ({DateTime at, double value});

/// [change] là phần trăm so với kỳ trước, null khi kỳ trước không có dữ liệu.
final class CountMetric {
  const CountMetric({required this.total, this.change, this.points = const []});

  final int total;
  final double? change;
  final List<SeriesPoint> points;
}

final class RatingMetric {
  const RatingMetric({
    this.average,
    this.count = 0,
    this.change,
    this.points = const [],
  });

  /// null khi trong kỳ không ai chấm.
  final double? average;

  /// Mọi lượt chấm từ trước tới nay, không riêng trong kỳ.
  final int count;
  final double? change;

  /// Chỉ có những mốc có người chấm.
  final List<SeriesPoint> points;
}

final class AnalyticsOverview {
  const AnalyticsOverview({
    required this.conversations,
    required this.aiClosures,
    required this.transfers,
    this.aiRating = const RatingMetric(),
    this.staffRating = const RatingMetric(),
    this.timezone,
  });

  final CountMetric conversations;

  /// AI trả lời xong, không cần nhân viên.
  final CountMetric aiClosures;
  final CountMetric transfers;
  final RatingMetric aiRating;
  final RatingMetric staffRating;

  /// Múi giờ dùng để chia ngày; null khi máy chủ không nói.
  final String? timezone;

  bool get hasRatings => aiRating.count + staffRating.count > 0;
}

final class AgentPerformance {
  const AgentPerformance({
    required this.id,
    required this.name,
    required this.total,
    required this.closed,
    this.rating,
    this.ratingCount = 0,
  });

  final String id;
  final String? name;
  final int total;
  final int closed;

  /// null khi chưa ai chấm.
  final double? rating;
  final int ratingCount;

  /// Phần trăm đã đóng.
  double get closureRate => total == 0 ? 0 : closed / total * 100;
}

final class TeamPerformance {
  const TeamPerformance({this.bots = const [], this.staff = const []});

  final List<AgentPerformance> bots;
  final List<AgentPerformance> staff;
}

final class SentimentReport {
  const SentimentReport({
    required this.positive,
    required this.neutral,
    required this.negative,
    this.average = 0,
    this.change,
    this.points = const [],
  });

  final int positive;
  final int neutral;
  final int negative;

  /// Từ -1 (tiêu cực) đến 1 (tích cực).
  final double average;
  final double? change;
  final List<SeriesPoint> points;

  /// Số tin nhắn của khách đã phân tích.
  int get total => positive + neutral + negative;
}
