import 'package:http/http.dart' as http;

import 'qa_server.dart';

const qaAnalytics = '/api/v1/analytics';
const qaTeam = '$qaAnalytics/agent-performance';
const qaSentiment = '$qaAnalytics/sentiment';

/// Phần báo cáo của server giả. Mỗi khoảng có tổng riêng để nhận ra nhau.
final class QaAnalytics {
  QaAnalytics(this.server) {
    server.analytics = _answer;
  }

  final QaServer server;

  /// false: gói dịch vụ không có phần này.
  bool allowed = true;

  static const totals = {'24h': 24, '7d': 1234, '30d': 3000, '90d': 9000};

  static List<String> labels(String range) => switch (range) {
    '24h' => [
      for (var hour = 0; hour < 25; hour++)
        '${DateTime.utc(2025, 12, 31, 9 + hour).toIso8601String().substring(0, 19)}+07:00',
    ],
    '7d' => [for (var day = 0; day < 8; day++) _date(25 + day)],
    '30d' => [for (var day = 0; day < 31; day++) _date(2 + day)],
    _ => [for (var week = 0; week < 14; week++) _date(1 - 7 * (13 - week))],
  };

  static String _date(int day) =>
      DateTime.utc(2025, 12, day).toIso8601String().substring(0, 10);

  http.Response? _answer(http.Request request) {
    final path = request.url.path;
    if (!path.startsWith(qaAnalytics)) return null;
    http.Response refuse(int status, String why) =>
        QaServer.json(status, {'detail': why});
    final account = server.sessionOf(request)?.account;
    if (account == null) return refuse(401, 'Expired');
    if (!allowed || !account.permissions.contains('view_analytics')) {
      return refuse(403, 'Not here');
    }
    final range = request.url.queryParameters['time_range'];
    if (!totals.containsKey(range)) {
      server.violations.add('khoảng báo cáo: $range');
      return refuse(422, 'time_range');
    }
    return QaServer.json(200, switch (path) {
      qaAnalytics => overview(range!),
      qaTeam => team(range!),
      _ => sentiment(range!),
    });
  }

  static QaRow overview(String range) {
    final moments = labels(range);
    QaRow metric(int total, double? change, int Function(int i) value) => {
      'total': total,
      'change': change,
      'trend': change == null || change == 0
          ? 'flat'
          : change > 0
          ? 'up'
          : 'down',
      'data': [for (var i = 0; i < moments.length; i++) value(i)],
      'labels': moments,
    };
    return {
      'conversations': metric(totals[range]!, 12.54, (i) => i),
      'aiClosures': metric(900, null, (i) => i ~/ 2),
      'transfers': metric(80, 25.0, (i) => 3),
      'ratings': {
        'bot': {
          'data': [4.5],
          'labels': [moments[2]],
          'change': -10.0,
          'trend': 'down',
        },
        'human': {
          'data': <double>[],
          'labels': <String>[],
          'change': null,
          'trend': 'flat',
        },
        'bot_avg': 4.5,
        'human_avg': 0.0,
        'bot_count': 1200,
        'human_count': 3,
        'bot_change': -10.0,
        'human_change': null,
        'bot_trend': 'down',
        'human_trend': 'flat',
      },
      'timezone': 'Asia/Ho_Chi_Minh',
    };
  }

  static QaRow team(String range) {
    QaRow agent(String id, String name, int total, int closed, double rating) =>
        {
          'id': id,
          'name': name,
          'total_chats': total,
          'closed_chats': closed,
          'avg_rating': rating,
          'rating_count': rating == 0 ? 0 : 12,
        };
    return {
      'bot_agents': [agent('bot-1', 'Bot Lễ Tân', 1000, 755, 4.5)],
      'human_agents': [
        agent('user-an', 'Nhân viên An', 40, 30, 0),
        agent('user-binh', 'Nhân viên Bình', 0, 0, 0),
      ],
      'time_range': range,
    };
  }

  static QaRow sentiment(String range) {
    final moments = labels(range);
    return {
      'distribution': {'positive': 50, 'neutral': 30, 'negative': 20},
      'total_analyzed': 100,
      'avg_score': 0.2512,
      'score_change': -5.25,
      'score_trend': 'down',
      'trend': {
        'data': [0.5, -0.25],
        'labels': [moments[0], moments[3]],
        'message_counts': [60, 40],
      },
      'negative_sessions': <Object>[],
      'time_range': range,
    };
  }
}
