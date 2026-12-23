import 'dart:async';

import 'package:chatbot_mutiple_mobile/app/config.dart';
import 'package:chatbot_mutiple_mobile/data/api_auth_repository.dart';
import 'package:chatbot_mutiple_mobile/data/api_client.dart';
import 'package:chatbot_mutiple_mobile/repositories/session_store.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../support/fake_clock.dart';
import '../support/fakes.dart';
import '../support/fixtures.dart';

typedef Handler = FutureOr<http.Response> Function(http.Request request);

const loginPath = '/api/v1/users/login';
const refreshPath = '/api/v1/users/refresh';
const logoutPath = '/api/v1/users/logout';

http.Response reply(
  int status, [
  String body = '',
  Map<String, String> headers = const {},
]) => http.Response.bytes(
  // Không ghi charset, như server thật có thể làm.
  http.Request('POST', Uri()).encoding.encode(body),
  status,
  headers: {'content-type': 'application/json', ...headers},
);

/// Phản hồi đăng nhập hoặc làm mới, token mang hậu tố [tag].
http.Response tokens(String tag, {int? expiresIn, String source = loginJson}) =>
    reply(
      200,
      source
          .replaceFirst('"fake-access"', '"access-$tag"')
          .replaceFirst('"fake-refresh"', '"refresh-$tag"'),
      {if (expiresIn != null) 'x-access-token-expires-in': '$expiresIn'},
    );

StoredSession stored(String tag, {DateTime? expiresAt}) => StoredSession(
  accessToken: 'access-$tag',
  refreshToken: 'refresh-$tag',
  user: testUser(),
  accessExpiresAt: expiresAt,
);

/// Server giả cùng tầng dữ liệu thật chạy trên nó.
final class Harness {
  Harness({StoredSession? session}) : store = FakeSessionStore(session) {
    final client = MockClient((request) async {
      requests.add(request);
      final handler = handlers[request.url.path];
      if (handler == null) throw http.ClientException('không có mạng');
      return handler(request);
    });
    final config = AppConfig.tryParse('https://api.example.com')!;
    auth = ApiAuthRepository(
      config: config,
      client: client,
      store: store,
      clock: clock,
    )..addListener(() => states.add(auth.state));
    api = ApiClient(config: config, client: client, auth: auth);
  }

  final FakeClock clock = FakeClock();
  final FakeSessionStore store;
  final List<http.Request> requests = [];
  final List<Object> states = [];
  final Map<String, Handler> handlers = {};
  late final ApiAuthRepository auth;
  late final ApiClient api;

  /// Đường dẫn không có handler thì coi như mất mạng.
  void on(String path, Handler handler) => handlers[path] = handler;

  List<http.Request> sentTo(String path) => [
    for (final request in requests)
      if (request.url.path == path) request,
  ];

  /// Đăng nhập bằng token `access-1`, rồi xóa lịch sử.
  Future<void> signIn({int? expiresIn}) async {
    on(loginPath, (_) => tokens('1', expiresIn: expiresIn));
    await auth.signIn(email: 'nhanvien@example.com', password: 'x');
    requests.clear();
    states.clear();
  }
}

String? bearer(http.BaseRequest request) => request.headers['Authorization'];
