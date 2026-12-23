enum PushPermission {
  granted,

  /// Còn hỏi được bằng hộp thoại của máy.
  askable,

  /// Chỉ bật lại được trong cài đặt máy.
  blocked,
}

/// Máy không nhận được thông báo đẩy, ví dụ thiếu dịch vụ Google.
final class PushUnavailableException implements Exception {
  const PushUnavailableException({this.canRetry = true});

  /// false khi thử lại cũng vô ích trên máy này.
  final bool canRetry;
}

/// Thông báo đẩy của điện thoại.
abstract interface class PushDevice {
  /// false khi nền tảng này chưa làm phần thông báo.
  bool get supported;

  Future<PushPermission> permission();

  Future<PushPermission> requestPermission();

  /// Mở cài đặt thông báo của app trong cài đặt máy.
  Future<void> openSettings();

  /// Bắt đầu nhận và trả mã đăng ký để gửi server. Gọi lại khi đang nhận thì
  /// trả mã hiện hành. Ném [PushUnavailableException] khi không được.
  Future<String> register(String serverPublicKey);

  /// Mã đổi khi app đang chạy: phải gửi server lại.
  Stream<String> get tokenChanges;

  /// Thôi nhận, xoá mọi thông báo đang hiện; tin đến muộn cũng bị bỏ.
  Future<void> unregister();

  /// Hội thoại của thông báo vừa mở app, chỉ trả một lần.
  Future<String?> takeOpenedSession();

  /// Hội thoại của thông báo được chạm khi app đang chạy.
  Stream<String> get openedSessions;

  /// Hội thoại đang xem ở tiền cảnh: xoá thông báo của nó và không hiện thêm;
  /// null là không xem hội thoại nào.
  Future<void> setVisibleSession(String? sessionId);
}
