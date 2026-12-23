import 'dart:async';
import 'dart:typed_data';

import 'package:chatbot_mutiple_mobile/core/failure.dart';
import 'package:chatbot_mutiple_mobile/data/memory_outbox.dart';
import 'package:chatbot_mutiple_mobile/models/message.dart';
import 'package:chatbot_mutiple_mobile/models/outgoing_attachment.dart';
import 'package:chatbot_mutiple_mobile/models/outgoing_message.dart';
import 'package:chatbot_mutiple_mobile/repositories/auth_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_clock.dart';
import '../support/fakes.dart';
import '../support/fixtures.dart';

const otherSession = 'hoi-thoai-khac';

void main() {
  late FakeAuthRepository auth;
  late FakeConversationRepository server;
  late MemoryOutbox outbox;
  late List<Completer<ReplyResult>> replies;
  late int notified;

  setUp(() {
    auth = FakeAuthRepository.signedIn();
    server = FakeConversationRepository();
    replies = [];
    server.onSend = (_) {
      replies.add(Completer());
      return replies.last.future;
    };
    outbox = MemoryOutbox(
      conversations: server,
      auth: auth,
      clock: FakeClock(),
    );
    notified = 0;
    outbox.addListener(() => notified++);
  });

  List<OutgoingMessage> messages() => outbox.messagesFor(sessionId);
  List<OutgoingStatus> statuses() => [for (final m in messages()) m.status];
  List<String> sentTexts() => [for (final c in server.sendCalls) c.text];

  Message stored(String id, {Map<String, Object?> attributes = const {}}) =>
      testMessage(id: 102, clientId: id, attributes: attributes);

  Future<void> succeed(int index, {String? error, Message? message}) {
    replies[index].complete(
      ReplyResult(
        message: message ?? stored(server.sendCalls[index].clientId),
        canTemplate: false,
        deliveryError: error,
      ),
    );
    return pumpEventQueue();
  }

  Future<void> fail(int index, [Object error = const NetworkFailure()]) {
    replies[index].completeError(error);
    return pumpEventQueue();
  }

  test('hiện ngay, gửi nền, giữ lại sau khi gửi xong', () async {
    outbox.send(sessionId, 'Chào');
    expect(statuses(), [OutgoingStatus.sending]);
    expect(messages().single.createdAt, testNow);
    expect(notified, 1);

    await pumpEventQueue();
    expect(server.sendCalls.single, (
      sessionId: sessionId,
      clientId: messages().single.clientId,
      text: 'Chào',
    ));
    await succeed(0);
    expect(statuses(), [OutgoingStatus.sent]);
    expect(messages().single.serverMessage?.id, 102);
    expect(notified, 2);
  });

  test('client_id là UUID v4, mỗi tin một mã', () {
    for (var i = 0; i < 200; i++) {
      outbox.send(sessionId, 'x');
    }
    final ids = {for (final m in messages()) m.clientId};
    expect(ids, hasLength(200));
    final v4 = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    );
    expect(ids, everyElement(matches(v4)));
  });

  test('bỏ tin rỗng', () {
    outbox.send(sessionId, ' \n ');
    expect(messages(), isEmpty);
    expect(notified, 0);
  });

  test(
    'trong một hội thoại thì lần lượt, khác hội thoại thì song song',
    () async {
      outbox
        ..send(sessionId, 'a')
        ..send(sessionId, 'b')
        ..send(otherSession, 'c');
      await pumpEventQueue();
      expect(sentTexts(), ['a', 'c']);
      await succeed(0);
      expect(sentTexts(), ['a', 'c', 'b']);
      expect(outbox.messagesFor(otherSession), hasLength(1));
    },
  );

  test('một tin lỗi không chặn tin sau', () async {
    outbox
      ..send(sessionId, 'a')
      ..send(sessionId, 'b');
    await pumpEventQueue();
    await fail(0);
    await succeed(1);
    expect(statuses(), [OutgoingStatus.notSent, OutgoingStatus.sent]);
    expect(messages().first.failure, isA<NetworkFailure>());

    outbox.send(sessionId, 'c');
    await pumpEventQueue();
    expect(sentTexts(), ['a', 'b', 'c']);
  });

  test('gửi lại giữ client_id, chỗ đứng; bấm hai lần chỉ gửi một', () async {
    outbox
      ..send(sessionId, 'a')
      ..send(sessionId, 'b');
    await pumpEventQueue();
    await fail(0, const TimeoutFailure());
    await succeed(1);
    final id = messages().first.clientId;

    outbox
      ..retry(id)
      ..retry(id);
    expect(messages().first.clientId, id);
    expect(messages().first.failure, isNull);
    await pumpEventQueue();
    expect(server.sendCalls, hasLength(3));
    expect(server.sendCalls.last.clientId, id);
    await succeed(2);
    expect(statuses(), [OutgoingStatus.sent, OutgoingStatus.sent]);

    outbox
      ..retry(id)
      ..retry('khong-co');
    await pumpEventQueue();
    expect(server.sendCalls, hasLength(3));
  });

  test('kênh từ chối: nhận ra từ mọi dấu vết, không gửi lại được', () async {
    final cases = <({String? error, Message? message})>[
      (error: 'Ngoài giờ cho phép', message: null),
      (
        error: null,
        message: stored('x', attributes: {'delivery_status': 'failed'}),
      ),
      (error: null, message: testMessage(channelStatus: ChannelStatus.failed)),
    ];
    for (final (index, item) in cases.indexed) {
      outbox.send(sessionId, 'x');
      await pumpEventQueue();
      await succeed(index, error: item.error, message: item.message);
      expect(statuses().last, OutgoingStatus.undelivered);
      expect(messages().last.deliveryError, item.error);
      outbox.retry(messages().last.clientId);
    }
    await pumpEventQueue();
    expect(server.sendCalls, hasLength(cases.length));
  });

  test('lỗi ngoài dự kiến vẫn thành chưa gửi', () async {
    outbox.send(sessionId, 'x');
    await pumpEventQueue();
    await fail(0, StateError('hỏng'));
    expect(statuses(), [OutgoingStatus.notSent]);
    expect(messages().single.failure, isA<UnexpectedResponseFailure>());
  });

  test('unsentCount: đang gửi và chưa gửi, mọi hội thoại', () async {
    expect(outbox.unsentCount, 0);
    outbox
      ..send(sessionId, 'a')
      ..send(sessionId, 'b')
      ..send(otherSession, 'c');
    expect(outbox.unsentCount, 3);
    await pumpEventQueue();
    await succeed(0);
    await fail(1);
    expect(outbox.unsentCount, 2);
    outbox.discard(outbox.messagesFor(otherSession).single.clientId);
    expect(outbox.unsentCount, 1);
  });

  group('reconcile', () {
    test('bỏ tin server đã có, giữ tin khác', () async {
      outbox
        ..send(sessionId, 'a')
        ..send(sessionId, 'b');
      final id = messages().first.clientId;
      notified = 0;
      outbox.reconcile(otherSession, [stored(id)]);
      outbox.reconcile(sessionId, [testMessage(), stored('la')]);
      expect(notified, 0);
      expect(messages(), hasLength(2));

      outbox.reconcile(sessionId, [testMessage(), stored(id)]);
      expect(notified, 1);
      expect(messages().single.text, 'b');
    });

    for (final ok in [true, false]) {
      test(
        'gỡ lúc đang gửi, POST về ${ok ? 'xong' : 'lỗi'} không thêm lại',
        () async {
          outbox.send(sessionId, 'a');
          await pumpEventQueue();
          outbox.reconcile(sessionId, [stored(messages().single.clientId)]);
          notified = 0;
          await (ok ? succeed(0) : fail(0));
          expect(messages(), isEmpty);
          expect(notified, 0);
        },
      );
    }
  });

  test('bỏ tin đang xếp hàng thì không gửi nữa', () async {
    outbox
      ..send(sessionId, 'a')
      ..send(sessionId, 'b')
      ..send(sessionId, 'c');
    await pumpEventQueue();
    outbox.discard(messages()[1].clientId);
    outbox.discard('khong-co');
    await succeed(0);
    expect(sentTexts(), ['a', 'c']);
  });

  group('đổi phiên', () {
    test('xóa hết, không gửi tiếp, kết quả cũ bị bỏ', () async {
      outbox
        ..send(sessionId, 'a')
        ..send(sessionId, 'b');
      await pumpEventQueue();
      notified = 0;
      auth.emit(const SignedOut(), newEpoch: true);
      expect(messages(), isEmpty);
      expect(notified, 1);

      auth.emit(SignedIn(testUser(id: colleagueId)), newEpoch: true);
      outbox.send(sessionId, 'mới');
      await pumpEventQueue();
      expect(sentTexts(), ['a', 'mới'], reason: 'không chờ tin của phiên cũ');
      await fail(0, const SessionChangedFailure());
      expect(sentTexts(), ['a', 'mới']);
      expect(statuses(), [OutgoingStatus.sending]);

      outbox.send(sessionId, 'sau');
      await pumpEventQueue();
      expect(sentTexts(), ['a', 'mới'], reason: 'vẫn lần lượt');
      await succeed(1);
      expect(sentTexts(), ['a', 'mới', 'sau']);
    });

    test('đăng xuất ngay sau khi bấm gửi thì chưa gửi gì', () async {
      outbox.send(sessionId, 'a');
      auth.emit(const SignedOut(), newEpoch: true);
      await pumpEventQueue();
      expect(server.sendCalls, isEmpty);
    });

    void expire() =>
        auth.emit(const SignedOut(SignedOutReason.expired), newEpoch: true);
    void signInAs(String id) =>
        auth.emit(SignedIn(testUser(id: id)), newEpoch: true);

    test('hết hạn rồi đúng người vào lại: còn tin, không tự gửi', () async {
      outbox
        ..send(sessionId, 'xong')
        ..send(sessionId, 'từ chối')
        ..send(sessionId, 'đang gửi')
        ..send(sessionId, 'đang chờ');
      await pumpEventQueue();
      await succeed(0);
      await fail(1, const ForbiddenFailure());
      final ids = [for (final m in messages().skip(1)) m.clientId];

      expire();
      expect(messages(), isEmpty);
      expect(outbox.unsentCount, 0);
      notified = 0;
      signInAs(myUserId);
      expect(notified, 1);
      expect([for (final m in messages()) m.clientId], ids);
      expect(statuses(), everyElement(OutgoingStatus.notSent));
      expect(messages().first.failure, isA<ForbiddenFailure>());
      expect(messages()[1].failure?.outcomeUnknown, isTrue);
      expect(outbox.unsentCount, 3);
      await pumpEventQueue();
      expect(sentTexts(), ['xong', 'từ chối', 'đang gửi']);

      outbox.retry(ids.last);
      await pumpEventQueue();
      expect(server.sendCalls.last.clientId, ids.last);
    });

    test(
      'mở lại phiên đã lưu rồi hết hạn: đúng người vào lại vẫn còn tin',
      () async {
        auth = FakeAuthRepository();
        outbox = MemoryOutbox(
          conversations: server,
          auth: auth,
          clock: FakeClock(),
        );
        auth.emit(SignedIn(testUser()));
        outbox.send(sessionId, 'a');
        await pumpEventQueue();
        final id = messages().single.clientId;

        expire();
        signInAs(myUserId);
        expect(messages().single.clientId, id);
        expect(statuses(), [OutgoingStatus.notSent]);
      },
    );

    test('mở lại phiên đã lưu rồi hết hạn: người khác vào thì xóa', () async {
      auth = FakeAuthRepository();
      outbox = MemoryOutbox(
        conversations: server,
        auth: auth,
        clock: FakeClock(),
      );
      auth.emit(SignedIn(testUser()));
      outbox.send(sessionId, 'a');
      expire();
      signInAs('nguoi-khac');
      expect(messages(), isEmpty);
      signInAs(myUserId);
      expect(messages(), isEmpty);
    });

    test('nhớ lần gửi không rõ kết quả, dù gửi lại bị từ chối', () async {
      outbox.send(sessionId, 'a');
      await pumpEventQueue();
      await fail(0, const TimeoutFailure());
      outbox.retry(messages().single.clientId);
      await pumpEventQueue();
      await fail(1, const ForbiddenFailure());
      expect(messages().single.failure, isA<ForbiddenFailure>());
      expect(messages().single.maybeDelivered, isTrue);

      outbox.retry(messages().single.clientId);
      await pumpEventQueue();
      await fail(2, const ForbiddenFailure());
      expect(messages().single.maybeDelivered, isTrue);
    });

    test('chỉ bị từ chối chắc chắn thì không đánh dấu', () async {
      outbox.send(sessionId, 'a');
      await pumpEventQueue();
      await fail(0, const ForbiddenFailure());
      outbox.retry(messages().single.clientId);
      await pumpEventQueue();
      await fail(1, const ForbiddenFailure());
      expect(messages().single.maybeDelivered, isFalse);
    });

    for (final early in [true, false]) {
      test('lần gửi cũ về ${early ? 'trước' : 'sau'} khi vào lại: vẫn chờ, '
          'tới khi thấy tin thật', () async {
        outbox.send(sessionId, 'a');
        await pumpEventQueue();
        final id = messages().single.clientId;
        expire();
        if (early) await succeed(0);
        signInAs(myUserId);
        if (!early) await succeed(0);
        expect(statuses(), [OutgoingStatus.notSent]);

        outbox.reconcile(sessionId, [stored(id)]);
        expect(messages(), isEmpty);
        expect(outbox.unsentCount, 0);
      });
    }

    test('gửi lại rồi, kết quả của lần cũ không lẫn vào', () async {
      outbox.send(sessionId, 'a');
      await pumpEventQueue();
      expire();
      signInAs(myUserId);
      outbox.retry(messages().single.clientId);
      await pumpEventQueue();
      await fail(0);
      expect(statuses(), [OutgoingStatus.sending]);
      await succeed(1);
      expect(statuses(), [OutgoingStatus.sent]);
    });

    test('hết hạn rồi người khác vào: xóa hẳn', () async {
      outbox.send(sessionId, 'a');
      await pumpEventQueue();
      expire();
      signInAs(colleagueId);
      await succeed(0);
      expect(messages(), isEmpty);
      expire();
      signInAs(myUserId);
      expect(messages(), isEmpty);
    });

    test('hết hạn hai lần vẫn còn', () {
      outbox.send(sessionId, 'a');
      expire();
      signInAs(myUserId);
      expire();
      signInAs(myUserId);
      expect(messages().single.text, 'a');
    });

    test('đăng xuất chủ động rồi vào lại: đã xóa', () {
      outbox.send(sessionId, 'a');
      auth.emit(const SignedOut(SignedOutReason.signedOut), newEpoch: true);
      signInAs(myUserId);
      expect(messages(), isEmpty);
    });

    test('làm mới quyền thì giữ nguyên', () {
      outbox.send(sessionId, 'a');
      auth.emit(SignedIn(testUser(permissions: manageAll)));
      expect(messages(), hasLength(1));
    });
  });

  group('ảnh', () {
    final photo = OutgoingAttachment(
      bytes: Uint8List.fromList([1, 2, 3]),
      filename: 'anh-1.jpg',
      contentType: 'image/jpeg',
    );
    Matcher holdsPhoto() => predicate<OutgoingMessage>(
      (m) => identical(m.attachments.single, photo),
      'còn ảnh',
    );

    test('chỉ có ảnh cũng gửi; rỗng cả hai thì bỏ', () async {
      outbox
        ..send(sessionId, ' \n', attachments: [photo])
        ..send(sessionId, ' ', attachments: []);
      expect(messages().single, holdsPhoto());
      await pumpEventQueue();
      expect(server.sendCalls.single.text, '');
      expect(server.sentAttachments.single.single, same(photo));
    });

    test('quá 3 ảnh thì chặn', () {
      expect(
        () => outbox.send(sessionId, 'x', attachments: List.filled(4, photo)),
        throwsArgumentError,
      );
      expect(messages(), isEmpty);
      outbox.send(sessionId, 'x', attachments: List.filled(3, photo));
      expect(messages().single.attachments, hasLength(3));
    });

    test('đổi danh sách sau khi gửi không ảnh hưởng tin', () {
      final attachments = [photo];
      outbox.send(sessionId, 'x', attachments: attachments);
      attachments.clear();
      expect(messages().single, holdsPhoto());
    });

    test(
      'gửi lại cùng client_id, cùng ảnh; giữ ảnh tới khi có tin thật',
      () async {
        outbox.send(sessionId, 'x', attachments: [photo]);
        await pumpEventQueue();
        await fail(0, const TimeoutFailure());
        expect(messages().single, holdsPhoto());

        final id = messages().single.clientId;
        outbox.retry(id);
        expect(messages().single, holdsPhoto());
        expect(messages().single.maybeDelivered, isTrue);
        await pumpEventQueue();
        expect([for (final c in server.sendCalls) c.clientId], [id, id]);
        expect(server.sentAttachments.last.single, same(photo));

        await succeed(1);
        expect(statuses(), [OutgoingStatus.sent]);
        expect(messages().single, holdsPhoto());
        outbox.reconcile(sessionId, [stored(id)]);
        expect(messages(), isEmpty);
      },
    );

    test(
      'bị từ chối (422) hoặc không tới khách: còn ảnh để soạn lại',
      () async {
        outbox.send(sessionId, 'x', attachments: [photo]);
        await pumpEventQueue();
        await fail(0, const ValidationFailure('Tệp không hợp lệ'));
        expect(statuses(), [OutgoingStatus.notSent]);
        expect(messages().single, holdsPhoto());
        expect(messages().single.failure, isA<ValidationFailure>());
        expect(messages().single.maybeDelivered, isFalse);

        outbox.retry(messages().single.clientId);
        await pumpEventQueue();
        await succeed(1, error: 'Kênh từ chối');
        expect(statuses(), [OutgoingStatus.undelivered]);
        expect(messages().single, holdsPhoto());
      },
    );

    test('hết phiên rồi vào lại: còn ảnh, không tự gửi', () async {
      outbox.send(sessionId, '', attachments: [photo]);
      await pumpEventQueue();
      auth.emit(const SignedOut(SignedOutReason.expired), newEpoch: true);
      auth.emit(SignedIn(testUser()), newEpoch: true);
      await pumpEventQueue();
      expect(statuses(), [OutgoingStatus.notSent]);
      expect(messages().single, holdsPhoto());
      expect(server.sendCalls, hasLength(1));

      outbox.retry(messages().single.clientId);
      await pumpEventQueue();
      expect(server.sentAttachments.last.single, same(photo));
    });

    group('tin không tới khách, đã gỡ khỏi hàng chờ', () {
      const refused = {'delivery_status': 'failed'};
      const expired = SignedOut(SignedOutReason.expired);

      /// Gửi một tin có ảnh, kênh từ chối, rồi server trả tin đó về.
      Future<String> undelivered() async {
        outbox.send(sessionId, 'x', attachments: [photo]);
        await pumpEventQueue();
        final id = messages().single.clientId;
        await succeed(0, error: 'Kênh từ chối');
        outbox.reconcile(sessionId, [stored(id, attributes: refused)]);
        expect(messages(), isEmpty);
        return id;
      }

      test('còn ảnh tới khi soạn lại', () async {
        final id = await undelivered();
        expect(outbox.attachmentsOf(id).single, same(photo));
        expect(outbox.unsentCount, 0);
        outbox.reconcile(sessionId, [stored(id, attributes: refused)]);
        expect(outbox.attachmentsOf(id).single, same(photo));
        outbox.discard(id);
        expect(outbox.attachmentsOf(id), isEmpty);
      });

      test('chỉ một phía báo không tới cũng giữ', () async {
        outbox.send(sessionId, 'x', attachments: [photo]);
        await pumpEventQueue();
        final id = messages().single.clientId;
        await succeed(0, error: 'Kênh từ chối');
        outbox.reconcile(sessionId, [stored(id)]);
        expect(outbox.attachmentsOf(id).single, same(photo));

        // Mất phản hồi, lượt tải sau mới biết là không tới.
        outbox.send(sessionId, 'y', attachments: [photo]);
        await pumpEventQueue();
        final lost = messages().single.clientId;
        await fail(1, const TimeoutFailure());
        outbox.reconcile(sessionId, [stored(lost, attributes: refused)]);
        expect(messages(), isEmpty);
        expect(outbox.attachmentsOf(lost).single, same(photo));
      });

      /// Gửi một tin có ảnh rồi server trả tin đó về, chưa báo lỗi, trong lúc
      /// lệnh gửi còn treo.
      Future<String> savedEarly() async {
        outbox.send(sessionId, 'x', attachments: [photo]);
        await pumpEventQueue();
        final id = messages().single.clientId;
        outbox.reconcile(sessionId, [stored(id)]);
        expect(messages(), isEmpty);
        expect(outbox.unsentCount, 0);
        return id;
      }

      test('gỡ lúc đang gửi, rồi kênh từ chối: còn ảnh', () async {
        final id = await savedEarly();
        await succeed(0, error: 'Kênh từ chối');
        expect(messages(), isEmpty);
        expect(outbox.attachmentsOf(id).single, same(photo));
      });

      test('gỡ lúc đang gửi, rồi gửi tốt: bỏ ảnh', () async {
        final id = await savedEarly();
        await succeed(0);
        expect(outbox.attachmentsOf(id), isEmpty);
      });

      test(
        'gỡ lúc đang gửi, mất phản hồi, poll sau báo lỗi: còn ảnh',
        () async {
          final id = await savedEarly();
          await fail(0, const TimeoutFailure());
          outbox.reconcile(sessionId, [stored(id)]);
          outbox.reconcile(sessionId, [stored(id, attributes: refused)]);
          expect(outbox.attachmentsOf(id).single, same(photo));
        },
      );

      test('poll đã báo lỗi thì phản hồi tốt về muộn không xóa ảnh', () async {
        final id = await savedEarly();
        outbox.reconcile(sessionId, [stored(id, attributes: refused)]);
        await succeed(0);
        expect(outbox.attachmentsOf(id).single, same(photo));
      });

      test('chưa rõ kết quả mới gỡ: tạm giữ ảnh', () async {
        outbox.send(sessionId, 'x', attachments: [photo]);
        await pumpEventQueue();
        final id = messages().single.clientId;
        await fail(0, const NetworkFailure());
        outbox.reconcile(sessionId, [stored(id)]);
        expect(messages(), isEmpty);
        outbox.reconcile(sessionId, [stored(id, attributes: refused)]);
        expect(outbox.attachmentsOf(id).single, same(photo));
      });

      test('đang tạm giữ mà bỏ tin hoặc đăng xuất: xóa', () async {
        final first = await savedEarly();
        outbox.discard(first);
        await succeed(0, error: 'Kênh từ chối');
        expect(outbox.attachmentsOf(first), isEmpty);

        final second = await savedEarly();
        auth.emit(const SignedOut(), newEpoch: true);
        auth.emit(SignedIn(testUser()), newEpoch: true);
        await succeed(1, error: 'Kênh từ chối');
        expect(outbox.attachmentsOf(second), isEmpty);
      });

      test('hết phiên khi đang tạm giữ: người đó vào lại vẫn còn', () async {
        final id = await savedEarly();
        auth.emit(expired, newEpoch: true);
        expect(outbox.attachmentsOf(id), isEmpty);
        auth.emit(SignedIn(testUser()), newEpoch: true);
        await succeed(0);
        expect(outbox.attachmentsOf(id).single, same(photo));
      });

      test('chỉ giữ ảnh của 10 tin gần nhất, tính cả tạm giữ', () async {
        final ids = <String>[];
        for (var i = 0; i < 12; i++) {
          outbox.send(sessionId, '$i', attachments: [photo]);
          await pumpEventQueue();
          final id = messages().single.clientId;
          ids.add(id);
          if (i.isEven) await succeed(i, error: 'Kênh từ chối');
          if (i.isOdd) await fail(i);
          outbox.reconcile(sessionId, [stored(id)]);
        }
        expect(
          [for (final id in ids) outbox.attachmentsOf(id).length],
          [0, 0, ...List.filled(10, 1)],
        );
      });

      test('tin đã tới khách thì không giữ', () async {
        outbox.send(sessionId, 'x', attachments: [photo]);
        await pumpEventQueue();
        final id = messages().single.clientId;
        await succeed(0);
        expect(outbox.attachmentsOf(id).single, same(photo));
        outbox.reconcile(sessionId, [stored(id)]);
        expect(outbox.attachmentsOf(id), isEmpty);
        expect(outbox.attachmentsOf('khong-co'), isEmpty);
      });

      test('hết phiên: giữ cho đúng người, kể cả hai lần', () async {
        final id = await undelivered();
        outbox.send(sessionId, 'y', attachments: [photo]);
        await pumpEventQueue();
        final waiting = messages().single.clientId;
        await succeed(1, error: 'Kênh từ chối');
        for (var i = 0; i < 2; i++) {
          auth.emit(expired, newEpoch: true);
          expect(outbox.attachmentsOf(id), isEmpty);
          expect(outbox.attachmentsOf(waiting), isEmpty);
          auth.emit(SignedIn(testUser()), newEpoch: true);
          expect(outbox.attachmentsOf(id).single, same(photo));
          expect(outbox.attachmentsOf(waiting).single, same(photo));
        }
        expect(messages(), isEmpty);
      });

      test('đăng xuất hoặc người khác vào: xóa hẳn', () async {
        final id = await undelivered();
        auth.emit(expired, newEpoch: true);
        auth.emit(SignedIn(testUser(id: 'nguoi-khac')), newEpoch: true);
        expect(outbox.attachmentsOf(id), isEmpty);
        auth.emit(expired, newEpoch: true);
        auth.emit(SignedIn(testUser()), newEpoch: true);
        expect(outbox.attachmentsOf(id), isEmpty);
      });

      test('đăng xuất rồi chính người đó vào lại: đã xóa', () async {
        final id = await undelivered();
        auth.emit(const SignedOut(), newEpoch: true);
        auth.emit(SignedIn(testUser()), newEpoch: true);
        expect(outbox.attachmentsOf(id), isEmpty);
      });
    });
  });

  group('tách tệp và chữ', () {
    final file = OutgoingAttachment(
      bytes: Uint8List.fromList([1]),
      filename: 'bao-gia.pdf',
      contentType: 'application/pdf',
    );
    const refused = {'delivery_status': 'failed'};

    void sendPair() =>
        outbox.send(sessionId, 'Chào', attachments: [file], textApart: true);

    test('tệp đi trước, xong mới tới chữ; mỗi tin một mã', () async {
      sendPair();
      expect(statuses(), [OutgoingStatus.sending, OutgoingStatus.sending]);
      expect([for (final m in messages()) m.text], ['', 'Chào']);
      await pumpEventQueue();
      expect(sentTexts(), ['']);
      expect(server.sentAttachments.single.single, same(file));
      await succeed(0);
      expect(sentTexts(), ['', 'Chào']);
      expect(server.sentAttachments.last, isEmpty);
      await succeed(1);
      expect(statuses(), [OutgoingStatus.sent, OutgoingStatus.sent]);
      expect({for (final c in server.sendCalls) c.clientId}, hasLength(2));
    });

    test('chỉ tệp, chỉ chữ, hoặc kênh không tách: một tin', () async {
      outbox
        ..send(sessionId, ' ', attachments: [file], textApart: true)
        ..send(sessionId, 'x', textApart: true)
        ..send(sessionId, 'y', attachments: [file]);
      expect(
        [for (final m in messages()) (m.text, m.attachments.length)],
        [('', 1), ('x', 0), ('y', 1)],
      );
    });

    for (final (name, breakFile) in [
      ('mất mạng', () => fail(0)),
      ('422', () => fail(0, const ValidationFailure())),
      ('kênh từ chối', () => succeed(0, error: 'Kênh từ chối')),
    ]) {
      test('tệp hỏng ($name): chữ dừng lại, chưa gửi lần nào', () async {
        sendPair();
        outbox.send(sessionId, 'tin sau');
        await pumpEventQueue();
        await breakFile();
        expect(sentTexts(), ['', 'tin sau']);
        final text = messages()[1];
        expect(text.isHeldBack, isTrue);
        expect(text.maybeDelivered, isFalse);
        expect(messages().first.isHeldBack, isFalse);
      });
    }

    for (final onText in [false, true]) {
      test('gửi lại từ tin ${onText ? 'chữ' : 'tệp'}: cả hai đi lại đúng '
          'thứ tự, cùng mã', () async {
        sendPair();
        await pumpEventQueue();
        await fail(0);
        final ids = [for (final m in messages()) m.clientId];
        outbox.retry(ids[onText ? 1 : 0]);
        expect(statuses(), [OutgoingStatus.sending, OutgoingStatus.sending]);
        await pumpEventQueue();
        expect(sentTexts(), ['', '']);
        await fail(1);
        expect(messages().last.isHeldBack, isTrue);
        outbox.retry(ids[onText ? 1 : 0]);
        await pumpEventQueue();
        await succeed(2);
        await succeed(3);
        expect(
          [for (final c in server.sendCalls) c.clientId],
          [ids[0], ids[0], ids[0], ids[1]],
        );
        expect(statuses(), [OutgoingStatus.sent, OutgoingStatus.sent]);
      });
    }

    test('tệp không gửi lại được nữa: chữ đi một mình khi bấm', () async {
      for (final undelivered in [false, true]) {
        sendPair();
        await pumpEventQueue();
        final index = replies.length - 1;
        undelivered
            ? await succeed(index, error: 'Kênh từ chối')
            : await fail(index, const ValidationFailure());
        final [first, second] = messages();
        outbox.retry(second.clientId);
        await pumpEventQueue();
        expect(server.sendCalls.last.clientId, second.clientId);
        await succeed(index + 1);
        expect(statuses().last, OutgoingStatus.sent);
        outbox
          ..discard(first.clientId)
          ..discard(second.clientId);
      }
    });

    test('bỏ tin tệp rồi vẫn gửi được chữ', () async {
      sendPair();
      await pumpEventQueue();
      await fail(0);
      outbox.discard(messages().first.clientId);
      outbox.retry(messages().single.clientId);
      await pumpEventQueue();
      await succeed(1);
      expect(statuses(), [OutgoingStatus.sent]);
    });

    test('chữ hỏng thì gửi lại riêng chữ, tệp không đi lần hai', () async {
      sendPair();
      await pumpEventQueue();
      await succeed(0);
      await fail(1);
      expect(messages().last.isHeldBack, isFalse);
      outbox.retry(messages().last.clientId);
      await pumpEventQueue();
      expect(sentTexts(), ['', 'Chào', 'Chào']);
    });

    test('làm mới gỡ tin tệp lúc đang gửi: chữ theo kết quả thật', () async {
      for (final (attributes, error, held) in [
        (const <String, Object?>{}, null, false),
        (const <String, Object?>{}, 'Kênh từ chối', true),
        (refused, null, true),
      ]) {
        sendPair();
        await pumpEventQueue();
        final [first, second] = messages();
        outbox.reconcile(sessionId, [
          stored(first.clientId, attributes: attributes),
        ]);
        await succeed(replies.length - 1, error: error);
        expect(messages().single.isHeldBack, held);
        if (!held) await succeed(replies.length - 1);
        outbox.discard(second.clientId);
      }
    });

    test('hết phiên giữa chừng: vào lại gửi lại vẫn đúng thứ tự', () async {
      sendPair();
      await pumpEventQueue();
      auth.emit(const SignedOut(SignedOutReason.expired), newEpoch: true);
      auth.emit(SignedIn(testUser()), newEpoch: true);
      await pumpEventQueue();
      expect(statuses(), [OutgoingStatus.notSent, OutgoingStatus.notSent]);
      expect(server.sendCalls, hasLength(1));
      outbox.retry(messages().last.clientId);
      await pumpEventQueue();
      await succeed(1);
      await succeed(2);
      expect(sentTexts(), ['', '', 'Chào']);
    });

    test('còn hai tin chưa gửi thì đếm đủ hai', () async {
      sendPair();
      await pumpEventQueue();
      await fail(0);
      expect(outbox.unsentCount, 2);
    });
  });

  test('sau dispose thì im lặng', () async {
    outbox
      ..send(sessionId, 'a')
      ..send(sessionId, 'b');
    await pumpEventQueue();
    final id = messages().first.clientId;
    notified = 0;
    outbox.dispose();
    await succeed(0);
    auth.emit(const SignedOut(), newEpoch: true);
    outbox
      ..send(sessionId, 'c')
      ..retry(id)
      ..discard(id)
      ..reconcile(sessionId, [stored(id)]);
    await pumpEventQueue();
    expect(notified, 0);
    expect(sentTexts(), ['a']);
  });
}
