import 'dart:async';

import 'package:chatbot_mutiple_mobile/core/failure.dart';
import 'package:chatbot_mutiple_mobile/data/memory_outbox.dart';
import 'package:chatbot_mutiple_mobile/models/message.dart';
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

    test('làm mới quyền thì giữ nguyên', () {
      outbox.send(sessionId, 'a');
      auth.emit(SignedIn(testUser(permissions: manageAll)));
      expect(messages(), hasLength(1));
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
