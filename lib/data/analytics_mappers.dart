/// Đổi JSON của báo cáo sang model. Thiếu con số chính thì báo lỗi, vì hiện 0
/// là nói sai; mốc biểu đồ hay dòng bảng hỏng thì bỏ.
library;

import '../core/failure.dart';
import '../models/analytics.dart';
import 'json_mappers.dart';

AnalyticsOverview overviewFromJson(Object? value) {
  final json = jsonObject(value);
  final ratings = requiredField<JsonMap>(json, 'ratings');
  RatingMetric rating(String who) {
    final average = _number(ratings, '${who}_avg');
    final series = optionalField<JsonMap>(ratings, who) ?? const {};
    // Thang điểm từ 1: máy chủ gửi 0 khi trong kỳ không ai chấm.
    final rated = average != null && average > 0;
    return RatingMetric(
      average: rated ? average : null,
      count: optionalField<int>(ratings, '${who}_count') ?? 0,
      change: rated ? _number(ratings, '${who}_change') : null,
      points: _points(series),
    );
  }

  final timezone = optionalField<String>(json, 'timezone')?.trim() ?? '';
  return AnalyticsOverview(
    conversations: _count(json, 'conversations'),
    aiClosures: _count(json, 'aiClosures'),
    transfers: _count(json, 'transfers'),
    aiRating: rating('bot'),
    staffRating: rating('human'),
    timezone: timezone.isEmpty ? null : timezone,
  );
}

TeamPerformance teamFromJson(Object? value) {
  final json = jsonObject(value);
  return TeamPerformance(
    bots: _agents(json, 'bot_agents'),
    staff: _agents(json, 'human_agents'),
  );
}

SentimentReport sentimentFromJson(Object? value) {
  final json = jsonObject(value);
  final shares = requiredField<JsonMap>(json, 'distribution');
  return SentimentReport(
    positive: requiredField<int>(shares, 'positive'),
    neutral: requiredField<int>(shares, 'neutral'),
    negative: requiredField<int>(shares, 'negative'),
    average: requiredField<num>(json, 'avg_score').toDouble(),
    change: _number(json, 'score_change'),
    points: _points(optionalField<JsonMap>(json, 'trend') ?? const {}),
  );
}

CountMetric _count(JsonMap json, String key) {
  final metric = requiredField<JsonMap>(json, key);
  return CountMetric(
    total: requiredField<int>(metric, 'total'),
    change: _number(metric, 'change'),
    points: _points(metric),
  );
}

double? _number(JsonMap json, String key) =>
    optionalField<num>(json, key)?.toDouble();

List<SeriesPoint> _points(JsonMap series) {
  final values = optionalField<List<Object?>>(series, 'data') ?? const [];
  final labels = optionalField<List<Object?>>(series, 'labels') ?? const [];
  return [
    for (final (i, value) in values.indexed)
      if (value is num && i < labels.length)
        if (_momentOrNull(labels[i]) case final at?)
          (at: at, value: value.toDouble()),
  ]..sort((a, b) => a.at.compareTo(b.at));
}

/// Nhãn ngày không có giờ được đọc thành ngày đó trên lịch của máy, để không
/// lệch sang hôm trước.
DateTime? _momentOrNull(Object? label) =>
    label is String ? DateTime.tryParse(label)?.toLocal() : null;

List<AgentPerformance> _agents(JsonMap json, String key) {
  final raw = jsonList(json[key]);
  final rows = [for (final row in raw) ?_agentOrNull(row)];
  // Không đọc được dòng nào thì báo lỗi, đừng để trông như chưa có ai.
  if (raw.isNotEmpty && rows.isEmpty) throw const UnexpectedResponseFailure();
  return rows;
}

AgentPerformance? _agentOrNull(Object? value) {
  try {
    final json = jsonObject(value);
    final name = optionalField<String>(json, 'name')?.trim() ?? '';
    final count = optionalField<int>(json, 'rating_count') ?? 0;
    return AgentPerformance(
      id: requiredId(json, 'id'),
      name: name.isEmpty ? null : name,
      total: requiredField<int>(json, 'total_chats'),
      closed: optionalField<int>(json, 'closed_chats') ?? 0,
      rating: count == 0 ? null : _number(json, 'avg_rating'),
      ratingCount: count,
    );
  } on UnexpectedResponseFailure {
    return null;
  }
}
