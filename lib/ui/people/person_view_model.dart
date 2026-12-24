import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../app/people_strings.dart';
import '../../core/clock.dart';
import '../../core/failure.dart';
import '../../models/person.dart';
import '../../repositories/people_repository.dart';
import '../common/failure_text.dart';
import 'people_view_model.dart';

/// Một khách. Các lệnh ghi trả câu báo lỗi: null là xong, rỗng là phiên đã
/// đổi nên không cần báo gì.
class PersonViewModel extends ChangeNotifier {
  PersonViewModel({
    required this._people,
    required this._clock,
    required this.personId,
    required this.onChanged,
  });

  final PeopleRepository _people;
  final Clock _clock;
  final String personId;

  /// Báo cho danh sách khi vừa sửa xong.
  final ValueChanged<PersonDetail> onChanged;

  PersonDetail? _person;
  DateTime? _loadedAt;
  PeopleProblem? _problem;
  bool _gone = false;
  bool _marking = false;
  bool _disposed = false;

  /// Tăng khi có bản mới hơn; lượt đọc bắt đầu trước đó bị bỏ.
  int _version = 0;

  PersonDetail? get person => _person;
  DateTime? get loadedAt => _loadedAt;
  PeopleProblem? get problem => _problem;
  bool get gone => _gone;
  bool get marking => _marking;

  void retry() {
    _problem = null;
    unawaited(load());
    _notify();
  }

  Future<void> load() async {
    final version = ++_version;
    try {
      final person = await _people.fetch(personId);
      if (version == _version) _take(person);
    } on SessionChangedFailure {
      return;
    } catch (error) {
      if (version != _version) return;
      _gone = error is NotFoundFailure;
      _problem = peopleProblemOf(error);
      if (_gone || _problem == PeopleProblem.denied) _person = null;
      _notify();
    }
  }

  /// Chỉ gửi phần đã đổi.
  Future<String?> save({required String name, required String phone}) async {
    final person = _person;
    if (person == null) return PeopleStrings.saveFailed;
    final fullName = name.trim();
    final number = phone.trim();
    final newName = fullName == (person.name ?? '') ? null : fullName;
    final newPhone = number == (person.phone ?? '') ? null : number;
    if (newName != null && newName.isEmpty) return PeopleStrings.nameRequired;
    if (newPhone != null && newPhone.isNotEmpty && !isFullPhone(newPhone)) {
      return PeopleStrings.phoneInvalid;
    }
    if (newName == null && newPhone == null) return null;
    return _write(
      () => _people.update(personId, fullName: newName, phone: newPhone),
      failed: PeopleStrings.saveFailed,
    );
  }

  Future<String?> markCustomer() async {
    if (_marking) return null;
    _marking = true;
    _notify();
    final error = await _write(
      () => _people.markCustomer(personId),
      failed: PeopleStrings.markFailed,
    );
    _marking = false;
    _notify();
    return error;
  }

  Future<String?> _write(
    Future<PersonDetail> Function() send, {
    required String failed,
  }) async {
    try {
      final person = await send();
      _version++;
      _take(person);
      if (!_disposed) onChanged(person);
      return null;
    } on SessionChangedFailure {
      return '';
    } on AppFailure catch (failure) {
      if (failure.outcomeUnknown) {
        unawaited(load());
        return PeopleStrings.outcomeUnknown;
      }
      return _reason(failure) ?? '$failed ${failureText(failure)}';
    } catch (_) {
      return failed;
    }
  }

  static String? _reason(AppFailure failure) {
    if (failure is ForbiddenFailure) return PeopleStrings.writeDenied;
    if (failure is NotFoundFailure) return PeopleStrings.personGone;
    if (failure is! BadRequestFailure) return null;
    final detail = failure.detail ?? '';
    if (detail.contains('already belongs')) return PeopleStrings.phoneTaken;
    if (detail.contains('WhatsApp')) return PeopleStrings.phoneLocked;
    if (detail.contains('international format')) {
      return PeopleStrings.phoneInvalid;
    }
    if (detail.contains('anonymous')) return PeopleStrings.identifyFirst;
    return null;
  }

  /// Dấu cộng, mã nước rồi tới số; cho phép khoảng trắng, gạch, chấm, ngoặc.
  static bool isFullPhone(String text) =>
      RegExp(r'^\+[1-9]\d{7,14}$')
          .hasMatch(text.replaceAll(RegExp(r'[\s\-().]'), ''));

  void _take(PersonDetail person) {
    _person = person;
    _loadedAt = _clock.now();
    _problem = null;
    _gone = false;
    _notify();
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
