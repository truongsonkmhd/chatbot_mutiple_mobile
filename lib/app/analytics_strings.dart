import '../models/analytics.dart';
import 'strings.dart';

/// Chữ của phần báo cáo.
abstract final class AnalyticsStrings {
  static const title = 'Báo cáo';
  static const rangeLabel = 'Khoảng thời gian';
  static const denied =
      'Tài khoản hoặc gói dịch vụ chưa được xem báo cáo. Hãy nhờ quản trị '
      'viên.';

  static String range(AnalyticsRange range) => switch (range) {
    AnalyticsRange.day => '24 giờ',
    AnalyticsRange.week => '7 ngày',
    AnalyticsRange.month => '30 ngày',
    AnalyticsRange.quarter => '90 ngày',
  };

  // Múi giờ
  static const deviceTime = 'Giờ trên biểu đồ theo đồng hồ máy này.';
  static String organizationTime(String timezone) =>
      'Ngày tính theo múi giờ của tổ chức: $timezone.';
  static const timezoneUnset =
      'Báo cáo đang tính ngày theo UTC, lệch với giờ của bạn. Quản trị viên '
      'chọn múi giờ trên bản web, ở Cài đặt → Tổ chức.';

  // Tổng quan
  static const overview = 'Tổng quan';
  static const overviewLoading = 'Đang tải số tổng quan…';
  static const overviewFailed = 'Không tải được số tổng quan.';
  static const conversations = 'Cuộc trò chuyện';
  static const conversationsHint = 'Mọi cuộc trò chuyện mới';
  static const aiClosures = 'AI tự trả lời xong';
  static const aiClosuresHint = 'Không cần nhân viên';
  static const transfers = 'Chuyển cho nhân viên';
  static const transfersHint = 'AI chuyển cho nhân viên xử lý';
  static const aiRating = 'Khách chấm trợ lý AI';
  static const staffRating = 'Khách chấm nhân viên';
  static const notRated = 'Chưa có đánh giá';
  static const notRatedInRange = 'Trong kỳ này chưa ai chấm';
  static String ratingTotal(int count) =>
      'Từ trước tới nay: ${AnalyticsStrings.count(count)} lượt';
  static const noRatings =
      'Chưa có đánh giá: khách chỉ chấm điểm được trong khung chat trên '
      'website.';

  /// Làm mới lỗi nhưng còn số cũ.
  static String staleSince(String failed, DateTime loadedAt) =>
      '$failed Đang hiện số lúc ${AppStrings.clockTime(loadedAt)}.';

  static const noPrevious = 'Chưa có kỳ trước để so';
  static const unchanged = 'Không đổi so với kỳ trước';

  /// Bản ngắn của [changed], đi sau mũi tên tăng giảm.
  static String changedShort(double change, {required bool better}) =>
      '${percent(change.abs())} · ${better ? 'tốt' : 'kém'} hơn';
  static String changed(double change, {required bool better}) =>
      '${change > 0 ? 'Tăng' : 'Giảm'} ${percent(change.abs())}, '
      '${better ? 'tốt' : 'kém'} hơn kỳ trước';

  // Biểu đồ
  static const conversationsChart = 'Cuộc trò chuyện theo thời gian';
  static const handlingChart = 'AI tự trả lời xong và chuyển cho nhân viên';
  static const ratingChart = 'Điểm khách chấm, thang 5';
  static const chartEmpty = 'Chưa có dữ liệu trong khoảng này.';
  static const previousMoment = 'Mốc trước';
  static const nextMoment = 'Mốc sau';
  static const noValue = 'chưa có';

  static String axisMoment(DateTime at, AnalyticsRange range) =>
      range == AnalyticsRange.day
      ? AppStrings.clockTime(at)
      : '${_two(at.day)}/${_two(at.month)}';

  static String moment(DateTime at, AnalyticsRange range) => switch (range) {
    AnalyticsRange.day =>
      '${AppStrings.clockTime(at)} ngày ${_two(at.day)}/${_two(at.month)}',
    AnalyticsRange.week ||
    AnalyticsRange.month => 'Ngày ${axisMoment(at, range)}',
    AnalyticsRange.quarter => 'Tuần từ ${axisMoment(at, range)}',
  };

  static String chartLabel(String title, List<String> lines) =>
      ['Biểu đồ: $title', ...lines].join('. ');
  static String seriesFlat(String name, String value) =>
      '$name: mọi mốc đều $value';
  static String seriesPeaks({
    required String name,
    required String high,
    required String highAt,
    required String low,
    required String lowAt,
    required String last,
  }) =>
      '$name: cao nhất $high ($highAt), thấp nhất $low ($lowAt), '
      'gần nhất $last';

  // Hiệu suất
  static const performance = 'Hiệu suất';
  static const bots = 'Trợ lý AI';
  static const staff = 'Nhân viên';
  static const teamLoading = 'Đang tải bảng hiệu suất…';
  static const teamFailed = 'Không tải được bảng hiệu suất.';
  static const noBots = 'Chưa có trợ lý AI nào.';
  static const noStaff = 'Chưa có nhân viên nào.';
  static const unnamed = 'Chưa có tên';
  static const chats = 'Trò chuyện';
  static const closed = 'Đã đóng';
  static const closureRate = 'Tỷ lệ đóng';
  static const rating = 'Điểm chấm';
  static const none = '—';
  static String showAll(int count) =>
      'Xem tất cả (${AnalyticsStrings.count(count)})';
  static String rated(double value, int count) =>
      '${decimal(value)} (${AnalyticsStrings.count(count)})';
  static String agentLabel(AgentPerformance agent) => [
    agent.name ?? unnamed,
    '${count(agent.total)} cuộc trò chuyện',
    'đã đóng ${count(agent.closed)}, ${percent(agent.closureRate)}',
    if (agent.rating case final rating?)
      'điểm ${decimal(rating)}, ${count(agent.ratingCount)} lượt chấm'
    else
      notRated,
  ].join('. ');

  // Cảm xúc
  static const sentiment = 'Cảm xúc của khách';
  static const sentimentLoading = 'Đang tải số liệu cảm xúc…';
  static const sentimentFailed = 'Không tải được số liệu cảm xúc.';
  static const sentimentEmpty = 'Chưa có dữ liệu cảm xúc trong khoảng này.';
  static const analyzed = 'Tin nhắn đã phân tích';
  static const averageSentiment = 'Cảm xúc trung bình';
  static const sentimentChart = 'Cảm xúc trung bình theo thời gian';
  static const positive = 'Tích cực';
  static const neutral = 'Trung tính';
  static const negative = 'Tiêu cực';
  static String mood(double score) => score > .1
      ? positive
      : score < -.1
      ? negative
      : neutral;
  static String moodHint(double score) => '${mood(score)}, thang từ -1 đến 1';
  static String share(int part, int total) =>
      '${count(part)} (${percent(total == 0 ? 0 : part / total * 100)})';

  // Số kiểu Việt: 1.234 và 4,5
  static String count(num value) => _group(value.round().toString());

  static String decimal(double value, [int digits = 1]) {
    final text = value.toStringAsFixed(digits);
    final [whole, fraction] = text.split('.');
    // Số âm rất nhỏ làm tròn thành "-0.0".
    final zero = double.parse(text) == 0;
    return '${_group(zero ? '0' : whole)},$fraction';
  }

  static String percent(double value) => '${decimal(value)}%';

  static String _group(String digits) =>
      digits.replaceAllMapped(_thousands, (match) => '${match[0]}.');

  static final _thousands = RegExp(r'\d(?=(\d{3})+$)');

  static String _two(int value) => value.toString().padLeft(2, '0');
}
