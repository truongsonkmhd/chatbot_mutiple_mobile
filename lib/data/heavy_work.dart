import 'package:flutter/foundation.dart';

/// Chạy [work] ở isolate riêng khi dữ liệu nặng từ [isolateThreshold] byte, để
/// giao diện không khựng. Nhẹ hơn thì chạy ngay: mở isolate còn tốn hơn.
Future<R> runBySize<Q, R>(
  ComputeCallback<Q, R> work,
  Q input, {
  required int size,
}) async => size < isolateThreshold ? await work(input) : compute(work, input);

const isolateThreshold = 128 * 1024;
