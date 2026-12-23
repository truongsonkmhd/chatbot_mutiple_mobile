import 'dart:async';

import 'package:chatbot_mutiple_mobile/core/clock.dart';

/// Đồng hồ chỉ chạy khi test gọi [elapse]. Dùng được trong cả `test` và
/// `testWidgets`.
final class FakeClock implements Clock {
  FakeClock([DateTime? start])
    : _now = start ?? DateTime.utc(2026, 1, 1, 2, 10);

  DateTime _now;
  final List<_FakeTimer> _timers = [];

  int get activeTimers => _timers.length;

  @override
  DateTime now() => _now;

  @override
  Timer timer(Duration duration, void Function() callback) {
    final timer = _FakeTimer(this, _now.add(duration), callback);
    _timers.add(timer);
    return timer;
  }

  /// Tua [duration], chạy từng hẹn giờ tới hạn theo đúng thứ tự và chờ
  /// microtask sau mỗi lần, nên hẹn giờ đặt lại trong lúc tua cũng được chạy.
  Future<void> elapse(Duration duration) async {
    final end = _now.add(duration);
    await flush();
    while (true) {
      final due = _nextDue(end);
      if (due == null) break;
      _timers.remove(due);
      _now = due.at;
      due.fire();
      await flush();
    }
    _now = end;
  }

  /// Chờ các Future đã xong chạy hết phần tiếp theo.
  static Future<void> flush() async {
    for (var i = 0; i < 20; i++) {
      await Future<void>.value();
    }
  }

  _FakeTimer? _nextDue(DateTime end) {
    _FakeTimer? next;
    for (final timer in _timers) {
      if (timer.at.isAfter(end)) continue;
      if (next == null || timer.at.isBefore(next.at)) next = timer;
    }
    return next;
  }
}

final class _FakeTimer implements Timer {
  _FakeTimer(this._clock, this.at, this._callback);

  final FakeClock _clock;
  final DateTime at;
  final void Function() _callback;
  int _tick = 0;

  void fire() {
    _tick = 1;
    _callback();
  }

  @override
  void cancel() => _clock._timers.remove(this);

  @override
  bool get isActive => _clock._timers.contains(this);

  @override
  int get tick => _tick;
}
