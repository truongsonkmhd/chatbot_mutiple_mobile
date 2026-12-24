import 'dart:async';

import 'package:flutter/widgets.dart';

import '../core/clock.dart';
import '../repositories/auth_repository.dart';
import '../repositories/profile_repository.dart';

/// Báo cho server biết app đang mở, để khách mới còn được giao cho người đang
/// trực. Chỉ báo khi app ở tiền cảnh, đã đăng nhập và đang trực. Không bao giờ
/// tự đổi công tắc trực. Sống cùng app.
final class PresenceController {
  PresenceController({
    required this._auth,
    required this._profile,
    required this._clock,
  }) : _foreground = switch (WidgetsBinding.instance.lifecycleState) {
         null ||
         AppLifecycleState.resumed ||
         AppLifecycleState.inactive => true,
         _ => false,
       } {
    _lifecycle = AppLifecycleListener(
      onHide: () => _setForeground(false),
      onShow: () => _setForeground(true),
    );
    _auth.addListener(_sync);
    _sync();
  }

  /// Dùng tới khi server cho biết khoảng chờ.
  static const defaultInterval = Duration(minutes: 1);

  /// Chặn khoảng chờ quá ngắn làm app gọi dồn dập.
  static const minInterval = Duration(seconds: 5);

  final AuthRepository _auth;
  final ProfileRepository _profile;
  final Clock _clock;
  late final AppLifecycleListener _lifecycle;

  bool _foreground;
  bool _disposed = false;
  bool _beating = false;
  int? _epoch;
  Timer? _timer;
  DateTime? _lastBeat;
  Duration _interval = defaultInterval;

  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _lifecycle.dispose();
    _auth.removeListener(_sync);
  }

  void _setForeground(bool foreground) {
    _foreground = foreground;
    _sync();
  }

  bool get _wanted =>
      !_disposed &&
      _foreground &&
      switch (_auth.state) {
        SignedIn(:final user) => user.isOnline ?? false,
        _ => false,
      };

  void _sync() {
    if (_auth.epoch != _epoch) {
      _epoch = _auth.epoch;
      _lastBeat = null;
      _interval = defaultInterval;
      _timer?.cancel();
      _timer = null;
    }
    if (!_wanted) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    if (_beating || _timer != null) return;
    final last = _lastBeat;
    final passed = last == null ? _interval : _clock.now().difference(last);
    // Âm là do đồng hồ máy vừa bị chỉnh lùi.
    if (passed >= _interval || passed.isNegative) {
      unawaited(_beat());
    } else {
      _timer = _clock.timer(_interval - passed, () {
        _timer = null;
        unawaited(_beat());
      });
    }
  }

  Future<void> _beat() async {
    final epoch = _epoch;
    _beating = true;
    _lastBeat = _clock.now();
    try {
      final interval = await _profile.heartbeat();
      if (interval != null && epoch == _epoch) {
        _interval = interval < minInterval ? minInterval : interval;
      }
    } catch (_) {
      // Lượt sau báo lại.
    }
    _beating = false;
    _sync();
  }
}
