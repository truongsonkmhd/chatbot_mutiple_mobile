import 'package:chatbot_mutiple_mobile/models/outgoing_attachment.dart';
import 'package:chatbot_mutiple_mobile/models/person.dart';
import 'package:chatbot_mutiple_mobile/models/user.dart';
import 'package:chatbot_mutiple_mobile/repositories/auth_repository.dart';
import 'package:chatbot_mutiple_mobile/repositories/people_repository.dart';
import 'package:chatbot_mutiple_mobile/repositories/profile_repository.dart';

import 'fakes.dart';

/// Ghi lại lệnh vào [calls]; mỗi `on...` thay được để ném lỗi hoặc giữ lại.
class FakeProfileRepository implements ProfileRepository {
  FakeProfileRepository(this.auth);

  final FakeAuthRepository auth;
  final List<String> calls = [];
  Future<void> Function(String call) onCall = (_) async {};
  Future<Duration?> Function() onHeartbeat = () async => null;

  Future<void> _do(String call, AppUser Function(AppUser user) change) async {
    calls.add(call);
    await onCall(call);
    if (auth.state case SignedIn(:final user)) {
      auth.emit(SignedIn(change(user)));
    }
  }

  @override
  Future<void> reload() => _do('reload', (user) => user);
  @override
  Future<void> rename(String fullName) =>
      _do('rename $fullName', (user) => user.withProfile(fullName: fullName));
  @override
  Future<void> setPicture(OutgoingAttachment image) => _do(
    'picture ${image.filename}',
    (user) => user.withProfile(profilePic: () => '/anh'),
  );
  @override
  Future<void> removePicture() =>
      _do('remove', (user) => user.withProfile(profilePic: () => null));
  @override
  Future<void> changePassword({
    required String current,
    required String next,
  }) => _do('password $current $next', (user) => user);
  @override
  Future<void> setOnline(bool online) =>
      _do('online $online', (user) => user.withProfile(isOnline: online));

  @override
  Future<Duration?> heartbeat() {
    calls.add('beat');
    return onHeartbeat();
  }

  @override
  Uri? pictureOf(AppUser user) => null;
}

PersonSummary testPerson(int n, {PersonStage stage = PersonStage.lead}) =>
    PersonSummary(id: 'khach-$n', stage: stage, name: 'Khách số $n');

/// [rows] cắt theo trang, không lọc theo query.
class FakePeopleRepository implements PeopleRepository {
  List<PersonSummary> rows = [];
  PersonDetail person = const PersonDetail(
    id: 'khach-1',
    stage: PersonStage.lead,
    name: 'Khách số 1',
    phone: '+84900000001',
    identified: true,
  );

  final List<({PeopleQuery query, int page})> pageCalls = [];
  final List<String> calls = [];

  late Future<PeoplePage> Function(int page) onPage = (page) async {
    const size = PeopleRepository.pageSize;
    return PeoplePage(
      rows: rows.skip((page - 1) * size).take(size).toList(),
      hasMore: page * size < rows.length,
    );
  };
  Future<PeopleStats> Function() onStats = () async => const PeopleStats(
    identified: 12,
    anonymous: 30,
    signedIn: 4,
    newLeads: 3,
    customers: 5,
  );
  late Future<PersonDetail> Function() onFetch = () async => person;
  late Future<PersonDetail> Function() onWrite = () async => person;

  @override
  Future<PeoplePage> fetchPage(PeopleQuery query, {int page = 1}) {
    pageCalls.add((query: query, page: page));
    return onPage(page);
  }

  @override
  Future<PeopleStats> fetchStats() => onStats();

  @override
  Future<PersonDetail> fetch(String personId) {
    calls.add('fetch');
    return onFetch();
  }

  @override
  Future<PersonDetail> update(
    String personId, {
    String? fullName,
    String? phone,
  }) {
    calls.add('update $fullName $phone');
    return onWrite();
  }

  @override
  Future<PersonDetail> markCustomer(String personId) {
    calls.add('mark');
    return onWrite();
  }
}
