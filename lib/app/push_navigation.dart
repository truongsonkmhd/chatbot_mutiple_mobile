import 'dart:async';

import 'package:flutter/widgets.dart';

import '../repositories/auth_repository.dart';
import 'push_controller.dart';

/// Gắn vào route hội thoại để biết màn nào đang nằm trên cùng.
final class ConversationPage {
  const ConversationPage(this.sessionId);
  final String sessionId;
}

/// Nối thông báo với điều hướng: hội thoại cần mở khi chạm thông báo, và hội
/// thoại đang hiện ở tiền cảnh.
final class PushNavigation {
  PushNavigation(this._auth, this._push);

  final AuthRepository _auth;
  final PushController? _push;

  /// Hội thoại chờ mở. Hộp thư lấy ra rồi đặt lại null.
  final target = ValueNotifier<String?>(null);

  StreamSubscription<String>? _taps;
  AppLifecycleListener? _lifecycle;
  NavigatorObserver? _observer;
  String? _top;
  bool _foreground = true;

  void start() {
    final push = _push;
    if (push == null) return;
    _foreground = switch (WidgetsBinding.instance.lifecycleState) {
      null || AppLifecycleState.resumed || AppLifecycleState.inactive => true,
      _ => false,
    };
    _lifecycle = AppLifecycleListener(
      onHide: () => _setForeground(false),
      onShow: () => _setForeground(true),
      onResume: () => unawaited(push.recheck()),
    );
    _auth.addListener(_dropTarget);
    _taps = push.openedSessions.listen(_onOpened, onError: (_) {});
    unawaited(_takeOpened(push));
  }

  void dispose() {
    unawaited(_taps?.cancel());
    _lifecycle?.dispose();
    if (_push != null) _auth.removeListener(_dropTarget);
    target.dispose();
    _disposed = true;
  }

  bool _disposed = false;

  Future<void> _takeOpened(PushController push) async {
    final epoch = _auth.epoch;
    final sessionId = await push.takeOpenedSession();
    if (sessionId == null || _disposed || _auth.epoch != epoch) return;
    // Vừa chạm thêm thông báo khác thì theo cái mới hơn.
    if (target.value == null) _onOpened(sessionId);
  }

  void _onOpened(String sessionId) {
    if (sessionId.isEmpty) return;
    target.value = sessionId;
    _dropTarget();
  }

  /// Chỉ giữ đích khi đang khôi phục phiên hoặc xem được hội thoại.
  void _dropTarget() {
    switch (_auth.state) {
      case SessionRestoring():
        break;
      case SignedIn(:final user) when user.canViewChats:
        break;
      default:
        target.value = null;
    }
  }

  /// Mỗi Navigator cần một observer mới; cái cũ thôi có hiệu lực.
  NavigatorObserver newObserver() {
    late final _PageObserver observer;
    observer = _PageObserver((sessionId) {
      if (!identical(_observer, observer)) return;
      _top = sessionId;
      _report();
    });
    _observer = observer;
    _top = null;
    _report();
    return observer;
  }

  void _setForeground(bool foreground) {
    _foreground = foreground;
    _report();
  }

  void _report() => _push?.setVisibleSession(_foreground ? _top : null);
}

/// Theo dõi màn trên cùng. Hộp thoại và bảng chọn không tính là che màn.
class _PageObserver extends NavigatorObserver {
  _PageObserver(this._onChanged);

  final ValueChanged<String?> _onChanged;
  final List<Route<dynamic>> _pages = [];

  void _update() => _onChanged(switch (_pages.lastOrNull?.settings.arguments) {
    ConversationPage(:final sessionId) => sessionId,
    _ => null,
  });

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is! PageRoute) return;
    _pages.add(route);
    _update();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _remove(route);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _remove(route);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    _pages.remove(oldRoute);
    if (newRoute is PageRoute) _pages.add(newRoute);
    _update();
  }

  void _remove(Route<dynamic> route) {
    if (_pages.remove(route)) _update();
  }
}
