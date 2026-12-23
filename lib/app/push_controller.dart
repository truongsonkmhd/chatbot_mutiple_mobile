import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/clock.dart';
import '../core/failure.dart';
import '../models/push.dart';
import '../repositories/auth_repository.dart';
import '../repositories/push_device.dart';
import '../repositories/push_repository.dart';
import '../repositories/push_store.dart';

enum PushStatus {
  /// Nền tảng này chưa làm phần thông báo.
  unsupported,
  checking,
  off,
  turningOn,
  on,

  /// Bị chặn trong cài đặt máy.
  blocked,

  /// Server chưa bật thông báo.
  serverOff,

  /// Máy này không nhận được, thử lại cũng vô ích.
  unavailable,
  error,
}

/// Dải nhắc trên hộp thư.
enum PushPrompt { none, enable, blocked }

/// Thông báo đẩy của máy này theo người đang đăng nhập. Sống cùng app.
///
/// Mỗi lần bật, tắt hoặc đổi phiên tăng [_run]; kết quả của lượt cũ bị bỏ.
final class PushController extends ChangeNotifier {
  PushController({
    required this._auth,
    required this._device,
    required this._repository,
    required this._store,
    required this._clock,
  }) {
    if (!_device.supported) return;
    _tokens = _device.tokenChanges.listen(_onToken, onError: (_) {});
    _auth.addListener(_onAuthChanged);
    _onAuthChanged();
  }

  static const promptPause = Duration(days: 7);
  static const deviceTimeout = Duration(seconds: 30);

  final AuthRepository _auth;
  final PushDevice _device;
  final PushRepository _repository;
  final PushStore _store;
  final Clock _clock;
  StreamSubscription<String>? _tokens;

  /// null khi chưa đăng nhập hoặc không được xem hội thoại.
  ({int epoch, String userId})? _session;
  bool _started = false;
  bool _loaded = false;
  bool _disposed = false;
  int _run = 0;
  int _registrations = 0;

  late PushStatus _status = _device.supported
      ? PushStatus.off
      : PushStatus.unsupported;
  AppFailure? _failure;
  PushChoice _choice = const PushChoice();
  bool _serverReady = false;

  /// Người dùng vừa tự bấm bật, nên lỗi phải hiện ra.
  bool _asked = false;

  /// Mã đang dùng. Không log, không hiện.
  String? _token;

  Future<void> _writes = Future.value();
  Future<void> _serverCalls = Future.value();
  Future<void> _unregistering = Future.value();

  PushStatus get status => _status;

  /// Lý do của [PushStatus.error] nếu do server hoặc mạng.
  AppFailure? get failure => _failure;

  /// Người dùng muốn nhận trên máy này.
  bool get wanted => _choice.enabled ?? false;

  PushRepository get repository => _repository;

  PushPrompt get prompt {
    if (_session == null || !_loaded || _choice.enabled == false || _paused) {
      return PushPrompt.none;
    }
    return switch (_status) {
      PushStatus.blocked => PushPrompt.blocked,
      PushStatus.off when wanted || _serverReady => PushPrompt.enable,
      PushStatus.turningOn => PushPrompt.enable,
      PushStatus.error when _asked => PushPrompt.enable,
      _ => PushPrompt.none,
    };
  }

  /// Mốc xa hơn [promptPause] là do đồng hồ máy từng sai.
  bool get _paused {
    final left = _choice.hiddenUntil?.difference(_clock.now());
    return left != null && left > Duration.zero && left <= promptPause;
  }

  // Bật, tắt

  Future<PushStatus> turnOn() async {
    if (_session == null || _status == PushStatus.turningOn) return _status;
    _loaded = true;
    _asked = true;
    _save(const PushChoice(enabled: true));
    return _connect(ask: true);
  }

  void turnOff() {
    if (_session == null) return;
    _loaded = true;
    _save(const PushChoice(enabled: false));
    _disconnect();
    _set(PushStatus.off);
  }

  /// Ẩn dải nhắc trong [promptPause].
  void later() {
    if (_session == null) return;
    _save(
      PushChoice(
        enabled: _choice.enabled,
        hiddenUntil: _clock.now().add(promptPause),
      ),
    );
    _notify();
  }

  /// Quay về app mà quyền đã được mở thì tự bật tiếp.
  Future<void> openSettings() async {
    if (_session != null) _save(const PushChoice(enabled: true));
    await _device.openSettings();
  }

  /// Khi chưa bật: xem máy và server có cho bật không.
  Future<void> inspect() async {
    if (_session == null || !_loaded || wanted) return;
    final run = _run;
    try {
      final permission = await _device.permission();
      if (run != _run) return;
      if (permission == PushPermission.blocked) {
        _set(PushStatus.blocked);
        return;
      }
      if (!_serverReady) {
        final key = await _repository.serverPublicKey();
        if (run != _run) return;
        _serverReady = key != null;
      }
      _set(_serverReady ? PushStatus.off : PushStatus.serverOff);
    } catch (_) {
      // Bấm bật thì sẽ thấy lỗi.
      if (run == _run) _set(PushStatus.off);
    }
  }

  /// Gọi khi app hiện lại: quyền có thể vừa đổi trong cài đặt máy.
  Future<void> recheck() async {
    if (_session == null ||
        !_loaded ||
        _status == PushStatus.turningOn ||
        _status == PushStatus.checking ||
        _status == PushStatus.unavailable) {
      return;
    }
    if (!wanted) {
      final hidden = _choice.enabled == false || _paused;
      if (!hidden || _status != PushStatus.off) await inspect();
      return;
    }
    final run = _run;
    final PushPermission permission;
    try {
      permission = await _device.permission();
    } catch (_) {
      return;
    }
    if (run != _run) return;
    final settled = switch (permission) {
      PushPermission.granted => _status == PushStatus.on,
      PushPermission.askable => _status == PushStatus.off,
      PushPermission.blocked => _status == PushStatus.blocked,
    };
    if (!settled) await _connect(ask: false);
  }

  Future<PushStatus> _connect({required bool ask}) async {
    final run = ++_run;
    bool stale() => run != _run;
    _set(ask ? PushStatus.turningOn : PushStatus.checking);
    try {
      var permission = await _device.permission();
      if (stale()) return _status;
      if (permission == PushPermission.blocked) return _set(PushStatus.blocked);
      if (permission == PushPermission.askable && !ask) {
        return _set(PushStatus.off);
      }

      final key = await _repository.serverPublicKey();
      if (stale()) return _status;
      if (key == null) return _set(PushStatus.serverOff);

      if (permission == PushPermission.askable) {
        permission = await _device.requestPermission();
        if (stale()) return _status;
        if (permission == PushPermission.blocked) {
          return _set(PushStatus.blocked);
        }
        if (permission == PushPermission.askable) {
          // Vừa từ chối: coi như "Để sau".
          _serverReady = true;
          _save(PushChoice(hiddenUntil: _clock.now().add(promptPause)));
          return _set(PushStatus.off);
        }
      }

      await _limited(_unregistering);
      if (stale()) return _status;
      final registration = ++_registrations;
      final registering = _device.register(key);
      registering.then((_) {
        // Đã tắt hoặc đăng xuất trong lúc chờ: huỷ ngay, trừ khi đã có lượt
        // đăng ký mới hơn thay chỗ.
        if (stale() && registration == _registrations) _unregister();
      }).ignore();
      final token = await _limited(registering);
      if (stale()) return _status;
      _token = token;
      await _announce(token);
      return _status;
    } on PushUnavailableException catch (error) {
      if (stale()) return _status;
      return _set(error.canRetry ? PushStatus.error : PushStatus.unavailable);
    } catch (error) {
      if (stale()) return _status;
      return _set(PushStatus.error, error is AppFailure ? error : null);
    }
  }

  /// Gửi [token] cho server rồi đặt trạng thái, trừ khi đã có mã mới hơn.
  Future<void> _announce(String token) async {
    final run = _run;
    bool current() => run == _run && _token == token;
    try {
      await _toServer(() => _repository.register(token));
      if (current()) _set(PushStatus.on);
    } catch (error) {
      if (current()) {
        _set(PushStatus.error, error is AppFailure ? error : null);
      }
    }
  }

  void _onToken(String token) {
    // Chưa có mã đầu tiên thì lượt đăng ký đang chạy sẽ trả mã hiện hành.
    if (_session == null || !wanted || _token == null || _token == token) {
      return;
    }
    _token = token;
    unawaited(_announce(token));
  }

  void _disconnect() {
    _run++;
    final token = _token;
    _token = null;
    _asked = false;
    _unregister();
    if (token != null) {
      _toServer(() => _repository.unregister(token)).ignore();
    }
  }

  void _unregister() {
    final running = Future.sync(_device.unregister).catchError((_) {});
    _unregistering = Future.wait([_unregistering, running]);
  }

  /// Lần lượt, để lệnh bật và tắt tới server đúng thứ tự.
  Future<void> _toServer(Future<void> Function() action) {
    final session = _session;
    final result = _serverCalls.then((_) {
      if (session == null || session.epoch != _auth.epoch) {
        throw const SessionChangedFailure();
      }
      return action();
    });
    _serverCalls = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  Future<T> _limited<T>(Future<T> action) {
    final result = Completer<T>();
    final timer = _clock.timer(deviceTimeout, () {
      if (!result.isCompleted) {
        result.completeError(const PushUnavailableException());
      }
    });
    action.then(
      (value) {
        if (!result.isCompleted) result.complete(value);
      },
      onError: (Object error) {
        if (!result.isCompleted) result.completeError(error);
      },
    );
    return result.future.whenComplete(timer.cancel);
  }

  // Phiên

  void _onAuthChanged() {
    final state = _auth.state;
    if (state is SessionRestoring) return;
    final session = switch (state) {
      SignedIn(:final user) when user.canViewChats => (
        epoch: _auth.epoch,
        userId: user.id,
      ),
      _ => null,
    };
    if (_started && session == _session) return;
    final first = !_started;
    _started = true;
    // Mở app khi đang có phiên: giữ nguyên máy tới khi đọc xong lựa chọn.
    if (!first || session == null) _disconnect();
    _run++;
    if (session?.epoch != _session?.epoch) _serverCalls = Future.value();
    _session = session;
    _loaded = false;
    _choice = const PushChoice();
    _serverReady = false;
    if (session == null) {
      _set(PushStatus.off);
    } else {
      unawaited(_load(session.userId));
    }
  }

  Future<void> _load(String userId) async {
    final run = _run;
    _set(PushStatus.checking);
    PushChoice? choice;
    try {
      choice = await _writes.then((_) => _store.read(userId));
    } catch (_) {
      // Không đọc được: để yên máy và không nhắc.
    }
    if (run != _run) return;
    _loaded = true;
    _choice = choice ?? const PushChoice(enabled: false);
    if (wanted) {
      await _connect(ask: false);
      return;
    }
    if (choice != null) _unregister();
    if (_choice.enabled == null && !_paused) {
      await inspect();
    } else {
      _set(PushStatus.off);
    }
  }

  void _save(PushChoice choice) {
    _choice = choice;
    final userId = _session!.userId;
    _writes = _writes
        .then((_) => _store.write(userId, choice))
        // Không lưu được thì lựa chọn vẫn đúng tới khi tắt app.
        .catchError((_) {});
  }

  // Điều hướng

  /// Báo khi thông báo vừa chạm là của chính hội thoại đang mở.
  Listenable get reloads => _reloads;
  final _reloads = _Signal();
  void requestReload() => _reloads.fire();

  Stream<String> get openedSessions =>
      _device.supported ? _device.openedSessions : const Stream.empty();

  Future<String?> takeOpenedSession() async {
    if (!_device.supported) return null;
    try {
      return await _device.takeOpenedSession();
    } catch (_) {
      return null;
    }
  }

  String? _visible;

  void setVisibleSession(String? sessionId) {
    if (!_device.supported || sessionId == _visible) return;
    _visible = sessionId;
    Future.sync(() => _device.setVisibleSession(sessionId)).ignore();
  }

  PushStatus _set(PushStatus status, [AppFailure? failure]) {
    _status = status;
    _failure = failure;
    _notify();
    return status;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _run++;
    if (_device.supported) _auth.removeListener(_onAuthChanged);
    unawaited(_tokens?.cancel());
    _reloads.dispose();
    super.dispose();
  }
}

final class _Signal extends ChangeNotifier {
  void fire() => notifyListeners();
}
