/// Loại thông báo, bật tắt theo tài khoản.
enum PushKind { newMessage, transferred, assigned, newChat }

/// Lựa chọn thông báo của một người dùng trên máy này.
final class PushChoice {
  const PushChoice({this.enabled, this.hiddenUntil});

  /// null khi chưa chọn bao giờ.
  final bool? enabled;

  /// Người dùng bấm "Để sau": trước mốc này không nhắc nữa.
  final DateTime? hiddenUntil;
}
