import 'dart:async';

import 'package:chatbot_mutiple_mobile/app/people_strings.dart';
import 'package:chatbot_mutiple_mobile/core/failure.dart';
import 'package:chatbot_mutiple_mobile/models/person.dart';
import 'package:chatbot_mutiple_mobile/repositories/people_repository.dart';
import 'package:chatbot_mutiple_mobile/ui/people/people_view_model.dart';
import 'package:chatbot_mutiple_mobile/ui/people/person_view_model.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_clock.dart';
import '../../support/fake_profile.dart';

void main() {
  late FakeClock clock;
  late FakePeopleRepository repo;

  setUp(() {
    clock = FakeClock();
    repo = FakePeopleRepository();
  });

  group('danh sách', () {
    late PeopleViewModel vm;
    setUp(() {
      vm = PeopleViewModel(people: repo, clock: clock);
      repo.rows = [for (var n = 1; n <= 45; n++) testPerson(n)];
    });
    tearDown(() => vm.dispose());

    test('tải từng trang, bỏ dòng lặp, dừng ở trang cuối', () async {
      await vm.load();
      expect(vm.rows, hasLength(20));
      expect(vm.stats!.customers, 5);
      // Khách mới chen lên đầu: trang 2 lặp lại một dòng.
      repo.rows = [testPerson(99), ...repo.rows];
      await Future.wait([vm.loadMore(), vm.loadMore()]);
      expect(vm.rows, hasLength(39));
      await vm.loadMore();
      expect(vm.hasMore, isFalse);
      await vm.loadMore();
      expect(repo.pageCalls.map((call) => call.page), [1, 2, 3]);
    });

    test('đổi bộ lọc trong lúc tải: kết quả cũ bị bỏ', () async {
      final old = Completer<PeoplePage>();
      repo.onPage = (_) => old.future;
      final first = vm.load();
      repo.onPage = (_) async =>
          PeoplePage(rows: [testPerson(2)], hasMore: false);
      vm.selectStage(PersonStage.customer);
      await pumpEventQueue();
      old.complete(PeoplePage(rows: [testPerson(1)], hasMore: true));
      await first;
      expect(vm.rows!.single.id, 'khach-2');
      vm
        ..selectStage(PersonStage.customer)
        ..selectGroup(PeopleGroup.identified);
      expect(repo.pageCalls, hasLength(2));
      expect(repo.pageCalls.last.query.stage, PersonStage.customer);
    });

    test('tìm: chờ gõ xong, cắt dài, xoá là tải lại ngay', () async {
      vm
        ..searchChanged('l')
        ..searchChanged('  ${'a' * 150} ');
      await clock.elapse(const Duration(milliseconds: 249));
      expect(repo.pageCalls, isEmpty);
      await clock.elapse(const Duration(milliseconds: 1));
      expect(repo.pageCalls.single.query.search, 'a' * 100);
      vm.clearSearch();
      expect(repo.pageCalls.last.query.search, '');
    });

    test('lỗi: giữ dữ liệu cũ; mất quyền thì xoá', () async {
      final failing = <Object>[
        const NetworkFailure(),
        const ForbiddenFailure(),
      ];
      await vm.load();
      repo.onPage = (_) async => throw failing.first;
      await vm.load();
      expect((vm.problem, vm.rows!.length), (PeopleProblem.offline, 20));
      await vm.loadMore();
      expect((vm.loadMoreFailed, vm.rows!.length), (true, 20));
      failing.removeAt(0);
      await vm.load();
      expect(
        (vm.problem, vm.rows, vm.stats),
        (PeopleProblem.denied, null, null),
      );
    });

    test('số tổng quan lỗi thì danh sách vẫn hiện', () async {
      repo.onStats = () async => throw const NetworkFailure();
      await vm.load();
      expect((vm.stats, vm.problem, vm.rows!.length), (null, null, 20));
    });

    test('khách vừa sửa cập nhật tại chỗ', () async {
      await vm.load();
      vm.apply(
        'khach-3',
        const PersonDetail(
          id: 'khach-3',
          stage: PersonStage.customer,
          name: 'Tên Mới',
          identified: true,
        ),
      );
      expect(vm.rows![2].name, 'Tên Mới');
      expect(vm.rows![2].stage, PersonStage.customer);
      expect(repo.pageCalls, hasLength(1));
    });
  });

  group('chi tiết', () {
    late PersonViewModel vm;
    final changed = <PersonDetail>[];
    setUp(() {
      changed.clear();
      vm = PersonViewModel(
        people: repo,
        clock: clock,
        personId: 'khach-1',
        onChanged: changed.add,
      );
    });
    tearDown(() => vm.dispose());

    Future<String?> save({String? name, String? phone}) => vm.save(
      name: name ?? vm.person!.name!,
      phone: phone ?? vm.person!.phone!,
    );

    test('chỉ gửi phần đổi, chặn trước khi gửi', () async {
      await vm.load();
      expect(await save(name: ' '), PeopleStrings.nameRequired);
      for (final phone in ['0900000001', '+84', 'abc', '+0900000001']) {
        expect(await save(phone: phone), PeopleStrings.phoneInvalid);
      }
      expect(await save(), isNull);
      expect(repo.calls, ['fetch']);
      expect(await save(name: ' B '), isNull);
      expect(await save(phone: '+84 (900) 000-002'), isNull);
      expect(await save(phone: ''), isNull);
      expect(repo.calls.skip(1), [
        'update B null',
        'update null +84 (900) 000-002',
        'update null ',
      ]);
      expect(changed, hasLength(3));
    });

    test('lời báo theo lỗi', () async {
      await vm.load();
      for (final (failure, text) in <(AppFailure, String)>[
        (
          const BadRequestFailure('That number already belongs to another'),
          PeopleStrings.phoneTaken,
        ),
        (
          const BadRequestFailure('This is their WhatsApp number'),
          PeopleStrings.phoneLocked,
        ),
        (const ForbiddenFailure(), PeopleStrings.writeDenied),
        (const NotFoundFailure(), PeopleStrings.personGone),
        (const SessionChangedFailure(), ''),
      ]) {
        repo.onWrite = () async => throw failure;
        expect(await save(name: 'B'), text);
      }
      expect(repo.calls.where((call) => call == 'fetch'), hasLength(1));
      repo.onWrite = () async => throw const TimeoutFailure();
      expect(await save(name: 'B'), PeopleStrings.outcomeUnknown);
      await pumpEventQueue();
      expect(repo.calls.where((call) => call == 'fetch'), hasLength(2));
      expect(changed, isEmpty);
    });

    test('bản đọc bắt đầu trước khi sửa không đè bản vừa sửa', () async {
      await vm.load();
      final old = Completer<PersonDetail>();
      repo.onFetch = () => old.future;
      final load = vm.load();
      repo.onWrite = () async => const PersonDetail(
        id: 'khach-1',
        stage: PersonStage.customer,
        identified: true,
      );
      expect(await vm.markCustomer(), isNull);
      old.complete(repo.person);
      await load;
      expect(vm.person!.stage, PersonStage.customer);
      expect(vm.marking, isFalse);
    });

    test('khách không còn thì bỏ dữ liệu', () async {
      await vm.load();
      repo.onFetch = () async => throw const NotFoundFailure();
      await vm.load();
      expect((vm.person, vm.gone), (null, true));
    });
  });

  test('chữ: tên thay thế, nguồn, giá trị thuộc tính', () {
    expect(PeopleStrings.nameOf(phone: '1'), '1');
    expect(PeopleStrings.nameOf(), PeopleStrings.anonymous);
    expect(PeopleStrings.shortId('abcdefghij'), '#abcdefgh');
    expect(
      PeopleStrings.sourceLabel(
        const PersonSource(channel: 'web', pageUrl: 'https://vidu.com/gia?x=1'),
      ),
      'vidu.com/gia',
    );
    expect(PeopleStrings.sourceLabel(const PersonSource()), isNull);
    expect(PeopleStrings.attributeLabel('so_nguoi'), 'so nguoi');
    expect(
      PeopleStrings.attributeValue([
        true,
        null,
        {'company': 'A'},
      ]),
      'Có, Chưa có, Công ty: A',
    );
  });
}
