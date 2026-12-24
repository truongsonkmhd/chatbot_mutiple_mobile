import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../app/config.dart';
import '../core/clock.dart';
import '../core/failure.dart';
import '../models/user.dart';
import '../repositories/auth_repository.dart';
import '../repositories/session_store.dart';
import 'api_client.dart';
import 'json_mappers.dart';

final class ApiAuthRepository extends ChangeNotifier implements AuthRepository {
  ApiAuthRepository({
    required AppConfig config,
    required http.Client client,
    required this._store,
    required this.clock,
  }) : _transport = ApiTransport(config: config, client: client, clock: clock);

  static const _refreshMargin = Duration(seconds: 60);
  static const _revokeTimeout = Duration(seconds: 10);

  final Clock clock;
  final SessionStore _store;
  final ApiTransport _transport;

  SessionState _state = const SessionRestoring();
  StoredSession? _session;
  int _epoch = 0;
  bool _disposed = false;

  /// Mã nhận thông báo của máy trong phiên này; đăng xuất gửi kèm để server
  /// thôi đẩy tin tới đây. Mất khi đổi phiên.
  String? deviceToken;

  /// Tăng mỗi lần [updateUser], để dữ liệu đọc từ trước đó không đè bản mới.
  int get userRevision => _userRevision;
  int _userRevision = 0;

  Future<void>? _restoring;
  Future<void>? _refreshing;

  /// Lệnh đọc, ghi, xóa chạy lần lượt để lệnh cũ không đè lệnh mới.
  Future<void> _storeQueue = Future.value();

  @override
  SessionState get state => _state;

  @override
  int get epoch => _epoch;

  @override
  Future<void> restore() => _restoring ??= _restore();

  Future<void> _restore() async {
    final epoch = _epoch;
    StoredSession? stored;
    try {
      stored = await _enqueue(_store.read);
    } catch (_) {
      // Không đọc được thì đăng nhập lại.
    }
    if (epoch != _epoch) return;
    if (stored == null) {
      _emit(const SignedOut());
      return;
    }
    _session = stored;
    _emit(SignedIn(stored.user));
    // Vào app ngay cả khi mất mạng; quyền mới tới sau.
    refresh().ignore();
  }

  @override
  Future<void> signIn({required String email, required String password}) async {
    final epoch = _epoch;
    final response = await _transport.send(
      'POST',
      '/users/login',
      form: {'username': email, 'password': password},
      timeout: ApiClient.defaultTimeout,
    );
    final session = _parseSession(response);
    try {
      await _enqueue(() async {
        if (epoch != _epoch) throw const SessionChangedFailure();
        await _store.write(session);
        if (epoch != _epoch) throw const SessionChangedFailure();
        _changeSession(session, SignedIn(session.user));
      });
    } catch (error) {
      // Phiên vừa mở trên server không dùng tới thì thu hồi.
      unawaited(_revoke(session));
      if (error is AppFailure) rethrow;
      throw const StorageFailure();
    }
  }

  @override
  Future<void> refresh() {
    if (_refreshing case final running?) return running;
    late final Future<void> current;
    current = _refresh().whenComplete(() {
      if (identical(_refreshing, current)) _refreshing = null;
    });
    return _refreshing = current;
  }

  Future<void> _refresh() async {
    final epoch = _epoch;
    final revision = _userRevision;
    final session = _session;
    if (session == null) throw const SessionChangedFailure();
    StoredSession renewed;
    try {
      renewed = await _requestRefresh(session, ApiClient.defaultTimeout);
    } on AppFailure catch (failure) {
      if (epoch != _epoch) throw const SessionChangedFailure();
      if (_isSessionOver(failure)) {
        _changeSession(null, const SignedOut(SignedOutReason.expired));
        _enqueue(_store.clear).ignore();
      }
      rethrow;
    }
    if (epoch != _epoch) throw const SessionChangedFailure();
    if (revision != _userRevision) {
      final user = _session!.user;
      renewed = _withUser(
        renewed,
        renewed.user.withProfile(
          fullName: user.fullName,
          profilePic: () => user.profilePic,
          isOnline: user.isOnline,
        ),
      );
    }
    await _replaceSession(renewed);
  }

  /// Cập nhật người dùng của phiên [epoch], cả trong bộ nhớ lẫn trên máy.
  /// Phiên không đổi. Phiên đã khác thì bỏ qua.
  Future<void> updateUser(
    int epoch,
    AppUser Function(AppUser user) change,
  ) async {
    final session = _session;
    if (session == null || epoch != _epoch) return;
    _userRevision++;
    await _replaceSession(_withUser(session, change(session.user)));
  }

  static StoredSession _withUser(StoredSession session, AppUser user) =>
      StoredSession(
        accessToken: session.accessToken,
        refreshToken: session.refreshToken,
        user: user,
        accessExpiresAt: session.accessExpiresAt,
      );

  /// Thay dữ liệu của phiên đang chạy.
  Future<void> _replaceSession(StoredSession session) async {
    final epoch = _epoch;
    _session = session;
    _emit(SignedIn(session.user));
    try {
      await _enqueue(() async {
        if (epoch == _epoch) await _store.write(session);
      });
    } catch (_) {
      // Phiên trong bộ nhớ vẫn dùng được; lần làm mới sau sẽ ghi lại.
    }
  }

  @override
  Future<void> signOut() async {
    final session = _session;
    if (session == null) return;
    final deviceToken = this.deviceToken;
    _changeSession(null, const SignedOut(SignedOutReason.signedOut));
    final epoch = _epoch;
    var cleared = true;
    try {
      await _enqueue(_store.clear);
    } catch (_) {
      cleared = false;
    }
    final revoked = await _revoke(session, deviceToken: deviceToken);
    if (cleared && revoked || epoch != _epoch) return;
    _emit(const SignedOut(SignedOutReason.signedOutLocallyOnly));
  }

  /// Token để gửi request; làm mới trước nếu sắp hết hạn.
  Future<String> accessToken() async {
    final session = _session;
    if (session == null) throw const SessionChangedFailure();
    if (!_expiresWithin(session, _refreshMargin)) return session.accessToken;
    try {
      await refresh();
    } on AppFailure {
      // Token cũ còn hạn thì cứ dùng.
      if (_session == null || _expiresWithin(session, Duration.zero)) rethrow;
    }
    return _currentToken();
  }

  /// Token thay cho [rejected] vừa bị server từ chối.
  Future<String> replaceAccessToken(String rejected) async {
    if (_currentToken() == rejected) await refresh();
    return _currentToken();
  }

  @override
  void dispose() {
    _disposed = true;
    _epoch++;
    _session = null;
    super.dispose();
  }

  String _currentToken() =>
      _session?.accessToken ?? (throw const SessionChangedFailure());

  bool _expiresWithin(StoredSession session, Duration margin) {
    final expiresAt = session.accessExpiresAt;
    return expiresAt != null && !expiresAt.isAfter(clock.now().add(margin));
  }

  static bool _isSessionOver(AppFailure failure) =>
      failure is UnauthorizedFailure || failure is ForbiddenFailure;

  /// Nơi duy nhất gửi cookie.
  Future<StoredSession> _requestRefresh(
    StoredSession session,
    Duration timeout,
  ) async => _parseSession(
    await _transport.send(
      'POST',
      '/users/refresh',
      headers: {'Cookie': 'refresh_token=${session.refreshToken}'},
      timeout: timeout,
    ),
  );

  StoredSession _parseSession(http.Response response) {
    final seconds = int.tryParse(
      response.headers['x-access-token-expires-in'] ?? '',
    );
    return sessionFromJson(
      ApiTransport.decode(response),
      // Hạn ngắn hơn khoảng làm mới sớm sẽ khiến request nào cũng làm mới:
      // khi đó chờ 401.
      accessExpiresAt: seconds != null && seconds > _refreshMargin.inSeconds
          ? clock.now().add(Duration(seconds: seconds))
          : null,
    );
  }

  /// true khi thu hồi xong. Không ném lỗi.
  Future<bool> _revoke(StoredSession session, {String? deviceToken}) async {
    final deadline = clock.now().add(_revokeTimeout);
    Duration remaining() {
      final left = deadline.difference(clock.now());
      return left > Duration.zero ? left : throw const TimeoutFailure();
    }

    Future<void> logout(String token) => _transport.send(
      'POST',
      '/users/logout',
      headers: {'Authorization': 'Bearer $token'},
      json: deviceToken == null ? null : {'fcm_token': deviceToken},
      timeout: remaining(),
    );

    try {
      if (!_expiresWithin(session, Duration.zero)) {
        try {
          await logout(session.accessToken);
          return true;
        } on UnauthorizedFailure {
          // Làm mới token rồi thử lại bên dưới.
        }
      }
      final StoredSession renewed;
      try {
        renewed = await _requestRefresh(session, remaining());
      } on AppFailure catch (failure) {
        return _isSessionOver(failure);
      }
      await logout(renewed.accessToken);
      return true;
    } on AppFailure {
      return false;
    }
  }

  void _changeSession(StoredSession? session, SessionState state) {
    _epoch++;
    _session = session;
    _refreshing = null;
    deviceToken = null;
    _emit(state);
  }

  void _emit(SessionState state) {
    if (_disposed) return;
    _state = state;
    notifyListeners();
  }

  Future<T> _enqueue<T>(Future<T> Function() action) {
    final result = _storeQueue.then((_) => action());
    _storeQueue = result.then<void>((_) {}, onError: (_) {});
    return result;
  }
}
