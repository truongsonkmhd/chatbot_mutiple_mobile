import '../core/clock.dart';
import '../repositories/auth_repository.dart';
import '../repositories/conversation_repository.dart';
import '../repositories/image_library.dart';
import '../repositories/inbox_repository.dart';
import '../repositories/outbox.dart';
import '../repositories/push_device.dart';
import '../repositories/push_repository.dart';
import '../repositories/push_store.dart';
import '../repositories/zalo_repository.dart';
import 'push_controller.dart';

/// Các phần dùng chung cả app. `main.dart` tạo và sở hữu.
final class AppDependencies {
  /// [pushDevice] null thì app không có phần thông báo; khác null thì phải có
  /// [pushRepository] và [pushStore].
  AppDependencies({
    required this.auth,
    required this.inbox,
    required this.conversations,
    required this.outbox,
    required this.images,
    this.zalo,
    this.clock = const SystemClock(),
    PushDevice? pushDevice,
    PushRepository? pushRepository,
    PushStore? pushStore,
  }) : push = pushDevice == null
           ? null
           : PushController(
               auth: auth,
               device: pushDevice,
               repository: pushRepository!,
               store: pushStore!,
               clock: clock,
             );

  final AuthRepository auth;
  final InboxRepository inbox;
  final ConversationRepository conversations;
  final Outbox outbox;
  final ImageLibrary images;
  final Clock clock;

  /// null thì Zalo cá nhân chỉ xem.
  final ZaloChannel? zalo;

  /// null thì app không có phần thông báo.
  final PushController? push;

  /// Số tin sẽ mất nếu đăng xuất lúc này.
  int get unsentCount => outbox.unsentCount + (zalo?.outbox.unsentCount ?? 0);

  /// Các phần nghe [auth] phải hủy trước.
  void dispose() {
    push?.dispose();
    zalo?.outbox.dispose();
    outbox.dispose();
    auth.dispose();
  }
}
