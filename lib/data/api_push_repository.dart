import '../core/failure.dart';
import '../models/push.dart';
import '../repositories/push_repository.dart';
import 'api_auth_repository.dart';
import 'api_client.dart';
import 'json_mappers.dart';

final class ApiPushRepository implements PushRepository {
  const ApiPushRepository(this._api, this._auth);

  static const _token = '/users/token/fcm-token';
  static const _settings = '/notifications/settings';

  static const _fields = {
    PushKind.newMessage: 'notify_new_message',
    PushKind.transferred: 'notify_chat_transfer',
    PushKind.assigned: 'notify_chat_assigned',
    PushKind.newChat: 'notify_new_chat',
  };

  final ApiClient _api;
  final ApiAuthRepository _auth;

  @override
  Future<String?> serverPublicKey() async {
    final Object? json;
    try {
      json = await _api.get('/users/push/config');
    } on NotFoundFailure {
      // Server bản cũ chưa có phần này.
      return null;
    }
    final key = optionalField<String>(jsonObject(json), 'web_push_public_key');
    return key == null || key.trim().isEmpty ? null : key.trim();
  }

  @override
  Future<void> register(String token) async {
    _auth.deviceToken = token;
    try {
      await _api.post(_token, json: {'token': token, 'is_phone': true});
    } on RejectedFailure {
      _forget(token);
      rethrow;
    }
  }

  @override
  Future<void> unregister(String token) async {
    try {
      await _api.delete(_token, json: {'token': token});
    } on NotFoundFailure {
      // Server đã bỏ mã này rồi.
    }
    _forget(token);
  }

  void _forget(String token) {
    if (_auth.deviceToken == token) _auth.deviceToken = null;
  }

  @override
  Future<Map<PushKind, bool>> fetchKinds() async {
    final json = jsonObject(await _api.get(_settings));
    return {
      for (final MapEntry(:key, :value) in _fields.entries)
        key: requiredField<bool>(json, value),
    };
  }

  @override
  Future<void> setKind(PushKind kind, bool enabled) async {
    await _api.put(_settings, json: {_fields[kind]!: enabled});
  }

  @override
  Future<void> sendTest() async {
    await _api.post('/notifications/test');
  }
}
