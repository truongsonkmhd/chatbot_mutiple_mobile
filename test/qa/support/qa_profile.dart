import 'dart:convert';

import 'package:http/http.dart' as http;

import 'qa_server.dart';

const qaMe = '/api/v1/users/me';
const qaPicture = '$qaMe/profile-pic';
const qaHeartbeat = '$qaMe/heartbeat';

/// Phần trang cá nhân của server giả.
final class QaProfile {
  QaProfile(this.server) {
    server.profile = _answer;
  }

  final QaServer server;
  int interval = 60;
  int _pictures = 0;
  int _signatures = 0;

  /// Như server thật: link ký lại mỗi lần trả.
  http.Response _user(QaAccount account) {
    final path = account.picture;
    return QaServer.json(200, {
      ...account.json,
      if (path != null) 'profile_pic': '$path?sig=${++_signatures}',
    });
  }

  http.Response? _answer(http.Request request) {
    final path = request.url.path;
    final session = server.sessionOf(request);
    final account = session?.account;
    final status = '/api/v1/users/${account?.id}/status';
    if (!path.startsWith(qaMe) && !path.endsWith('/status')) return null;
    http.Response refuse(int status, String why) =>
        QaServer.json(status, {'detail': why});
    if (session == null || account == null) return refuse(401, 'Expired');
    switch ((request.method, path)) {
      case ('GET', qaMe):
        return _user(account);
      case ('PATCH', qaMe):
        final body = jsonDecode(request.body) as QaRow;
        if (body['password'] case final String password) {
          if (body['current_password'] != account.password) {
            return refuse(400, 'Incorrect current password');
          }
          account.password = password;
          server.revokeOthers(session);
        }
        if (body['full_name'] case final String name) account.name = name;
        return _user(account);
      case ('POST', qaPicture):
        final text = latin1.decode(request.bodyBytes);
        if (!RegExp('name="file"; filename="[^"]+[.]jpg"').hasMatch(text)) {
          return refuse(400, 'Invalid image file');
        }
        account.picture = '/api/v1/files/anh-${++_pictures}.webp';
        return _user(account);
      case ('DELETE', qaPicture):
        account.picture = null;
        return _user(account);
      case ('POST', qaHeartbeat):
        if (request.body.isNotEmpty) server.violations.add('heartbeat có thân');
        return QaServer.json(200, {'interval_seconds': interval});
      case ('POST', final path) when path == status:
        final body = jsonDecode(request.body) as QaRow;
        account.online = body['is_online']! as bool;
        return QaServer.json(200, {
          'message': 'ok',
          'is_online': account.online,
          'last_seen': null,
        });
      default:
        return refuse(405, 'Method not allowed');
    }
  }
}
