import 'dart:async';

abstract interface class Clock {
  DateTime now();
  Timer timer(Duration duration, void Function() callback);
}

final class SystemClock implements Clock {
  const SystemClock();
  @override
  DateTime now() => DateTime.now();
  @override
  Timer timer(Duration duration, void Function() callback) =>
      Timer(duration, callback);
}
