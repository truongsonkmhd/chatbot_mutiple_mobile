import '../models/zalo.dart';
import 'strings.dart';

/// Chữ tiếng Việt của phần Zalo cá nhân.
abstract final class ZaloStrings {
  // Vì sao ở đây chỉ xem được
  static const off =
      'Zalo cá nhân đang tắt hoặc không dùng được cho cuộc trò chuyện này, '
      'nên ở đây chỉ xem được.';
  static const loading = 'Đang tải trạng thái Zalo…';
  static const loadFailed = 'Không tải được trạng thái Zalo.';

  /// AI chỉ soạn, không tự trả lời khách.
  static String draftsOnly(String agent) =>
      '$agent soạn nháp ở đây để bạn duyệt.';

  static const _blocked = {
    'connection_inactive': 'Kết nối Zalo đang tắt: không gửi được.',
    'session_lost': 'Mất phiên Zalo: admin cần kết nối lại.',
    'mode_off': 'Đang dừng gửi qua Zalo.',
    'thread_not_allowed':
        'Cuộc trò chuyện này không nằm trong danh sách được phép.',
    'chat_closed': 'Cuộc trò chuyện đã đóng.',
    'not_the_holder': 'Đồng nghiệp đang giữ cuộc trò chuyện này.',
  };

  static String blocked(String? code) =>
      _blocked[code] ?? 'Hiện không gửi được ở đây.';

  /// null khi mã lạ: không hiện mã của server.
  static String? reason(String? code) => _blocked[code];

  static String? attention(String? code) => switch (code) {
    'media' => 'Khách gửi ảnh hoặc tin thoại. Mở ứng dụng Zalo để xem.',
    'customer_stopped' => 'Khách yêu cầu không nhận tin tự động.',
    'owner_replied' =>
      'Chủ nick đã trả lời trên điện thoại: AI tạm dừng ở hội thoại này.',
    'needs_staff' =>
      'Cần người xử lý: giá, cọc, hoàn tiền, khiếu nại hoặc booking.',
    _ => null,
  };

  // Tin gửi
  static String status(ZaloSendStatus status) => switch (status) {
    ZaloSendStatus.pending => 'Đang chờ gửi',
    ZaloSendStatus.sending => 'Đang gửi…',
    ZaloSendStatus.sent => 'Đã gửi',
    ZaloSendStatus.failed => 'Gửi lỗi, khách chưa nhận',
    ZaloSendStatus.cancelled => 'Đã huỷ, khách chưa nhận',
    ZaloSendStatus.unknown => outcomeUnknown,
  };
  static const pendingHint = 'Máy chủ sẽ tự gửi khi có thể.';
  static const outcomeUnknown = 'Chưa rõ kết quả';
  static const unknownHint =
      'Kiểm tra trên ứng dụng Zalo xem khách đã nhận chưa: '
      'tin này không bao giờ tự gửi lại.';
  static const checkingHint =
      'Chưa nhận được trả lời của máy chủ. '
      'Bấm Gửi lại thì khách cũng không nhận hai lần.';
  static const errorOff =
      'Zalo cá nhân đang không dùng được cho cuộc trò chuyện này.';
  static String withImages(int count) => 'Kèm $count ảnh';

  /// Ngày kèm giờ khi không phải hôm nay.
  static String time(DateTime at, DateTime now) {
    final day = AppStrings.dayLabel(at, now);
    final time = AppStrings.clockTime(at);
    return day == AppStrings.today ? time : '$time, $day';
  }

  // Nháp
  static String draftTitle(String agent) => 'Nháp của $agent · Chưa gửi';
  static const staffDraftTitle = 'Nháp của nhân viên · Chưa gửi';
  static String intent(String? intent) => switch (intent) {
    'faq' => 'Câu trả lời đã duyệt',
    'ask_dates' => 'Hỏi ngày nhận/trả phòng',
    'handover' => 'Cần người quyết định',
    'needs_review' => 'Có nhắc tiền hoặc phòng: kiểm tra kỹ',
    'staff' => 'Nhân viên',
    _ => 'AI trả lời',
  };
  static const approve = 'Duyệt và gửi';
  static const discardDraft = 'Bỏ nháp';
  static String approveTitle(String name) => 'Gửi nội dung này cho $name?';
  static const approved = 'Đã gửi qua Zalo';
  static const queued = 'Đã duyệt: đang chờ gửi';
  static const approvedNotSent =
      'Đã duyệt nhưng tin chưa gửi được. Xem lý do trong cuộc trò chuyện.';
  static const approvedUnknown = 'Đã duyệt nhưng chưa rõ kết quả. $unknownHint';
  static const approveUnsure =
      'Chưa rõ nháp đã gửi chưa. Xem lại trước khi duyệt lại.';
  static const draftDiscarded = 'Đã bỏ nháp';
  static const draftChanged = 'Nháp vừa thay đổi nên chưa gửi. Hãy xem lại.';
  static const draftGone = 'Nháp này không còn hiện hành.';
  static const actionFailed = 'Chưa làm được. Thử lại.';

  // Thôi giữ hội thoại khi server còn tin chờ
  static const waitingTitle = 'Còn tin đang chờ gửi qua Zalo';
  static String waitingBody(int count) =>
      'Còn $count tin chưa tới khách. Nếu tiếp tục, tin có thể bị huỷ.';
  static const goOn = 'Vẫn tiếp tục';
  static const closeBody =
      'Khách có thể nhận tin báo cuộc trò chuyện đã kết thúc.';
}
