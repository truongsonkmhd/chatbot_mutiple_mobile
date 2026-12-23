import 'package:chatbot_mutiple_mobile/app/app.dart';
import 'package:chatbot_mutiple_mobile/app/strings.dart';
import 'package:chatbot_mutiple_mobile/repositories/auth_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/fixtures.dart';

void main() {
  late FakeAuthRepository auth;
  late int closedCount;

  setUp(() => closedCount = 0);

  Future<void> pumpApp(WidgetTester tester) => tester.pumpWidget(
    ChatBotMultiApp(
      dependencies: fakeDependencies(auth: auth),
      loginBuilder: (_, _) => const Scaffold(body: Text('đăng nhập')),
      inboxBuilder: (_, _, onOpen) => Scaffold(
        body: TextButton(
          onPressed: () async {
            await onOpen(sessionId);
            closedCount++;
          },
          child: const Text('hộp thư'),
        ),
      ),
      conversationBuilder: (_, _, id) =>
          Scaffold(appBar: AppBar(), body: Text('hội thoại $id')),
    ),
  );

  final conversation = find.text('hội thoại $sessionId');

  Future<void> openConversation(WidgetTester tester) async {
    await tester.tap(find.text('hộp thư'));
    await tester.pumpAndSettle();
    expect(conversation, findsOneWidget);
  }

  testWidgets('khôi phục phiên một lần rồi vào màn đăng nhập', (tester) async {
    auth = FakeAuthRepository();
    await pumpApp(tester);
    expect(find.byType(SplashScreen), findsOneWidget);
    expect(auth.restoreCalls, 1);

    auth.emit(const SignedOut());
    await tester.pumpAndSettle();
    expect(find.text('đăng nhập'), findsOneWidget);
    expect(auth.restoreCalls, 1);
  });

  testWidgets('đăng nhập xong vào hộp thư, chữ hệ thống tiếng Việt', (
    tester,
  ) async {
    auth = FakeAuthRepository(const SignedOut());
    await pumpApp(tester);
    await auth.signIn(email: 'a@example.com', password: 'x');
    await tester.pumpAndSettle();

    expect(find.text('hộp thư'), findsOneWidget);
    final context = tester.element(find.text('hộp thư'));
    expect(MaterialLocalizations.of(context).backButtonTooltip, 'Quay lại');
  });

  testWidgets('mở hội thoại rồi quay về', (tester) async {
    auth = FakeAuthRepository.signedIn();
    await pumpApp(tester);
    await openConversation(tester);
    expect(closedCount, 0);

    // Không dùng pageBack(): hàm đó tìm nút theo nhãn tiếng Anh.
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('hộp thư'), findsOneWidget);
    expect(closedCount, 1);
  });

  testWidgets('làm mới quyền không đóng hội thoại đang mở', (tester) async {
    auth = FakeAuthRepository.signedIn();
    await pumpApp(tester);
    await openConversation(tester);

    auth.emit(SignedIn(testUser(permissions: manageAll)));
    await tester.pumpAndSettle();
    expect(conversation, findsOneWidget);
  });

  testWidgets('hết phiên thì ra đăng nhập, đúng người vào lại mở tiếp', (
    tester,
  ) async {
    auth = FakeAuthRepository.signedIn();
    await pumpApp(tester);
    await openConversation(tester);

    auth.emit(const SignedOut(SignedOutReason.expired), newEpoch: true);
    await tester.pumpAndSettle();
    expect(find.text('đăng nhập'), findsOneWidget);
    expect(conversation, findsNothing);

    auth.emit(SignedIn(testUser()), newEpoch: true);
    await tester.pumpAndSettle();
    expect(conversation, findsOneWidget);
  });

  testWidgets('người khác đăng nhập thì không mở lại hội thoại cũ', (
    tester,
  ) async {
    auth = FakeAuthRepository.signedIn();
    await pumpApp(tester);
    await openConversation(tester);

    auth.emit(const SignedOut(SignedOutReason.expired), newEpoch: true);
    await tester.pumpAndSettle();
    auth.emit(SignedIn(testUser(id: colleagueId)), newEpoch: true);
    await tester.pumpAndSettle();
    expect(find.text('hộp thư'), findsOneWidget);
    expect(conversation, findsNothing);
  });

  testWidgets('tự đăng xuất thì lần sau vào thẳng hộp thư', (tester) async {
    auth = FakeAuthRepository.signedIn();
    await pumpApp(tester);
    await openConversation(tester);

    await auth.signOut();
    await tester.pumpAndSettle();
    auth.emit(SignedIn(testUser()), newEpoch: true);
    await tester.pumpAndSettle();
    expect(find.text('hộp thư'), findsOneWidget);
    expect(conversation, findsNothing);
  });

  testWidgets('không có quyền xem: báo rõ, đăng xuất có hỏi lại', (
    tester,
  ) async {
    auth = FakeAuthRepository.signedIn(permissions: const {});
    await pumpApp(tester);
    expect(find.text(AppStrings.noAccess), findsOneWidget);

    await tester.tap(find.text(AppStrings.signOut));
    await tester.pumpAndSettle();
    await tester.tap(find.text(AppStrings.cancel));
    await tester.pumpAndSettle();
    expect(auth.signOutCalls, 0);

    await tester.tap(find.text(AppStrings.signOut));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, AppStrings.signOut),
      ),
    );
    await tester.pumpAndSettle();
    expect(auth.signOutCalls, 1);
    expect(find.text('đăng nhập'), findsOneWidget);
  });

  testWidgets('màn cấu hình không tràn ở chữ 200%, sáng và tối', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(360, 640)
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);

    for (final brightness in Brightness.values) {
      tester.platformDispatcher.platformBrightnessTestValue = brightness;
      await tester.pumpWidget(const ConfigErrorApp());
      await tester.pumpAndSettle();
      final title = find.text(AppStrings.configTitle);
      expect(title, findsOneWidget);
      expect(Theme.of(tester.element(title)).brightness, brightness);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('đăng xuất: nêu số tin chưa gửi sẽ mất', (tester) async {
    auth = FakeAuthRepository.signedIn();
    final outbox = FakeOutbox();
    await tester.pumpWidget(
      ChatBotMultiApp(
        dependencies: fakeDependencies(auth: auth, outbox: outbox),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> askSignOut() async {
      await tester.tap(find.byTooltip(AppStrings.account));
      await tester.pumpAndSettle();
      await tester.tap(find.text(AppStrings.signOut));
      await tester.pumpAndSettle();
    }

    await askSignOut();
    expect(find.text(AppStrings.signOutBody), findsOneWidget);
    await tester.tap(find.text(AppStrings.cancel));
    await tester.pumpAndSettle();

    outbox
      ..send(sessionId, 'một')
      ..send('hội thoại khác', 'hai');
    await askSignOut();
    expect(find.textContaining(AppStrings.signOutUnsent(2)), findsOneWidget);
    expect(auth.signOutCalls, 0);
  });

  testWidgets('không có quyền xem: đăng xuất cũng cảnh báo tin chưa gửi', (
    tester,
  ) async {
    auth = FakeAuthRepository.signedIn(permissions: const {});
    await tester.pumpWidget(
      ChatBotMultiApp(
        dependencies: fakeDependencies(
          auth: auth,
          outbox: FakeOutbox()..send(sessionId, 'một'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(AppStrings.signOut));
    await tester.pumpAndSettle();
    expect(find.textContaining(AppStrings.signOutUnsent(1)), findsOneWidget);
  });
}
