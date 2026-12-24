import 'package:flutter/foundation.dart';

import '../core/clock.dart';
import '../repositories/analytics_repository.dart';
import '../repositories/auth_repository.dart';
import '../repositories/conversation_repository.dart';
import '../repositories/image_library.dart';
import '../repositories/inbox_repository.dart';
import '../repositories/outbox.dart';
import '../repositories/people_repository.dart';
import '../repositories/profile_repository.dart';
import '../repositories/push_device.dart';
import '../repositories/push_repository.dart';
import '../repositories/push_store.dart';
import '../repositories/ticket_repository.dart';
import '../repositories/zalo_repository.dart';
import 'presence_controller.dart';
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
    this.people,
    this.profile,
    this.tickets,
    this.clock = const SystemClock(),
    PushDevice? pushDevice,
    PushRepository? pushRepository,
    PushStore? pushStore,
    this.analytics,
  }) : push = pushDevice == null
           ? null
           : PushController(
               auth: auth,
               device: pushDevice,
               repository: pushRepository!,
               store: pushStore!,
               clock: clock,
             ),
       _presence = profile == null
           ? null
           : PresenceController(auth: auth, profile: profile, clock: clock);

  final AuthRepository auth;
  final InboxRepository inbox;
  final ConversationRepository conversations;
  final Outbox outbox;
  final ImageLibrary images;
  final Clock clock;

  /// null thì Zalo cá nhân chỉ xem.
  final ZaloChannel? zalo;

  /// null thì app không có phần khách hàng.
  final PeopleRepository? people;

  /// null thì app không có phần phiếu hỗ trợ.
  final TicketRepository? tickets;

  /// null thì app không có trang cá nhân và không báo đang trực.
  final ProfileRepository? profile;
  final PresenceController? _presence;

  /// null thì app không có phần thông báo.
  final PushController? push;

  /// null thì app không có phần báo cáo.
  final AnalyticsRepository? analytics;

  /// Tăng mỗi khi người dùng vừa đổi tình trạng một hội thoại, để danh sách
  /// nằm cạnh cập nhật ngay.
  final handled = ValueNotifier(0);

  /// Số tin sẽ mất nếu đăng xuất lúc này.
  int get unsentCount => outbox.unsentCount + (zalo?.outbox.unsentCount ?? 0);

  /// Các phần nghe [auth] phải hủy trước.
  void dispose() {
    handled.dispose();
    _presence?.dispose();
    push?.dispose();
    zalo?.outbox.dispose();
    outbox.dispose();
    auth.dispose();
  }
}
