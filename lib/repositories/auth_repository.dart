import 'package:flutter/foundation.dart';

import '../models/user.dart';

enum SignedOutReason { none, expired, signedOut, signedOutLocallyOnly }

sealed class SessionState {
  const SessionState();
}

final class SessionRestoring extends SessionState {
  const SessionRestoring();
}

final class SignedOut extends SessionState {
  const SignedOut([this.reason = SignedOutReason.none]);
  final SignedOutReason reason;
}

final class SignedIn extends SessionState {
  const SignedIn(this.user);
  final AppUser user;
}

abstract interface class AuthRepository implements Listenable {
  SessionState get state;

  /// Tăng khi đăng nhập, đăng xuất, hết phiên. Refresh KHÔNG tăng.
  int get epoch;

  /// Không ném lỗi.
  Future<void> restore();
  Future<void> signIn({required String email, required String password});

  /// Gộp các lần gọi đồng thời; cập nhật token và user.
  Future<void> refresh();

  /// Xóa phiên trên máy trước, rồi thu hồi trên server. Không ném lỗi.
  Future<void> signOut();
  void dispose();
}
