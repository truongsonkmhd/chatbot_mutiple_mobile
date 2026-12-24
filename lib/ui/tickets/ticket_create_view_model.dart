import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../app/ticket_strings.dart';
import '../../core/failure.dart';
import '../../models/ticket.dart';
import '../../repositories/ticket_repository.dart';
import '../common/failure_text.dart';
import 'tickets_view_model.dart';

/// Tạo phiếu, có thể từ một hội thoại.
class TicketCreateViewModel extends ChangeNotifier {
  TicketCreateViewModel({
    required this._tickets,
    required this._userId,
    this.sessionId,
  });

  final TicketRepository _tickets;
  final String _userId;

  /// null là tạo tay.
  final String? sessionId;

  late bool _preparing = sessionId != null;
  Ticket? _existing;
  TicketProblem? _problem;
  ({String title, String description})? _suggestion;
  bool _submitting = false;
  bool _disposed = false;

  /// Số phiếu mới nhất trước lần gửi đầu.
  int? _after;

  /// Phiếu đã gửi mà chưa rõ kết quả.
  TicketDraft? _unsure;

  bool get preparing => _preparing;

  /// Phiếu hội thoại này đã có: mở nó thay vì tạo thêm.
  Ticket? get existing => _existing;

  /// Chưa kiểm tra được hội thoại đã có phiếu chưa.
  TicketProblem? get problem => _problem;

  /// Bản soạn sẵn từ hội thoại; null khi không có.
  ({String title, String description})? get suggestion => _suggestion;
  bool get submitting => _submitting;

  Future<void> prepare() async {
    final session = sessionId;
    if (session == null) return;
    _preparing = true;
    _problem = null;
    _notify();
    try {
      _existing = await _tickets.fetchBySession(session);
      if (_existing == null) {
        try {
          _suggestion = await _tickets.draftFromSession(session);
        } on SessionChangedFailure {
          return;
        } catch (_) {
          // Người dùng vẫn tự điền được.
        }
      }
    } on SessionChangedFailure {
      return;
    } catch (error) {
      _problem = ticketProblemOf(error);
    }
    _preparing = false;
    _notify();
  }

  /// null khi điền đúng.
  static String? check(TicketDraft draft) {
    if (draft.title.isEmpty) return TicketStrings.titleRequired;
    if (draft.title.runes.length > TicketStrings.titleMaxLength) {
      return TicketStrings.tooLong(
        TicketStrings.fieldTitle,
        TicketStrings.titleMaxLength,
      );
    }
    if (draft.description.runes.length > TicketStrings.textMaxLength) {
      return TicketStrings.tooLong(
        TicketStrings.description,
        TicketStrings.textMaxLength,
      );
    }
    final email = draft.customerEmail;
    final name = draft.customerName;
    if (email == null) {
      return name == null ? null : TicketStrings.nameNeedsEmail;
    }
    if (!_email.hasMatch(email)) return TicketStrings.emailInvalid;
    if (name != null &&
        name.runes.length > TicketStrings.customerNameMaxLength) {
      return TicketStrings.tooLong(
        TicketStrings.customerName,
        TicketStrings.customerNameMaxLength,
      );
    }
    return null;
  }

  static final _email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

  /// Phiếu đã tạo, hoặc câu báo lỗi; cả hai null là không cần báo gì.
  Future<({Ticket? ticket, String? error})> submit(TicketDraft draft) async {
    if (_submitting) return (ticket: null, error: null);
    if (check(draft) case final error?) return (ticket: null, error: error);
    _submitting = true;
    _notify();
    try {
      return await _submit(draft);
    } on SessionChangedFailure {
      return (ticket: null, error: null);
    } on AppFailure catch (failure) {
      return (ticket: null, error: _reason(failure));
    } finally {
      _submitting = false;
      _notify();
    }
  }

  Future<({Ticket? ticket, String? error})> _submit(TicketDraft draft) async {
    const unknown = (ticket: null, error: TicketStrings.createUnknown);
    final after = _after ??= await _tickets.newestNumber();
    if (_unsure case final sent?) {
      final Ticket? found;
      try {
        found = await _tickets.findCreated(
          sent,
          currentUserId: _userId,
          after: after,
        );
      } on SessionChangedFailure {
        rethrow;
      } on AppFailure {
        return unknown;
      }
      if (found != null) {
        _unsure = null;
        _after = null;
        return sent == draft
            ? (ticket: found, error: null)
            : (ticket: null, error: TicketStrings.alreadyCreated(found.code));
      }
    }
    try {
      final ticket = await _tickets.create(
        draft,
        currentUserId: _userId,
        after: after,
      );
      return (ticket: ticket, error: null);
    } on SessionChangedFailure {
      rethrow;
    } on AppFailure catch (failure) {
      if (!failure.outcomeUnknown) rethrow;
      _unsure = draft;
      return unknown;
    }
  }

  static String _reason(AppFailure failure) => switch (failure) {
    ForbiddenFailure() =>
      ticketProblemOf(failure) == TicketProblem.notInPlan
          ? TicketStrings.notInPlan
          : TicketStrings.createDenied,
    ValidationFailure() => TicketStrings.createInvalid,
    _ => '${TicketStrings.createFailed} ${failureText(failure)}',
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
