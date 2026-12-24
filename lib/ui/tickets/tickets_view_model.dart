import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/clock.dart';
import '../../core/failure.dart';
import '../../models/ticket.dart';
import '../../repositories/ticket_repository.dart';

enum TicketProblem { offline, notInPlan, denied, other }

/// Câu từ chối vì vai trò của tài khoản; các câu từ chối khác là do gói.
final _roleRefusal = RegExp(
  'permission|requires manage_',
  caseSensitive: false,
);

TicketProblem ticketProblemOf(Object error) => switch (error) {
  NetworkFailure() || TimeoutFailure() => TicketProblem.offline,
  ForbiddenFailure(:final detail) =>
    detail == null || _roleRefusal.hasMatch(detail)
        ? TicketProblem.denied
        : TicketProblem.notInPlan,
  _ => TicketProblem.other,
};

extension TicketProblemKind on TicketProblem {
  /// Không còn được xem: phải bỏ dữ liệu đang hiện.
  bool get refused =>
      this == TicketProblem.denied || this == TicketProblem.notInPlan;
}

/// Danh sách phiếu. Không tự thăm dò: tải khi mở, khi đổi bộ lọc và khi kéo.
class TicketsViewModel extends ChangeNotifier {
  TicketsViewModel({
    required this._tickets,
    required this._clock,
    required this._userId,
  });

  static const searchDelay = Duration(milliseconds: 250);
  static const maxSearchLength = 100;

  final TicketRepository _tickets;
  final Clock _clock;
  final String _userId;
  Timer? _searchTimer;
  bool _disposed = false;

  TicketQuery _query = (
    group: TicketGroup.open,
    priority: null,
    owner: TicketOwner.anyone,
    search: '',
  );

  /// Tăng ở mỗi lượt tải lại từ đầu; kết quả của lượt cũ bị bỏ.
  int _run = 0;
  int _page = 0;

  List<TicketSummary>? _rows;
  int _total = 0;
  TicketStats? _stats;
  DateTime? _loadedAt;
  TicketProblem? _problem;
  bool _hasMore = false;
  bool _loadingMore = false;
  bool _loadMoreFailed = false;

  TicketQuery get query => _query;

  /// null khi chưa tải xong lần nào với bộ lọc này.
  List<TicketSummary>? get rows => _rows;

  /// Tổng số phiếu khớp bộ lọc.
  int get total => _total;

  /// null khi chưa có; số đếm lỗi không ảnh hưởng danh sách.
  TicketStats? get stats => _stats;
  DateTime? get loadedAt => _loadedAt;

  /// Lỗi của lượt tải gần nhất; [rows] có thể vẫn còn dữ liệu cũ.
  TicketProblem? get problem => _problem;
  bool get hasMore => _hasMore;
  bool get loadingMore => _loadingMore;
  bool get loadMoreFailed => _loadMoreFailed;

  void selectGroup(TicketGroup group) => _setQuery((
    group: group,
    priority: _query.priority,
    owner: _query.owner,
    search: _query.search,
  ));

  /// null là mọi mức.
  void selectPriority(TicketPriority? priority) => _setQuery((
    group: _query.group,
    priority: priority,
    owner: _query.owner,
    search: _query.search,
  ));

  void selectOwner(TicketOwner owner) => _setQuery((
    group: _query.group,
    priority: _query.priority,
    owner: owner,
    search: _query.search,
  ));

  void searchChanged(String text) {
    _searchTimer?.cancel();
    if (_disposed) return;
    _searchTimer = _clock.timer(searchDelay, () => _applySearch(text));
  }

  void clearSearch() {
    _searchTimer?.cancel();
    _applySearch('');
  }

  void _applySearch(String text) => _setQuery((
    group: _query.group,
    priority: _query.priority,
    owner: _query.owner,
    search: String.fromCharCodes(text.trim().runes.take(maxSearchLength)),
  ));

  void _setQuery(TicketQuery query) {
    if (query == _query) return;
    _query = query;
    retry();
  }

  /// Tải lại từ đầu, bỏ dữ liệu đang hiện.
  void retry() {
    _rows = null;
    _hasMore = false;
    _problem = null;
    unawaited(load());
    _notify();
  }

  /// Tải trang đầu và số đếm, giữ dữ liệu đang hiện tới khi có bản mới.
  Future<void> load() async {
    if (_disposed) return;
    final run = ++_run;
    _loadingMore = false;
    _loadMoreFailed = false;
    unawaited(_loadStats(run));
    try {
      final page = await _tickets.fetchPage(_query, currentUserId: _userId);
      if (_disposed || run != _run) return;
      _page = 1;
      _rows = _unique(page.rows);
      _total = page.total;
      _hasMore = page.hasMore;
      _loadedAt = _clock.now();
      _problem = null;
    } on SessionChangedFailure {
      return;
    } catch (error) {
      if (_disposed || run != _run) return;
      _fail(ticketProblemOf(error));
    }
    _notify();
  }

  Future<void> _loadStats(int run) async {
    try {
      final stats = await _tickets.fetchStats();
      if (_disposed || run != _run) return;
      _stats = stats;
      _notify();
    } catch (_) {
      // Danh sách vẫn dùng được khi thiếu số đếm.
    }
  }

  Future<void> loadMore() async {
    if (_disposed || _rows == null || !_hasMore || _loadingMore) return;
    final run = _run;
    _loadingMore = true;
    _loadMoreFailed = false;
    _notify();
    try {
      final page = await _tickets.fetchPage(
        _query,
        currentUserId: _userId,
        page: _page + 1,
      );
      if (_disposed || run != _run) return;
      _page++;
      _rows = _unique([...?_rows, ...page.rows]);
      _total = page.total;
      _hasMore = page.hasMore;
    } catch (error) {
      if (_disposed || run != _run) return;
      _loadMoreFailed = error is! SessionChangedFailure;
      final problem = ticketProblemOf(error);
      if (problem.refused) _fail(problem);
    }
    _loadingMore = false;
    _notify();
  }

  /// Phiếu vừa đổi ở màn chi tiết: cập nhật tại chỗ, không mất chỗ đang cuộn.
  void apply(Ticket ticket) {
    final rows = _rows;
    if (rows == null) return;
    _rows = [for (final row in rows) row.id == ticket.id ? ticket : row];
    unawaited(_loadStats(_run));
    _notify();
  }

  void _fail(TicketProblem problem) {
    _problem = problem;
    if (!problem.refused) return;
    _rows = null;
    _stats = null;
    _hasMore = false;
  }

  /// Phiếu vừa cập nhật thì nhảy lên đầu, nên trang sau có thể lặp dòng.
  static List<TicketSummary> _unique(List<TicketSummary> rows) {
    final seen = <String>{};
    return [
      for (final row in rows)
        if (seen.add(row.id)) row,
    ];
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _searchTimer?.cancel();
    super.dispose();
  }
}
