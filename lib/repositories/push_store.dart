import '../models/push.dart';

/// Nhớ lựa chọn thông báo theo người dùng trên máy.
abstract interface class PushStore {
  /// Trống hoặc dữ liệu hỏng thì trả [PushChoice] mặc định.
  Future<PushChoice> read(String userId);

  Future<void> write(String userId, PushChoice choice);
}
