import 'dart:async';

import 'package:chatbot_mutiple_mobile/models/push.dart';
import 'package:chatbot_mutiple_mobile/repositories/push_device.dart';
import 'package:chatbot_mutiple_mobile/repositories/push_repository.dart';
import 'package:chatbot_mutiple_mobile/repositories/push_store.dart';

/// Máy giả. Mặc định đã có quyền và trả lần lượt ma-1, ma-2...
class FakePushDevice implements PushDevice {
  FakePushDevice({
    this.supported = true,
    this.granted = PushPermission.granted,
    this.opened,
  });

  @override
  final bool supported;

  /// Quyền hiện tại của máy.
  PushPermission granted;

  /// Người dùng trả lời hộp hỏi quyền thế này.
  PushPermission answer = PushPermission.granted;

  /// Hội thoại của thông báo đã mở app.
  String? opened;

  /// Tên lệnh theo thứ tự gọi: request, settings, register, unregister.
  final List<String> calls = [];
  final List<String> keys = [];

  /// Giá trị `setVisibleSession` theo thứ tự.
  final List<String?> visible = [];

  /// Máy có đang nhận không, theo lệnh hoàn tất sau cùng.
  bool receiving = false;
  int _next = 1;

  final _tokens = StreamController<String>.broadcast(sync: true);
  final _taps = StreamController<String>.broadcast(sync: true);

  late Future<String> Function() onRegister = () async => 'ma-${_next++}';
  Future<void> Function() onUnregister = () async {};
  Future<void> Function() onOpenSettings = () async {};
  late Future<String?> Function() onTakeOpened = () async {
    final session = opened;
    opened = null;
    return session;
  };

  void changeToken(String token) => _tokens.add(token);
  void tap(String sessionId) => _taps.add(sessionId);

  @override
  Future<PushPermission> permission() async => granted;

  @override
  Future<PushPermission> requestPermission() async {
    calls.add('request');
    return granted = answer;
  }

  @override
  Future<void> openSettings() {
    calls.add('settings');
    return onOpenSettings();
  }

  @override
  Future<String> register(String serverPublicKey) async {
    calls.add('register');
    keys.add(serverPublicKey);
    final token = await onRegister();
    receiving = true;
    return token;
  }

  @override
  Stream<String> get tokenChanges => _tokens.stream;

  @override
  Future<void> unregister() async {
    calls.add('unregister');
    await onUnregister();
    receiving = false;
  }

  @override
  Future<String?> takeOpenedSession() => onTakeOpened();

  @override
  Stream<String> get openedSessions => _taps.stream;

  @override
  Future<void> setVisibleSession(String? sessionId) async =>
      visible.add(sessionId);
}

class FakePushRepository implements PushRepository {
  String? key = 'khoa-cong-khai';
  Map<PushKind, bool> kinds = {for (final kind in PushKind.values) kind: true};

  /// Lệnh theo thứ tự: `+mã` là đăng ký, `-mã` là bỏ.
  final List<String> tokens = [];
  final List<(PushKind, bool)> kindCalls = [];
  int configCalls = 0;
  int testCalls = 0;

  late Future<String?> Function() onConfig = () async => key;
  Future<void> Function(String token) onRegister = (_) async {};
  Future<void> Function(String token) onUnregister = (_) async {};
  late Future<Map<PushKind, bool>> Function() onFetchKinds = () async => kinds;
  Future<void> Function(PushKind kind, bool enabled) onSetKind = (
    _,
    _,
  ) async {};
  Future<void> Function() onTest = () async {};

  @override
  Future<String?> serverPublicKey() {
    configCalls++;
    return onConfig();
  }

  @override
  Future<void> register(String token) {
    tokens.add('+$token');
    return onRegister(token);
  }

  @override
  Future<void> unregister(String token) {
    tokens.add('-$token');
    return onUnregister(token);
  }

  @override
  Future<Map<PushKind, bool>> fetchKinds() => onFetchKinds();

  @override
  Future<void> setKind(PushKind kind, bool enabled) {
    kindCalls.add((kind, enabled));
    return onSetKind(kind, enabled);
  }

  @override
  Future<void> sendTest() {
    testCalls++;
    return onTest();
  }
}

class FakePushStore implements PushStore {
  FakePushStore([Map<String, PushChoice>? choices]) : choices = choices ?? {};

  final Map<String, PushChoice> choices;
  Object? error;

  @override
  Future<PushChoice> read(String userId) async {
    if (error case final error?) throw error;
    return choices[userId] ?? const PushChoice();
  }

  @override
  Future<void> write(String userId, PushChoice choice) async {
    if (error case final error?) throw error;
    choices[userId] = choice;
  }
}
