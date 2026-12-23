import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../repositories/push_device.dart';

/// Thông báo đẩy qua phần Kotlin của app; hiện chỉ có Android.
final class DevicePush implements PushDevice {
  DevicePush();

  static const _methods = MethodChannel('chatbotmulti/push');

  // Mỗi lần gọi receiveBroadcastStream sẽ chiếm kênh của lần trước.
  static final Stream<String> _tokens = const EventChannel(
    'chatbotmulti/push/tokens',
  ).receiveBroadcastStream().cast<String>();
  static final Stream<String> _opened = const EventChannel(
    'chatbotmulti/push/opened',
  ).receiveBroadcastStream().cast<String>();

  @override
  bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  Future<PushPermission> permission() => _permission('permission');

  @override
  Future<PushPermission> requestPermission() =>
      _permission('requestPermission');

  Future<PushPermission> _permission(String method) async {
    if (!supported) return PushPermission.blocked;
    return switch (await _methods.invokeMethod<String>(method)) {
      'granted' => PushPermission.granted,
      'askable' => PushPermission.askable,
      _ => PushPermission.blocked,
    };
  }

  @override
  Future<void> openSettings() => _call('openSettings');

  @override
  Future<String> register(String serverPublicKey) async {
    if (!supported) throw const PushUnavailableException(canRetry: false);
    final String? token;
    try {
      token = await _methods.invokeMethod<String>('register', serverPublicKey);
    } on PlatformException catch (error) {
      throw PushUnavailableException(canRetry: error.code != 'unsupported');
    }
    if (token == null) throw const PushUnavailableException();
    return token;
  }

  @override
  Stream<String> get tokenChanges => supported ? _tokens : const Stream.empty();

  @override
  Future<void> unregister() => _call('unregister');

  @override
  Future<String?> takeOpenedSession() async => supported
      ? await _methods.invokeMethod<String>('takeOpenedSession')
      : null;

  @override
  Stream<String> get openedSessions =>
      supported ? _opened : const Stream.empty();

  @override
  Future<void> setVisibleSession(String? sessionId) =>
      _call('setVisibleSession', sessionId);

  Future<void> _call(String method, [Object? argument]) async {
    if (supported) await _methods.invokeMethod<void>(method, argument);
  }
}
