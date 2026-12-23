import 'dart:async';

import 'package:chatbot_mutiple_mobile/core/failure.dart';
import 'package:chatbot_mutiple_mobile/data/memory_zalo_outbox.dart';
import 'package:chatbot_mutiple_mobile/models/zalo.dart';
import 'package:chatbot_mutiple_mobile/repositories/auth_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_clock.dart';
import '../support/fake_zalo.dart';
import '../support/fakes.dart';
import '../support/fixtures.dart';

const _expired = SignedOut(SignedOutReason.expired);
const _text = 'Dạ còn phòng ạ';

void main() {
  late FakeAuthRepository auth;
  late FakeZaloRepository server;
  late MemoryZaloOutbox outbox;
  late List<Completer<ZaloCommand>> replies;

  setUp(() {
    auth = FakeAuthRepository.signedIn();
    server = FakeZaloRepository();
    replies = [];
    server.onSend = (_) {
      replies.add(Completer());
      return replies.last.future;
    };
    outbox = MemoryZaloOutbox(
      repository: server,
      auth: auth,
      clock: FakeClock(),
    );
  });

  List<ZaloOutgoing> all() => outbox.messagesFor(sessionId);
  ZaloOutgoing only() => all().single;
  void send([String text = _text, Set<String> known = const {}]) =>
      outbox.send(sessionId, text, knownCommandIds: known);
  Future<void> fail([Object error = const NetworkFailure()]) async {
    await pumpEventQueue();
    replies.last.completeError(error);
    await pumpEventQueue();
  }

  Future<void> accept([
    String id = 'lenh-1',
    ZaloSendStatus status = ZaloSendStatus.pending,
  ]) async {
    await pumpEventQueue();
    replies.last.complete(ZaloCommand(commandId: id, status: status));
    await pumpEventQueue();
  }

  void reconcile({
    List<ZaloSend> sends = const [],
    Set<String> settled = const {},
  }) => outbox.reconcile(
    sessionId,
    sends: sends,
    messages: const [],
    settled: settled,
  );

  test('client_id khác nhau, tối đa 64 ký tự, gửi lần lượt', () async {
    send('một');
    send('hai');
    await pumpEventQueue();
    expect(server.sendCalls.map((c) => c.text), ['một']);
    await accept('a');
    expect(server.sendCalls.map((c) => c.text), ['một', 'hai']);
    final ids = {for (final call in server.sendCalls) call.clientId};
    expect(ids, hasLength(2));
    expect(ids.every((id) => id.isNotEmpty && id.length <= 64), isTrue);
  });

  test('server nhận: giữ tới khi thấy trong trạng thái', () async {
    send();
    expect(outbox.unsentCount, 1);
    await accept();
    expect(only().status, ZaloOutgoingStatus.accepted);
    expect(outbox.unsentCount, 0);
    expect(outbox.isMine('lenh-1'), isTrue);
    reconcile();
    expect(all(), hasLength(1), reason: 'không biến mất giữa hai lượt');
    reconcile(sends: [zaloSend('lenh-1')]);
    expect(all(), isEmpty);
  });

  final unclear = <Object>[
    const NetworkFailure(),
    const TimeoutFailure(),
    const ServerFailure(502),
    const UnexpectedResponseFailure(),
    StateError('lạ'),
  ];
  for (final error in unclear) {
    test('${error.runtimeType}: gửi lại đúng client_id cũ', () async {
      send();
      await fail(error);
      expect(only().outcomeUnknown, isTrue);
      outbox
        ..retry(only().clientId)
        ..retry(only().clientId);
      await pumpEventQueue();
      expect(server.sendCalls, hasLength(2), reason: 'bấm đúp');
      expect(server.sendCalls.map((c) => c.clientId).toSet(), hasLength(1));
      await accept();
      expect(only().status, ZaloOutgoingStatus.accepted);
    });
  }

  test('từng chưa rõ rồi mới bị từ chối: vẫn là chưa rõ', () async {
    send();
    await fail();
    outbox.retry(only().clientId);
    await fail(const ForbiddenFailure());
    expect(only().outcomeUnknown, isTrue);
  });

  test('bị từ chối ngay: chắc chắn chưa gửi', () async {
    send();
    await fail(const ConflictFailure());
    expect(only().outcomeUnknown, isFalse);
  });

  test('không tự gửi lại', () async {
    send();
    await fail();
    reconcile(settled: {only().clientId});
    await pumpEventQueue();
    expect(server.sendCalls, hasLength(1));
  });

  group('đối chiếu khi mất phản hồi', () {
    test('thấy đúng một lệnh mới cùng chữ: coi là đã nhận', () async {
      send();
      await fail();
      reconcile(sends: [zaloSend('lenh-1', text: ' $_text\r\n')]);
      expect(all(), isEmpty);
      expect(outbox.isMine('lenh-1'), isTrue);
    });

    test('tin đã vào khung hội thoại cũng tính', () async {
      send();
      await fail();
      outbox.reconcile(
        sessionId,
        sends: const [],
        messages: [zaloMessage('lenh-1')],
      );
      expect(all(), isEmpty);
    });

    test('lệnh đã biết hoặc của AI: không nhận nhầm', () async {
      send(_text, {'cu'});
      await fail();
      reconcile(
        sends: [zaloSend('cu'), zaloSend('ai', fromAi: true)],
        settled: {only().clientId},
      );
      expect(only().checked, isTrue);
    });

    test(
      'server có lệnh lạ khác chữ: không nhận, cũng không kết luận chưa gửi',
      () async {
        send();
        await fail();
        for (final other in [
          zaloSend('khac', text: 'khác'),
          zaloSend('anh', imageCount: 1),
        ]) {
          reconcile(sends: [other], settled: {only().clientId});
          expect(only().checked, isFalse);
        }
      },
    );

    test('hai lệnh cùng chữ, hoặc hai tin cùng chữ: để người quyết', () async {
      send();
      await fail();
      final id = only().clientId;
      reconcile(sends: [zaloSend('a'), zaloSend('b')], settled: {id});
      expect(only().checked, isFalse);
      send();
      await fail();
      reconcile(sends: [zaloSend('a')]);
      expect(all(), hasLength(2));
    });

    test('lệnh đã là của tin khác thì không nhận', () async {
      send();
      await fail();
      send();
      await accept('b');
      reconcile(sends: [zaloSend('b')]);
      expect(only().status, ZaloOutgoingStatus.notSent);
    });

    test('lỗi sau khi hỏi trạng thái: chưa kết luận gì', () async {
      send();
      await fail();
      reconcile();
      expect(only().checked, isFalse);
      reconcile(settled: {only().clientId});
      expect(only().checked, isTrue);
      outbox.retry(only().clientId);
      expect(only().checked, isFalse);
    });
  });

  group('phiên', () {
    test('hết phiên lúc đang gửi: cất lại, đúng người thì hiện', () async {
      send();
      await pumpEventQueue();
      final id = only().clientId;
      auth.emit(_expired, newEpoch: true);
      expect(all(), isEmpty);
      expect(outbox.unsentCount, 0);
      replies.single.complete(
        const ZaloCommand(commandId: 'x', status: ZaloSendStatus.sent),
      );
      await pumpEventQueue();
      auth.emit(SignedIn(testUser()), newEpoch: true);
      expect(only().clientId, id);
      expect(only().outcomeUnknown, isTrue);
      await pumpEventQueue();
      expect(server.sendCalls, hasLength(1), reason: 'không tự gửi');
      outbox.retry(id);
      await pumpEventQueue();
      expect(server.sendCalls.last.clientId, id);
    });

    test('người khác đăng nhập hoặc đăng xuất: xóa sạch', () async {
      for (final states in <List<SessionState>>[
        [_expired, SignedIn(testUser(id: colleagueId))],
        [SignedIn(testUser(id: colleagueId))],
        [const SignedOut(SignedOutReason.signedOut), SignedIn(testUser())],
      ]) {
        auth.emit(SignedIn(testUser()), newEpoch: true);
        send();
        await accept('mine');
        send('chưa gửi');
        await fail();
        for (final state in states) {
          auth.emit(state, newEpoch: true);
        }
        expect(all(), isEmpty);
        expect(outbox.isMine('mine'), isFalse);
        auth
          ..emit(_expired, newEpoch: true)
          ..emit(SignedIn(testUser()), newEpoch: true);
        expect(all(), isEmpty);
      }
    });
  });

  test('bỏ tin và dispose lúc đang gửi: kết quả muộn không thêm lại', () async {
    send();
    await pumpEventQueue();
    outbox.discard(only().clientId);
    await accept();
    expect(all(), isEmpty);
    send();
    await pumpEventQueue();
    outbox.dispose();
    replies.last.completeError(const NetworkFailure());
    await pumpEventQueue();
    expect(all(), isEmpty);
  });
}
