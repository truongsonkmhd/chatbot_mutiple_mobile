import 'dart:convert';

import 'package:http/http.dart' as http;

import 'qa_server.dart';

const qaPushConfig = '/api/v1/users/push/config';
const qaPushToken = '/api/v1/users/token/fcm-token';
const qaPushKinds = '/api/v1/notifications/settings';
const qaPushTest = '/api/v1/notifications/test';

/// Phần thông báo của server giả: giữ mã theo tài khoản.
final class QaPush {
  QaPush(this.server) {
    server
      ..push = _answer
      ..onLogout = _onLogout;
  }

  final QaServer server;
  String? key = 'khoa-cong-khai';

  /// Mã đang nhận tin, và chủ của nó.
  final Map<String, QaAccount> tokens = {};
  final Map<String, Object?> kinds = {
    'notify_new_message': true,
    'notify_chat_transfer': true,
    'notify_chat_assigned': false,
    'notify_new_chat': false,
  };
  int tests = 0;

  void _onLogout(QaAccount account, String body) {
    if (body.isEmpty) return;
    final json = jsonDecode(body) as Map<String, Object?>;
    if (json.keys.join() != 'fcm_token') server.violations.add('logout $json');
    tokens.remove(json['fcm_token']);
  }

  http.Response? _answer(http.Request request) {
    final path = request.url.path;
    if (![qaPushConfig, qaPushToken, qaPushKinds, qaPushTest].contains(path)) {
      return null;
    }
    final account = server.sessionOf(request)?.account;
    if (account == null) return QaServer.json(401, {'detail': 'Expired'});
    final body = request.body.isEmpty
        ? const <String, Object?>{}
        : jsonDecode(request.body) as Map<String, Object?>;
    switch ((request.method, path)) {
      case ('GET', qaPushConfig):
        return QaServer.json(200, {'web_push_public_key': key});
      case ('POST', qaPushToken) when body['is_phone'] == true:
        tokens[body['token']! as String] = account;
        return QaServer.json(200, {'message': 'ok'});
      case ('DELETE', qaPushToken):
        tokens.remove(body['token']);
        return QaServer.json(200, {'message': 'ok'});
      case ('GET', qaPushKinds):
        return QaServer.json(200, kinds);
      case ('PUT', qaPushKinds) when body.keys.every(kinds.containsKey):
        kinds.addAll(body);
        return QaServer.json(200, kinds);
      case ('POST', qaPushTest):
        tests++;
        return QaServer.json(200, {'message': 'ok'});
      default:
        server.violations.add('${request.method} $path $body');
        return QaServer.json(422, {'detail': 'Bad request'});
    }
  }
}
