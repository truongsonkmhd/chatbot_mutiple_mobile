import 'dart:async';

import 'clock.dart';

/// Hẹn lượt sau khi lượt trước xong nên không chồng request.
final class Poller<T> {
  Poller({
    required this.interval,
    required this.clock,
    required this.load,
    required this.onData,
    required this.onError,
  });

  final Duration interval;
  final Clock clock;
  final Future<T> Function() load;
  final void Function(T data) onData;
  final void Function(Object error) onError;

  Timer? _timer;
  Future<void>? _running;
  int _generation = 0;
  bool _active = false;
  bool _disposed = false;

  void start({bool immediately = true}) {
    if (_disposed || _active) return;
    _active = true;
    if (immediately) {
      unawaited(_run());
    } else {
      _schedule();
    }
  }

  /// Phản hồi đang bay của thế hệ cũ sẽ bị bỏ.
  void stop() {
    _active = false;
    _generation++;
    _running = null;
    _timer?.cancel();
    _timer = null;
  }

  /// Kéo để làm mới: nhập vào lượt đang chạy nếu có.
  Future<void> refresh() =>
      _active ? (_running ?? _run()) : Future<void>.value();

  void dispose() {
    stop();
    _disposed = true;
  }

  Future<void> _run() {
    _timer?.cancel();
    final generation = _generation;
    return _running = _execute(generation).whenComplete(() {
      if (generation != _generation) return;
      _running = null;
      _schedule();
    });
  }

  Future<void> _execute(int generation) async {
    final T data;
    try {
      data = await load();
    } catch (error) {
      if (generation == _generation) onError(error);
      return;
    }
    if (generation == _generation) onData(data);
  }

  void _schedule() {
    _timer = clock.timer(interval, () => unawaited(_run()));
  }
}
