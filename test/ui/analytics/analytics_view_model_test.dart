import 'dart:async';

import 'package:chatbot_mutiple_mobile/core/failure.dart';
import 'package:chatbot_mutiple_mobile/models/analytics.dart';
import 'package:chatbot_mutiple_mobile/ui/analytics/analytics_view_model.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_analytics.dart';
import '../../support/fake_clock.dart';

void main() {
  late FakeAnalyticsRepository repo;
  late AnalyticsViewModel model;

  setUp(() {
    repo = FakeAnalyticsRepository();
    model = AnalyticsViewModel(analytics: repo, clock: FakeClock());
    addTearDown(model.dispose);
  });

  test('mỗi nguồn lỗi riêng, thử lại riêng', () async {
    repo.onTeam = (_) async => throw const ServerFailure(500);
    await model.load();
    expect(model.overview.data, isNotNull);
    expect(model.sentiment.data, isNotNull);
    expect(model.team.failure, isA<ServerFailure>());
    repo
      ..calls.clear()
      ..onTeam = (_) async => const TeamPerformance();
    model.retry(model.team);
    expect(model.team.failure, isNull);
    await FakeClock.flush();
    expect(model.team.data, isNotNull);
    expect(repo.calls, ['team 7d']);
  });

  test('đổi khoảng: bỏ số cũ, kết quả lượt cũ không đè lượt mới', () async {
    await model.load();
    final slow = Completer<AnalyticsOverview>();
    repo.onOverview = (range) => range == AnalyticsRange.month
        ? slow.future
        : Future.value(testOverview(total: 90));
    model.selectRange(AnalyticsRange.month);
    expect(model.overview.data, isNull);
    expect(model.team.data, isNull);
    model.selectRange(AnalyticsRange.quarter);
    await FakeClock.flush();
    slow.complete(testOverview(total: 30));
    await FakeClock.flush();
    expect(model.overview.data!.conversations.total, 90);
    repo.calls.clear();
    model.selectRange(AnalyticsRange.quarter);
    expect(repo.calls, isEmpty);
  });

  test('lỗi của lượt cũ cũng bị bỏ', () async {
    final slow = Completer<AnalyticsOverview>();
    repo.onOverview = (_) => slow.future;
    unawaited(model.load());
    repo.onOverview = (_) async => testOverview();
    model.selectRange(AnalyticsRange.day);
    await FakeClock.flush();
    slow.completeError(const NetworkFailure());
    await FakeClock.flush();
    expect(model.overview.failure, isNull);
    expect(model.overview.data, isNotNull);
  });

  test('làm mới lỗi: giữ số đang có; đổi phiên thì im lặng', () async {
    await model.load();
    repo
      ..onOverview = ((_) async => throw const NetworkFailure())
      ..onTeam = ((_) async => throw const SessionChangedFailure());
    await model.load();
    expect(model.overview.data, isNotNull);
    expect(model.overview.failure, isA<NetworkFailure>());
    expect(model.team.failure, isNull);
  });

  test('mất quyền: bỏ hết số, kể cả nguồn về sau; thử lại thì mở', () async {
    final slow = Completer<TeamPerformance>();
    repo
      ..onOverview = ((_) async => throw const ForbiddenFailure())
      ..onTeam = (_) => slow.future;
    unawaited(model.load());
    await FakeClock.flush();
    expect(model.denied, isTrue);
    slow.complete(const TeamPerformance());
    await FakeClock.flush();
    expect(model.team.data, isNull);
    expect(model.sentiment.data, isNull);
    repo
      ..onOverview = ((_) async => testOverview())
      ..onTeam = (_) async => const TeamPerformance();
    model.reload();
    await FakeClock.flush();
    expect(model.denied, isFalse);
    expect(model.overview.data, isNotNull);
  });

  test('đóng màn khi đang tải: không báo gì nữa', () async {
    final slow = Completer<AnalyticsOverview>();
    repo.onOverview = (_) => slow.future;
    final closing = AnalyticsViewModel(analytics: repo, clock: FakeClock());
    unawaited(closing.load());
    closing.dispose();
    slow.complete(testOverview());
    await FakeClock.flush();
  });
}
