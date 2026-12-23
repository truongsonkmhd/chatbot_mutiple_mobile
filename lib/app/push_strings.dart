import '../models/push.dart';

/// Chữ của phần thông báo đẩy.
abstract final class PushStrings {
  static const title = 'Thông báo';

  // Dải nhắc trên hộp thư
  static const prompt = 'Bật thông báo để biết ngay khi khách nhắn';
  static const promptBlocked =
      'Thông báo đang bị chặn trong cài đặt máy nên bạn sẽ không biết khi '
      'khách nhắn';
  static const enable = 'Bật';
  static const enabling = 'Đang bật…';
  static const later = 'Để sau';
  static const openSettings = 'Mở cài đặt máy';
  static const openSettingsFailed =
      'Không mở được cài đặt. Hãy mở cài đặt máy, vào mục thông báo của app.';

  // Máy này
  static const thisDevice = 'Máy này';
  static const deviceSwitch = 'Nhận thông báo trên máy này';
  static const checking = 'Đang kiểm tra…';
  static const on = 'Đang bật. Máy sẽ báo khi khách nhắn.';
  static const off = 'Đang tắt. Máy này không báo khi khách nhắn.';
  static const blocked =
      'Đang bị chặn trong cài đặt máy. Hãy mở cài đặt máy và cho phép thông '
      'báo của app.';
  static const serverOff = 'Máy chủ chưa bật thông báo. Hãy nhờ quản trị viên.';
  static const unsupported =
      'App trên iPhone, iPad chưa hỗ trợ thông báo. Hãy mở app để xem tin mới.';
  static const unavailable =
      'Máy này không nhận được thông báo vì thiếu dịch vụ Google Play.';
  static const failed = 'Chưa bật được thông báo trên máy này.';
  static const checkAgain = 'Kiểm tra lại';
  static const turnedOn = 'Đã bật thông báo trên máy này.';
  static const declined =
      'Bạn chưa cho phép thông báo. Có thể bật lại trong bảng tài khoản.';

  // Gửi thử
  static const sendTest = 'Gửi thử';
  static const sendingTest = 'Đang gửi thử…';
  static const testSent = 'Đã gửi. Thông báo thử sẽ hiện sau vài giây.';

  // Loại thông báo
  static const kinds = 'Loại thông báo';
  static const kindsScope =
      'Áp dụng cho tài khoản của bạn, kể cả trên bản web.';
  static const kindsLoading = 'Đang tải cài đặt…';
  static const kindsFailed = 'Không tải được cài đặt thông báo.';
  static const kindNotSaved = 'Chưa lưu được cài đặt.';

  static String kindLabel(PushKind kind) => switch (kind) {
    PushKind.newMessage => 'Tin nhắn mới của khách',
    PushKind.transferred => 'Khách cần nhân viên tiếp nhận',
    PushKind.assigned => 'Bạn được giao cuộc trò chuyện',
    PushKind.newChat => 'Có cuộc trò chuyện mới',
  };
}
