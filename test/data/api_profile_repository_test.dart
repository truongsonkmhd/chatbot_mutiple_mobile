import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:chatbot_mutiple_mobile/core/failure.dart';
import 'package:chatbot_mutiple_mobile/data/api_profile_repository.dart';
import 'package:chatbot_mutiple_mobile/models/outgoing_attachment.dart';
import 'package:chatbot_mutiple_mobile/models/user.dart';
import 'package:chatbot_mutiple_mobile/repositories/auth_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import '../support/fixtures.dart';
import 'fake_server.dart';

const _me = '/api/v1/users/me';
const _picture = '$_me/profile-pic';
const _status = '/api/v1/users/$myUserId/status';
const _heartbeat = '$_me/heartbeat';

String _user({
  String name = 'Nhân Viên A',
  String? picture,
  bool online = true,
}) => jsonEncode({
  ...jsonMap(meJson),
  'full_name': name,
  'profile_pic': picture,
  'is_online': online,
});

final _image = OutgoingAttachment(
  bytes: Uint8List.fromList([0xff, 0xd8, 0xff, 0]),
  filename: 'anh-1.jpg',
  contentType: 'image/jpeg',
);

void main() {
  late Harness server;
  late ApiProfileRepository repo;

  setUp(() async {
    server = Harness();
    await server.signIn();
    repo = ApiProfileRepository(server.api, server.auth);
  });

  AppUser user() => (server.auth.state as SignedIn).user;
  AppUser saved() => server.store.session!.user;

  test('đổi tên: hiện ngay, lưu máy, giữ quyền và phiên', () async {
    final epoch = server.auth.epoch;
    final permissions = user().permissions;
    // Phản hồi thiếu vai trò: không được làm mất quyền.
    server.on(
      _me,
      (_) => reply(
        200,
        '{"id":"$myUserId","email":"nhanvien@example.com",'
        '"full_name":"Tên Mới"}',
      ),
    );
    await repo.rename('Tên Mới');
    expect(server.requests.single.method, 'PATCH');
    expect(server.requests.single.body, '{"full_name":"Tên Mới"}');
    expect(user().fullName, 'Tên Mới');
    expect(user().permissions, permissions);
    expect(user().isOnline, isTrue);
    expect(saved().fullName, 'Tên Mới');
    expect(server.store.session!.accessToken, 'access-1');
    expect(server.auth.epoch, epoch);
  });

  test('ảnh: gửi biểu mẫu đúng một tệp, xoá ảnh', () async {
    server.on(
      _picture,
      (request) => reply(
        200,
        _user(
          picture: request.method == 'POST' ? '/api/v1/tep/a.webp?sig=1' : null,
        ),
      ),
    );
    await repo.setPicture(_image);
    final request = server.requests.single;
    expect(
      request.headers['content-type'],
      startsWith('multipart/form-data; boundary='),
    );
    final body = latin1.decode(request.bodyBytes);
    expect(body, contains('name="file"; filename="anh-1.jpg"'));
    expect(body, contains(latin1.decode(_image.bytes)));
    expect(bearer(request), 'Bearer access-1');
    expect(request.followRedirects, isFalse);
    expect(
      repo.pictureOf(user()).toString(),
      'https://api.example.com/api/v1/tep/a.webp?sig=1',
    );
    expect(saved().profilePic, isNotNull);

    await repo.removePicture();
    expect(server.requests.last.method, 'DELETE');
    expect(saved().profilePic, isNull);
    expect(repo.pictureOf(user()), isNull);
  });

  test('link ảnh: tuyệt đối giữ nguyên, loại lạ thì bỏ', () {
    Uri? of(String url) =>
        repo.pictureOf(testUser().withProfile(profilePic: () => url));
    expect('${of('https://anh.example.com/a?b=1')}', contains('example.com/a'));
    expect(of('file:///etc/hosts'), isNull);
    expect(of('http://[hỏng'), isNull);
    expect(of(' '), isNull);
  });

  test('không rõ kết quả: đọc lại, không gửi lại', () async {
    server.on(
      _me,
      (request) => request.method == 'GET'
          ? reply(200, _user(name: 'Tên Mới'))
          : reply(502),
    );
    await repo.rename('Tên Mới');
    expect(server.requests.map((r) => r.method), ['PATCH', 'GET']);
    expect(user().fullName, 'Tên Mới');
    await expectLater(repo.rename('Khác'), throwsA(isA<ServerFailure>()));
    expect(user().fullName, 'Tên Mới');

    // Ảnh: chỉ link ký lại thì chưa phải ảnh mới.
    server
      ..on(_picture, (_) => reply(500))
      ..on(_me, (_) => reply(200, _user(picture: '/tep/a?sig=1')));
    await repo.setPicture(_image);
    server.on(_me, (_) => reply(200, _user(picture: '/tep/a?sig=2')));
    await expectLater(repo.setPicture(_image), throwsA(isA<ServerFailure>()));
  });

  test('đổi mật khẩu: đúng thân, không đụng tới phiên', () async {
    server.on(_me, (_) => reply(200, _user()));
    await repo.changePassword(current: 'cu', next: 'Moi-12345');
    expect(jsonDecode(server.requests.single.body), {
      'current_password': 'cu',
      'password': 'Moi-12345',
    });
    expect(server.states, isEmpty);
    // Không đọc lại được để biết, nên báo lỗi luôn.
    server.on(_me, (_) => reply(502));
    await expectLater(
      repo.changePassword(current: 'cu', next: 'Moi-12345'),
      throwsA(isA<ServerFailure>()),
    );
    expect(server.requests, hasLength(2));
  });

  test('công tắc trực và nhịp báo', () async {
    server.on(_status, (_) => reply(200, '{"is_online":false}'));
    await repo.setOnline(false);
    expect(server.requests.single.body, '{"is_online":false}');
    expect(saved().isOnline, isFalse);
    server
      ..on(_status, (_) => reply(502))
      ..on(_me, (_) => reply(200, _user(online: false)));
    await expectLater(repo.setOnline(true), throwsA(isA<ServerFailure>()));

    server.on(_heartbeat, (_) => reply(200, '{"interval_seconds":45}'));
    expect(await repo.heartbeat(), const Duration(seconds: 45));
    for (final body in ['{}', '{"interval_seconds":0}']) {
      server.on(_heartbeat, (_) => reply(200, body));
      expect(await repo.heartbeat(), isNull);
    }
  });

  test('làm mới phiên bắt đầu trước khi đổi tên không trả tên cũ', () async {
    final refreshing = Completer<http.Response>();
    server
      ..on(refreshPath, (_) => refreshing.future)
      ..on(_me, (_) => reply(200, _user(name: 'Tên Mới')));
    final refresh = server.auth.refresh();
    await repo.rename('Tên Mới');
    refreshing.complete(tokens('2'));
    await refresh;
    expect(user().fullName, 'Tên Mới');
    expect(saved().fullName, 'Tên Mới');
    expect(server.store.session!.accessToken, 'access-2');
    // Lượt làm mới sau thì theo server.
    server.on(refreshPath, (_) => tokens('3'));
    await server.auth.refresh();
    expect(user().fullName, 'Nhân Viên A');
  });

  test('đọc hồ sơ bắt đầu trước khi đổi tên không trả tên cũ', () async {
    final reading = Completer<http.Response>();
    server.on(
      _me,
      (request) => request.method == 'GET'
          ? reading.future
          : reply(200, _user(name: 'Tên Mới')),
    );
    final reload = repo.reload();
    await repo.rename('Tên Mới');
    reading.complete(reply(200, _user()));
    await reload;
    expect(user().fullName, 'Tên Mới');
  });

  test('đổi phiên giữa chừng: không ghi vào phiên mới', () async {
    final answer = Completer<http.Response>();
    server
      ..on(_me, (_) => answer.future)
      ..on(logoutPath, (_) => reply(200));
    final rename = repo.rename('Tên Mới');
    final failed = expectLater(rename, throwsA(isA<SessionChangedFailure>()));
    await Future<void>.delayed(Duration.zero);
    await server.auth.signOut();
    answer.complete(reply(200, _user(name: 'Tên Mới')));
    await failed;
    expect(server.auth.state, isA<SignedOut>());
    expect(server.store.session, isNull);

    final epoch = server.auth.epoch;
    await server.signIn();
    await server.auth.updateUser(epoch, (_) => testUser(fullName: 'Sai'));
    expect(user().fullName, 'Nhân Viên A');
  });
}
