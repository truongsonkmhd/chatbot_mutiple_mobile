import '../core/failure.dart';
import '../models/person.dart';
import '../repositories/people_repository.dart';
import 'api_client.dart';
import 'json_mappers.dart';
import 'person_mappers.dart';

final class ApiPeopleRepository implements PeopleRepository {
  const ApiPeopleRepository(this._api);

  final ApiClient _api;

  @override
  Future<PeoplePage> fetchPage(PeopleQuery query, {int page = 1}) async {
    final search = _searchTerm(query.search);
    final json = jsonObject(
      await _api.get(
        '/people',
        query: {
          'view': query.group.wire,
          'page': '$page',
          'page_size': '${PeopleRepository.pageSize}',
          'stage': ?query.stage?.wire,
          if (search.isNotEmpty) 'search': search,
        },
      ),
    );
    final raw = jsonList(json['items']);
    final rows = [for (final row in raw) ?personSummaryOrNull(row)];
    // Không đọc được dòng nào thì báo lỗi, đừng để trông như danh sách trống.
    if (raw.isNotEmpty && rows.isEmpty) throw const UnexpectedResponseFailure();
    final total = requiredField<int>(json, 'total');
    return PeoplePage(
      rows: rows,
      hasMore: raw.isNotEmpty && page * PeopleRepository.pageSize < total,
    );
  }

  /// Số lưu kèm mã nước, còn nhân viên quen gõ số 0 đầu: bỏ số 0 để vẫn khớp.
  static String _searchTerm(String text) {
    final term = text.trim();
    final digits = term.replaceAll(_phoneDecoration, '');
    return _localPhone.hasMatch(digits) ? digits.substring(1) : term;
  }

  static final _phoneDecoration = RegExp(r'[\s\-().]');
  static final _localPhone = RegExp(r'^0[1-9]\d{2,}$');

  @override
  Future<PeopleStats> fetchStats() async =>
      peopleStatsFromJson(await _api.get('/people/stats'));

  @override
  Future<PersonDetail> fetch(String personId) async =>
      personFromJson(await _api.get(_path(personId)));

  @override
  Future<PersonDetail> update(
    String personId, {
    String? fullName,
    String? phone,
  }) => _change(
    personId,
    () => _api.patch(
      _path(personId),
      json: {'full_name': ?fullName, 'phone': ?phone},
    ),
    achieved: (person) =>
        (fullName == null || person.name == fullName) &&
        (phone == null || _digits(person.phone) == _digits(phone)),
  );

  @override
  Future<PersonDetail> markCustomer(String personId) => _change(
    personId,
    () => _api.post('${_path(personId)}/mark-customer'),
    achieved: (person) => person.stage == PersonStage.customer,
  );

  /// Kết quả không rõ thì đọc lại chứ không gửi lại; chưa thấy thay đổi thì
  /// báo lỗi gốc.
  Future<PersonDetail> _change(
    String personId,
    Future<Object?> Function() send, {
    required bool Function(PersonDetail person) achieved,
  }) async {
    try {
      return personFromJson(await send());
    } on AppFailure catch (failure) {
      if (!failure.outcomeUnknown) rethrow;
      final PersonDetail person;
      try {
        person = await fetch(personId);
      } on SessionChangedFailure {
        rethrow;
      } on AppFailure {
        throw failure;
      }
      if (!achieved(person)) rethrow;
      return person;
    }
  }

  static String _digits(String? phone) =>
      (phone ?? '').replaceAll(RegExp(r'\D'), '');

  static String _path(String personId) =>
      '/people/${Uri.encodeComponent(personId)}';
}
