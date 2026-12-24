import 'dart:async';

import 'package:chatbot_mutiple_mobile/app/people_strings.dart';
import 'package:chatbot_mutiple_mobile/app/strings.dart';
import 'package:chatbot_mutiple_mobile/app/theme.dart';
import 'package:chatbot_mutiple_mobile/core/failure.dart';
import 'package:chatbot_mutiple_mobile/models/conversation.dart';
import 'package:chatbot_mutiple_mobile/models/person.dart';
import 'package:chatbot_mutiple_mobile/repositories/auth_repository.dart';
import 'package:chatbot_mutiple_mobile/ui/common/filters.dart';
import 'package:chatbot_mutiple_mobile/ui/people/people_screen.dart';
import 'package:chatbot_mutiple_mobile/ui/people/person_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../qa/support/qa_server.dart' show loadRealFont;
import '../../support/fake_clock.dart';
import '../../support/fake_profile.dart';
import '../../support/fakes.dart';
import '../../support/fixtures.dart';

final _full = PersonDetail(
  id: 'khach-1',
  stage: PersonStage.lead,
  name: 'Khách có cái tên rất dài để thử xuống dòng',
  phone: '+84900000001',
  email: 'mot.dia.chi.thu.dien.tu.rat.dai@example.com',
  identified: true,
  qualified: true,
  source: const PersonSource(channel: 'web'),
  summary: 'Hỏi giá phòng cuối tuần',
  attributes: const {'company': 'Công ty A', 'so_nguoi': 4},
  timeline: [PersonMilestone(stage: PersonStage.visitor, at: testNow)],
  conversations: [
    PersonConversation(
      sessionId: 'hoi-thoai-1',
      status: ConversationStatus.closed,
      agentName: 'Bot',
      lastMessage: 'Cảm ơn\nbạn nhé',
      createdAt: testNow,
    ),
  ],
);

void main() {
  setUpAll(loadRealFont);

  late FakePeopleRepository repo;
  late FakeAuthRepository auth;
  late List<String> opened;
  late List<String> copied;

  setUp(() {
    repo = FakePeopleRepository()
      ..rows = [for (var n = 1; n <= 25; n++) testPerson(n)];
    auth = FakeAuthRepository.signedIn();
    opened = [];
    copied = [];
  });

  Future<void> pump(WidgetTester tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map)['text'] as String);
        }
        return null;
      },
    );
    await tester.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        home: PeopleScreen(
          auth: auth,
          people: repo,
          clock: FakeClock(),
          onOpenConversation: (id) async => opened.add(id),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> openFirst(WidgetTester tester) async {
    await pump(tester);
    await tap(tester, find.byType(PersonTile).first);
  }

  testWidgets('nhóm có số đếm, lọc, cuộn tải thêm', (tester) async {
    await pump(tester);
    expect(find.text('Đã biết (12)'), findsOneWidget);
    expect(find.textContaining('7 ngày: 3'), findsOneWidget);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -3000));
    await tester.pumpAndSettle();
    expect(repo.pageCalls.last.page, 2);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 5000));
    await tester.pumpAndSettle();
    await tap(tester, find.text('Ẩn danh (30)'));
    await tap(tester, find.text('Mọi giai đoạn'));
    await tap(tester, find.widgetWithText(ListTile, 'Tiềm năng'));
    expect(repo.pageCalls.last.query.group, PeopleGroup.anonymous);
    expect(repo.pageCalls.last.query.stage, PersonStage.lead);
  });

  testWidgets('trống, lỗi, thử lại, mất quyền', (tester) async {
    repo.rows = [];
    await pump(tester);
    expect(
      find.text(PeopleStrings.groupEmpty(PeopleGroup.identified)),
      findsOneWidget,
    );
    final good = repo.onPage;
    repo.onPage = (_) async => throw const NetworkFailure();
    await pump(tester);
    expect(find.text(AppStrings.errorNetwork), findsOneWidget);
    repo
      ..onPage = good
      ..rows = [testPerson(1)];
    await tap(tester, find.text(AppStrings.retry));
    expect(find.byType(PersonTile), findsOneWidget);
    repo.onPage = (_) async => throw const ForbiddenFailure();
    await pump(tester);
    expect(find.text(PeopleStrings.denied), findsOneWidget);
    expect(find.byType(TextTab), findsNothing);
  });

  testWidgets('chi tiết: đủ phần, chép, mở hội thoại rồi đọc lại', (
    tester,
  ) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(400, 1600);
    addTearDown(tester.view.reset);
    repo.person = _full;
    await openFirst(tester);
    expect(find.text('Công ty A'), findsOneWidget);
    expect(find.text('so nguoi'), findsOneWidget);
    await tap(tester, find.byTooltip(PeopleStrings.copyPhone));
    expect(find.text(PeopleStrings.phoneCopied), findsOneWidget);
    await tester.longPress(find.text(_full.email!));
    await tester.pumpAndSettle();
    expect(copied, [_full.phone, _full.email]);
    await tap(tester, find.text('Cảm ơn bạn nhé'));
    expect(opened, ['hoi-thoai-1']);
    expect(repo.calls, ['fetch', 'fetch']);
  });

  testWidgets('đánh dấu: hỏi trước, xong thì hết nút', (tester) async {
    await openFirst(tester);
    await tap(tester, find.text(PeopleStrings.mark));
    await tap(tester, find.text(AppStrings.cancel));
    expect(repo.calls, ['fetch']);
    repo.onWrite = () async => const PersonDetail(
      id: 'khach-1',
      stage: PersonStage.customer,
      name: 'Khách số 1',
      identified: true,
    );
    await tap(tester, find.text(PeopleStrings.mark));
    await tap(tester, find.widgetWithText(FilledButton, PeopleStrings.mark));
    expect(find.text(PeopleStrings.marked), findsOneWidget);
    expect(find.text(PeopleStrings.mark), findsNothing);
  });

  testWidgets('ẩn danh: không đánh dấu được, nói rõ vì sao', (tester) async {
    repo.person = const PersonDetail(id: 'khach-1', stage: PersonStage.visitor);
    await openFirst(tester);
    expect(find.text(PeopleStrings.identifyFirst), findsOneWidget);
    expect(
      tester
          .widget<OutlinedButton>(
            find.widgetWithText(OutlinedButton, PeopleStrings.mark),
          )
          .onPressed,
      isNull,
    );
  });

  testWidgets('sửa: đang lưu thì khoá, lỗi giữ chữ, xong thì đóng', (
    tester,
  ) async {
    await openFirst(tester);
    await tap(tester, find.byTooltip(PeopleStrings.edit));
    await tester.enterText(find.byType(TextField).first, 'Tên Mới');
    final answer = Completer<PersonDetail>();
    repo.onWrite = () => answer.future;
    await tester.tap(find.text(PeopleStrings.save));
    await tester.pump();
    expect(find.text(PeopleStrings.saving), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text(PeopleStrings.editTitle), findsOneWidget);
    answer.completeError(const BadRequestFailure('already belongs'));
    await tester.pumpAndSettle();
    expect(find.text(PeopleStrings.phoneTaken), findsOneWidget);
    expect(find.text('Tên Mới'), findsOneWidget);
    repo.onWrite = () async => const PersonDetail(
      id: 'khach-1',
      stage: PersonStage.lead,
      name: 'Tên Mới',
      identified: true,
    );
    await tap(tester, find.text(PeopleStrings.save));
    expect(find.text(PeopleStrings.editTitle), findsNothing);
    expect(find.text(PeopleStrings.saved), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Tên Mới'), findsOneWidget);
  });

  testWidgets('không có quyền thì không có nút sửa', (tester) async {
    await openFirst(tester);
    auth.emit(SignedIn(testUser(permissions: const {})));
    await tester.pumpAndSettle();
    expect(find.byTooltip(PeopleStrings.edit), findsNothing);
    expect(find.text(PeopleStrings.mark), findsNothing);
  });

  testWidgets('màn rộng: không quá 720', (tester) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(1200, 800);
    addTearDown(tester.view.reset);
    await pump(tester);
    expect(tester.getSize(find.byType(PersonTile).first).width, 720);
  });

  for (final brightness in Brightness.values) {
    testWidgets('320x568 chữ 200% ${brightness.name}: không tràn, đủ nhãn', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = const Size(320, 568);
      tester.platformDispatcher
        ..textScaleFactorTestValue = 2
        ..platformBrightnessTestValue = brightness;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);

      Future<void> check() async {
        expect(tester.takeException(), isNull);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
      }

      repo.person = _full;
      await pump(tester);
      await check();
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
      await tester.pumpAndSettle();
      await check();
      await tap(tester, find.byType(PersonTile).hitTestable().first);
      await check();
      for (var i = 0; i < 5; i++) {
        await tester.drag(find.byType(ListView).last, const Offset(0, -350));
        await tester.pumpAndSettle();
        await check();
      }
      await tap(tester, find.byTooltip(PeopleStrings.edit));
      await check();
      semantics.dispose();
    });
  }
}
