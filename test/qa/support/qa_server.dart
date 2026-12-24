/// Server giả có trạng thái, dựng độc lập theo hợp đồng API, và app thật chạy
/// trên nó: chỉ thay HTTP, đồng hồ và bộ nhớ của kho lưu bảo mật.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:chatbot_mutiple_mobile/app/app.dart';
import 'package:chatbot_mutiple_mobile/app/config.dart';
import 'package:chatbot_mutiple_mobile/app/dependencies.dart';
import 'package:chatbot_mutiple_mobile/data/api_analytics_repository.dart';
import 'package:chatbot_mutiple_mobile/data/api_auth_repository.dart';
import 'package:chatbot_mutiple_mobile/data/api_client.dart';
import 'package:chatbot_mutiple_mobile/data/api_conversation_repository.dart';
import 'package:chatbot_mutiple_mobile/data/api_inbox_repository.dart';
import 'package:chatbot_mutiple_mobile/data/api_people_repository.dart';
import 'package:chatbot_mutiple_mobile/data/api_profile_repository.dart';
import 'package:chatbot_mutiple_mobile/data/api_push_repository.dart';
import 'package:chatbot_mutiple_mobile/data/api_ticket_repository.dart';
import 'package:chatbot_mutiple_mobile/data/api_zalo_repository.dart';
import 'package:chatbot_mutiple_mobile/data/memory_outbox.dart';
import 'package:chatbot_mutiple_mobile/data/memory_zalo_outbox.dart';
import 'package:chatbot_mutiple_mobile/data/secure_push_store.dart';
import 'package:chatbot_mutiple_mobile/data/secure_session_store.dart';
import 'package:chatbot_mutiple_mobile/repositories/image_library.dart';
import 'package:chatbot_mutiple_mobile/repositories/push_device.dart';
import 'package:chatbot_mutiple_mobile/repositories/zalo_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../../support/fake_clock.dart';
import '../../support/fakes.dart';

const qaLogin = '/api/v1/users/login';
const qaRefresh = '/api/v1/users/refresh';
const qaLogout = '/api/v1/users/logout';
const qaRecent = '/api/v1/chats/recent';
const qaCounts = '/api/v1/chats/counts';
const qaTeammates = '/api/v1/users/teammates';

typedef QaIntercept = FutureOr<http.Response?> Function(http.Request request);
typedef QaRow = Map<String, Object?>;

final class QaAccount {
  QaAccount(this.id, this.email, this.name);

  final String id;
  final String email;
  String name;
  String password = 'mat-khau-gia';
  bool active = true;

  /// null thì server không gửi trường này.
  bool? online;
  String? picture;
  Set<String> permissions = {
    'view_assigned_chats',
    'view_unassigned_chats',
    'manage_assigned_chats',
  };

  /// Các hội thoại server cho người này thấy.
  List<QaRow> rows = [];

  Map<String, Object?> get json => {
    'id': id,
    'email': email,
    'full_name': name,
    'organization_id': 'to-chuc',
    'is_active': active,
    'is_online': ?online,
    'profile_pic': ?picture,
    'groups': null,
    'role': {
      'id': 2,
      'name': 'Agent',
      'permissions': [
        for (final (i, name) in permissions.indexed) {'id': i, 'name': name},
      ],
    },
  };
}

final class QaServer {
  QaServer(this.clock);

  final FakeClock clock;
  final an = QaAccount('user-an', 'an@example.com', 'Nhân viên An');
  final binh = QaAccount('user-binh', 'binh@example.com', 'Nhân viên Bình');

  bool online = true;

  /// Giá trị header báo hạn; null thì server không gửi.
  int? announcedLifetime;
  final List<http.Request> requests = [];
  final List<String> violations = [];
  final Map<String, QaIntercept> intercepts = {};

  final Map<String, ({int sid, QaAccount account})> _access = {};
  final Map<String, ({int sid, QaAccount account})> _refresh = {};
  final Set<int> revoked = {};
  int _serial = 0;

  http.Client get client => MockClient(_handle);

  List<http.Request> to(String path) => [
    for (final request in requests)
      if (request.url.path == path) request,
  ];

  /// Mọi access token đã cấp hết hạn; refresh token vẫn dùng được.
  void expireAccess() => _access.clear();
  void expireRefresh() => _refresh.clear();

  /// Đăng xuất mọi phiên khác của người đang gọi.
  void revokeOthers(({int sid, QaAccount account}) keep) => revoked.addAll([
    for (final session in [..._access.values, ..._refresh.values])
      if (session.account == keep.account && session.sid != keep.sid)
        session.sid,
  ]);

  static http.Response json(int status, Object? body, [int? lifetime]) =>
      http.Response.bytes(
        utf8.encode(jsonEncode(body)),
        status,
        headers: {
          'content-type': 'application/json',
          if (lifetime != null) 'x-access-token-expires-in': '$lifetime',
        },
      );

  Future<http.Response> _handle(http.Request request) async {
    requests.add(request);
    _check(request);
    if (!online) throw http.ClientException('mất mạng');
    final intercepted = await intercepts[request.url.path]?.call(request);
    if (intercepted != null) return intercepted;
    return answer(request);
  }

  /// Trả lời theo trạng thái hiện tại, bỏ qua [intercepts].
  http.Response answer(http.Request request) => switch (request.url.path) {
    qaLogin => _login(request),
    qaRefresh => _renew(request),
    qaLogout => _logout(request),
    qaRecent => _recent(request),
    qaCounts => _counts(request),
    qaTeammates => _teammates(request),
    final path =>
      push?.call(request) ??
          zalo?.call(request) ??
          people?.call(request) ??
          profile?.call(request) ??
          tickets?.call(request) ??
          analytics?.call(request) ??
          _conversation(request, path),
  };

  /// Phần Zalo cá nhân, xem `QaZalo`; null thì kênh tắt.
  http.Response? Function(http.Request request)? zalo;

  /// Phần thông báo, xem `QaPush`; null thì server chưa có.
  http.Response? Function(http.Request request)? push;

  /// Phần khách hàng, xem `QaPeople`.
  http.Response? Function(http.Request request)? people;

  /// Phần trang cá nhân, xem `QaProfile`.
  http.Response? Function(http.Request request)? profile;

  /// Phần phiếu hỗ trợ; null thì server không có phần đó.
  http.Response? Function(http.Request request)? tickets;

  /// Phần báo cáo, xem `QaAnalytics`.
  http.Response? Function(http.Request request)? analytics;

  /// Nhận thân của lệnh đăng xuất thành công.
  void Function(QaAccount account, String body)? onLogout;

  /// Đồng nghiệp ngoài [an] và [binh]; không đăng nhập được.
  final List<QaAccount> colleagues = [];

  http.Response _teammates(http.Request request) {
    if (sessionOf(request) == null) return json(401, {'detail': 'Expired'});
    return json(200, [
      for (final account in [an, binh, ...colleagues])
        {
          'id': account.id,
          'full_name': account.name,
          'email': account.email,
          'profile_pic': null,
          'is_online': account == binh,
        },
    ]);
  }

  /// Tin và ghi chú đã lưu, theo session_id.
  final Map<String, List<QaRow>> messages = {};
  final Map<String, List<QaRow>> notes = {};

  /// Vì sao từng tệp bị từ chối.
  final List<String> rejectedFiles = [];

  List<QaRow> _store(List<Object?> files) => [
    for (final file in files.cast<QaRow>())
      {
        'id': ++_serial,
        'filename': file['filename'],
        'file_url': '/api/v1/files/local/${file['filename']}?sig=x',
        'content_type': file['content_type'],
        'file_size': file['size'],
        'caption': null,
      },
  ];

  /// null khi mọi tệp đúng hợp đồng.
  static String? _badFiles(List<Object?> files) {
    if (files.length > 3) return 'too many files';
    const ole = [0xd0, 0xcf, 0x11, 0xe0, 0xa1, 0xb1, 0x1a, 0xe1];
    const zip = [0x50, 0x4b, 3, 4];
    const office = 'application/vnd.openxmlformats-officedocument';
    const kinds = {
      'image/jpeg': (['jpg', 'jpeg'], [0xff, 0xd8, 0xff], 0),
      'image/png': (['png'], [0x89, 0x50, 0x4e, 0x47, 13, 10, 26, 10], 0),
      'image/gif': (['gif'], [0x47, 0x49, 0x46, 0x38], 0),
      'image/webp': (['webp'], [0x57, 0x45, 0x42, 0x50], 8),
      'application/pdf': (['pdf'], [0x25, 0x50, 0x44, 0x46], 0),
      'application/msword': (['doc'], ole, 0),
      'application/vnd.ms-excel': (['xls'], ole, 0),
      '$office.wordprocessingml.document': (['docx'], zip, 0),
      '$office.spreadsheetml.sheet': (['xlsx'], zip, 0),
      'text/plain': (['txt'], <int>[], 0),
      'text/csv': (['csv'], <int>[], 0),
    };
    for (final file in files.cast<QaRow>()) {
      final image = '${file['content_type']}'.startsWith('image/');
      final most = (image ? 5 : 10) * 1024 * 1024;
      final List<int> bytes;
      try {
        bytes = base64.decode(file['content']! as String);
      } on FormatException {
        return 'bad base64';
      }
      if (bytes.isEmpty || bytes.length > most) return 'bad size';
      if (file['size'] != bytes.length) return 'size mismatch';
      final kind = kinds[file['content_type']];
      if (kind == null) return 'bad type';
      final (extensions, magic, offset) = kind;
      final name = file['filename']! as String;
      if (name.length > 255 || name.contains(RegExp(r'[/\\\x00-\x1f]'))) {
        return 'bad name';
      }
      if (!extensions.contains(name.split('.').last)) return 'bad extension';
      if (bytes.length < offset + magic.length) return 'bad magic';
      for (final (i, byte) in magic.indexed) {
        if (bytes[offset + i] != byte) return 'bad magic';
      }
    }
    return null;
  }

  /// App phải tự biết kênh nào nhận gì.
  void _checkChannel(String channel, String text, List<QaRow> files) {
    if (files.isEmpty) return;
    final others = files.any(
      (file) => !'${file['content_type']}'.startsWith('image/'),
    );
    if (!const {'web', 'messenger', 'instagram'}.contains(channel) ||
        channel == 'instagram' && others) {
      violations.add('kênh $channel không nhận tệp này');
    }
    if (channel != 'web' && text.isNotEmpty) {
      violations.add('kênh $channel phải nhận tệp và chữ thành hai tin');
    }
  }

  /// Chữ đã thật sự tới khách.
  final List<String> delivered = [];

  /// Khác null: kênh từ chối mọi tin, và tin lưu lại mang các trường này.
  QaRow? channelRefuses;

  static String detailPath(int n) => '/api/v1/chats/hoi-thoai-$n';
  static String actionPath(int n, String action) =>
      '/api/v1/sessions/hoi-thoai-$n/$action';

  QaRow note(String body, QaAccount author) => {
    'id': ++_serial,
    'body': body,
    'user_id': author.id,
    'user_name': author.name,
    'agent_name': null,
    'mentions': <Object>[],
    'created_at': clock.now().toUtc().toIso8601String(),
  };

  QaRow message(String type, String? text, {QaRow extra = const {}}) => {
    'id': ++_serial,
    'message': text,
    'message_type': type,
    'created_at': clock.now().toUtc().toIso8601String(),
    'attributes': <String, Object?>{},
    'channel_status': null,
    'user_id': null,
    'user_name': null,
    'client_id': null,
    'attachments': null,
    ...extra,
  };

  http.Response _conversation(http.Request request, String path) {
    final account = sessionOf(request)?.account;
    if (_refuseView(account) case final refused?) return refused;
    final parts = path.split('/');
    final row = account!.rows
        .where((row) => row['session_id'] == parts.elementAtOrNull(4))
        .firstOrNull;
    if (row == null) return json(404, {'detail': 'Chat not found'});
    final id = row['session_id']! as String;

    http.Response detail() => json(200, {
      for (final MapEntry(:key, :value) in row.entries)
        if (key != 'last_message' && key != 'message_count') key: value,
      'created_at': row['updated_at'],
      'messages': messages[id] ?? <Object>[],
      'notes': notes[id] ?? <Object>[],
    });
    http.Response refuse(int status, String why) =>
        json(status, {'detail': why});

    if (parts[3] == 'chats') return detail();
    final manageAll = account.permissions.contains('manage_all_chats');
    if (!manageAll && !account.permissions.contains('manage_assigned_chats')) {
      return refuse(403, 'Not enough permissions');
    }
    final mine = row['user_id'] == account.id;
    final closed = row['status'] == 'closed';
    switch (parts[5]) {
      case 'takeover':
        if (row['user_id'] != null) return refuse(409, 'Already taken');
        row.addAll({
          'user_id': account.id,
          'user_name': account.name,
          'status': 'open',
        });
      case 'release':
        if (closed) return refuse(400, 'Chat is closed');
        if (row['user_id'] == null && row['status'] == 'open') {
          return refuse(400, 'AI is already handling');
        }
        if (!mine && row['user_id'] != null && !manageAll) {
          return refuse(403, 'Not yours');
        }
        row.addAll({
          'user_id': null,
          'user_name': null,
          'status': 'open',
          'group_id': null,
          'handed_over_at': null,
          'ai_paused_until': null,
        });
      case 'reassign':
        final target = [an, binh, ...colleagues]
            .where((a) => a.id == request.url.queryParameters['to_user_id'])
            .firstOrNull;
        if (request.body.isNotEmpty) return refuse(422, 'Unexpected body');
        if (target == null) return refuse(404, 'User not found');
        if (closed) return refuse(400, 'Chat is closed');
        if (!mine && row['user_id'] != null && !manageAll) {
          return refuse(403, 'Not yours');
        }
        row.addAll({
          'user_id': target.id,
          'user_name': target.name,
          'status': 'open',
        });
        // Người giao mất quyền xem ngay, trừ khi được xem tất cả.
        if (target != account &&
            !account.permissions.contains('view_all_chats')) {
          account.rows = [...account.rows]..remove(row);
        }
        if (!target.rows.contains(row)) target.rows = [...target.rows, row];
      case 'close':
        if (!mine) return refuse(403, 'Not yours');
        row['status'] = 'closed';
      case 'reopen':
        if (!closed) return refuse(400, 'Not closed');
        row.addAll({
          'status': 'open',
          'user_id': account.id,
          'user_name': account.name,
        });
      case 'messages':
        final body = jsonDecode(request.body) as Map<String, Object?>;
        final text = body['message']! as String;
        final clientId = body['client_id'] as String?;
        if (!mine) return refuse(403, 'Not yours');
        if (closed) return refuse(409, 'Closed');
        final files = (body['files'] ?? const <Object>[]) as List<Object?>;
        if (text.trim().isEmpty && files.isEmpty || text.runes.length > 20000) {
          return refuse(422, 'Bad message');
        }
        if (_badFiles(files) case final why?) {
          rejectedFiles.add(why);
          return refuse(422, why);
        }
        _checkChannel('${row['channel']}', text, files.cast<QaRow>());
        final thread = messages[id] ??= [];
        final known = thread
            .where((m) => clientId != null && m['client_id'] == clientId)
            .firstOrNull;
        final saved =
            known ??
            message(
              'agent',
              text,
              extra: {
                'user_id': account.id,
                'user_name': account.name,
                'client_id': clientId,
                if (files.isNotEmpty) 'attachments': _store(files),
                ...?channelRefuses,
              },
            );
        if (known == null) {
          thread.add(saved);
          if (channelRefuses == null) delivered.add(text);
        }
        // Gửi lại thì server không nhắc lại lỗi giao tin.
        return json(200, {
          'message': saved,
          'delivery_error': known == null && channelRefuses != null
              ? 'Channel refused'
              : null,
          'can_template': false,
        });
      case 'notes':
        // Không cần đang giữ, không chống trùng: mỗi lệnh là một ghi chú.
        final body = jsonDecode(request.body) as Map<String, Object?>;
        final text = (body['body']! as String).trim();
        if (text.isEmpty || text.runes.length > 4000) {
          return refuse(422, 'Bad note');
        }
        if (body['mentions'] case final List<Object?> mentions
            when mentions.isEmpty) {
          final saved = note(text, account);
          (notes[id] ??= []).add(saved);
          return json(201, saved);
        }
        return refuse(422, 'Bad mentions');
      default:
        return refuse(404, 'Not found');
    }
    return detail();
  }

  void _check(http.Request request) {
    final path = request.url.path;
    final headers = {
      for (final MapEntry(:key, :value) in request.headers.entries)
        key.toLowerCase(): value,
    };
    void bad(String message) => violations.add('$path: $message');
    if (headers.containsKey('cookie') != (path == qaRefresh)) {
      bad('Cookie sai chỗ');
    }
    if (headers.containsKey('authorization') ==
        (path == qaRefresh || path == qaLogin)) {
      bad('Authorization sai chỗ');
    }
    if (request.url.toString().contains('bi-mat')) bad('token trong URL');
    if (request.url.toString().contains(an.password)) bad('mật khẩu trong URL');
    if (request.followRedirects) bad('có theo chuyển hướng');
  }

  http.Response _login(http.Request request) {
    final form = Uri.splitQueryString(request.body);
    for (final account in [an, binh]) {
      if (form['username'] == account.email &&
          form['password'] == account.password) {
        return _tokens(account, ++_serial);
      }
    }
    return json(401, {'detail': 'Incorrect email or password'});
  }

  http.Response _tokens(QaAccount account, int sid) {
    final n = ++_serial;
    final session = (sid: sid, account: account);
    _access['bi-mat-access-$n'] = session;
    _refresh['bi-mat-refresh-$n'] = session;
    return json(200, {
      'access_token': 'bi-mat-access-$n',
      'refresh_token': 'bi-mat-refresh-$n',
      'token_type': 'bearer',
      'user': account.json,
    }, announcedLifetime);
  }

  http.Response _renew(http.Request request) {
    final cookie = request.headers['Cookie'] ?? '';
    final session = _refresh[cookie.replaceFirst('refresh_token=', '')];
    if (session == null ||
        revoked.contains(session.sid) ||
        !session.account.active) {
      return json(401, {'detail': 'Could not refresh'});
    }
    return _tokens(session.account, session.sid);
  }

  ({int sid, QaAccount account})? sessionOf(http.Request request) {
    final header = request.headers['Authorization'] ?? '';
    final session = _access[header.replaceFirst('Bearer ', '')];
    return session == null || revoked.contains(session.sid) ? null : session;
  }

  http.Response _logout(http.Request request) {
    final session = sessionOf(request);
    if (session == null) return json(401, {'detail': 'Expired'});
    revoked.add(session.sid);
    onLogout?.call(session.account, request.body);
    return json(200, {'message': 'ok'});
  }

  http.Response? _refuseView(QaAccount? account) => account == null
      ? json(401, {'detail': 'Expired'})
      : account.permissions.any((name) => name.startsWith('view_'))
      ? null
      : json(403, {'detail': 'Not enough permissions'});

  List<QaRow> _inView(QaAccount account, String? view) => [
    for (final row in account.rows)
      if (switch (view) {
        'waiting' => row['status'] == 'transferred' && row['user_id'] == null,
        'mine' => row['user_id'] == account.id,
        'closed' => row['status'] == 'closed',
        'open' => row['status'] != 'closed',
        _ => false,
      })
        row,
  ];

  http.Response _recent(http.Request request) {
    final account = sessionOf(request)?.account;
    if (_refuseView(account) case final refused?) return refused;
    final query = request.url.queryParameters;
    final skip = int.parse(query['skip'] ?? '0');
    final limit = int.parse(query['limit'] ?? '20');
    final q = query['q'] ?? '';
    if (skip < 0 || limit < 1 || limit > 100 || q.runes.length > 100) {
      return json(422, {
        'detail': [
          {'loc': <String>[], 'msg': 'Invalid', 'type': 'value'},
        ],
      });
    }
    final rows = [
      for (final row in _inView(account!, query['view']))
        if (jsonEncode(row).toLowerCase().contains(q.toLowerCase()) &&
            (query['channel'] == null || row['channel'] == query['channel']))
          row,
    ];
    int by(String key, QaRow a, QaRow b) =>
        (a[key] as String? ?? '').compareTo(b[key] as String? ?? '');
    rows.sort(
      (a, b) => query['sort'] == 'waiting_longest'
          ? by('handed_over_at', a, b)
          : by('updated_at', b, a),
    );
    return json(200, rows.skip(skip).take(limit).toList());
  }

  Map<String, Object?> extraCounts = {};

  http.Response _counts(http.Request request) {
    final account = sessionOf(request)?.account;
    if (_refuseView(account) case final refused?) return refused;
    int count(String view) => _inView(account!, view).length;
    return json(200, {
      'open': count('open'),
      'waiting_for_human': count('waiting'),
      'assigned_to_me': count('mine'),
      'ai_handling': 0,
      'negative': 0,
      'resolved_by_ai_today': 0,
      'mentions': 0,
      'snoozed': 0,
      'channels': <String, int>{},
      ...extraCounts,
    });
  }
}

/// Hội thoại [n]: hoạt động và bắt đầu chờ cách đây [minutesAgo] phút.
QaRow qaRow(
  int n, {
  required FakeClock clock,
  int? minutesAgo,
  String status = 'open',
  String? name,
  String? phone,
  String? userId,
  String? userName,
  Map<String, Object?> extra = const {},
}) {
  final at = clock
      .now()
      .toUtc()
      .subtract(Duration(minutes: minutesAgo ?? n))
      .toIso8601String();
  return {
    'session_id': 'hoi-thoai-$n',
    'customer': {
      'id': 'khach-$n',
      'email': null,
      'full_name': name ?? 'Khách số $n.',
      'meta_data': null,
      'phone': phone,
    },
    'agent': {
      'id': 'tro-ly',
      'name': 'Bot',
      'display_name': null,
      'ai_replies_enabled': true,
    },
    'last_message': 'Tin cuối $n.',
    'updated_at': at,
    'handed_over_at': status == 'transferred' ? at : null,
    'message_count': 1,
    'status': status,
    'channel': 'web',
    'group_id': null,
    'user_id': userId,
    'user_name': userName,
    ...extra,
  };
}

/// App thật chạy trên [server]. Gọi [launch] lần nữa là mở lại app.
final class QaApp {
  QaApp(this.tester) {
    FlutterSecureStorage.setMockInitialValues({});
    addTearDown(() => expect(server.violations, isEmpty));
  }

  final WidgetTester tester;
  final clock = FakeClock();
  late final server = QaServer(clock);
  final images = FakeImageLibrary();

  /// Khác null thì dùng thay [images]; đặt trước khi mở app.
  ImageLibrary? library;

  /// null thì app không có phần thông báo; đặt trước khi mở app.
  PushDevice? pushDevice;
  late AppDependencies dependencies;
  int _launches = 0;

  /// [realConversation] false: thay màn hội thoại bằng khung chỉ ghi mã.
  Future<void> launch({bool realConversation = false}) async {
    final client = server.client;
    final config = AppConfig.tryParse('https://api.example.com')!;
    final auth = ApiAuthRepository(
      config: config,
      client: client,
      store: const SecureSessionStore(),
      clock: clock,
    );
    final api = ApiClient(config: config, client: client, auth: auth);
    final conversations = ApiConversationRepository(api);
    final zalo = ApiZaloRepository(api);
    dependencies = AppDependencies(
      images: library ?? images,
      auth: auth,
      inbox: ApiInboxRepository(api),
      conversations: conversations,
      outbox: MemoryOutbox(
        conversations: conversations,
        auth: auth,
        clock: clock,
      ),
      clock: clock,
      people: ApiPeopleRepository(api),
      profile: ApiProfileRepository(api, auth),
      tickets: ApiTicketRepository(api),
      pushDevice: pushDevice,
      pushRepository: ApiPushRepository(api, auth),
      pushStore: const SecurePushStore(),
      analytics: ApiAnalyticsRepository(api),
      zalo: ZaloChannel(
        repository: zalo,
        outbox: MemoryZaloOutbox(repository: zalo, auth: auth, clock: clock),
      ),
    );
    final key = ValueKey(_launches++);
    await tester.pumpWidget(
      realConversation
          ? ChatBotMultiApp(key: key, dependencies: dependencies)
          : ChatBotMultiApp(
              key: key,
              dependencies: dependencies,
              conversationBuilder: (_, _, id) =>
                  Scaffold(appBar: AppBar(), body: Text('đang mở $id')),
            ),
    );
    await settle();
  }

  /// Không dùng pumpAndSettle: vòng quay chờ tải không bao giờ dừng.
  Future<void> settle() async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }
  }

  Future<void> elapse(Duration duration) async {
    await clock.elapse(duration);
    await settle();
  }

  Finder get emailField => find.byType(TextField).at(0);
  Finder get passwordField => find.byType(TextField).at(1);

  Future<void> submitLogin([QaAccount? account, String? password]) async {
    final who = account ?? server.an;
    await tester.enterText(emailField, who.email);
    await tester.enterText(passwordField, password ?? who.password);
    // Màn thấp hay chữ lớn thì nút nằm dưới, phải cuộn tới.
    final button = find.widgetWithText(FilledButton, 'Đăng nhập');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await settle();
  }

  Future<void> launchSignedIn() async {
    await launch();
    await submitLogin();
  }

  /// Đăng nhập rồi mở hội thoại [n] bằng màn thật.
  Future<void> launchInto(int n) async {
    await launch(realConversation: true);
    await submitLogin();
    await open(n);
  }

  Future<void> open(int n) async {
    await tester.tap(find.textContaining('Khách số $n.').first);
    await settle();
    expect(find.byTooltip(_back), findsOneWidget);
  }

  Future<void> back() async {
    await tester.tap(find.byTooltip(_back));
    await settle();
  }

  static const _back = 'Quay lại danh sách trò chuyện';

  Finder get composer => find.widgetWithText(TextField, 'Nhập tin nhắn');
  String get draft => tester.widget<TextField>(composer).controller!.text;

  Future<void> type(String text) async {
    await tester.enterText(composer, text);
    await tester.pump();
  }

  Future<void> say(String text) async {
    await type(text);
    await tester.tap(find.byTooltip('Gửi'));
    await settle();
  }

  Future<void> press(String label) async {
    final button = find.descendant(
      of: find.byWidgetPredicate(
        (widget) => widget is ButtonStyleButton || widget is PopupMenuItem,
      ),
      matching: find.text(label),
    );
    await tester.ensureVisible(button.last);
    await tester.tap(button.last);
    await settle();
  }

  List<Map<String, Object?>> sent(int n) => [
    for (final request in server.to(QaServer.actionPath(n, 'messages')))
      jsonDecode(request.body) as Map<String, Object?>,
  ];

  /// Chữ của các bong bóng và thẻ đang vẽ.
  List<String> bubbles() => [
    for (final widget in tester.widgetList<SelectableText>(
      find.byType(SelectableText),
    ))
      widget.data!,
  ];

  Future<void> signOut() async {
    await tester.tap(find.byTooltip('Tài khoản'));
    await settle();
    await tester.tap(find.widgetWithText(ListTile, 'Đăng xuất'));
    await settle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, 'Đăng xuất'),
      ),
    );
    await settle();
  }

  Future<void> search(String text) async {
    await tester.enterText(find.byType(TextField), text);
    await elapse(const Duration(milliseconds: 250));
  }

  Future<void> background() async {
    for (final state in const [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await clock.elapse(Duration.zero);
  }

  Future<void> foreground() async {
    for (final state in const [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await settle();
  }

  void screen(Size size, {double text = 1, double keyboard = 0}) {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = size
      ..viewInsets = FakeViewPadding(bottom: keyboard);
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
  }

  Future<String?> stored() =>
      const FlutterSecureStorage().read(key: SecureSessionStore.storageKey);

  List<String> texts() => [
    for (final widget in tester.widgetList<RichText>(find.byType(RichText)))
      widget.text.toPlainText(),
  ];

  /// Tên khách đang vẽ trên màn, từ trên xuống.
  List<String> visibleRows() {
    final name = RegExp(r'^Khách số \d+\.');
    final found = find.byWidgetPredicate(
      (widget) =>
          widget is Text &&
          name.hasMatch(widget.data ?? widget.textSpan!.toPlainText()),
    );
    final items = [
      for (final element in found.evaluate())
        (
          y: tester.getTopLeft(find.byWidget(element.widget)).dy,
          name:
              (element.widget as Text).textSpan?.toPlainText() ??
              (element.widget as Text).data!,
        ),
    ]..sort((a, b) => a.y.compareTo(b.y));
    return [for (final item in items) item.name];
  }
}

const signInTitle = 'Chào mừng trở lại';
const expiredText = 'Phiên đăng nhập đã hết hạn. Hãy đăng nhập lại.';
const localOnlyText =
    'Đã đăng xuất trên máy này, nhưng chưa báo được cho máy chủ.';
const deniedText =
    'Tài khoản của bạn không có quyền xem Hộp thư. Hãy nhờ quản trị viên.';
const loadFailedText = 'Không tải được cuộc trò chuyện.';
const offlineText = 'Mất kết nối. Kiểm tra mạng rồi thử lại.';

/// Ghi thẳng chuỗi vào kho lưu, như khi dữ liệu trên máy bị hỏng.
Future<void> writeRawSession(String value) => const FlutterSecureStorage()
    .write(key: SecureSessionStore.storageKey, value: value);

/// Font mặc định của test có chữ vuông, rộng gấp đôi chữ thật. Đo tràn thì
/// dùng Roboto đi kèm Flutter.
Future<void> loadRealFont() async {
  final fonts =
      '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
  final loader = FontLoader('Roboto');
  final wanted = RegExp(
    r'roboto-(regular|medium|bold)\.ttf$',
    caseSensitive: false,
  );
  for (final file in Directory(fonts).listSync().whereType<File>()) {
    if (!wanted.hasMatch(file.path)) continue;
    final bytes = file.readAsBytesSync();
    loader.addFont(Future.value(ByteData.sublistView(bytes)));
  }
  await loader.load();
}
