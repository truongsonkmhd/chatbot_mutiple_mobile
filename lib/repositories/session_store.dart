import '../models/user.dart';

final class StoredSession {
  const StoredSession({
    required this.accessToken,
    required this.refreshToken,
    required this.user,
    this.accessExpiresAt,
  });
  final String accessToken;
  final String refreshToken;
  final AppUser user;
  final DateTime? accessExpiresAt;
}

abstract interface class SessionStore {
  /// null khi trống hoặc dữ liệu hỏng.
  Future<StoredSession?> read();

  /// Một khóa, một chuỗi JSON: token và user luôn khớp nhau.
  Future<void> write(StoredSession session);
  Future<void> clear();
}
