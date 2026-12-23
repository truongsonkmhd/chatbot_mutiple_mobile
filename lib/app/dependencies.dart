import '../core/clock.dart';
import '../repositories/auth_repository.dart';
import '../repositories/conversation_repository.dart';
import '../repositories/image_library.dart';
import '../repositories/inbox_repository.dart';
import '../repositories/outbox.dart';

/// Các phần dùng chung cả app. `main.dart` tạo và sở hữu.
final class AppDependencies {
  const AppDependencies({
    required this.auth,
    required this.inbox,
    required this.conversations,
    required this.outbox,
    required this.images,
    this.clock = const SystemClock(),
  });

  final AuthRepository auth;
  final InboxRepository inbox;
  final ConversationRepository conversations;
  final Outbox outbox;
  final ImageLibrary images;
  final Clock clock;

  /// Outbox nghe [auth] nên phải hủy trước.
  void dispose() {
    outbox.dispose();
    auth.dispose();
  }
}
