import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../app/ticket_strings.dart';
import '../../core/clock.dart';
import '../../core/failure.dart';
import '../../models/ticket.dart';
import '../../repositories/ticket_repository.dart';
import '../common/failure_text.dart';
import 'tickets_view_model.dart';

/// Việc đang ghi lên máy chủ.
enum TicketWork { saving, resolving, reopening, commenting }

/// Một phiếu. Các lệnh ghi trả câu báo lỗi: null là xong, rỗng là không cần
/// báo gì (phiên đã đổi hoặc đang có lệnh khác).
class TicketViewModel extends ChangeNotifier {
  TicketViewModel({
    required this._tickets,
    required this._clock,
    required this.ticketId,
    required this.userId,
    required this.onChanged,
  });

  final TicketRepository _tickets;
  final Clock _clock;
  final String ticketId;
  final String userId;

  /// Báo cho danh sách khi có bản mới.
  final ValueChanged<Ticket> onChanged;

  TicketDetail? _detail;
  TicketFindings? _findings;
  DateTime? _loadedAt;
  TicketProblem? _problem;
  bool _gone = false;
  TicketWork? _work;
  bool _disposed = false;

  /// Tăng khi có bản mới hơn; lượt đọc bắt đầu trước đó bị bỏ.
  int _version = 0;

  /// Chữ đang gõ, theo loại bình luận (khoá là `internal`).
  final Map<bool, String> _drafts = {};

  /// Bình luận đã gửi mà chưa rõ kết quả, kèm các hoạt động có trước đó.
  ({TicketComment comment, Set<String> knownIds})? _unsure;

  TicketDetail? get detail => _detail;

  /// null khi phiếu chưa từng được điều tra hoặc không đọc được.
  TicketFindings? get findings => _findings;
  DateTime? get loadedAt => _loadedAt;
  TicketProblem? get problem => _problem;
  bool get gone => _gone;
  TicketWork? get work => _work;

  String draft({required bool internal}) => _drafts[internal] ?? '';
  bool get hasDraft => _drafts.values.any((text) => text.trim().isNotEmpty);
  void setDraft(String text, {required bool internal}) =>
      _drafts[internal] = text;

  void retry() {
    _problem = null;
    unawaited(load());
    _notify();
  }

  Future<void> load() async {
    final version = ++_version;
    try {
      final detail = await _tickets.fetch(ticketId);
      if (version == _version && !_disposed) _take(detail);
    } on SessionChangedFailure {
      return;
    } catch (error) {
      if (version != _version) return;
      _gone = error is NotFoundFailure;
      _problem = ticketProblemOf(error);
      if (_gone || _problem!.refused) _detail = null;
      _notify();
    }
  }

  void _take(TicketDetail detail) {
    _detail = detail;
    _loadedAt = _clock.now();
    _problem = null;
    _gone = false;
    onChanged(detail.ticket);
    unawaited(_loadFindings(detail));
    _notify();
  }

  Future<void> _loadFindings(TicketDetail detail) async {
    if (!detail.runs.any((run) => run.investigation)) return;
    final version = _version;
    try {
      final findings = await _tickets.fetchFindings(ticketId);
      if (version != _version) return;
      _findings = findings;
      _notify();
    } catch (_) {
      // Phiếu vẫn dùng được khi thiếu phần này.
    }
  }

  Future<String?> setStatus(TicketStatus status) => _change(
    TicketWork.saving,
    () => _tickets.setStatus(ticketId, status),
    failed: TicketStrings.saveFailed,
  );

  Future<String?> setPriority(TicketPriority priority) => _change(
    TicketWork.saving,
    () => _tickets.setPriority(ticketId, priority),
    failed: TicketStrings.saveFailed,
  );

  /// null là bỏ người phụ trách.
  Future<String?> assign(String? assigneeId) => _change(
    TicketWork.saving,
    () => _tickets.assign(ticketId, assigneeId),
    failed: TicketStrings.saveFailed,
    notFound: assigneeId == null ? null : TicketStrings.assigneeGone,
  );

  Future<String?> resolve(TicketOutcome outcome, String customerMessage) async {
    final message = customerMessage.trim();
    if (message.runes.length > TicketStrings.textMaxLength) {
      return TicketStrings.tooLong(
        TicketStrings.messageToCustomer,
        TicketStrings.textMaxLength,
      );
    }
    return _change(
      TicketWork.resolving,
      () => _tickets.resolve(
        ticketId,
        outcome: outcome,
        customerMessage: message,
      ),
      failed: TicketStrings.resolveFailed,
      rejected: _detail?.ticket.status == TicketStatus.triaging
          ? TicketStrings.stillTriaging
          : null,
    );
  }

  Future<String?> reopen() => _change(
    TicketWork.reopening,
    () => _tickets.reopen(ticketId),
    failed: TicketStrings.reopenFailed,
  );

  /// Gửi chữ đang gõ của loại này; xong thì xoá chữ.
  Future<String?> sendComment({required bool internal}) async {
    final body = draft(internal: internal).trim();
    if (body.isEmpty) return TicketStrings.commentRequired;
    if (body.runes.length > TicketStrings.commentMaxLength) {
      return TicketStrings.tooLong(
        internal ? TicketStrings.writeNote : TicketStrings.writeCustomer,
        TicketStrings.commentMaxLength,
      );
    }
    final detail = _detail;
    if (_work != null || detail == null) return '';
    final comment = (body: body, internal: internal);
    final unknown = internal
        ? TicketStrings.noteUnknown
        : TicketStrings.customerUnknown;
    return _run(TicketWork.commenting, () async {
      if (_unsure case final sent?) {
        final TicketActivity? found;
        try {
          found = await _tickets.findComment(
            ticketId,
            sent.comment,
            currentUserId: userId,
            knownIds: sent.knownIds,
          );
        } on SessionChangedFailure {
          rethrow;
        } on AppFailure {
          return unknown;
        }
        if (found != null) {
          _unsure = null;
          _addActivity(found);
          if (sent.comment != comment) return TicketStrings.commentAlreadySent;
          _drafts.remove(internal);
          return null;
        }
      }
      final knownIds =
          _unsure?.knownIds ?? {for (final a in detail.activities) a.id};
      try {
        final activity = await _tickets.addComment(
          ticketId,
          comment,
          currentUserId: userId,
          knownIds: knownIds,
        );
        _unsure = null;
        _drafts.remove(internal);
        _addActivity(activity);
        return null;
      } on SessionChangedFailure {
        rethrow;
      } on AppFailure catch (failure) {
        if (failure.outcomeUnknown) {
          _unsure = (comment: comment, knownIds: knownIds);
          unawaited(load());
          return unknown;
        }
        if (failure is ForbiddenFailure &&
            ticketProblemOf(failure) == TicketProblem.denied) {
          return internal
              ? TicketStrings.noteDenied
              : TicketStrings.customerDenied;
        }
        return _reason(failure) ??
            '${internal ? TicketStrings.noteFailed : TicketStrings.customerFailed} '
                '${failureText(failure)}';
      }
    });
  }

  void _addActivity(TicketActivity activity) {
    _detail = _detail?.withActivity(activity);
    unawaited(load());
  }

  Future<String?> _change(
    TicketWork work,
    Future<Ticket> Function() send, {
    required String failed,
    String? notFound,
    String? rejected,
  }) => _run(work, () async {
    try {
      final ticket = await send();
      _detail = _detail?.withTicket(ticket);
      if (!_disposed) onChanged(ticket);
      // Đọc lại để có hoạt động mới.
      unawaited(load());
      return null;
    } on SessionChangedFailure {
      rethrow;
    } on AppFailure catch (failure) {
      unawaited(load());
      if (failure.outcomeUnknown) return TicketStrings.outcomeUnknown;
      if (failure is NotFoundFailure && notFound != null) return notFound;
      if (failure is BadRequestFailure && rejected != null) return rejected;
      return _reason(failure) ?? '$failed ${failureText(failure)}';
    }
  });

  /// Mỗi lúc một lệnh ghi.
  Future<String?> _run(
    TicketWork work,
    Future<String?> Function() action,
  ) async {
    if (_work != null) return '';
    _work = work;
    // Lượt đọc đang chạy có thể trả bản trước khi ghi.
    _version++;
    _notify();
    try {
      return await action();
    } on SessionChangedFailure {
      return '';
    } finally {
      _work = null;
      _notify();
    }
  }

  static String? _reason(AppFailure failure) => switch (failure) {
    ForbiddenFailure() =>
      ticketProblemOf(failure) == TicketProblem.notInPlan
          ? TicketStrings.notInPlan
          : TicketStrings.writeDenied,
    NotFoundFailure() => TicketStrings.ticketGone,
    BadRequestFailure() || ConflictFailure() => TicketStrings.stateMoved,
    _ => null,
  };

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
