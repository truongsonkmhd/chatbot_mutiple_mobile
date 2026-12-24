/// Kho nháp và lệnh gửi Zalo cá nhân giả, dựng theo hợp đồng API.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'qa_server.dart';

const _root = '/api/v1/channels/zalo-personal';
String zaloStatePath(int n) => '$_root/sessions/hoi-thoai-$n/state';
String zaloSendPath(int n) => '$_root/sessions/hoi-thoai-$n/messages';
String zaloDraftPath(String id, String action) => '$_root/drafts/$id/$action';

final class QaZalo {
  QaZalo(this.server) {
    server.zalo = _answer;
  }

  final QaServer server;

  /// false: mọi đường dẫn của kênh trả 404.
  bool enabled = true;

  /// Khác null: chưa gửi được, kèm lý do.
  String? blocked;
  String? attention;

  /// Trạng thái lệnh ngay sau khi nhận; `sent` thì khách nhận luôn.
  String outcome = 'sent';

  /// Chữ khách nhận được qua Zalo, theo thứ tự.
  final List<String> received = [];

  /// Ảnh khách nhận được, theo từng tin có ảnh.
  final List<List<Uint8List>> photos = [];

  /// Vì sao từng tin có ảnh bị từ chối.
  final List<String> refusedImages = [];
  final Map<QaRow, List<QaRow>> _images = Map.identity();
  final List<QaRow> commands = [];
  final List<QaRow> drafts = [];
  final Map<QaRow, String> _sessions = Map.identity();
  final Map<(String, String), QaRow> _byClientId = {};
  int _serial = 0;

  QaRow draft(String text, {int session = 1, String intent = 'reply'}) {
    final row = <String, Object?>{
      'id': 'nhap-${++_serial}',
      'author': 'ai',
      'intent': intent,
      'status': 'pending',
      'text': text,
      'edited_text': null,
      'revision': 1,
      'created_at': _now,
    };
    drafts.add(row);
    _sessions[row] = 'hoi-thoai-$session';
    return row;
  }

  String get _now => server.clock.now().toUtc().toIso8601String();

  QaRow _command(
    String session,
    String text, {
    QaRow? draft,
    QaAccount? by,
    List<QaRow> images = const [],
  }) {
    final row = <String, Object?>{
      'command_id': 'lenh-${++_serial}',
      'draft_id': draft?['id'],
      'author': draft == null ? 'human' : 'ai',
      'status': 'pending',
      'last_error': null,
      'created_at': _now,
      'sent_at': null,
      'text': text,
      'image_count': images.length,
      'chat_message_id': null,
      'by': by,
    };
    commands.add(row);
    _sessions[row] = session;
    _images[row] = images;
    finish(row, outcome);
    return row;
  }

  /// Kết thúc lệnh; `sent` thì khách nhận và tin vào hội thoại.
  void finish(QaRow command, String status) {
    command['status'] = status;
    if (status != 'sent') return;
    final by = command['by'] as QaAccount?;
    received.add(command['text']! as String);
    final images = _images[command]!;
    if (images.isNotEmpty) {
      photos.add([for (final image in images) _bytes(image)]);
    }
    final saved = server.message(
      by == null ? 'bot' : 'agent',
      command['text']! as String,
      extra: {
        'attributes': {
          'zalo_command_id': command['command_id'],
          if (images.isNotEmpty) 'zalo_images': images.length,
        },
        if (images.isNotEmpty)
          'attachments': [
            for (final image in images)
              {
                'id': ++_serial,
                'filename': image['filename'],
                'file_url': '/api/v1/files/local/${image['filename']}?sig=x',
                'content_type': image['content_type'],
                'file_size': _bytes(image).length,
                'caption': null,
              },
          ],
        'user_id': by?.id,
        'user_name': by?.name,
      },
    );
    (server.messages[_sessions[command]!] ??= []).add(saved);
    command.addAll({'sent_at': _now, 'chat_message_id': saved['id']});
  }

  static Uint8List _bytes(QaRow image) =>
      base64.decode(image['content']! as String);

  /// null khi mọi ảnh đúng hợp đồng.
  static String? _badImages(List<QaRow> images) {
    if (images.length > 5) return 'too many';
    const magics = {
      'image/jpeg': [0xff, 0xd8, 0xff],
      'image/png': [0x89, 0x50, 0x4e, 0x47],
    };
    for (final image in images) {
      if (image.keys.toSet().difference({
        'content',
        'filename',
        'content_type',
      }).isNotEmpty) {
        return 'extra field';
      }
      final bytes = _bytes(image);
      if (bytes.length > 2 * 1024 * 1024) return 'too large';
      final magic = magics[image['content_type']];
      if (magic == null) return 'bad type';
      for (final (i, byte) in magic.indexed) {
        if (bytes.elementAtOrNull(i) != byte) return 'bad magic';
      }
    }
    return null;
  }

  static QaRow _public(QaRow row) => {...row}..remove('by');

  http.Response? _answer(http.Request request) {
    final path = request.url.path;
    if (!path.startsWith(_root)) return null;
    http.Response refuse(int status, String why) =>
        QaServer.json(status, {'detail': why});
    final account = server.sessionOf(request)?.account;
    if (account == null) return refuse(401, 'Expired');
    if (!account.permissions.any((name) => name.startsWith('manage_'))) {
      return refuse(403, 'Not enough permissions');
    }
    if (!enabled) return refuse(404, 'Not found');
    final [kind, id, action] = path.substring(_root.length + 1).split('/');
    final draft = kind == 'drafts'
        ? drafts.where((row) => row['id'] == id).firstOrNull
        : null;
    final session = draft == null ? id : _sessions[draft]!;
    final row = account.rows
        .where((row) => row['session_id'] == session)
        .firstOrNull;
    if (row == null || row['channel'] != 'zalo_personal') {
      return refuse(404, 'Not found');
    }
    final holder = row['user_id'];
    final why =
        blocked ??
        (row['status'] == 'closed'
            ? 'chat_closed'
            : holder != null && holder != account.id
            ? 'not_the_holder'
            : null);
    final body = request.body.isEmpty
        ? const <String, Object?>{}
        : jsonDecode(request.body) as QaRow;
    switch (action) {
      case 'state':
        final mine = [
          for (final command in commands)
            if (_sessions[command] == session) _public(command),
        ];
        return QaServer.json(200, {
          'owner': holder == null ? 'ai' : 'human',
          'attention': attention,
          'allowed': true,
          'mode': 'draft',
          'send_blocked': why,
          'may_send': why == null,
          'drafts': [
            for (final draft in drafts)
              if (_sessions[draft] == session &&
                  draft['status'] == 'pending' &&
                  holder == null)
                draft,
          ],
          'sends': mine.skip(mine.length > 20 ? mine.length - 20 : 0).toList(),
        });
      case 'messages':
        final clientId = body['client_id']! as String;
        final text = (body['text']! as String).trim();
        final images = [
          for (final image in (body['images'] ?? const []) as List<Object?>)
            image! as QaRow,
        ];
        if (clientId.isEmpty || clientId.length > 64) {
          return refuse(422, 'Bad message');
        }
        final known = _byClientId[(session, clientId)];
        if (known != null) return QaServer.json(200, _public(known));
        if (text.isEmpty && images.isEmpty) return refuse(422, 'Write a reply');
        if (_badImages(images) case final why?) {
          refusedImages.add(why);
          return refuse(422, why);
        }
        if (holder != account.id) return refuse(403, 'Not yours');
        if (why != null) return refuse(409, why);
        final command = _command(session, text, by: account, images: images);
        _byClientId[(session, clientId)] = command;
        return QaServer.json(200, _public(command));
      case 'approve':
        final known = commands.where((c) => c['draft_id'] == id).firstOrNull;
        if (known != null) return QaServer.json(200, _public(known));
        if (why != null || draft!['status'] != 'pending' || holder != null) {
          return refuse(409, 'Not current');
        }
        draft['status'] = 'approved';
        return QaServer.json(
          200,
          _public(
            _command(
              session,
              (body['text'] ?? draft['text'])! as String,
              draft: draft,
            ),
          ),
        );
      case 'discard':
        if (draft!['status'] != 'pending') return refuse(409, 'Not current');
        draft['status'] = 'discarded';
        return QaServer.json(200, draft);
    }
    return refuse(404, 'Not found');
  }
}
