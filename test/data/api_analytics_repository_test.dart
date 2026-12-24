import 'dart:convert';

import 'package:chatbot_mutiple_mobile/core/failure.dart';
import 'package:chatbot_mutiple_mobile/data/api_analytics_repository.dart';
import 'package:chatbot_mutiple_mobile/models/analytics.dart';
import 'package:flutter_test/flutter_test.dart';

import '../qa/support/qa_analytics.dart';
import 'fake_server.dart';

void main() {
  late Harness server;
  late ApiAnalyticsRepository repo;

  setUp(() async {
    server = Harness();
    await server.signIn();
    repo = ApiAnalyticsRepository(server.api);
  });

  void answer(String path, Object? body) =>
      server.on(path, (_) => reply(200, jsonEncode(body)));

  test('tổng quan: tham số, số, điểm chấm, múi giờ', () async {
    answer(qaAnalytics, QaAnalytics.overview('7d'));
    final report = await repo.fetchOverview(AnalyticsRange.week);
    expect(server.sentTo(qaAnalytics).single.url.query, 'time_range=7d');
    expect(report.conversations.total, 1234);
    expect(report.conversations.change, 12.54);
    expect(report.aiClosures.change, isNull);
    expect(report.conversations.points, hasLength(8));
    expect(report.conversations.points.first, (
      at: DateTime(2025, 12, 25),
      value: 0.0,
    ));
    expect(report.aiRating.average, 4.5);
    expect(report.aiRating.count, 1200);
    expect(report.staffRating.average, isNull);
    expect(report.hasRatings, isTrue);
    expect(report.timezone, 'Asia/Ho_Chi_Minh');
  });

  test('mốc giờ là đúng thời điểm, theo giờ máy', () async {
    answer(qaAnalytics, QaAnalytics.overview('24h'));
    final report = await repo.fetchOverview(AnalyticsRange.day);
    expect(
      report.conversations.points.first.at,
      DateTime.utc(2025, 12, 31, 2).toLocal(),
    );
  });

  test('kỳ này chưa ai chấm thì không báo giảm 100%', () async {
    final body = QaAnalytics.overview('7d');
    (body['ratings']! as Map)
      ..['human_avg'] = 0
      ..['human_change'] = -100.0;
    answer(qaAnalytics, body);
    final report = await repo.fetchOverview(AnalyticsRange.week);
    expect(report.staffRating.average, isNull);
    expect(report.staffRating.change, isNull);
  });

  test('mốc hỏng bị bỏ, thiếu con số chính thì báo lỗi', () async {
    final body = QaAnalytics.overview('7d');
    body['conversations'] = {
      'total': 5,
      'data': [1, null, 3, 4],
      'labels': ['2025-12-02', '2025-12-03', 'không phải ngày'],
    };
    answer(qaAnalytics, body);
    final report = await repo.fetchOverview(AnalyticsRange.week);
    expect(report.conversations.points, [
      (at: DateTime(2025, 12, 2), value: 1.0),
    ]);
    answer(qaAnalytics, {...body, 'transfers': <String, Object?>{}});
    await expectLater(
      repo.fetchOverview(AnalyticsRange.week),
      throwsA(isA<UnexpectedResponseFailure>()),
    );
  });

  test('hiệu suất: dòng hỏng bị bỏ, hỏng hết thì báo lỗi', () async {
    final body = QaAnalytics.team('30d');
    (body['bot_agents']! as List).add({'name': 'thiếu mã'});
    answer(qaTeam, body);
    final team = await repo.fetchTeam(AnalyticsRange.month);
    expect(server.sentTo(qaTeam).single.url.query, 'time_range=30d');
    expect(team.bots.single.closureRate, 75.5);
    expect(team.bots.single.rating, 4.5);
    expect(team.staff.last.closureRate, 0);
    expect(team.staff.last.rating, isNull);
    answer(qaTeam, {
      'bot_agents': [1],
      'human_agents': <Object>[],
    });
    await expectLater(
      repo.fetchTeam(AnalyticsRange.month),
      throwsA(isA<UnexpectedResponseFailure>()),
    );
  });

  test('cảm xúc', () async {
    answer(qaSentiment, QaAnalytics.sentiment('90d'));
    final report = await repo.fetchSentiment(AnalyticsRange.quarter);
    expect(server.sentTo(qaSentiment).single.url.query, 'time_range=90d');
    expect(report.total, 100);
    expect(report.average, .2512);
    expect(report.change, -5.25);
    expect([for (final point in report.points) point.value], [.5, -.25]);
  });
}
