import '../models/push.dart';

/// Phần thông báo ở phía server. Mọi lệnh ném AppFailure khi lỗi.
abstract interface class PushRepository {
  /// null khi server chưa bật thông báo.
  Future<String?> serverPublicKey();

  /// Từ lúc gọi tới khi [unregister] xong, đăng xuất sẽ gửi kèm [token].
  Future<void> register(String token);

  Future<void> unregister(String token);

  Future<Map<PushKind, bool>> fetchKinds();

  Future<void> setKind(PushKind kind, bool enabled);

  /// Gửi thông báo thử cho chính mình.
  Future<void> sendTest();
}
