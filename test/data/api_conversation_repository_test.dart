import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:chatbot_mutiple_mobile/core/failure.dart';
import 'package:chatbot_mutiple_mobile/data/api_conversation_repository.dart';
import 'package:chatbot_mutiple_mobile/data/heavy_work.dart';
import 'package:chatbot_mutiple_mobile/models/conversation.dart';
import 'package:chatbot_mutiple_mobile/models/outgoing_attachment.dart';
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

  group('hội thoại dài, giải mã ở isolate riêng', () {
    final long = detailWith({
      'messages': [
        for (var i = 0; i < 1500; i++)
          {
            ...(jsonMap(detailJson)['messages']! as List).first
                as Map<String, Object?>,
            'id': i,
            'message': 'Tin số $i, có dấu tiếng Việt và 🙂',
          },
      ],
      'notes': <Object>[],
    });

    test('đủ dài để rời luồng giao diện, kết quả như thường', () async {
      expect(utf8.encode(long).length, greaterThan(isolateThreshold));
      h.on(detailPath, (_) => reply(200, long));
      final detail = await conversations.fetch(sessionId);
      expect(detail.messages, hasLength(1500));
      expect(detail.messages.last.message, contains('🙂'));
      expect(await conversations.fetch(sessionId), same(detail));
    });

    test('nội dung hỏng vẫn ra đúng lỗi', () async {
      h.on(detailPath, (_) => reply(200, long.substring(0, long.length - 1)));
      await expectLater(
        conversations.fetch(sessionId),
        throwsA(isA<UnexpectedResponseFailure>()),
      );
    });

    test('đổi phiên trong lúc giải mã: bỏ kết quả', () async {
      h.on(detailPath, (_) => reply(200, long));
      final fetching = conversations.fetch(sessionId);
      final outcome = expectLater(
        fetching,
        throwsA(isA<SessionChangedFailure>()),
      );
      while (h.requests.isEmpty) {
        await Future<void>.value();
      }
      // Phản hồi đã về, đang giải mã.
      for (var i = 0; i < 50; i++) {
        await Future<void>.value();
      }
      await h.signIn();
      await outcome;
    });

    test('tiếp nhận và thêm ghi chú', () async {
      final mine = jsonEncode(jsonMap(long)..['user_id'] = myUserId);
      h.on(actionPath('takeover'), (_) => reply(200, mine));
      final detail = await conversations.takeOver(
        sessionId,
        currentUserId: myUserId,
      );
      expect(detail.userId, myUserId);
      expect(detail.messages, hasLength(1500));

      h.on(detailPath, (_) => reply(200, long));
      await conversations.fetch(sessionId);
      h
        ..on(detailPath, (_) => reply(502))
        ..on(
          actionPath('notes'),
          (_) => reply(
            201,
            jsonEncode({
              'id': 77,
              'body': 'Gọi lại',
              'user_id': myUserId,
              'user_name': 'An',
              'agent_name': null,
              'mentions': <Object>[],
              'created_at': '2026-01-01T03:00:00Z',
            }),
          ),
        );
      final noted = await conversations.addNote(
        sessionId,
        body: 'Gọi lại',
        currentUserId: myUserId,
        knownNoteIds: {},
      );
      expect(noted.notes.single.body, 'Gọi lại');
      expect(noted.messages, hasLength(1500));
    });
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

  group('đồng nghiệp', () {
    const path = '/api/v1/users/teammates';

    test('đọc danh sách, bỏ dòng hỏng', () async {
      h.on(
        path,
        (_) => reply(
          200,
          jsonEncode([
            {
              'id': myUserId,
              'email': 'a@example.com',
              'full_name': ' An ',
              'profile_pic': null,
              'is_online': true,
            },
            {'id': colleagueId, 'email': 'b@example.com', 'full_name': ' '},
            {'id': '', 'email': 'c@example.com'},
            {'id': 'd'},
            null,
          ]),
        ),
      );
      final teammates = await conversations.teammates();
      expect(h.requests.single.method, 'GET');
      expect(
        [for (final t in teammates) (t.id, t.label, t.email, t.isOnline)],
        [
          (myUserId, 'An', 'a@example.com', true),
          (colleagueId, 'b@example.com', 'b@example.com', false),
        ],
      );
    });

    test('lỗi và phản hồi hỏng', () async {
      for (final (handler, error) in <(Handler, Matcher)>[
        ((_) => reply(403), isA<ForbiddenFailure>()),
        ((_) => reply(500), isA<ServerFailure>()),
        ((_) => reply(200, '{}'), isA<UnexpectedResponseFailure>()),
        ((_) => reply(200), isA<UnexpectedResponseFailure>()),
      ]) {
        h.on(path, handler);
        await expectLater(conversations.teammates(), throwsA(error));
      }
    });
  });

  group('giao người', () {
    final path = actionPath('reassign');
    Future<void> assign({bool canViewAll = false}) => conversations.reassign(
      sessionId,
      toUserId: colleagueId,
      canViewAll: canViewAll,
    );

    test(
      'một lệnh, người nhận trong query, không thân, không đọc lại',
      () async {
        h.on(path, (_) => reply(200, heldByOther));
        await assign();
        final request = h.requests.single;
        expect(request.method, 'POST');
        expect(request.url.queryParameters, {'to_user_id': colleagueId});
        expect(request.bodyBytes, isEmpty);
        expect(bearer(request), 'Bearer access-1');
      },
    );

    final unclear = <String, Handler?>{
      'mất mạng': null,
      '502': (_) => reply(502),
      'phản hồi hỏng': (_) => reply(200, '{'),
    };
    for (final MapEntry(key: name, value: handler) in unclear.entries) {
      test('$name: đọc lại, không gửi lại', () async {
        for (final (current, viewAll, done) in <(Handler?, bool, bool)>[
          ((_) => reply(200, heldByOther), false, true),
          ((_) => reply(200, heldByOther), true, true),
          ((_) => reply(404), false, true),
          ((_) => reply(404), true, false),
          ((_) => reply(200, held), false, false),
          ((_) => reply(200, free), true, false),
          ((_) => reply(403), false, false),
          ((_) => reply(500), false, false),
          (null, false, false),
        ]) {
          h.requests.clear();
          h.handlers.clear();
          if (handler != null) h.on(path, handler);
          if (current != null) h.on(detailPath, current);
          await expectLater(
            assign(canViewAll: viewAll),
            done
                ? completes
                : throwsA(switch (name) {
                    'mất mạng' => isA<NetworkFailure>(),
                    '502' => isA<ServerFailure>().having(
                      (f) => f.statusCode,
                      'mã gốc',
                      502,
                    ),
                    _ => isA<UnexpectedResponseFailure>(),
                  }),
          );
          expect(h.sentTo(path), hasLength(1));
          expect(h.sentTo(detailPath), hasLength(1));
        }
      });
    }

    test('bị từ chối: ném đúng lỗi, không đọc lại', () async {
      for (final (status, error) in <(int, Matcher)>[
        (400, isA<BadRequestFailure>()),
        (403, isA<ForbiddenFailure>()),
        (404, isA<NotFoundFailure>()),
        (409, isA<ConflictFailure>()),
        (422, isA<ValidationFailure>()),
        (429, isA<RateLimitedFailure>()),
      ]) {
        h.on(path, (_) => reply(status, errorJson('x')));
        await expectLater(assign(), throwsA(error));
      }
      expect(h.sentTo(detailPath), isEmpty);
    });

    test('quá 60 giây mới đọc lại', () async {
      h.on(path, (_) => Completer<http.Response>().future);
      h.on(detailPath, (_) => reply(404));
      final result = assign();
      await pumpEventQueue();
      await h.clock.elapse(const Duration(seconds: 59));
      expect(h.sentTo(detailPath), isEmpty);
      await h.clock.elapse(const Duration(seconds: 1));
      await result;
    });

    test('đăng xuất lúc đang giao hoặc đang đọc lại', () async {
      for (final slow in [path, detailPath]) {
        await h.signIn();
        final pending = Completer<http.Response>();
        h.on(path, (_) => reply(500));
        h.on(detailPath, (_) => reply(404));
        h.on(slow, (_) => pending.future);
        final result = expectLater(
          assign(),
          throwsA(isA<SessionChangedFailure>()),
        );
        await pumpEventQueue();
        await h.auth.signOut();
        pending.complete(reply(404));
        await result;
      }
    });
  });

  group('ghi chú', () {
    final notesPath = actionPath('notes');
    Map<String, Object?> note(
      int id, {
      String body = 'Khách cần xe',
      String? userId = myUserId,
      String? agentName,
    }) => {
      'id': id,
      'body': body,
      'user_id': userId,
      'agent_name': agentName,
      'created_at': '2026-01-01T03:00:00+00:00',
    };
    String withNotes(List<Map<String, Object?>> notes) =>
        detailWith({'notes': notes});

    Future<ConversationDetail> save([String body = 'Khách cần xe']) =>
        conversations.addNote(
          sessionId,
          body: body,
          currentUserId: myUserId,
          knownNoteIds: {7, 3},
        );
    List<int> ids(ConversationDetail detail) => [
      for (final note in detail.notes) note.id,
    ];

    test('lưu một lần rồi đọc lại', () async {
      h.on(notesPath, (_) => reply(201, jsonEncode(note(8))));
      h.on(detailPath, (_) => reply(200, withNotes([note(7), note(8)])));
      expect(ids(await save()), [7, 8]);
      expect(h.requests.map((r) => r.method), ['POST', 'GET']);
      expect(jsonDecode(h.requests.first.body), {
        'body': 'Khách cần xe',
        'mentions': <Object>[],
      });
    });

    test('đã lưu, đọc lại lỗi hoặc ra bản cũ: thêm vào bản gần nhất', () async {
      final old = withNotes([note(7)]);
      h.on(notesPath, (_) => reply(201, jsonEncode(note(8, body: 'Mới'))));
      for (final Handler handler in [
        (_) => reply(503),
        (_) => reply(404),
        (_) => reply(200, '{'),
        (_) => reply(200, old),
      ]) {
        h.on(detailPath, (_) => reply(200, old));
        final before = await conversations.fetch(sessionId);
        h.on(detailPath, handler);
        final detail = await save('Mới');
        expect(ids(detail), [7, 8]);
        expect(detail.notes.last.body, 'Mới');
        expect(detail.messages, hasLength(before.messages.length));
        expect(ids(before), [7]);
      }
      expect(h.sentTo(notesPath), hasLength(4));
    });

    test('đang lưu thì đọc hội thoại khác: vẫn còn bản gần nhất', () async {
      h.on(detailPath, (_) => reply(200, withNotes([note(7)])));
      await conversations.fetch(sessionId);
      final pending = Completer<http.Response>();
      h.on(notesPath, (_) => pending.future);
      h.on('/api/v1/chats/khac', (_) => reply(200, withNotes([])));
      final result = save();
      await pumpEventQueue();
      await conversations.fetch('khac');
      h.on(detailPath, (_) => reply(503));
      pending.complete(reply(201, jsonEncode(note(8))));
      expect(ids(await result), [7, 8]);
    });

    test('đã lưu mà chưa từng đọc hội thoại: báo chưa rõ kết quả', () async {
      h.on(notesPath, (_) => reply(201, jsonEncode(note(8))));
      h.on(detailPath, (_) => reply(404));
      await expectLater(
        save(),
        throwsA(
          isA<UnexpectedResponseFailure>().having(
            (f) => f.outcomeUnknown,
            'chưa rõ',
            isTrue,
          ),
        ),
      );
      expect(h.sentTo(notesPath), hasLength(1));
    });

    test('không rõ kết quả, đọc lại thấy ghi chú: coi là xong', () async {
      for (final Handler? handler in [
        null,
        (_) => reply(502),
        (_) => reply(201, '{'),
        (_) => reply(201),
      ]) {
        h.requests.clear();
        h.handlers.clear();
        if (handler != null) h.on(notesPath, handler);
        h.on(detailPath, (_) => reply(200, withNotes([note(7), note(8)])));
        expect(ids(await save('  Khách cần xe\n')), [7, 8]);
        expect(h.sentTo(notesPath), hasLength(1), reason: 'gửi một lần');
      }
    });

    test('quá 15 giây rồi đọc lại', () async {
      h.on(notesPath, (_) => Completer<http.Response>().future);
      h.on(detailPath, (_) => reply(200, withNotes([note(8)])));
      final result = save();
      await pumpEventQueue();
      await h.clock.elapse(const Duration(seconds: 14));
      expect(h.sentTo(detailPath), isEmpty);
      await h.clock.elapse(const Duration(seconds: 1));
      expect(ids(await result), [8]);
      expect(h.sentTo(notesPath), hasLength(1));
    });

    test('không rõ kết quả, không thấy ghi chú: ném lỗi gốc', () async {
      h.on(notesPath, (_) => reply(502));
      for (final Handler handler in [
        (_) => reply(503),
        for (final other in [
          note(7),
          note(5),
          note(8, body: 'Khác'),
          note(8, userId: colleagueId),
          note(8, userId: null),
          note(8, agentName: 'Trợ lý'),
        ])
          (_) => reply(200, withNotes([other])),
      ]) {
        h.on(detailPath, handler);
        await expectLater(
          save(),
          throwsA(isA<ServerFailure>().having((f) => f.statusCode, 'mã', 502)),
        );
      }
      expect(h.sentTo(notesPath), hasLength(7));
    });

    test('bị từ chối: giữ lời server, không đọc lại', () async {
      for (final status in [400, 403, 404, 409, 422, 429]) {
        h.on(notesPath, (_) => reply(status, errorJson('Lời gốc')));
        await expectLater(
          save(),
          throwsA(
            isA<RejectedFailure>().having((f) => f.detail, 'lời', 'Lời gốc'),
          ),
        );
      }
      expect(h.sentTo(detailPath), isEmpty);
    });

    test('token hết hạn: làm mới rồi lưu', () async {
      h.on(refreshPath, (_) => tokens('2'));
      h.on(
        notesPath,
        (r) => bearer(r) == 'Bearer access-2'
            ? reply(201, jsonEncode(note(8)))
            : reply(401),
      );
      h.on(detailPath, (_) => reply(200, withNotes([note(8)])));
      expect(ids(await save()), [8]);
      expect(h.sentTo(notesPath), hasLength(2));
    });

    test('đăng xuất lúc đang lưu hoặc đang đọc lại', () async {
      for (final path in [notesPath, detailPath]) {
        for (final status in [201, 502]) {
          await h.signIn();
          h.on(detailPath, (_) => reply(200, withNotes([])));
          await conversations.fetch(sessionId);
          final body = jsonEncode(note(8));
          h.on(notesPath, (_) => reply(status, body));
          final pending = Completer<http.Response>();
          h.on(path, (_) => pending.future);
          final result = expectLater(
            save(),
            throwsA(isA<SessionChangedFailure>()),
          );
          await pumpEventQueue();
          await h.auth.signOut();
          pending.complete(reply(status, body));
          await result;
        }
      }
    });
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

    OutgoingAttachment image(String contentType, int size) =>
        OutgoingAttachment(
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
          attachments: images,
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

    test('tệp giữ tên và loại, ảnh đánh số riêng', () async {
      h.on(actionPath('messages'), (_) => reply(200, sendResponseJson));
      await conversations.sendMessage(
        sessionId,
        clientId: clientId,
        text: '',
        attachments: [
          OutgoingAttachment(
            bytes: Uint8List(3),
            filename: 'Báo giá tháng 1.pdf',
            contentType: 'application/pdf',
          ),
          image('image/png', 5),
        ],
      );
      final body = jsonDecode(utf8.decode(h.requests.single.bodyBytes));
      expect(
        [
          for (final file in (body as Map)['files'] as List)
            ((file as Map)['filename'], file['content_type'], file['size']),
        ],
        [
          ('Báo giá tháng 1.pdf', 'application/pdf', 3),
          ('anh-1.png', 'image/png', 5),
        ],
      );
    });

    test('có ảnh thì 180 giây, chữ được rỗng', () async {
      h.on(actionPath('messages'), (_) => Completer<http.Response>().future);
      final result = expectLater(
        conversations.sendMessage(
          sessionId,
          clientId: clientId,
          text: '',
          attachments: [image('image/gif', 10)],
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
          attachments: [image('image/png', 400 * 1024)],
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
        attachments: [image('image/png', 10)],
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
        (413, isA<ValidationFailure>()),
        (500, isA<ServerFailure>()),
      ]) {
        h.on(actionPath('messages'), (_) => reply(status));
        await expectLater(send(), throwsA(matcher));
      }
    });
  });
}
