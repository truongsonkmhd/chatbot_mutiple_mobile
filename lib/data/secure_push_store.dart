import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../core/failure.dart';
import '../models/push.dart';
import '../repositories/push_store.dart';

/// Dùng chung kho lưu với phiên đăng nhập, mỗi người dùng một khóa.
final class SecurePushStore implements PushStore {
  const SecurePushStore([
    this._storage = const FlutterSecureStorage(
      iOptions: IOSOptions(
        accessibility: KeychainAccessibility.first_unlock_this_device,
      ),
    ),
  ]);

  final FlutterSecureStorage _storage;

  static String keyFor(String userId) => 'push.$userId';

  @override
  Future<PushChoice> read(String userId) async {
    final String? raw;
    try {
      raw = await _storage.read(key: keyFor(userId));
    } catch (_) {
      throw const StorageFailure();
    }
    if (raw == null) return const PushChoice();
    try {
      final json = jsonDecode(raw);
      if (json is! Map<String, Object?>) return const PushChoice();
      final enabled = json['enabled'];
      final hiddenUntil = json['hidden_until'];
      return PushChoice(
        enabled: enabled is bool ? enabled : null,
        hiddenUntil: hiddenUntil is String
            ? DateTime.tryParse(hiddenUntil)
            : null,
      );
    } on FormatException {
      return const PushChoice();
    }
  }

  @override
  Future<void> write(String userId, PushChoice choice) async {
    try {
      await _storage.write(
        key: keyFor(userId),
        value: jsonEncode({
          'enabled': choice.enabled,
          'hidden_until': choice.hiddenUntil?.toUtc().toIso8601String(),
        }),
      );
    } catch (_) {
      throw const StorageFailure();
    }
  }
}
