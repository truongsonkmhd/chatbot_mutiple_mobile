import 'dart:async';
import 'dart:typed_data';

import 'package:chatbot_mutiple_mobile/app/strings.dart';
import 'package:chatbot_mutiple_mobile/core/failure.dart';
import 'package:chatbot_mutiple_mobile/models/conversation.dart';
import 'package:chatbot_mutiple_mobile/models/message.dart';
import 'package:chatbot_mutiple_mobile/models/outgoing_attachment.dart';
import 'package:chatbot_mutiple_mobile/models/outgoing_message.dart';
import 'package:chatbot_mutiple_mobile/models/user.dart';
import 'package:chatbot_mutiple_mobile/repositories/auth_repository.dart';
import 'package:chatbot_mutiple_mobile/ui/conversation/conversation_drafts.dart';
import 'package:chatbot_mutiple_mobile/ui/conversation/conversation_view_model.dart';
import 'package:chatbot_mutiple_mobile/ui/conversation/thread_items.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_clock.dart';
import '../../support/fakes.dart';
import '../../support/fixtures.dart';

void main() {
  late FakeAuthRepository auth;
  late FakeConversationRepository repo;
  late FakeOutbox outbox;
  late FakeClock clock;
  late ConversationViewModel vm;
  late List<String> notices;
  late int changes;

  final mine = testDetail(userId: myUserId, messages: [testMessage()]);

  setUp(() {
    auth = FakeAuthRepository.signedIn();
    repo = FakeConversationRepository(mine);
    outbox = FakeOutbox();
    clock = FakeClock();
    notices = [];
    changes = 0;
    vm = ConversationViewModel(
      sessionId: sessionId,
      auth: auth,
      conversations: repo,
      outbox: outbox,
      clock: clock,
      onNotice: notices.add,
    )..addListener(() => changes++);
  });

  Future<void> start() async {
    vm.start();
    await FakeClock.flush();
  }

  Future<void> poll() => clock.elapse(ConversationViewModel.pollInterval);

  Attachment photo(String signature) => Attachment(
    id: 9,
    filename: 'anh.jpg',
    fileUrl: Uri.parse('https://example.com/anh.jpg?sig=$signature'),
    contentType: 'image/jpeg',
    fileSize: 1234,
  );

  ConversationDetail withPhoto(String signature) => testDetail(
    userId: myUserId,
    messages: [
      testMessage(attachments: [photo(signature)]),
    ],
  );

  test('poll 5 giây; dữ liệu không đổi thì không báo thay đổi', () async {
    await start();
    expect(changes, 1);
    await poll();
    await poll();
    expect(repo.calls, hasLength(3));
    expect(changes, 1);

    repo.detail = testDetail(
      userId: myUserId,
      messages: [testMessage(channelStatus: ChannelStatus.read)],
    );
    await poll();
    expect(changes, 2);
    vm.dispose();
  });

  group('giao người', () {
    const binh = Teammate(
      id: colleagueId,
      email: 'b@example.com',
      fullName: 'Bình',
    );
    final assigned = AppStrings.assigned('Bình');
    final theirs = testDetail(userId: colleagueId, userName: 'Bình');
    Future<ActionResult?> assign() =>
        vm.perform(ThreadAction.assign, assignee: binh);

    test('danh sách bỏ mình và người đang giữ, đang trực đứng trước', () async {
      auth.emit(SignedIn(testUser(permissions: manageAll)));
      repo
        ..detail = theirs
        ..onTeammates = () async => const [
          Teammate(id: 'c', email: 'c@example.com'),
          Teammate(id: myUserId, email: 'a@example.com', isOnline: true),
          binh,
          Teammate(id: 'd', email: 'd@example.com'),
          Teammate(id: 'e', email: 'e@example.com', isOnline: true),
        ];
      await start();
      final others = await vm.assignableTeammates();
      expect([for (final t in others) t.id], ['e', 'c', 'd']);
      vm.dispose();
    });

    test('xong thì ngừng tải hẳn, khoá màn, không báo mất quyền giữ', () async {
      await start();
      final gate = Completer<void>();
      repo
        ..onReassign = ((_) => gate.future)
        ..onFetch = (_) async => throw const NotFoundFailure();
      final result = assign();
      expect(vm.running, ThreadAction.assign);
      expect(await assign(), isNull, reason: 'bấm hai lần');
      gate.complete();
      expect(await result, (succeeded: true, message: assigned));
      vm
        ..hide()
        ..show()
        ..reload();
      await poll();
      expect(repo.calls, ['fetch', 'reassign']);
      expect(repo.reassignCalls.single, (
        toUserId: colleagueId,
        canViewAll: false,
      ));
      expect(vm.failure, isNull);
      expect(vm.detail, isNotNull);
      expect(vm.send('Chào'), isFalse);
      expect(notices, isEmpty);
      vm.dispose();
    });

    test('quyền xem tất cả được chuyển xuống repository', () async {
      auth.emit(SignedIn(testUser(permissions: manageAll)));
      await start();
      await assign();
      expect(repo.reassignCalls.single.canViewAll, isTrue);
      vm.dispose();
    });

    for (final (error, message) in <(Object, String)>[
      (const ForbiddenFailure('Denied'), AppStrings.errorAssignForbidden),
      (const NotFoundFailure('Not found'), AppStrings.errorAssignNotFound),
      (const BadRequestFailure('Closed'), AppStrings.errorAlreadyClosed),
      (const BadRequestFailure('Đã đóng rồi'), 'Đã đóng rồi'),
      (const RateLimitedFailure(), AppStrings.errorUnknown),
      (const NetworkFailure(), AppStrings.assignOutcomeUnknown),
      (const TimeoutFailure(), AppStrings.assignOutcomeUnknown),
      (const ServerFailure(500), AppStrings.assignOutcomeUnknown),
      (StateError('lạ'), AppStrings.assignOutcomeUnknown),
    ]) {
      test('lỗi $error: báo, mở khoá, tải lại, không giao lại', () async {
        await start();
        repo.onReassign = (_) async => throw error;
        expect(await assign(), (succeeded: false, message: message));
        await FakeClock.flush();
        expect(vm.running, isNull);
        expect(repo.calls, ['fetch', 'reassign', 'fetch']);
        expect(notices, isEmpty);
        vm.dispose();
      });
    }

    test('403 vì đồng nghiệp vừa giữ: chỉ báo một lý do', () async {
      await start();
      repo
        ..detail = theirs
        ..onReassign = (_) async => throw const ForbiddenFailure();
      await assign();
      await FakeClock.flush();
      expect(vm.detail?.userId, colleagueId);
      expect(notices, isEmpty);
      vm.dispose();
    });

    test('chưa rõ, sau đó thấy người nhận đang giữ: báo đã giao', () async {
      await start();
      repo
        ..onReassign = ((_) async => throw const NetworkFailure())
        ..onFetch = (_) async => throw const NetworkFailure();
      await assign();
      await FakeClock.flush();
      expect(notices, isEmpty);
      repo.onFetch = (_) async => theirs;
      await poll();
      expect(notices, [assigned]);
      await poll();
      expect(notices, hasLength(1));
      vm.dispose();
    });

    test('chưa rõ, sau đó 404: đã giao, trừ khi xem được tất cả', () async {
      await start();
      repo
        ..onReassign = ((_) async => throw const NetworkFailure())
        ..onFetch = (_) async => throw const NotFoundFailure();
      await assign();
      await FakeClock.flush();
      expect(vm.gone, isTrue);
      expect(vm.handedOverTo, binh);
      auth.emit(SignedIn(testUser(permissions: manageAll)));
      expect(vm.handedOverTo, isNull);
      vm.dispose();
    });

    test(
      'chưa rõ nhưng mình vẫn giữ: 404 về sau không tính là đã giao',
      () async {
        await start();
        repo.onReassign = (_) async => throw const NetworkFailure();
        await assign();
        await FakeClock.flush();
        repo.onFetch = (_) async => throw const NotFoundFailure();
        await poll();
        expect(vm.gone, isTrue);
        expect(vm.handedOverTo, isNull);
        vm.dispose();
      },
    );

    test('còn tin chưa gửi thì chặn', () async {
      await start();
      for (final status in [OutgoingStatus.sending, OutgoingStatus.notSent]) {
        outbox.put(
          OutgoingMessage(
            clientId: 'client-9',
            sessionId: sessionId,
            text: 'x',
            createdAt: testNow,
            status: status,
          ),
        );
        expect(await assign(), (
          succeeded: false,
          message: AppStrings.errorUnsent(1),
        ));
      }
      expect(repo.reassignCalls, isEmpty);
      vm.dispose();
    });

    test('đổi phiên hoặc bỏ màn khi đang giao', () async {
      await start();
      repo.onReassign = (_) async => throw const SessionChangedFailure();
      expect(await assign(), isNull);
      final gate = Completer<void>();
      repo.onReassign = (_) => gate.future;
      final result = assign();
      vm.dispose();
      gate.complete();
      expect((await result)?.succeeded, isTrue);
      expect(await assign(), isNull);
    });
  });

  test('đang chờ: số phút tăng thì vẽ lại', () async {
    repo.detail = testDetail(
      status: ConversationStatus.transferred,
      handedOverAt: testNow,
    );
    await start();
    await clock.elapse(const Duration(seconds: 50));
    expect(changes, 1);
    await clock.elapse(const Duration(seconds: 10));
    expect(changes, 2);
    vm.dispose();
  });

  test('link ảnh: giữ link đầu, chỉ đổi khi người dùng tải lại', () async {
    repo.detail = withPhoto('1');
    await start();
    repo.detail = withPhoto('2');
    await poll();
    expect(changes, 1);
    expect(vm.image(photo('2')).url, photo('1').fileUrl);

    vm.reloadImage(photo('2'));
    expect(vm.image(photo('2')).reloading, isTrue);
    await FakeClock.flush();
    expect(vm.image(photo('2')).url, photo('2').fileUrl);
    expect(vm.image(photo('2')).attempt, 1);
    expect(vm.image(photo('2')).reloading, isFalse);
    vm.dispose();
  });

  test('tải lại ảnh mà mất mạng thì bấm lại được', () async {
    repo.detail = withPhoto('1');
    await start();
    repo.onFetch = (_) async => throw const NetworkFailure();
    vm.reloadImage(photo('1'));
    await FakeClock.flush();
    expect(vm.image(photo('1')).reloading, isFalse);
    vm.dispose();
  });

  test('ra nền và đang thao tác thì không poll', () async {
    await start();
    vm.hide();
    await clock.elapse(const Duration(minutes: 1));
    expect(repo.calls, ['fetch']);
    vm.show();
    await FakeClock.flush();
    expect(repo.calls, ['fetch', 'fetch']);

    final response = Completer<ConversationDetail>();
    repo.onRelease = (_) => response.future;
    final result = vm.perform(ThreadAction.release);
    expect(await vm.perform(ThreadAction.close), isNull);
    await clock.elapse(const Duration(minutes: 1));
    expect(repo.calls, ['fetch', 'fetch', 'release']);

    response.complete(testDetail());
    expect((await result)!.succeeded, isTrue);
    expect(vm.actions.reply, isFalse);
    expect(notices, isEmpty, reason: 'tự trả lại thì không báo mất quyền giữ');
    await poll();
    expect(repo.calls.last, 'fetch');
    vm.dispose();
  });

  test('poll trả lời muộn không đè kết quả thao tác', () async {
    repo.detail = testDetail();
    await start();
    final late = Completer<ConversationDetail>();
    repo.onFetch = (_) => late.future;
    vm.reload();
    repo.onTakeOver = (_) async => mine;
    await vm.perform(ThreadAction.takeOver);
    late.complete(testDetail());
    await FakeClock.flush();
    expect(vm.actions.reply, isTrue);
    vm.dispose();
  });

  for (final (action, failure, message) in const [
    (ThreadAction.takeOver, ConflictFailure('x'), AppStrings.errorTaken),
    (ThreadAction.takeOver, NetworkFailure(), AppStrings.errorNetwork),
    (ThreadAction.takeOver, ServerFailure(500), AppStrings.errorUnknown),
    (ThreadAction.close, ForbiddenFailure('x'), AppStrings.errorCloseNotHolder),
    (ThreadAction.close, TimeoutFailure(), AppStrings.errorCloseFailed),
    (
      ThreadAction.release,
      ConflictFailure('Channel AI is off'),
      AppStrings.errorReleaseFailed,
    ),
    (ThreadAction.release, NetworkFailure(), AppStrings.errorNetwork),
    (ThreadAction.reopen, BadRequestFailure(), AppStrings.errorReopenFailed),
    (
      ThreadAction.reopen,
      BadRequestFailure('Không mở được.'),
      'Không mở được.',
    ),
  ]) {
    test(
      '$action gặp ${failure.runtimeType}: báo đúng câu rồi tải lại',
      () async {
        await start();
        Future<ConversationDetail> fail(String _) async => throw failure;
        repo
          ..onTakeOver = fail
          ..onRelease = fail
          ..onClose = fail
          ..onReopen = fail;
        final result = await vm.perform(action);
        await FakeClock.flush();
        expect(result, (succeeded: false, message: message));
        expect(repo.calls, ['fetch', action.name, 'fetch']);
        expect(vm.running, isNull);
        vm.dispose();
      },
    );
  }

  test('kết quả của phiên cũ: im lặng', () async {
    await start();
    repo.onRelease = (_) async => throw const SessionChangedFailure();
    expect(await vm.perform(ThreadAction.release), isNull);
    repo.onFetch = (_) async => throw const SessionChangedFailure();
    await poll();
    expect(vm.failure, isNull);
    vm.dispose();
  });

  test('mất quyền giữ khi poll: báo một lần', () async {
    await start();
    repo.detail = testDetail(userId: colleagueId);
    await poll();
    await poll();
    expect(notices, [AppStrings.errorNotHolder]);
    vm.dispose();
  });

  test('tin bị 403 hoặc 409 thì tải lại ngay, mỗi tin một lần', () async {
    await start();
    outbox.put(
      OutgoingMessage(
        clientId: 'a',
        sessionId: sessionId,
        text: 'x',
        createdAt: testNow,
        status: OutgoingStatus.notSent,
        failure: const ForbiddenFailure(),
      ),
    );
    await FakeClock.flush();
    expect(repo.calls, hasLength(2));
    vm.dispose();
  });

  test('gửi: cắt trắng, chặn rỗng, quá dài và khi không giữ', () async {
    await start();
    expect(vm.send('  '), isFalse);
    expect(vm.send('a' * 20001), isFalse);
    expect(vm.send(' chào '), isTrue);
    expect(outbox.sent.single.text, 'chào');
    final photo = OutgoingAttachment(
      bytes: Uint8List(1),
      filename: 'anh-1.png',
      contentType: 'image/png',
    );
    expect(vm.send('', attachments: List.filled(4, photo)), isFalse);
    expect(vm.send(' ', attachments: [photo]), isTrue);
    expect(outbox.sent.last.text, '');
    expect(outbox.sentAttachments.last, [photo]);
    repo.detail = testDetail();
    await poll();
    expect(vm.send('chào'), isFalse);
    vm.dispose();
  });

  test('đính kèm theo kênh: chặn thứ kênh không nhận, báo có tách', () async {
    OutgoingAttachment item(String contentType) => OutgoingAttachment(
      bytes: Uint8List(1),
      filename: 'x',
      contentType: contentType,
    );
    final image = item('image/png');
    final file = item('application/pdf');
    await start();
    for (final (channel, sendsImage, sendsFile, apart) in [
      ('web', true, true, false),
      ('messenger', true, true, true),
      ('instagram', true, false, true),
      ('whatsapp', false, false, false),
      ('kenh-la', false, false, false),
    ]) {
      repo.detail = testDetail(userId: myUserId, channel: channel);
      await poll();
      expect(vm.send('a', attachments: [image]), sendsImage, reason: channel);
      expect(vm.send('a', attachments: [image, file]), sendsFile);
      if (sendsImage) expect(outbox.sentApart.last, apart, reason: channel);
      expect(vm.send('chỉ chữ'), isTrue);
    }
    vm.dispose();
  });

  test('tin hỏng xuất hiện khi hộp xác nhận đang mở: vẫn không đóng', () async {
    await start();
    outbox.send(sessionId, 'x');
    final result = await vm.perform(ThreadAction.close);
    expect(result, (succeeded: false, message: AppStrings.errorUnsent(1)));
    expect(repo.calls, ['fetch']);
    expect(vm.running, isNull);
    vm.dispose();
  });

  test('đóng bị 403: không báo thêm câu mất quyền giữ', () async {
    await start();
    repo.onClose = (_) async => throw const ForbiddenFailure();
    repo.detail = testDetail(userId: colleagueId);
    await vm.perform(ThreadAction.close);
    await FakeClock.flush();
    expect(vm.detail!.userId, colleagueId);
    expect(notices, isEmpty);
    vm.dispose();
  });

  test('404 thì ngừng hỏi', () async {
    repo.onFetch = (_) async => throw const NotFoundFailure();
    await start();
    expect(vm.gone, isTrue);
    await clock.elapse(const Duration(minutes: 1));
    expect(repo.calls, hasLength(1));
    vm.dispose();
  });

  test('sau dispose không chạy lại poll, kể cả khi đang thao tác', () async {
    await start();
    final response = Completer<ConversationDetail>();
    repo.onClose = (_) => response.future;
    final result = vm.perform(ThreadAction.close);
    vm.dispose();
    response.completeError(const NetworkFailure());
    expect((await result)!.message, AppStrings.errorCloseFailed);
    vm
      ..show()
      ..reload();
    await clock.elapse(const Duration(minutes: 1));
    expect(clock.activeTimers, 0);
    expect(repo.calls, ['fetch', 'close']);
  });

  group('nháp', () {
    test('giữ khi hết phiên và đúng người vào lại', () {
      ConversationDrafts.of(auth).write(sessionId, 'nháp');
      auth
        ..emit(const SignedOut(SignedOutReason.expired), newEpoch: true)
        ..emit(SignedIn(testUser()), newEpoch: true);
      expect(ConversationDrafts.of(auth).read(sessionId), 'nháp');
    });

    test('xoá khi đổi tài khoản hoặc đăng xuất', () {
      final drafts = ConversationDrafts.of(auth)..write(sessionId, 'nháp');
      auth
        ..emit(const SignedOut(SignedOutReason.expired), newEpoch: true)
        ..emit(SignedIn(testUser(id: colleagueId)), newEpoch: true);
      expect(drafts.read(sessionId), '');

      drafts.write(sessionId, 'nháp');
      auth.emit(const SignedOut(SignedOutReason.signedOut), newEpoch: true);
      expect(drafts.read(sessionId), '');
    });
  });

  group('thẻ chuyển giao', () {
    DateTime at(int minute) => DateTime.utc(2026, 1, 1, 2, minute);
    List<String> keys(ConversationDetail detail) => [
      for (final item in buildThreadItems(
        mergeThread(detail.messages, const []),
        detail,
      ))
        item.key,
    ];
    final messages = [
      testMessage(id: 1, createdAt: at(1)),
      testMessage(id: 2, createdAt: at(3), type: MessageType.agent),
    ];

    test('trước tin đầu tiên sau giờ chuyển', () {
      ConversationDetail detail(DateTime? handedOverAt) => testDetail(
        transferReason: 'FRUSTRATED',
        handedOverAt: handedOverAt,
        messages: messages,
      );
      expect(keys(detail(at(2))), ['m1', 'handover', 'm2']);
      expect(keys(detail(at(5))), ['m1', 'm2', 'handover']);
      expect(keys(detail(null)), ['m1', 'handover', 'm2']);
    });

    test('không có tóm tắt thì không có thẻ', () {
      expect(keys(testDetail(handedOverAt: at(2), messages: messages)), [
        'm1',
        'm2',
      ]);
    });
  });
}
