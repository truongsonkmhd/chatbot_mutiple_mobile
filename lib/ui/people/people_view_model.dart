import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/clock.dart';
import '../../core/failure.dart';
import '../../models/person.dart';
import '../../repositories/people_repository.dart';

enum PeopleProblem { offline, denied, other }

PeopleProblem peopleProblemOf(Object error) => switch (error) {
  NetworkFailure() || TimeoutFailure() => PeopleProblem.offline,
  ForbiddenFailure() => PeopleProblem.denied,
  _ => PeopleProblem.other,
};

/// Danh sách khách. Không tự thăm dò: tải khi mở, khi đổi bộ lọc và khi kéo.
class PeopleViewModel extends ChangeNotifier {
  PeopleViewModel({required this._people, required this._clock});

  static const searchDelay = Duration(milliseconds: 250);
  static const maxSearchLength = 100;

  final PeopleRepository _people;
  final Clock _clock;
  Timer? _searchTimer;
  bool _disposed = false;

  PeopleQuery _query = const PeopleQuery();

  /// Tăng ở mỗi lượt tải lại từ đầu; kết quả của lượt cũ bị bỏ.
  int _run = 0;
  int _page = 0;

  List<PersonSummary>? _rows;
  PeopleStats? _stats;
  DateTime? _loadedAt;
  PeopleProblem? _problem;
  bool _hasMore = false;
  bool _loadingMore = false;
  bool _loadMoreFailed = false;

  PeopleQuery get query => _query;

  /// null khi chưa tải xong lần nào với bộ lọc này.
  List<PersonSummary>? get rows => _rows;

  /// null khi chưa có; số đếm lỗi không ảnh hưởng danh sách.
  PeopleStats? get stats => _stats;
  DateTime? get loadedAt => _loadedAt;

  /// Lỗi của lượt tải gần nhất; [rows] có thể vẫn còn dữ liệu cũ.
  PeopleProblem? get problem => _problem;
  bool get hasMore => _hasMore;
  bool get loadingMore => _loadingMore;
  bool get loadMoreFailed => _loadMoreFailed;

  void selectGroup(PeopleGroup group) {
    if (group == _query.group) return;
    _setQuery(
      PeopleQuery(group: group, stage: _query.stage, search: _query.search),
    );
  }

  /// null là mọi giai đoạn.
  void selectStage(PersonStage? stage) {
    if (stage == _query.stage) return;
    _setQuery(
      PeopleQuery(group: _query.group, stage: stage, search: _query.search),
    );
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
    final search = String.fromCharCodes(
      text.trim().runes.take(maxSearchLength),
    );
    if (search == _query.search) return;
    _setQuery(
      PeopleQuery(group: _query.group, stage: _query.stage, search: search),
    );
  }

  void _setQuery(PeopleQuery query) {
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

  /// Tải trang đầu và số tổng quan, giữ dữ liệu đang hiện tới khi có bản mới.
  Future<void> load() async {
    if (_disposed) return;
    final run = ++_run;
    _loadingMore = false;
    _loadMoreFailed = false;
    unawaited(_loadStats(run));
    try {
      final page = await _people.fetchPage(_query);
      if (_disposed || run != _run) return;
      _page = 1;
      _rows = _unique(page.rows);
      _hasMore = page.hasMore;
      _loadedAt = _clock.now();
      _problem = null;
    } on SessionChangedFailure {
      return;
    } catch (error) {
      if (_disposed || run != _run) return;
      _fail(peopleProblemOf(error));
    }
    _notify();
  }

  Future<void> _loadStats(int run) async {
    try {
      final stats = await _people.fetchStats();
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
      final page = await _people.fetchPage(_query, page: _page + 1);
      if (_disposed || run != _run) return;
      _page++;
      _rows = _unique([...?_rows, ...page.rows]);
      _hasMore = page.hasMore;
    } catch (error) {
      if (_disposed || run != _run) return;
      _loadMoreFailed = error is! SessionChangedFailure;
      if (error is ForbiddenFailure) _fail(PeopleProblem.denied);
    }
    _loadingMore = false;
    _notify();
  }

  /// Khách vừa sửa ở màn chi tiết: cập nhật tại chỗ, không mất chỗ đang cuộn.
  void apply(String id, PersonDetail person) {
    final rows = _rows;
    if (rows == null) return;
    _rows = [
      for (final row in rows)
        if (row.id != id)
          row
        else
          PersonSummary(
            id: id,
            stage: person.stage,
            name: person.name,
            email: person.email,
            phone: person.phone,
            qualified: person.qualified,
            source: person.source,
            lastActivity: row.lastActivity,
          ),
    ];
    unawaited(_loadStats(_run));
    _notify();
  }

  void _fail(PeopleProblem problem) {
    _problem = problem;
    if (problem != PeopleProblem.denied) return;
    // Mất quyền xem: không giữ dữ liệu khách trên màn.
    _rows = null;
    _stats = null;
    _hasMore = false;
  }

  /// Khách vừa nhắn thì nhảy lên đầu, nên trang sau có thể lặp dòng.
  static List<PersonSummary> _unique(List<PersonSummary> rows) {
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
