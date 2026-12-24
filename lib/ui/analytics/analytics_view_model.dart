import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/clock.dart';
import '../../core/failure.dart';
import '../../models/analytics.dart';
import '../../repositories/analytics_repository.dart';

/// Một nguồn số liệu, tải và báo lỗi riêng.
final class AnalyticsBlock<T extends Object> {
  AnalyticsBlock._(this._fetch);

  final Future<T> Function(AnalyticsRange range) _fetch;

  /// Tăng ở mỗi lượt tải; kết quả của lượt cũ bị bỏ.
  int _run = 0;
  T? _data;
  DateTime? _loadedAt;
  AppFailure? _failure;

  /// null khi chưa tải xong lần nào với khoảng này.
  T? get data => _data;
  DateTime? get loadedAt => _loadedAt;

  /// Lỗi của lượt tải gần nhất; [data] có thể vẫn là số cũ.
  AppFailure? get failure => _failure;

  void _clear() {
    _run++;
    _data = null;
    _loadedAt = null;
    _failure = null;
  }
}

/// Không tự thăm dò: tải khi mở, khi đổi khoảng và khi kéo.
class AnalyticsViewModel extends ChangeNotifier {
  AnalyticsViewModel({
    required AnalyticsRepository analytics,
    required this._clock,
  }) : overview = AnalyticsBlock._(analytics.fetchOverview),
       team = AnalyticsBlock._(analytics.fetchTeam),
       sentiment = AnalyticsBlock._(analytics.fetchSentiment);

  final Clock _clock;
  final AnalyticsBlock<AnalyticsOverview> overview;
  final AnalyticsBlock<TeamPerformance> team;
  final AnalyticsBlock<SentimentReport> sentiment;

  AnalyticsRange _range = AnalyticsRange.week;
  bool _denied = false;
  bool _disposed = false;

  AnalyticsRange get range => _range;

  /// Ba nguồn chung một quyền nên một nguồn từ chối là từ chối cả màn.
  bool get denied => _denied;

  List<AnalyticsBlock<Object>> get _blocks => [overview, team, sentiment];

  void selectRange(AnalyticsRange range) {
    if (range == _range) return;
    _range = range;
    reload();
  }

  /// Tải lại từ đầu, bỏ số đang hiện để số cũ không nằm dưới nhãn mới.
  void reload() {
    _clear();
    _denied = false;
    unawaited(load());
    _notify();
  }

  /// Tải cả ba, giữ số đang hiện tới khi có số mới.
  Future<void> load() => Future.wait([for (final b in _blocks) _load(b)]);

  void retry(AnalyticsBlock<Object> block) {
    block._failure = null;
    unawaited(_load(block));
    _notify();
  }

  Future<void> _load<T extends Object>(AnalyticsBlock<T> block) async {
    if (_disposed) return;
    final run = ++block._run;
    try {
      final data = await block._fetch(_range);
      if (_disposed || run != block._run) return;
      block
        .._data = data
        .._loadedAt = _clock.now()
        .._failure = null;
    } on SessionChangedFailure {
      return;
    } catch (error) {
      if (_disposed || run != block._run) return;
      if (error is ForbiddenFailure) {
        _denied = true;
        _clear();
      } else {
        block._failure = error is AppFailure
            ? error
            : const UnexpectedResponseFailure();
      }
    }
    _notify();
  }

  void _clear() {
    for (final block in _blocks) {
      block._clear();
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
