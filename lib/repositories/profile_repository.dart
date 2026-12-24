import '../models/outgoing_attachment.dart';
import '../models/user.dart';

/// Hồ sơ của người đang đăng nhập. Thay đổi hiện ra ở `AuthRepository.state`.
abstract interface class ProfileRepository {
  /// Đọc lại từ server.
  Future<void> reload();
  Future<void> rename(String fullName);
  Future<void> setPicture(OutgoingAttachment image);
  Future<void> removePicture();

  /// Các máy khác bị đăng xuất; máy này thì không.
  Future<void> changePassword({required String current, required String next});
  Future<void> setOnline(bool online);

  /// Báo app đang mở. Trả khoảng chờ tới lần báo kế, null nếu server không nói.
  Future<Duration?> heartbeat();

  /// null khi chưa có ảnh.
  Uri? pictureOf(AppUser user);
}
