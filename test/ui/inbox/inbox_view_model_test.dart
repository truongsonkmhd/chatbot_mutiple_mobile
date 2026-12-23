import 'dart:async';

import 'package:chatbot_mutiple_mobile/core/failure.dart';
import 'package:chatbot_mutiple_mobile/models/conversation.dart';
import 'package:chatbot_mutiple_mobile/ui/inbox/inbox_view_model.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_clock.dart';
import '../../support/fakes.dart';
import '../../support/fixtures.dart';
import 'inbox_fixtures.dart';

void main() {
  late FakeInboxRepository inbox;
  late FakeClock clock;
  late InboxViewModel vm;

  setUp(() {
    inbox = FakeInboxRepository();
    clock = FakeClock();
    vm = InboxViewModel(inbox: inbox, clock: clock);
  });

  Future<void> start() async {
    vm.start();
    await FakeClock.flush();
  }

  List<String> ids() => [for (final row in vm.rows!) row.sessionId];

  test('có khách chờ thì vào "Chờ", lâu nhất trước', () async {
    inbox.counts = testCounts(waiting: 1, open: 5);
    await start();
    expect(vm.view, InboxView.waiting);
    expect(inbox.pageCalls.single.query.sort, InboxSort.waitingLongest);
    expect(inbox.pageCalls.single.limit, 25);
    final now = clock.now().toLocal();
    expect(inbox.countCalls.single, DateTime(now.year, now.month, now.day));
    vm.dispose();
  });

  test('không ai chờ thì vào "Tất cả", mới nhất trước', () async {
    await start();
    expect(vm.view, InboxView.open);
    expect(vm.sort, InboxSort.newest);

    // Sau đó có khách chờ cũng không tự đổi mục.
    inbox.counts = testCounts(waiting: 2);
    await clock.elapse(InboxViewModel.pollInterval);
    expect(vm.view, InboxView.open);
    expect(vm.counts!.waitingForHuman, 2);
    vm.dispose();
  });

  test('tìm chờ 250 ms, cắt còn 100 ký tự', () async {
    await start();
    vm.searchChanged('a');
    await clock.elapse(const Duration(milliseconds: 200));
    vm.searchChanged(' ${'b' * 120} ');
    await clock.elapse(const Duration(milliseconds: 249));
    expect(inbox.pageCalls, hasLength(1));
    await clock.elapse(const Duration(milliseconds: 1));
    expect(inbox.pageCalls, hasLength(2));
    expect(inbox.pageCalls.last.query.search, 'b' * 100);

    vm.clearSearch();
    await FakeClock.flush();
    expect(inbox.pageCalls.last.query.search, '');
    vm.dispose();
  });

  test('đổi mục: bỏ kết quả của mục trước', () async {
    await start();
    final slow = Completer<List<ConversationSummary>>();
    inbox.onFetchPage = (call) => call.query.view == InboxView.mine
        ? slow.future
        : Future.value([testSummary(id: 'closed')]);
    vm.select(InboxView.mine);
    await FakeClock.flush();
    expect(vm.rows, isNull);
    vm.select(InboxView.closed);
    await FakeClock.flush();
    slow.complete([testSummary(id: 'mine')]);
    await FakeClock.flush();
    expect(ids(), ['closed']);
    vm.dispose();
  });

  test('đổi mục khi đang tải thêm: bỏ trang tải thêm', () async {
    inbox.rows = summaries(30);
    await start();
    final slow = Completer<List<ConversationSummary>>();
    inbox.onFetchPage = (call) =>
        call.skip > 0 ? slow.future : Future.value([testSummary(id: 'closed')]);
    unawaited(vm.loadMore());
    vm.select(InboxView.closed);
    await FakeClock.flush();
    slow.complete(summaries(5, from: 25));
    await FakeClock.flush();
    expect(ids(), ['closed']);
    expect(vm.loadingMore, isFalse);
    vm.dispose();
  });

  test('tải thêm: đúng skip, khử trùng, poll dừng trong lúc tải', () async {
    inbox.rows = summaries(25);
    await start();
    expect(vm.hasMore, isTrue);

    final page = Completer<List<ConversationSummary>>();
    inbox.onFetchPage = (_) => page.future;
    unawaited(vm.loadMore());
    unawaited(vm.loadMore());
    await clock.elapse(const Duration(minutes: 2));
    expect(inbox.pageCalls, hasLength(2));
    expect(inbox.pageCalls.last.skip, 25);
    expect(inbox.pageCalls.last.limit, 25);

    page.complete(summaries(5, from: 23));
    await FakeClock.flush();
    expect(ids(), [for (var i = 0; i < 28; i++) 's$i']);
    expect(vm.hasMore, isFalse);
    expect(clock.activeTimers, 1);
    vm.dispose();
  });

  test('dưới 25 dòng thì không tải thêm', () async {
    inbox.rows = summaries(24);
    await start();
    await vm.loadMore();
    expect(inbox.pageCalls, hasLength(1));
    vm.dispose();
  });

  test('đúng 25 dòng: biết là hết rồi thì poll không hỏi lại', () async {
    inbox.rows = summaries(25);
    await start();
    await vm.loadMore();
    expect(vm.hasMore, isFalse);
    await clock.elapse(InboxViewModel.pollInterval);
    expect(vm.hasMore, isFalse);
    vm.dispose();
  });

  test(
    'có dòng hỏng: còn trang và skip tính theo số dòng server trả',
    () async {
      inbox
        ..rows = summaries(23)
        ..brokenRows = 2;
      await start();
      expect(vm.rows, hasLength(23));
      expect(vm.hasMore, isTrue);

      inbox.onFetchPage = (_) async => summaries(3, from: 23);
      await vm.loadMore();
      expect(inbox.pageCalls.last.skip, 25);
      expect(vm.rows, hasLength(26));
      expect(vm.hasMore, isFalse);
      vm.dispose();
    },
  );

  test('403 khi tải thêm: xoá dữ liệu, báo không có quyền', () async {
    inbox.rows = summaries(30);
    await start();
    inbox.onFetchPage = (_) async => throw const ForbiddenFailure();
    await vm.loadMore();
    expect(vm.problem, InboxProblem.denied);
    expect(vm.rows, isNull);
    expect(vm.counts, isNull);
    vm.dispose();
  });

  test('tải thêm lỗi: giữ dữ liệu, thử lại được', () async {
    inbox.rows = summaries(30);
    await start();
    final load = inbox.onFetchPage;
    inbox.onFetchPage = (_) async => throw const NetworkFailure();
    await vm.loadMore();
    expect(vm.loadMoreFailed, isTrue);
    expect(vm.rows, hasLength(25));

    inbox.onFetchPage = load;
    await vm.loadMore();
    expect(vm.loadMoreFailed, isFalse);
    expect(vm.rows, hasLength(30));
    vm.dispose();
  });

  test('poll tải lại đủ số dòng đang có; quá 100 thì giữ đuôi', () async {
    inbox.rows = summaries(130);
    await start();
    await vm.loadMore();
    await clock.elapse(InboxViewModel.pollInterval);
    expect(inbox.pageCalls.last.limit, 50);

    await vm.loadMore();
    await vm.loadMore();
    await vm.loadMore();
    expect(vm.rows, hasLength(125));
    await clock.elapse(InboxViewModel.pollInterval);
    expect(inbox.pageCalls.last.limit, 100);
    expect(inbox.pageCalls.last.skip, 0);
    expect(vm.rows, hasLength(125));
    expect(vm.hasMore, isTrue);
    vm.dispose();
  });

  test('đang đọc giữa danh sách: đổi nội dung, không đổi thứ tự', () async {
    inbox.rows = summaries(3);
    await start();
    vm.setAtTop(false);

    inbox.rows = [
      testSummary(id: 'new'),
      testSummary(id: 's1', lastMessage: 'tin mới'),
      testSummary(id: 's0'),
      testSummary(id: 's2'),
    ];
    await clock.elapse(InboxViewModel.pollInterval);
    expect(ids(), ['s0', 's1', 's2']);
    expect(vm.rows![1].lastMessage, 'tin mới');
    expect(vm.hasUpdates, isTrue);

    vm.setAtTop(true);
    expect(ids(), ['new', 's1', 's0', 's2']);
    expect(vm.hasUpdates, isFalse);
    vm.dispose();
  });

  test('đang ở đầu, hoặc thứ tự không đổi: thay tại chỗ', () async {
    inbox.rows = summaries(2);
    await start();
    inbox.rows = summaries(3);
    await clock.elapse(InboxViewModel.pollInterval);
    expect(ids(), ['s0', 's1', 's2']);

    vm.setAtTop(false);
    await clock.elapse(InboxViewModel.pollInterval);
    expect(vm.hasUpdates, isFalse);
    vm.dispose();
  });

  test('poll lỗi: giữ dữ liệu và giờ tải, lượt sau tự hồi', () async {
    inbox.rows = summaries(2);
    await start();
    final loadedAt = vm.loadedAt;
    inbox.onFetchCounts = () async => throw const NetworkFailure();
    await clock.elapse(InboxViewModel.pollInterval);
    expect(vm.problem, InboxProblem.offline);
    expect(vm.rows, hasLength(2));
    expect(vm.loadedAt, loadedAt);

    inbox.onFetchCounts = () async => inbox.counts;
    await clock.elapse(InboxViewModel.pollInterval);
    expect(vm.problem, isNull);
    vm.dispose();
  });

  test('bỏ qua kết quả của phiên cũ', () async {
    inbox.rows = summaries(2);
    await start();
    inbox.onFetchPage = (_) async => throw const SessionChangedFailure();
    await clock.elapse(InboxViewModel.pollInterval);
    expect(vm.problem, isNull);
    expect(vm.rows, hasLength(2));
    vm.dispose();
  });

  test('ra nền thì không gọi mạng, hiện lại thì tải ngay', () async {
    await start();
    vm.hide();
    await clock.elapse(const Duration(minutes: 5));
    expect(inbox.pageCalls, hasLength(1));
    vm.show();
    await FakeClock.flush();
    expect(inbox.pageCalls, hasLength(2));
    vm.dispose();
  });

  test('lượt đang chạy bị tải thêm ngắt thì chạy lại ngay sau đó', () async {
    inbox.rows = summaries(30);
    await start();
    final load = inbox.onFetchPage;
    inbox.onFetchPage = (call) =>
        call.skip > 0 ? load(call) : Completer<Never>().future;
    vm.reload();
    await FakeClock.flush();
    inbox.onFetchPage = load;
    await vm.loadMore();
    await FakeClock.flush();
    expect(inbox.pageCalls.last.skip, 0);
    expect(inbox.pageCalls.last.limit, 30);
    vm.dispose();
  });

  test('sau dispose không chạy lại poll', () async {
    inbox.rows = summaries(30);
    await start();
    final page = Completer<List<ConversationSummary>>();
    inbox.onFetchPage = (_) => page.future;
    unawaited(vm.loadMore());
    vm.searchChanged('abc');
    vm.dispose();
    final calls = inbox.pageCalls.length;

    page.complete([]);
    vm.show();
    vm.reload();
    vm.retry();
    vm.searchChanged('abc');
    await vm.refresh();
    await clock.elapse(const Duration(minutes: 5));
    expect(clock.activeTimers, 0);
    expect(inbox.pageCalls, hasLength(calls));
  });
}
