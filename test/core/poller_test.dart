import 'dart:async';

import 'package:chatbot_mutiple_mobile/core/poller.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_clock.dart';

void main() {
  const interval = Duration(seconds: 5);
  late FakeClock clock;
  late List<Completer<int>> loads;
  late List<int> data;
  late List<Object> errors;
  late Poller<int> poller;

  setUp(() {
    clock = FakeClock();
    loads = [];
    data = [];
    errors = [];
    poller = Poller<int>(
      interval: interval,
      clock: clock,
      load: () {
        loads.add(Completer<int>());
        return loads.last.future;
      },
      onData: data.add,
      onError: errors.add,
    );
  });

  tearDown(() => poller.dispose());

  test('tải ngay, rồi hẹn lượt sau khi lượt trước xong', () async {
    poller.start();
    expect(loads, hasLength(1));

    await clock.elapse(interval * 3);
    expect(loads, hasLength(1), reason: 'không chồng request');

    loads[0].complete(1);
    await FakeClock.flush();
    expect(data, [1]);

    await clock.elapse(interval - const Duration(milliseconds: 1));
    expect(loads, hasLength(1));
    await clock.elapse(const Duration(milliseconds: 1));
    expect(loads, hasLength(2));
  });

  test('start khi đang chạy không tạo lượt thứ hai', () {
    poller
      ..start()
      ..start();
    expect(loads, hasLength(1));
  });

  test('có thể chờ hết nhịp rồi mới tải', () async {
    poller.start(immediately: false);
    expect(loads, isEmpty);
    await clock.elapse(interval);
    expect(loads, hasLength(1));
  });

  test('lỗi được báo và vẫn tải tiếp', () async {
    poller.start();
    loads[0].completeError(StateError('hỏng'));
    await FakeClock.flush();
    expect(errors.single, isA<StateError>());

    await clock.elapse(interval);
    loads[1].complete(2);
    await FakeClock.flush();
    expect(data, [2]);
  });

  test('stop bỏ phản hồi đang bay và không hẹn thêm', () async {
    poller.start();
    poller.stop();
    loads[0].complete(1);
    await clock.elapse(interval * 2);
    expect(data, isEmpty);
    expect(loads, hasLength(1));
    expect(clock.activeTimers, 0);
  });

  test('chạy lại thì chỉ nhận kết quả của lượt mới', () async {
    poller.start();
    poller.stop();
    poller.start();
    loads[1].complete(2);
    await FakeClock.flush();
    loads[0].complete(1);
    await FakeClock.flush();
    expect(data, [2]);
    expect(clock.activeTimers, 1);
  });

  test('lỗi của lượt cũ cũng bị bỏ', () async {
    poller.start();
    poller.stop();
    loads[0].completeError(StateError('cũ'));
    await FakeClock.flush();
    expect(errors, isEmpty);
  });

  test('refresh nhập vào lượt đang chạy', () async {
    poller.start();
    var done = false;
    unawaited(poller.refresh().then((_) => done = true));
    expect(loads, hasLength(1));
    await FakeClock.flush();
    expect(done, isFalse);

    loads[0].complete(1);
    await FakeClock.flush();
    expect(done, isTrue);
  });

  test('refresh giữa nhịp tải ngay và đặt lại nhịp', () async {
    poller.start();
    loads[0].complete(1);
    await clock.elapse(const Duration(seconds: 3));

    unawaited(poller.refresh());
    expect(loads, hasLength(2));
    loads[1].complete(2);
    await clock.elapse(const Duration(seconds: 4));
    expect(loads, hasLength(2));
    await clock.elapse(const Duration(seconds: 1));
    expect(loads, hasLength(3));
  });

  test('dispose dừng hẳn', () async {
    poller.start();
    poller.dispose();
    loads[0].complete(1);
    poller.start();
    await poller.refresh();
    await clock.elapse(interval * 2);
    expect(loads, hasLength(1));
    expect(data, isEmpty);
    expect(clock.activeTimers, 0);
  });
}
