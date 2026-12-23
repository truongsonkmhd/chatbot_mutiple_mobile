import 'dart:async';

import 'package:chatbot_mutiple_mobile/app/strings.dart';
import 'package:chatbot_mutiple_mobile/app/zalo_strings.dart';
import 'package:chatbot_mutiple_mobile/core/failure.dart';
import 'package:chatbot_mutiple_mobile/data/memory_zalo_outbox.dart';
import 'package:chatbot_mutiple_mobile/models/conversation.dart';
import 'package:chatbot_mutiple_mobile/models/message.dart';
import 'package:chatbot_mutiple_mobile/models/zalo.dart';
import 'package:chatbot_mutiple_mobile/repositories/auth_repository.dart';
import 'package:chatbot_mutiple_mobile/repositories/zalo_repository.dart';
import 'package:chatbot_mutiple_mobile/ui/conversation/conversation_view_model.dart';
import 'package:chatbot_mutiple_mobile/ui/conversation/zalo_thread_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_clock.dart';
import '../../support/fake_zalo.dart';
import '../../support/fakes.dart';
import '../../support/fixtures.dart';

const _poll = ConversationViewModel.pollInterval;

void main() {
  late FakeAuthRepository auth;
  late FakeZaloRepository server;
  late FakeConversationRepository conversations;
  late FakeOutbox common;
  late MemoryZaloOutbox outbox;
  late FakeClock clock;
  late ConversationViewModel viewModel;

  ConversationDetail detail({
    String? userId = myUserId,
    List<Message> messages = const [],
    ConversationStatus status = ConversationStatus.open,
  }) => testDetail(
    channel: 'zalo_personal',
    userId: userId,
    messages: messages,
    status: status,
  );

  ConversationViewModel create() => ConversationViewModel(
    sessionId: sessionId,
    auth: auth,
    conversations: conversations,
    outbox: common,
    clock: clock,
    zalo: ZaloChannel(repository: server, outbox: outbox),
  );

  setUp(() {
    auth = FakeAuthRepository.signedIn();
    server = FakeZaloRepository();
    conversations = FakeConversationRepository(detail());
    common = FakeOutbox();
    clock = FakeClock();
    outbox = MemoryZaloOutbox(repository: server, auth: auth, clock: clock);
    viewModel = create();
  });

  Future<ZaloThreadController> start() async {
    viewModel.start();
    await pumpEventQueue();
    return viewModel.zalo!;
  }

  Future<void> tick([Duration by = _poll]) async {
    await clock.elapse(by);
    await pumpEventQueue();
  }

  group('trạng thái kênh', () {
    test('chưa tải được thì khoá, tải xong thì mở', () async {
      final first = Completer<ZaloState>();
      server.onFetch = () => first.future;
      final zalo = await start();
      expect(zalo.lockReason, ZaloStrings.loading);
      expect(viewModel.sendZalo('Chào'), isFalse);
      first.complete(zaloState());
      await pumpEventQueue();
      expect(zalo.lockReason, isNull);
      expect(viewModel.sendZalo('Chào'), isTrue);
    });

    test('mỗi lý do chặn có câu riêng; mã lạ có câu chung', () async {
      final zalo = await start();
      final seen = <String?>{};
      for (final code in [
        'connection_inactive',
        'session_lost',
        'mode_off',
        'thread_not_allowed',
        'chat_closed',
        'not_the_holder',
        'ma_la',
      ]) {
        server.state = zaloState(blocked: code);
        await tick();
        expect(zalo.canSend, isFalse);
        expect(zalo.lockReason, isNot(contains(code)));
        seen.add(zalo.lockReason);
      }
      expect(seen, hasLength(7));
    });

    test('404: cả hội thoại chỉ xem, bật lại kênh thì dùng tiếp', () async {
      server.onFetch = () async => throw const NotFoundFailure();
      final zalo = await start();
      expect(zalo.access, ZaloAccess.off);
      expect(viewModel.actions.reply, isFalse);
      expect(viewModel.channelNote, ZaloStrings.off);
      expect(viewModel.detail, isNotNull);
      server.onFetch = () async => zaloState();
      await tick();
      expect(viewModel.actions.reply, isTrue);
    });

    test('403: chỉ xem', () async {
      server.onFetch = () async => throw const ForbiddenFailure();
      final zalo = await start();
      expect(zalo.access, ZaloAccess.forbidden);
      expect(viewModel.channelNote, AppStrings.bannerViewOnly);
    });

    for (final error in <AppFailure>[
      const NetworkFailure(),
      const TimeoutFailure(),
      const ServerFailure(500),
      const UnexpectedResponseFailure(),
    ]) {
      test('${error.runtimeType}: khoá ô soạn, không mất quyền giữ', () async {
        final zalo = await start();
        server.onFetch = () async => throw error;
        await tick();
        expect(zalo.lockReason, ZaloStrings.loadFailed);
        expect(viewModel.actions.reply, isTrue);
        expect(viewModel.sendZalo('Chào'), isFalse);
        expect(zalo.drafts, isEmpty);
      });
    }

    test('không có quyền trả lời: không hỏi trạng thái', () async {
      auth = FakeAuthRepository.signedIn(permissions: viewOnly);
      viewModel = create();
      await start();
      await tick();
      expect(server.fetches, 0);
      expect(viewModel.channelNote, AppStrings.bannerViewOnly);
    });

    test('kênh khác: không hỏi trạng thái Zalo', () async {
      conversations.detail = testDetail(userId: myUserId);
      viewModel.start();
      await pumpEventQueue();
      await tick();
      expect(server.fetches, 0);
      expect(viewModel.zalo, isNull);
    });

    test('5 giây một lượt, dừng khi ẩn, hiện lại tải ngay', () async {
      await start();
      expect(server.fetches, 1);
      await tick();
      expect(server.fetches, 2);
      viewModel.hide();
      await tick(const Duration(minutes: 1));
      expect(server.fetches, 2);
      viewModel.show();
      await pumpEventQueue();
      expect(server.fetches, 3);
      viewModel.dispose();
      await tick();
      expect(server.fetches, 3);
      expect(clock.activeTimers, 0);
    });
  });

  group('gửi', () {
    test('không bao giờ dùng đường gửi chung', () async {
      await start();
      expect(viewModel.send('Chào'), isFalse);
      expect(viewModel.sendZalo(' Chào '), isTrue);
      await pumpEventQueue();
      expect(common.sent, isEmpty);
      expect(conversations.sendCalls, isEmpty);
      expect(server.sendCalls.single.text, 'Chào');
    });

    test('rỗng, quá dài, không giữ: không gửi', () async {
      await start();
      expect(viewModel.sendZalo('  '), isFalse);
      expect(viewModel.sendZalo('a' * 20001), isFalse);
      conversations.detail = detail(userId: null);
      viewModel.reload();
      await pumpEventQueue();
      expect(viewModel.sendZalo('Chào'), isFalse);
      expect(server.sendCalls, isEmpty);
    });

    for (final status in ZaloSendStatus.values) {
      test('${status.name}: hiện đúng một lần qua mọi lượt tải', () async {
        final zalo = await start();
        server.onSend = (_) async =>
            ZaloCommand(commandId: 'x', status: status);
        viewModel.sendZalo('Chào');
        expect(zalo.outgoing, hasLength(1));
        expect(viewModel.blockedReason(ThreadAction.close), isNotNull);
        await pumpEventQueue();
        expect(zalo.outgoing.single.command?.status, status);
        expect(viewModel.blockedReason(ThreadAction.close), isNull);
        // Lượt tải bắt đầu trước khi gửi, chưa có lệnh.
        await tick();
        expect(zalo.outgoing.length + zalo.sends.length, 1);
        server.state = zaloState(
          sends: [
            zaloSend(
              'x',
              status: status,
              text: 'Chào',
              chatMessageId: status == ZaloSendStatus.sent ? 500 : null,
            ),
          ],
        );
        await tick();
        expect(zalo.outgoing, isEmpty);
        expect(zalo.sends.single.commandId, 'x');
        expect(zalo.isMine('x'), isTrue);
        expect(zalo.waitingCount, status.isWaiting ? 1 : 0);
        conversations.detail = detail(messages: [zaloMessage('x')]);
        await tick();
        expect(zalo.sends, isEmpty, reason: 'đã là tin trong hội thoại');
      });
    }

    test('tin vào hội thoại trước khi trạng thái kịp biết', () async {
      final zalo = await start();
      server.onSend = (_) async =>
          const ZaloCommand(commandId: 'x', status: ZaloSendStatus.pending);
      viewModel.sendZalo('Chào');
      await pumpEventQueue();
      conversations.detail = detail(messages: [zaloMessage('x', text: 'Chào')]);
      await tick();
      expect(zalo.outgoing, isEmpty);
      expect(zalo.sends, isEmpty);
    });

    test('phản hồi còn bay mà trạng thái đã thấy lệnh: hiện một', () async {
      final zalo = await start();
      final reply = Completer<ZaloCommand>();
      server.onSend = (_) => reply.future;
      viewModel.sendZalo('Chào');
      server.state = zaloState(sends: [zaloSend('x', text: 'Chào')]);
      await tick();
      expect(zalo.outgoing, hasLength(1));
      expect(zalo.sends, isEmpty);
      conversations.detail = detail(messages: [zaloMessage('x', text: 'Chào')]);
      await tick();
      expect(zalo.outgoing, isEmpty);
      reply.complete(
        const ZaloCommand(commandId: 'x', status: ZaloSendStatus.sent),
      );
      await pumpEventQueue();
      await tick();
      expect(zalo.outgoing, isEmpty);
      expect(zalo.sends, isEmpty);
    });

    test('tin của lần trò chuyện trước không hiện lại', () async {
      server.state = zaloState(
        sends: [
          zaloSend(
            'cu',
            chatMessageId: 1,
            createdAt: DateTime.utc(2025, 12, 31),
          ),
        ],
      );
      expect((await start()).sends, isEmpty);
    });

    test('quá giờ: đọc lại ngay, rồi gửi lại đúng client_id', () async {
      final zalo = await start();
      server.onSend = (_) async => throw const TimeoutFailure();
      viewModel.sendZalo('Chào');
      final fetches = server.fetches;
      await pumpEventQueue();
      expect(server.fetches, fetches + 1);
      expect(zalo.outgoing.single.checked, isTrue);
      expect(server.sendCalls, hasLength(1), reason: 'không tự gửi lại');
      server.onSend = (_) async =>
          const ZaloCommand(commandId: 'x', status: ZaloSendStatus.sent);
      zalo.resend(zalo.outgoing.single);
      await pumpEventQueue();
      expect(server.sendCalls.map((c) => c.clientId).toSet(), hasLength(1));
      expect(zalo.outgoing.single.status, ZaloOutgoingStatus.accepted);
    });

    test('quá giờ nhưng server đã nhận: thành tin của mình', () async {
      final zalo = await start();
      server.onSend = (_) async {
        server.state = zaloState(sends: [zaloSend('x', text: 'Chào')]);
        throw const TimeoutFailure();
      };
      viewModel.sendZalo('Chào');
      await pumpEventQueue();
      expect(zalo.outgoing, isEmpty);
      expect(zalo.sends.single.commandId, 'x');
      expect(zalo.isMine('x'), isTrue);
    });

    test('danh sách lệnh không đủ: không kết luận là chưa gửi', () async {
      final zalo = await start();
      server
        ..state = zaloState(complete: false)
        ..onSend = (_) async => throw const NetworkFailure();
      viewModel.sendZalo('Chào');
      await pumpEventQueue();
      expect(zalo.outgoing.single.checked, isFalse);
    });

    test('ô khoá thì không gửi lại được', () async {
      final zalo = await start();
      server.onSend = (_) async => throw const NetworkFailure();
      viewModel.sendZalo('Chào');
      await pumpEventQueue();
      server.state = zaloState(blocked: 'mode_off');
      await tick();
      zalo.resend(zalo.outgoing.single);
      await pumpEventQueue();
      expect(server.sendCalls, hasLength(1));
      expect(viewModel.blockedReason(ThreadAction.release), isNotNull);
      zalo.discard(zalo.outgoing.single);
      expect(viewModel.blockedReason(ThreadAction.release), isNull);
    });

    test('rời màn: tin vẫn gửi, mở lại vẫn thấy', () async {
      final reply = Completer<ZaloCommand>();
      server.onSend = (_) => reply.future;
      await start();
      viewModel.sendZalo('Chào');
      await pumpEventQueue();
      viewModel.dispose();
      reply.completeError(const NetworkFailure());
      await pumpEventQueue();
      expect(outbox.unsentCount, 1);
      viewModel = create();
      expect((await start()).outgoing.single.text, 'Chào');
    });

    test('đổi người: người sau không thấy tin của người trước', () async {
      final zalo = await start();
      server.onSend = (_) async => throw const NetworkFailure();
      viewModel.sendZalo('Chào');
      await pumpEventQueue();
      auth.emit(const SignedOut(SignedOutReason.expired), newEpoch: true);
      expect(zalo.outgoing, isEmpty);
      auth.emit(SignedIn(testUser(id: colleagueId)), newEpoch: true);
      expect(zalo.outgoing, isEmpty);
      expect(outbox.unsentCount, 0);
    });
  });

  group('nháp', () {
    setUp(() {
      conversations.detail = detail(userId: null);
      server.state = zaloState(drafts: [zaloDraft()]);
    });

    Future<String?> approve() async {
      final zalo = await start();
      return zalo.approve(zalo.drafts.single);
    }

    for (final (status, text) in [
      (ZaloSendStatus.sent, ZaloStrings.approved),
      (ZaloSendStatus.pending, ZaloStrings.queued),
      (ZaloSendStatus.sending, ZaloStrings.queued),
      (ZaloSendStatus.failed, ZaloStrings.approvedNotSent),
      (ZaloSendStatus.cancelled, ZaloStrings.approvedNotSent),
      (ZaloSendStatus.unknown, ZaloStrings.approvedUnknown),
    ]) {
      test('duyệt, kết quả ${status.name}', () async {
        server.onApprove = (id) async =>
            ZaloCommand(commandId: 'd', status: status, draftId: id);
        expect(await approve(), text);
        expect(server.approveCalls, [
          (id: 'nhap-1', text: 'Dạ bên em còn phòng ạ'),
        ]);
      });
    }

    test('nháp đổi trong lúc xem: không gửi bản mới', () async {
      final zalo = await start();
      final shown = zalo.drafts.single;
      for (final changed in [zaloDraft(text: 'Khác'), zaloDraft(revision: 4)]) {
        server.state = zaloState(drafts: [changed]);
        expect(await zalo.approve(shown), ZaloStrings.draftChanged);
      }
      server.state = zaloState();
      expect(await zalo.approve(shown), ZaloStrings.draftGone);
      server.state = zaloState(blocked: 'mode_off', drafts: [shown]);
      expect(await zalo.approve(shown), ZaloStrings.blocked('mode_off'));
      expect(server.approveCalls, isEmpty);
    });

    test('không đọc lại được trước khi duyệt: không gửi', () async {
      final zalo = await start();
      final shown = zalo.drafts.single;
      server.onFetch = () async => throw const NetworkFailure();
      expect(await zalo.approve(shown), ZaloStrings.actionFailed);
      expect(server.approveCalls, isEmpty);
    });

    for (final (error, text) in <(AppFailure, String)>[
      (const ConflictFailure(), ZaloStrings.draftGone),
      (const NotFoundFailure(), ZaloStrings.draftGone),
      (const ForbiddenFailure(), AppStrings.errorNotHolder),
      (const ValidationFailure(), AppStrings.errorMessageRejected),
      (const RateLimitedFailure(), ZaloStrings.actionFailed),
      (const NetworkFailure(), ZaloStrings.approveUnsure),
      (const TimeoutFailure(), ZaloStrings.approveUnsure),
      (const ServerFailure(500), ZaloStrings.approveUnsure),
    ]) {
      test('duyệt lỗi ${error.runtimeType}: gọi một lần, tải lại', () async {
        server.onApprove = (_) async => throw error;
        expect(await approve(), text);
        await pumpEventQueue();
        expect(server.approveCalls, hasLength(1));
        expect(server.fetches, greaterThanOrEqualTo(3));
      });
    }

    test('mất phản hồi nhưng đã gửi: nhận ra nhờ draft_id', () async {
      server.onApprove = (id) async {
        server.state = zaloState(
          sends: [zaloSend('d', draftId: id, fromAi: true)],
        );
        throw const NetworkFailure();
      };
      expect(await approve(), ZaloStrings.approved);
      expect(server.approveCalls, hasLength(1));
    });

    test('bấm đúp, hoặc bỏ nháp lúc đang duyệt: chỉ một lệnh', () async {
      final zalo = await start();
      final draft = zalo.drafts.single;
      final first = zalo.approve(draft);
      expect(zalo.workingDraft, draft.id);
      expect(await zalo.approve(draft), isNull);
      expect(await zalo.discardDraft(draft), isNull);
      await first;
      expect(zalo.workingDraft, isNull);
      expect(server.approveCalls, hasLength(1));
      expect(server.discardCalls, isEmpty);
    });

    test('lượt tải cũ về muộn không trả lại nháp đã duyệt', () async {
      final zalo = await start();
      final stale = Completer<ZaloState>();
      final old = server.state;
      server.onFetch = () => stale.future;
      await tick();
      server.onFetch = () async => server.state;
      server.onApprove = (id) async {
        server.state = zaloState(sends: [zaloSend('d', draftId: id)]);
        return ZaloCommand(
          commandId: 'd',
          status: ZaloSendStatus.sent,
          draftId: id,
        );
      };
      await zalo.approve(zalo.drafts.single);
      stale.complete(old);
      await pumpEventQueue();
      expect(zalo.drafts, isEmpty);
      expect(zalo.sends, hasLength(1));
    });

    test('đăng xuất lúc đang đọc lại: không duyệt', () async {
      final zalo = await start();
      final draft = zalo.drafts.single;
      final again = Completer<ZaloState>();
      server.onFetch = () => again.future;
      final result = zalo.approve(draft);
      auth.emit(const SignedOut(SignedOutReason.signedOut), newEpoch: true);
      again.complete(zaloState(drafts: [draft]));
      expect(await result, isNull);
      expect(server.approveCalls, isEmpty);
    });

    test('bỏ nháp', () async {
      final zalo = await start();
      server.onDiscard = (_) async => server.state = zaloState();
      expect(
        await zalo.discardDraft(zalo.drafts.single),
        ZaloStrings.draftDiscarded,
      );
      await pumpEventQueue();
      expect(zalo.drafts, isEmpty);
    });

    test('ai được duyệt: chưa ai giữ, chưa đóng', () async {
      await start();
      expect(viewModel.canHandleDrafts, isTrue);
      for (final other in [
        detail(userId: colleagueId),
        detail(userId: null, status: ConversationStatus.closed),
      ]) {
        conversations.detail = other;
        await tick();
        expect(viewModel.canHandleDrafts, isFalse);
      }
    });
  });
}
