import 'dart:async';

import 'package:chatbot_mutiple_mobile/app/ticket_strings.dart';
import 'package:chatbot_mutiple_mobile/core/failure.dart';
import 'package:chatbot_mutiple_mobile/models/ticket.dart';
import 'package:chatbot_mutiple_mobile/repositories/ticket_repository.dart';
import 'package:chatbot_mutiple_mobile/ui/tickets/ticket_create_view_model.dart';
import 'package:chatbot_mutiple_mobile/ui/tickets/ticket_view_model.dart';
import 'package:chatbot_mutiple_mobile/ui/tickets/tickets_view_model.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_clock.dart';
import '../../support/fake_tickets.dart';
import '../../support/fixtures.dart';

void main() {
  late FakeTicketRepository repo;
  late FakeClock clock;

  setUp(() {
    repo = FakeTicketRepository();
    clock = FakeClock();
  });

  group('danh sách', () {
    late TicketsViewModel vm;

    setUp(() {
      repo.rows = [for (var n = 1; n <= 30; n++) testTicket(n)];
      vm = TicketsViewModel(tickets: repo, clock: clock, userId: myUserId);
    });
    tearDown(() => vm.dispose());

    test('tải thêm, bỏ dòng lặp', () async {
      await vm.load();
      expect(vm.rows, hasLength(25));
      expect((vm.total, vm.stats?.open), (30, 12));
      repo.rows.insert(0, testTicket(99));
      await vm.loadMore();
      expect(vm.rows, hasLength(30));
      expect(vm.hasMore, isFalse);
    });

    test('đổi bộ lọc bỏ kết quả của lượt cũ', () async {
      final old = Completer<TicketPage>();
      final good = repo.onPage;
      repo.onPage = (_) => old.future;
      unawaited(vm.load());
      repo.onPage = good;
      vm.selectOwner(TicketOwner.mine);
      await pumpEventQueue();
      old.complete(const TicketPage(rows: [], total: 0, hasMore: false));
      await pumpEventQueue();
      expect(vm.rows, hasLength(25));
      expect(repo.pageCalls.last.query.owner, TicketOwner.mine);
    });

    test('gõ tìm thì chờ, chỉ hỏi một lần', () async {
      await vm.load();
      vm
        ..searchChanged('m')
        ..searchChanged(' máy ');
      await clock.elapse(TicketsViewModel.searchDelay);
      expect(repo.pageCalls, hasLength(2));
      expect(repo.pageCalls.last.query.search, 'máy');
    });

    test(
      'mất mạng giữ dữ liệu cũ; bị từ chối thì bỏ và nói đúng lý do',
      () async {
        await vm.load();
        repo.onPage = (_) async => throw const NetworkFailure();
        await vm.load();
        expect(vm.rows, hasLength(25));
        expect(vm.problem, TicketProblem.offline);
        repo.onPage = (_) async =>
            throw const ForbiddenFailure('requires manage_tickets');
        await vm.load();
        expect(vm.rows, isNull);
        expect(vm.problem, TicketProblem.denied);
        repo.onPage = (_) async => throw const ForbiddenFailure('Not in plan');
        await vm.load();
        expect(vm.problem, TicketProblem.notInPlan);
      },
    );

    test(
      'số đếm lỗi không làm hỏng danh sách; tải thêm lỗi thì thử lại',
      () async {
        repo.onStats = () async => throw const ServerFailure(500);
        await vm.load();
        expect(vm.problem, isNull);
        expect(vm.stats, isNull);
        final good = repo.onPage;
        repo.onPage = (_) async => throw const ServerFailure(500);
        await vm.loadMore();
        expect(vm.loadMoreFailed, isTrue);
        expect(vm.rows, hasLength(25));
        repo.onPage = good;
        await vm.loadMore();
        expect(vm.rows, hasLength(30));
      },
    );

    test('phiếu vừa sửa được cập nhật tại chỗ', () async {
      await vm.load();
      vm.apply(testTicket(2, status: TicketStatus.closed));
      expect(vm.rows![1].status, TicketStatus.closed);
    });
  });

  group('chi tiết', () {
    late TicketViewModel vm;
    late List<Ticket> changed;

    setUp(() {
      changed = [];
      vm = TicketViewModel(
        tickets: repo,
        clock: clock,
        ticketId: 'phieu-1',
        userId: myUserId,
        onChanged: changed.add,
      );
    });

    test('chỉ hỏi kết quả điều tra khi đã có lượt điều tra', () async {
      await vm.load();
      await pumpEventQueue();
      expect(repo.calls, ['fetch']);
      repo
        ..detail = TicketDetail(
          ticket: testTicket(1),
          runs: const [
            TicketRun(investigation: true, status: TicketRunStatus.running),
          ],
        )
        ..findings = const TicketFindings(
          proposal: TicketProposalStatus.pending,
        );
      await vm.load();
      await pumpEventQueue();
      expect(vm.findings?.proposal, TicketProposalStatus.pending);
    });

    test('bấm hai lần chỉ gửi một', () async {
      await vm.load();
      final answer = Completer<Ticket>();
      repo.onWrite = () => answer.future;
      final first = vm.setPriority(TicketPriority.low);
      expect(await vm.setPriority(TicketPriority.low), '');
      answer.complete(testTicket(1, priority: TicketPriority.low));
      expect(await first, isNull);
      expect(repo.calls.where((c) => c.startsWith('priority')), hasLength(1));
      expect(changed.map((t) => t.priority), contains(TicketPriority.low));
    });

    test('lỗi ghi: mỗi loại một câu, luôn đọc lại', () async {
      await vm.load();
      Future<String?> fail(AppFailure failure, {String? to = 'binh'}) {
        repo.onWrite = () async => throw failure;
        return vm.assign(to);
      }

      expect(await fail(const NetworkFailure()), TicketStrings.outcomeUnknown);
      expect(
        await fail(const BadRequestFailure('Illegal')),
        TicketStrings.stateMoved,
      );
      expect(await fail(const NotFoundFailure()), TicketStrings.assigneeGone);
      expect(
        await fail(const NotFoundFailure(), to: null),
        TicketStrings.ticketGone,
      );
      expect(
        await fail(const ForbiddenFailure('Missing permission')),
        TicketStrings.writeDenied,
      );
      expect(
        await fail(const ForbiddenFailure('Not in plan')),
        TicketStrings.notInPlan,
      );
      expect(await fail(const SessionChangedFailure()), '');
      expect(repo.calls.where((c) => c == 'fetch'), hasLength(7));
    });

    test('giải quyết khi AI đang phân loại: nói rõ lý do', () async {
      repo.detail = TicketDetail(
        ticket: testTicket(1, status: TicketStatus.triaging),
      );
      await vm.load();
      repo.onWrite = () async => throw const BadRequestFailure('Illegal');
      expect(
        await vm.resolve(TicketOutcome.fixed, ''),
        TicketStrings.stillTriaging,
      );
    });

    test('phiếu bị xoá', () async {
      repo.onFetch = () async => throw const NotFoundFailure();
      await vm.load();
      expect(vm.gone, isTrue);
      expect(vm.detail, isNull);
    });

    test('bình luận xong thì xoá chữ đã gõ, giữ chữ của loại kia', () async {
      await vm.load();
      vm
        ..setDraft(' ghi chú ', internal: true)
        ..setDraft('cho khách', internal: false);
      expect(await vm.sendComment(internal: true), isNull);
      expect(repo.calls, contains('note ghi chú'));
      expect(vm.draft(internal: true), '');
      expect(vm.draft(internal: false), 'cho khách');
    });

    test('bình luận không rõ kết quả: lần sau kiểm tra trước', () async {
      await vm.load();
      repo.onComment = (_) async => throw const TimeoutFailure();
      vm.setDraft('Chào', internal: false);
      expect(
        await vm.sendComment(internal: false),
        TicketStrings.customerUnknown,
      );
      expect(vm.draft(internal: false), 'Chào');

      // Không kiểm tra được thì không gửi.
      repo.onFindComment = (_) async => throw const NetworkFailure();
      expect(
        await vm.sendComment(internal: false),
        TicketStrings.customerUnknown,
      );
      expect(repo.calls.where((c) => c == 'customer Chào'), hasLength(1));

      // Đã có trên máy chủ thì coi như xong.
      repo.onFindComment = (sent) async =>
          testComment('moi', sent.body, internal: sent.internal);
      expect(await vm.sendComment(internal: false), isNull);
      expect(repo.calls.where((c) => c == 'customer Chào'), hasLength(1));
      expect(vm.draft(internal: false), '');
    });

    test(
      'sửa chữ sau lần không rõ: báo lần trước đã gửi, không gửi thêm',
      () async {
        await vm.load();
        repo
          ..onComment = ((_) async => throw const TimeoutFailure())
          ..onFindComment = (sent) async => testComment('moi', sent.body);
        vm.setDraft('Chào', internal: true);
        await vm.sendComment(internal: true);
        vm.setDraft('Chào bạn', internal: true);
        expect(
          await vm.sendComment(internal: true),
          TicketStrings.commentAlreadySent,
        );
        expect(vm.draft(internal: true), 'Chào bạn');
        expect(repo.calls, isNot(contains('note Chào bạn')));
      },
    );

    test('quá dài thì không gửi', () async {
      await vm.load();
      vm.setDraft('a' * 10001, internal: true);
      expect(await vm.sendComment(internal: true), contains('10000'));
      expect(repo.calls, ['fetch']);
    });
  });

  group('tạo', () {
    TicketDraft draft({String title = 'Hỏng', String? email, String? name}) => (
      title: title,
      description: '',
      priority: TicketPriority.medium,
      sessionId: null,
      customerEmail: email,
      customerName: name,
    );
    TicketCreateViewModel create({String? sessionId}) => TicketCreateViewModel(
      tickets: repo,
      userId: myUserId,
      sessionId: sessionId,
    );

    test('kiểm tra ô nhập', () {
      String? check(TicketDraft d) => TicketCreateViewModel.check(d);
      expect(check(draft(title: '')), TicketStrings.titleRequired);
      expect(check(draft(title: 'a' * 501)), contains('500'));
      expect(check(draft(email: 'sai')), TicketStrings.emailInvalid);
      expect(check(draft(name: 'Lan')), TicketStrings.nameNeedsEmail);
      expect(check(draft(email: 'a@vidu.com', name: 'Lan')), isNull);
    });

    test('từ hội thoại: có phiếu rồi, bản nháp lỗi, kiểm tra lỗi', () async {
      final vm = create(sessionId: 's1');
      repo.ofSession = testTicket(3);
      await vm.prepare();
      expect(vm.existing?.code, 'TKT-3');
      repo
        ..ofSession = null
        ..onDraft = () async => throw const ServerFailure(500);
      await vm.prepare();
      expect((vm.existing, vm.problem, vm.suggestion), (null, null, null));
      repo.onBySession = () async => throw const NetworkFailure();
      await vm.prepare();
      expect(vm.problem, TicketProblem.offline);
    });

    test('không rõ kết quả: lần sau tìm trước, không tạo thêm', () async {
      final vm = create();
      repo.onCreate = (_) async => throw const TimeoutFailure();
      expect((await vm.submit(draft())).error, TicketStrings.createUnknown);
      repo.onFindCreated = (_) async => throw const NetworkFailure();
      expect((await vm.submit(draft())).error, TicketStrings.createUnknown);
      repo.onFindCreated = (_) async => testTicket(9);
      expect((await vm.submit(draft())).ticket?.number, 9);
      expect(repo.calls.where((c) => c.startsWith('create')), hasLength(1));
      expect(repo.calls.where((c) => c == 'newest'), hasLength(1));
    });

    test('sửa chữ sau lần không rõ: báo phiếu cũ đã có', () async {
      final vm = create();
      repo
        ..onCreate = ((_) async => throw const TimeoutFailure())
        ..onFindCreated = (_) async => testTicket(9);
      await vm.submit(draft());
      final result = await vm.submit(draft(title: 'Khác'));
      expect(result.ticket, isNull);
      expect(result.error, contains('TKT-9'));
      expect(repo.calls, isNot(contains('create Khác')));
    });

    test('bấm hai lần chỉ tạo một; lỗi quyền và gói nói riêng', () async {
      final vm = create();
      final first = vm.submit(draft());
      expect(await vm.submit(draft()), (ticket: null, error: null));
      expect((await first).ticket?.number, 9);
      repo.onCreate = (_) async => throw const ForbiddenFailure('permission');
      expect((await vm.submit(draft())).error, TicketStrings.createDenied);
      repo.onCreate = (_) async => throw const ForbiddenFailure('Not in plan');
      expect((await vm.submit(draft())).error, TicketStrings.notInPlan);
    });
  });
}
