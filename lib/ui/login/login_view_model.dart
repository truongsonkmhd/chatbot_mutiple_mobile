import 'package:flutter/foundation.dart';

import '../../app/strings.dart';
import '../../core/failure.dart';
import '../../repositories/auth_repository.dart';
import '../common/failure_text.dart';

class LoginViewModel extends ChangeNotifier {
  LoginViewModel(this._auth) {
    _auth.addListener(_notify);
  }

  final AuthRepository _auth;
  bool _disposed = false;
  bool _submitting = false;
  String? _emailError;
  String? _passwordError;
  String? _error;
  SignedOutReason? _dismissedReason;

  bool get submitting => _submitting;
  String? get emailError => _emailError;
  String? get passwordError => _passwordError;

  /// Lỗi của lần đăng nhập vừa rồi.
  String? get error => _error;

  /// Vì sao đang ở màn này. Ẩn sau khi người dùng bấm đăng nhập.
  String? get notice => switch (_reason) {
    final reason when reason == _dismissedReason => null,
    SignedOutReason.expired => AppStrings.sessionExpired,
    SignedOutReason.signedOutLocallyOnly => AppStrings.signedOutLocallyOnly,
    _ => null,
  };

  SignedOutReason? get _reason => switch (_auth.state) {
    SignedOut(:final reason) => reason,
    _ => null,
  };

  void emailChanged() {
    if (_emailError == null) return;
    _emailError = null;
    _notify();
  }

  void passwordChanged() {
    if (_passwordError == null) return;
    _passwordError = null;
    _notify();
  }

  Future<void> submit({required String email, required String password}) async {
    if (_submitting) return;
    final trimmedEmail = email.trim();
    _emailError = trimmedEmail.isEmpty ? AppStrings.emailRequired : null;
    _passwordError = password.isEmpty ? AppStrings.passwordRequired : null;
    if (_emailError != null || _passwordError != null) {
      _notify();
      return;
    }
    _error = null;
    _dismissedReason = _reason;
    _submitting = true;
    _notify();
    try {
      await _auth.signIn(email: trimmedEmail, password: password);
    } on SessionChangedFailure {
      // Kết quả của phiên cũ.
    } on AppFailure catch (failure) {
      _error = _loginFailureText(failure);
    } on Exception {
      _error = AppStrings.errorUnknown;
    } finally {
      _submitting = false;
      _notify();
    }
  }

  static String _loginFailureText(AppFailure failure) => switch (failure) {
    UnauthorizedFailure() => AppStrings.loginWrongCredentials,
    ForbiddenFailure() =>
      vietnameseDetail(failure) ?? AppStrings.loginForbidden,
    RateLimitedFailure() => AppStrings.loginTooMany,
    ServerFailure() => AppStrings.loginServerError,
    NetworkFailure() || TimeoutFailure() => AppStrings.loginNetwork,
    _ => failureText(failure),
  };

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _auth.removeListener(_notify);
    super.dispose();
  }
}
