import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:chatbot_mutiple_mobile/core/failure.dart';
import 'package:chatbot_mutiple_mobile/data/api_zalo_repository.dart';
import 'package:chatbot_mutiple_mobile/models/outgoing_attachment.dart';
import 'package:chatbot_mutiple_mobile/models/zalo.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import '../support/fixtures.dart';
import 'fake_server.dart';

const _root = '/api/v1/channels/zalo-personal';
const _state = '$_root/sessions/$sessionId/state';
const _messages = '$_root/sessions/$sessionId/messages';
const _approve = '$_root/drafts/nhap-1/approve';
const _discard = '$_root/drafts/nhap-1/discard';
const _command =
    '{"command_id":"lenh-1","draft_id":"nhap-1","author":"ai",'
    '"status":"pending","last_error":null,"created_at":null,"sent_at":null}';

void main() {
  late Harness server;
  late ApiZaloRepository repo;

  setUp(() async {
    server = Harness();
    await server.signIn();
    repo = ApiZaloRepository(server.api);
  });

  Future<Object?> call(String path) => switch (path) {
    _state => repo.fetchState(sessionId),
    _messages => repo.sendMessage(
      sessionId,
      clientId: 'khoa-1',
      text: 'Chào bạn',
    ),
    _approve => repo.approveDraft('nhap-1', text: 'Đúng bản đã xem'),
    _ => repo.discardDraft('nhap-1').then((_) => null),
  };

  test('đúng đường dẫn, phương thức và thân', () async {
    server
      ..on(_state, (_) => reply(200, '{"may_send":true,"sends":[]}'))
      ..on(_messages, (_) => reply(200, _command))
      ..on(_approve, (_) => reply(200, _command))
      ..on(_discard, (_) => reply(200, '{"id":"nhap-1"}'));
    expect((await repo.fetchState(sessionId)).maySend, isTrue);
    for (final path in [_messages, _approve, _discard]) {
      await call(path);
    }
    expect(server.requests.map((r) => (r.method, r.url.path, r.body)), [
      ('GET', _state, ''),
      (
        'POST',
        _messages,
        jsonEncode({'text': 'Chào bạn', 'client_id': 'khoa-1'}),
      ),
      ('POST', _approve, jsonEncode({'text': 'Đúng bản đã xem'})),
      ('POST', _discard, ''),
    ]);
    final command = (await call(_messages))! as ZaloCommand;
    expect(command.status, ZaloSendStatus.pending, reason: '200 chưa là gửi');
  });

  for (final size in [10, 200 * 1024]) {
    test('tin có ảnh $size byte: base64, tên theo thứ tự', () async {
      server.on(_messages, (_) => reply(200, _command));
      OutgoingAttachment image(String type) => OutgoingAttachment(
        bytes: Uint8List(size),
        filename: 'IMG_that.jpg',
        contentType: type,
      );
      await repo.sendMessage(
        sessionId,
        clientId: 'khoa-1',
        text: '',
        images: [image('image/jpeg'), image('image/png')],
      );
      final content = base64Encode(Uint8List(size));
      expect(jsonDecode(server.requests.single.body), {
        'text': '',
        'client_id': 'khoa-1',
        'images': [
          {
            'content': content,
            'filename': 'anh-1.jpg',
            'content_type': 'image/jpeg',
          },
          {
            'content': content,
            'filename': 'anh-2.png',
            'content_type': 'image/png',
          },
        ],
      });
    });
  }

  for (final path in [_state, _messages, _approve, _discard]) {
    final name = path.split('/').last;
    for (final (status, check, unknown) in [
      (400, isA<BadRequestFailure>(), false),
      (403, isA<ForbiddenFailure>(), false),
      (404, isA<NotFoundFailure>(), false),
      (409, isA<ConflictFailure>(), false),
      (422, isA<ValidationFailure>(), false),
      (429, isA<RateLimitedFailure>(), false),
      (500, isA<ServerFailure>(), true),
      (503, isA<ServerFailure>(), true),
      (302, isA<UnexpectedResponseFailure>(), true),
    ]) {
      test('$name: $status, gọi đúng một lần', () async {
        server.on(path, (_) => reply(status, errorJson('lý do')));
        await expectLater(
          call(path),
          throwsA(
            allOf(
              check,
              predicate<AppFailure>((f) => f.outcomeUnknown == unknown),
            ),
          ),
        );
        expect(server.sentTo(path), hasLength(1));
      });
    }

    test('$name: mất mạng', () async {
      server.on(path, (_) => throw http.ClientException('đứt'));
      await expectLater(call(path), throwsA(isA<NetworkFailure>()));
      expect(server.sentTo(path), hasLength(1));
    });

    test('$name: quá giờ', () async {
      server.on(path, (_) => Completer<http.Response>().future);
      final result = expectLater(call(path), throwsA(isA<TimeoutFailure>()));
      await server.clock.elapse(const Duration(seconds: 60));
      await result;
      expect(server.sentTo(path), hasLength(1));
    });
  }
}
