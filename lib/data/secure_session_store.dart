import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../core/failure.dart';
import '../repositories/session_store.dart';
import 'json_mappers.dart';

/// Lưu phiên trong Keychain (iOS) hoặc Keystore (Android).
final class SecureSessionStore implements SessionStore {
  const SecureSessionStore([
    this._storage = const FlutterSecureStorage(
      iOptions: IOSOptions(
        accessibility: KeychainAccessibility.first_unlock_this_device,
      ),
    ),
  ]);

  static const storageKey = 'session';

  final FlutterSecureStorage _storage;

  @override
  Future<StoredSession?> read() async {
    final raw = await _guard(() => _storage.read(key: storageKey));
    if (raw == null) return null;
    try {
      return sessionFromJson(jsonDecode(raw));
    } on FormatException {
      return null;
    } on UnexpectedResponseFailure {
      return null;
    }
  }

  @override
  Future<void> write(StoredSession session) => _guard(
    () => _storage.write(
      key: storageKey,
      value: jsonEncode(sessionToJson(session)),
    ),
  );

  @override
  Future<void> clear() => _guard(() => _storage.delete(key: storageKey));

  /// Bỏ lỗi gốc: thông báo của plugin có thể chứa dữ liệu đang lưu.
  static Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } catch (_) {
      throw const StorageFailure();
    }
  }
}
