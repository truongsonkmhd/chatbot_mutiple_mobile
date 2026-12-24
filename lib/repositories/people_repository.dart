import '../models/person.dart';

final class PeopleQuery {
  const PeopleQuery({
    this.group = PeopleGroup.identified,
    this.stage,
    this.search = '',
  });

  final PeopleGroup group;

  /// null là mọi giai đoạn.
  final PersonStage? stage;
  final String search;
}

/// Một trang danh sách. Dòng không đọc được bị bỏ khỏi [rows].
final class PeoplePage {
  const PeoplePage({required this.rows, required this.hasMore});
  final List<PersonSummary> rows;
  final bool hasMore;
}

abstract interface class PeopleRepository {
  static const pageSize = 20;

  /// [page] tính từ 1.
  Future<PeoplePage> fetchPage(PeopleQuery query, {int page = 1});
  Future<PeopleStats> fetchStats();
  Future<PersonDetail> fetch(String personId);

  /// null thì giữ nguyên; [phone] rỗng thì xoá số.
  Future<PersonDetail> update(
    String personId, {
    String? fullName,
    String? phone,
  });
  Future<PersonDetail> markCustomer(String personId);
}
