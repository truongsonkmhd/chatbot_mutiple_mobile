import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../core/clock.dart';
import '../../core/failure.dart';
import '../../core/poller.dart';
import '../../models/conversation.dart';
import '../../repositories/inbox_repository.dart';

enum InboxProblem { offline, denied, other }

typedef _Snapshot = ({
  InboxQuery query,
  InboxCounts counts,
  InboxPage page,
  int limit,
});

/// Danh sách và số đếm, tự tải lại mỗi 30 giây khi app đang hiện.
class InboxViewModel extends ChangeNotifier {
  InboxViewModel({required this._inbox, required this._clock}) {
    _poller = Poller(
      interval: pollInterval,
      clock: _clock,
      load: _load,
      onData: _onData,
      onError: _onError,
    );
  }

  static const pollInterval = Duration(seconds: 30);
  static const searchDelay = Duration(milliseconds: 250);
  static const maxSearchLength = 100;

  final InboxRepository _inbox;
  final Clock _clock;
  late final Poller<_Snapshot> _poller;
  Timer? _searchTimer;
  bool _disposed = false;
  bool _visible = true;

  /// Còn nợ một lượt tải: chưa bắt đầu, hoặc bị dừng giữa chừng.
  bool _due = true;

  // null: chưa chọn, lượt tải đầu sẽ chọn theo số đếm.
  InboxView? _view;
  InboxSort? _sort;
  String? _channel;
  String _search = '';

  /// Tăng khi đổi mục, sắp xếp hay từ khoá, để bỏ trang tải thêm của lượt cũ.
  int _queryVersion = 0;

  List<ConversationSummary>? _rows;

  /// Thứ tự mới, chờ người dùng về đầu danh sách mới áp dụng.
  List<ConversationSummary>? _pending;

  /// Số dòng server đã trả, kể cả dòng hỏng đã bỏ: vị trí trang kế.
  int _rawCount = 0;
  InboxCounts? _counts;
  DateTime? _loadedAt;
  InboxProblem? _problem;
  bool _atTop = true;
  bool _hasMore = false;
  bool _loadingMore = false;
  bool _loadMoreFailed = false;

  InboxView? get view => _view;
  InboxSort? get sort => _sort;
  String? get channel => _channel;
  String get search => _search;

  /// null khi chưa tải xong lần nào với bộ lọc này.
  List<ConversationSummary>? get rows => _rows;
  InboxCounts? get counts => _counts;
  DateTime? get loadedAt => _loadedAt;

  /// Lỗi của lượt tải gần nhất; [rows] có thể vẫn còn dữ liệu cũ.
  InboxProblem? get problem => _problem;
  bool get hasUpdates => _pending != null;
  bool get hasMore => _hasMore;
  bool get loadingMore => _loadingMore;
  bool get loadMoreFailed => _loadMoreFailed;

  /// Bản đầy đủ nhất đang có, kể cả phần chưa hiện.
  List<ConversationSummary> get _latest => _pending ?? _rows ?? const [];

  void start() => _syncPolling();

  /// App ra nền.
  void hide() {
    _visible = false;
    _syncPolling();
  }

  /// App hiện lại: tải ngay.
  void show() {
    _visible = true;
    reload();
  }

  /// Bỏ lượt đang chạy (có thể đã cũ) và tải lại ngay, giữ dữ liệu trên màn.
  void reload() {
    if (_disposed) return;
    _poller.stop();
    _due = true;
    _syncPolling();
  }

  /// Kéo để làm mới.
  Future<void> refresh() => _poller.refresh();

  void retry() {
    _problem = null;
    reload();
    _notify();
  }

  void select(InboxView view, {String? channel}) {
    if (view == _view && channel == _channel) return;
    _view = view;
    _channel = channel;
    _sort = _defaultSort(view);
    _queryChanged();
  }

  void setSort(InboxSort sort) {
    if (sort == _sort) return;
    _sort = sort;
    _queryChanged();
  }

  void searchChanged(String text) {
    _searchTimer?.cancel();
    if (_disposed) return;
    _searchTimer = _clock.timer(searchDelay, () => _applySearch(text));
  }

  void clearSearch() {
    _searchTimer?.cancel();
    _applySearch('');
  }

  void _applySearch(String text) {
    // Server đếm theo mã ký tự, ô nhập đếm theo chữ hiển thị.
    final search = String.fromCharCodes(
      text.trim().runes.take(maxSearchLength),
    );
    if (search == _search) return;
    _search = search;
    _queryChanged();
  }

  void _queryChanged() {
    if (_disposed) return;
    _queryVersion++;
    _rows = null;
    _pending = null;
    _rawCount = 0;
    _problem = null;
    _atTop = true;
    _hasMore = false;
    _loadingMore = false;
    _loadMoreFailed = false;
    reload();
    _notify();
  }

  void setAtTop(bool atTop) {
    if (atTop == _atTop) return;
    _atTop = atTop;
    if (atTop && hasUpdates) applyUpdates();
  }

  void applyUpdates() {
    final pending = _pending;
    if (pending == null) return;
    _rows = pending;
    _pending = null;
    _atTop = true;
    _notify();
  }

  Future<void> loadMore() async {
    final view = _view;
    final sort = _sort;
    if (_disposed ||
        _rows == null ||
        view == null ||
        sort == null ||
        !_hasMore ||
        _loadingMore) {
      return;
    }
    final version = _queryVersion;
    _loadingMore = true;
    _loadMoreFailed = false;
    _syncPolling();
    _notify();
    try {
      final page = await _inbox.fetchPage(_query(view, sort), skip: _rawCount);
      if (_disposed || version != _queryVersion) return;
      _rawCount += page.rawCount;
      _rows = _unique([...?_rows, ...page.rows]);
      if (_pending case final pending?) {
        _pending = _unique([...pending, ...page.rows]);
      }
      _hasMore = page.rawCount == InboxRepository.pageSize;
    } catch (error) {
      if (_disposed || version != _queryVersion) return;
      _loadMoreFailed = error is! SessionChangedFailure;
      if (error is ForbiddenFailure) _deny();
    }
    _loadingMore = false;
    _syncPolling();
    _notify();
  }

  void _syncPolling() {
    if (_disposed) return;
    if (_visible && !_loadingMore) {
      _poller.start(immediately: _due);
    } else {
      _poller.stop();
    }
  }

  Future<_Snapshot> _load() async {
    _due = true;
    final now = _clock.now().toLocal();
    final countsLoad = _inbox.fetchCounts(
      todayStart: DateTime(now.year, now.month, now.day),
    );
    final limit = _rawCount.clamp(
      InboxRepository.pageSize,
      InboxRepository.maxLimit,
    );
    if (_view case final view?) {
      final query = _query(view, _sort ?? _defaultSort(view));
      final (counts, page) = await (
        countsLoad,
        _inbox.fetchPage(query, limit: limit),
      ).wait;
      return (query: query, counts: counts, page: page, limit: limit);
    }
    final counts = await countsLoad;
    final view = counts.waitingForHuman > 0
        ? InboxView.waiting
        : InboxView.open;
    final query = _query(view, _sort ?? _defaultSort(view));
    final page = await _inbox.fetchPage(query, limit: limit);
    return (query: query, counts: counts, page: page, limit: limit);
  }

  void _onData(_Snapshot data) {
    _due = false;
    _view = data.query.view;
    _sort = data.query.sort;
    _counts = data.counts;
    _loadedAt = _clock.now();
    _problem = null;
    _loadMoreFailed = false;

    final held = _latest;
    final heldIds = _ids(held).toSet();
    final page = data.page.rows;
    final full = data.page.rawCount == data.limit;
    // Phần đuôi nằm ngoài giới hạn một lượt tải.
    final tail = full ? max(0, _rawCount - data.limit) : 0;
    final latest = _unique([...page, ...held.skip(max(0, held.length - tail))]);
    _rawCount = data.page.rawCount + tail;
    // Đã biết là hết mà không có dòng mới thì vẫn là hết.
    final nothingNew = _rows != null && _ids(page).every(heldIds.contains);
    _hasMore = full && (_hasMore || !nothingNew);

    final rows = _rows;
    if (rows == null || _atTop || listEquals(_ids(rows), _ids(latest))) {
      _rows = latest;
      _pending = null;
    } else {
      // Đang đọc giữa danh sách: cập nhật nội dung, giữ nguyên thứ tự.
      final fresh = {for (final row in latest) row.sessionId: row};
      _rows = [for (final row in rows) fresh[row.sessionId] ?? row];
      _pending = latest;
    }
    _notify();
  }

  void _onError(Object error) {
    _due = false;
    final failure = switch (error) {
      ParallelWaitError(errors: (final AsyncError? a, final AsyncError? b)) =>
        a?.error ?? b?.error,
      _ => error,
    };
    if (failure is SessionChangedFailure) return;
    _problem = switch (failure) {
      NetworkFailure() || TimeoutFailure() => InboxProblem.offline,
      ForbiddenFailure() => InboxProblem.denied,
      _ => InboxProblem.other,
    };
    if (_problem == InboxProblem.denied) _deny();
    _notify();
  }

  /// Mất quyền xem: không giữ dữ liệu khách trên màn.
  void _deny() {
    _problem = InboxProblem.denied;
    _rows = null;
    _pending = null;
    _rawCount = 0;
    _counts = null;
    _atTop = true;
    _hasMore = false;
    _loadMoreFailed = false;
  }

  InboxQuery _query(InboxView view, InboxSort sort) =>
      InboxQuery(view: view, sort: sort, search: _search, channel: _channel);

  static InboxSort _defaultSort(InboxView view) =>
      view == InboxView.waiting ? InboxSort.waitingLongest : InboxSort.newest;

  static List<String> _ids(List<ConversationSummary> rows) => [
    for (final row in rows) row.sessionId,
  ];

  /// Giữ lần xuất hiện đầu của mỗi hội thoại.
  static List<ConversationSummary> _unique(List<ConversationSummary> rows) {
    final seen = <String>{};
    return [
      for (final row in rows)
        if (seen.add(row.sessionId)) row,
    ];
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _searchTimer?.cancel();
    _poller.dispose();
    super.dispose();
  }
}
