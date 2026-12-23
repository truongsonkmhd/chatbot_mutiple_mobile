import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:chatbot_mutiple_mobile/core/failure.dart';
import 'package:chatbot_mutiple_mobile/data/api_conversation_repository.dart';
import 'package:chatbot_mutiple_mobile/models/conversation.dart';
import 'package:chatbot_mutiple_mobile/models/outgoing_image.dart';
import 'package:chatbot_mutiple_mobile/repositories/conversation_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import '../support/fixtures.dart';
import 'fake_server.dart';

const detailPath = '/api/v1/chats/$sessionId';
String actionPath(String action) => '/api/v1/sessions/$sessionId/$action';

String detailWith(Map<String, Object?> changes) =>
    jsonEncode(jsonMap(detailJson)..addAll(changes));

void main() {
  late Harness h;
  late ConversationRepository conversations;

  setUp(() async {
    h = Harness();
    await h.signIn();
    conversations = ApiConversationRepository(h.api);
  });

  final held = detailWith({'user_id': myUserId});
  final heldByOther = detailWith({'user_id': colleagueId});
  final free = detailWith({'user_id': null});
  final closed = detailWith({'status': 'closed'});

  final actions =
      <
        String,
        ({
          Future<ConversationDetail> Function() run,
          String done,
          List<String> notDone,
        })
      >{
        'takeover': (
          run: () => conversations.takeOver(sessionId, currentUserId: myUserId),
          done: held,
          notDone: [heldByOther, free, closed],
        ),
        'reopen': (
          run: () => conversations.reopen(sessionId, currentUserId: myUserId),
          done: held,
          notDone: [heldByOther, free, closed],
        ),
        'release': (
          run: () => conversations.release(sessionId),
          done: free,
          notDone: [
            held,
            detailWith({'user_id': null, 'status': 'closed'}),
            detailWith({'user_id': null, 'status': 'transferred'}),
            detailWith({'user_id': null, 'group_id': 'nhom'}),
            detailWith({'user_id': null, 'channel_ai_enabled': false}),
            detailWith({
              'user_id': null,
              'ai_paused_until': '9999-12-31T00:00:00Z',
            }),
          ],
        ),
        'close': (
          run: () => conversations.close(sessionId),
          done: closed,
          notDone: [held, free],
        ),
      };

  test('đọc chi tiết', () async {
    h.on(detailPath, (_) => reply(200, detailJson));
    expect((await conversations.fetch(sessionId)).messages, hasLength(1));
    h.on(detailPath, (_) => reply(404, errorJson('x')));
    await expectLater(
      conversations.fetch(sessionId),
      throwsA(isA<NotFoundFailure>()),
    );
  });

  test('nội dung không đổi thì dùng lại, đổi phiên thì quên', () async {
    h.on(detailPath, (_) => reply(200, detailJson));
    final first = await conversations.fetch(sessionId);
    expect(await conversations.fetch(sessionId), same(first));

    h.on(detailPath, (_) => reply(200, held));
    expect(await conversations.fetch(sessionId), isNot(same(first)));
    h.on(detailPath, (_) => reply(200, detailJson));
    final again = await conversations.fetch(sessionId);
    expect(again, isNot(same(first)));

    h.on('/api/v1/chats/khac', (_) => reply(200, detailJson));
    expect(await conversations.fetch('khac'), isNot(same(again)));

    final last = await conversations.fetch(sessionId);
    await h.signIn();
    expect(await conversations.fetch(sessionId), isNot(same(last)));
  });

  test('mã hội thoại lạ không đổi được đường dẫn', () async {
    await expectLater(
      conversations.fetch('../users/me?x=1'),
      throwsA(isA<NetworkFailure>()),
    );
    expect(h.requests.single.url.pathSegments, [
      'api',
      'v1',
      'chats',
      '../users/me?x=1',
    ]);
    expect(h.requests.single.url.hasQuery, isFalse);
  });

  for (final MapEntry(key: name, value: action) in actions.entries) {
    group(name, () {
      test('thành công thì dùng luôn kết quả, không đọc lại', () async {
        h.on(actionPath(name), (_) => reply(200, action.done));
        await action.run();
        expect(h.requests.single.method, 'POST');
      });

      test('kết quả không rõ, 400, 409: đọc lại thấy đã xong', () async {
        for (final Handler? handler in [
          null,
          (_) => reply(502),
          (_) => reply(200, '{'),
          (_) => reply(400, errorJson('x')),
          (_) => reply(409, errorJson('x')),
        ]) {
          h.requests.clear();
          h.handlers.clear();
          if (handler != null) h.on(actionPath(name), handler);
          h.on(detailPath, (_) => reply(200, action.done));
          await action.run();
          expect(
            h.sentTo(actionPath(name)),
            hasLength(1),
            reason: 'gửi một lần',
          );
          expect(h.sentTo(detailPath), hasLength(1));
        }
      });

      test('đọc lại thấy chưa xong: ném lỗi gốc', () async {
        h.on(actionPath(name), (_) => reply(409, errorJson('Lời gốc')));
        for (final body in action.notDone) {
          h.on(detailPath, (_) => reply(200, body));
          await expectLater(
            action.run(),
            throwsA(
              isA<ConflictFailure>().having((f) => f.detail, 'lời', 'Lời gốc'),
            ),
            reason: body,
          );
        }
      });

      test('không đọc lại được: ném lỗi gốc', () async {
        h.on(actionPath(name), (_) => reply(503));
        h.on(detailPath, (_) => reply(404));
        await expectLater(action.run(), throwsA(isA<ServerFailure>()));
      });

      test('403, 404, 422: không đọc lại', () async {
        for (final status in [403, 404, 422]) {
          h.on(actionPath(name), (_) => reply(status));
          await expectLater(action.run(), throwsA(isA<RejectedFailure>()));
        }
        expect(h.sentTo(detailPath), isEmpty);
      });

      test('đăng xuất lúc đang đọc lại', () async {
        final pending = Completer<http.Response>();
        h.on(actionPath(name), (_) => reply(500));
        h.on(detailPath, (_) => pending.future);
        final result = expectLater(
          action.run(),
          throwsA(isA<SessionChangedFailure>()),
        );
        await pumpEventQueue();
        await h.auth.signOut();
        pending.complete(reply(200, action.done));
        await result;
      });
    });
  }

  test('đóng: request_rating và thời hạn 60 giây', () async {
    h.on(actionPath('close'), (_) => reply(200, closed));
    await conversations.close(sessionId);
    expect(jsonDecode(h.requests.last.body), {'request_rating': true});
    await conversations.close(sessionId, requestRating: false);
    expect(jsonDecode(h.requests.last.body), {'request_rating': false});

    h.on(actionPath('close'), (_) => Completer<http.Response>().future);
    h.on(detailPath, (_) => reply(200, closed));
    final late = conversations.close(sessionId);
    await pumpEventQueue();
    await h.clock.elapse(const Duration(seconds: 59));
    expect(h.sentTo(detailPath), isEmpty);
    await h.clock.elapse(const Duration(seconds: 1));
    expect((await late).status, ConversationStatus.closed);
  });

  group('gửi tin', () {
    Future<Object?> send() => conversations.sendMessage(
      sessionId,
      clientId: clientId,
      text: 'Chào bạn',
    );

    test('nội dung gửi và kết quả', () async {
      h.on(actionPath('messages'), (_) => reply(200, sendResponseJson));
      final result = await conversations.sendMessage(
        sessionId,
        clientId: clientId,
        text: 'Chào bạn',
      );
      expect(jsonDecode(h.requests.single.body), jsonMap(sendRequestJson));
      expect(result.message.id, 102);
    });

    test('60 giây, không tự gửi lại', () async {
      h.on(actionPath('messages'), (_) => Completer<http.Response>().future);
      final result = expectLater(send(), throwsA(isA<TimeoutFailure>()));
      await pumpEventQueue();
      await h.clock.elapse(const Duration(seconds: 59));
      expect(h.clock.activeTimers, 1);
      await h.clock.elapse(const Duration(seconds: 1));
      await result;
      expect(h.requests, hasLength(1));
    });

    OutgoingImage image(String contentType, int size) => OutgoingImage(
      bytes: Uint8List.fromList(List.generate(size, (i) => i % 256)),
      filename: 'IMG_nha_rieng.HEIC',
      contentType: contentType,
    );

    // Ảnh lớn được mã hóa ở isolate khác.
    for (final size in [300, 400 * 1024]) {
      test('ảnh $size byte: thân JSON đúng, không lộ tên gốc', () async {
        h.on(actionPath('messages'), (_) => reply(200, sendResponseJson));
        final images = [
          image('image/jpeg', size),
          image('image/png', 5),
          image('image/webp', 1),
        ];
        await conversations.sendMessage(
          sessionId,
          clientId: clientId,
          text: 'Phòng đây ạ',
          images: images,
        );
        final request = h.requests.single;
        expect(request.headers['Content-Type'], 'application/json');
        expect(jsonDecode(utf8.decode(request.bodyBytes)), {
          'message': 'Phòng đây ạ',
          'client_id': clientId,
          'files': [
            for (final (index, name) in [
              'anh-1.jpg',
              'anh-2.png',
              'anh-3.webp',
            ].indexed)
              {
                'content': base64Encode(images[index].bytes),
                'filename': name,
                'content_type': images[index].contentType,
                'size': images[index].bytes.length,
              },
          ],
        });
      });
    }

    test('có ảnh thì 180 giây, chữ được rỗng', () async {
      h.on(actionPath('messages'), (_) => Completer<http.Response>().future);
      final result = expectLater(
        conversations.sendMessage(
          sessionId,
          clientId: clientId,
          text: '',
          images: [image('image/gif', 10)],
        ),
        throwsA(isA<TimeoutFailure>()),
      );
      await pumpEventQueue();
      expect(jsonDecode(h.requests.single.body)['message'], '');
      await h.clock.elapse(const Duration(seconds: 179));
      expect(h.clock.activeTimers, 1);
      await h.clock.elapse(const Duration(seconds: 1));
      await result;
    });

    test('đổi tài khoản lúc đang mã hóa ảnh: không gửi', () async {
      h.on(actionPath('messages'), (_) => reply(200, sendResponseJson));
      h.on(logoutPath, (_) => reply(200));
      final result = expectLater(
        conversations.sendMessage(
          sessionId,
          clientId: clientId,
          text: '',
          images: [image('image/png', 400 * 1024)],
        ),
        throwsA(isA<SessionChangedFailure>()),
      );
      unawaited(h.auth.signOut());
      await h.auth.signIn(email: 'b@example.com', password: 'x');
      await result;
      expect(h.sentTo(actionPath('messages')), isEmpty);
    });

    test('token hết hạn: gửi lại đúng nội dung đó', () async {
      h.on(refreshPath, (_) => tokens('2'));
      h.on(
        actionPath('messages'),
        (r) => bearer(r) == 'Bearer access-2'
            ? reply(200, sendResponseJson)
            : reply(401),
      );
      await conversations.sendMessage(
        sessionId,
        clientId: clientId,
        text: '',
        images: [image('image/png', 10)],
      );
      final bodies = [for (final r in h.sentTo(actionPath('messages'))) r.body];
      expect(bodies, hasLength(2));
      expect(bodies.toSet(), hasLength(1));
    });

    test('lỗi giữ nguyên nghĩa', () async {
      for (final (status, matcher) in [
        (403, isA<ForbiddenFailure>()),
        (409, isA<ConflictFailure>()),
        (422, isA<ValidationFailure>()),
        (500, isA<ServerFailure>()),
      ]) {
        h.on(actionPath('messages'), (_) => reply(status));
        await expectLater(send(), throwsA(matcher));
      }
    });
  });
}
