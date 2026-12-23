import 'dart:async';

import 'package:chatbot_mutiple_mobile/app/app.dart';
import 'package:chatbot_mutiple_mobile/app/strings.dart';
import 'package:chatbot_mutiple_mobile/app/theme.dart';
import 'package:chatbot_mutiple_mobile/core/failure.dart';
import 'package:chatbot_mutiple_mobile/repositories/auth_repository.dart';
import 'package:chatbot_mutiple_mobile/ui/login/login_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fakes.dart';

void main() {
  late FakeAuthRepository auth;

  setUp(() => auth = FakeAuthRepository(const SignedOut()));

  final email = find.byType(TextField).first;
  final password = find.byType(TextField).last;
  final button = find.byType(FilledButton);

  Future<void> pumpLogin(WidgetTester tester, {ThemeData? theme}) =>
      tester.pumpWidget(
        MaterialApp(
          theme: theme ?? AppTheme.light,
          home: LoginScreen(auth: auth),
        ),
      );

  Future<void> fill(WidgetTester tester) async {
    await tester.enterText(email, ' a@example.com ');
    await tester.enterText(password, ' mat khau ');
  }

  Future<void> submit(WidgetTester tester) async {
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  String textOf(WidgetTester tester, Finder field) =>
      tester.widget<TextField>(field).controller!.text;

  bool focused(WidgetTester tester, Finder field) =>
      tester.widget<TextField>(field).focusNode!.hasFocus;

  testWidgets('đăng nhập được thì rời màn, chỉ cắt khoảng trắng của email', (
    tester,
  ) async {
    await tester.pumpWidget(
      ChatBotMultiApp(
        dependencies: fakeDependencies(auth: auth),
        loginBuilder: (_, dependencies) => LoginScreen(auth: dependencies.auth),
        inboxBuilder: (_, _, _) => const Scaffold(body: Text('hộp thư')),
      ),
    );
    await fill(tester);
    await submit(tester);

    expect(auth.signInCalls, [
      (email: 'a@example.com', password: ' mat khau '),
    ]);
    expect(find.text('hộp thư'), findsOneWidget);
    expect(find.byType(LoginScreen), findsNothing);
  });

  const serverReason = 'Hãy đăng nhập bằng tài khoản công ty.';
  for (final (name, failure, message) in const [
    (
      '401',
      UnauthorizedFailure('Incorrect email or password'),
      AppStrings.loginWrongCredentials,
    ),
    (
      '403 tiếng Anh',
      ForbiddenFailure('Password sign-in is disabled'),
      AppStrings.loginForbidden,
    ),
    ('403 tiếng Việt', ForbiddenFailure(serverReason), serverReason),
    ('429', RateLimitedFailure('Too many attempts'), AppStrings.loginTooMany),
    ('5xx', ServerFailure(503), AppStrings.loginServerError),
    ('mất mạng', NetworkFailure(), AppStrings.loginNetwork),
    ('quá giờ', TimeoutFailure(), AppStrings.loginNetwork),
    ('không lưu được phiên', StorageFailure(), AppStrings.errorStorage),
  ]) {
    testWidgets('lỗi $name: báo lỗi, giữ nội dung, thử lại được', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      auth.onSignIn = (_, _) async => throw failure;
      await pumpLogin(tester);
      await fill(tester);
      await submit(tester);

      expect(find.text(message), findsOneWidget);
      expect(
        tester.getSemantics(find.text(message)),
        isSemantics(label: message, isLiveRegion: true),
      );
      expect(textOf(tester, email), ' a@example.com ');
      expect(textOf(tester, password), ' mat khau ');

      await submit(tester);
      expect(auth.signInCalls, hasLength(2));
      semantics.dispose();
    });
  }

  testWidgets('kết quả của phiên cũ không hiện lỗi', (tester) async {
    auth.onSignIn = (_, _) async => throw const SessionChangedFailure();
    await pumpLogin(tester);
    await fill(tester);
    await submit(tester);

    expect(find.byIcon(Icons.error_outline), findsNothing);
    expect(find.text(AppStrings.signIn), findsOneWidget);
  });

  testWidgets('ô trống: báo tại ô, đưa con trỏ tới ô thiếu, không gọi mạng', (
    tester,
  ) async {
    await pumpLogin(tester);
    await submit(tester);
    expect(find.text(AppStrings.emailRequired), findsOneWidget);
    expect(find.text(AppStrings.passwordRequired), findsOneWidget);
    expect(focused(tester, email), isTrue);

    await tester.enterText(email, 'a@example.com');
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.emailRequired), findsNothing);
    expect(find.text(AppStrings.passwordRequired), findsOneWidget);

    await submit(tester);
    expect(focused(tester, password), isTrue);
    expect(auth.signInCalls, isEmpty);
  });

  testWidgets('bấm đúp chỉ gửi một lần, khoá trong lúc chờ', (tester) async {
    final response = Completer<void>();
    auth.onSignIn = (_, _) => response.future;
    await pumpLogin(tester);
    await fill(tester);
    await tester.tap(button);
    await tester.tap(button);
    await tester.pump();

    expect(auth.signInCalls, hasLength(1));
    expect(find.text(AppStrings.signingIn), findsOneWidget);
    expect(tester.widget<FilledButton>(button).onPressed, isNull);
    expect(tester.widget<TextField>(email).readOnly, isTrue);
    expect(tester.widget<TextField>(password).readOnly, isTrue);

    response.completeError(const NetworkFailure());
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(button).onPressed, isNotNull);
    expect(tester.widget<TextField>(email).readOnly, isFalse);
  });

  testWidgets('bàn phím: Tiếp sang mật khẩu, Xong thì gửi', (tester) async {
    await pumpLogin(tester);
    await fill(tester);
    await tester.showKeyboard(email);
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pump();
    expect(focused(tester, password), isTrue);

    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(auth.signInCalls, hasLength(1));
    expect(focused(tester, password), isFalse);
  });

  testWidgets('hiện và ẩn mật khẩu', (tester) async {
    await pumpLogin(tester);
    expect(tester.widget<TextField>(password).obscureText, isTrue);

    await tester.tap(find.byTooltip(AppStrings.showPassword));
    await tester.pump();
    expect(tester.widget<TextField>(password).obscureText, isFalse);

    await tester.tap(find.byTooltip(AppStrings.hidePassword));
    await tester.pump();
    expect(tester.widget<TextField>(password).obscureText, isTrue);
  });

  testWidgets('hết phiên: báo lý do, lỗi mới thay thông báo cũ', (
    tester,
  ) async {
    auth = FakeAuthRepository(const SignedOut(SignedOutReason.expired));
    auth.onSignIn = (_, _) async => throw const UnauthorizedFailure();
    await pumpLogin(tester);
    expect(find.text(AppStrings.sessionExpired), findsOneWidget);

    await fill(tester);
    await submit(tester);
    expect(find.text(AppStrings.sessionExpired), findsNothing);
    expect(find.text(AppStrings.loginWrongCredentials), findsOneWidget);
  });

  testWidgets('chỉ đăng xuất được trên máy: báo khi biết kết quả', (
    tester,
  ) async {
    auth = FakeAuthRepository(const SignedOut(SignedOutReason.signedOut));
    await pumpLogin(tester);
    expect(find.byIcon(Icons.info_outline), findsNothing);

    auth.emit(const SignedOut(SignedOutReason.signedOutLocallyOnly));
    await tester.pump();
    expect(find.text(AppStrings.signedOutLocallyOnly), findsOneWidget);
  });

  testWidgets('rời màn khi đang gửi không gây lỗi', (tester) async {
    final response = Completer<void>();
    auth.onSignIn = (_, _) => response.future;
    await pumpLogin(tester);
    await fill(tester);
    await tester.tap(button);
    await tester.pump();

    await tester.pumpWidget(const SizedBox());
    response.completeError(const NetworkFailure());
    await tester.pumpAndSettle();
    auth.emit(const SignedOut(SignedOutReason.expired));
    expect(tester.takeException(), isNull);
  });

  for (final (name, theme) in [
    ('sáng', AppTheme.light),
    ('tối', AppTheme.dark),
  ]) {
    testWidgets('chữ 200% ở 360x640, nền $name: không tràn, thấy lỗi', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      auth.onSignIn = (_, _) async => throw const ForbiddenFailure();

      await pumpLogin(tester, theme: theme);
      await submit(tester);
      expect(tester.takeException(), isNull);

      await fill(tester);
      await submit(tester);
      expect(tester.takeException(), isNull);
      expect(
        find.text(AppStrings.loginForbidden).hitTestable(),
        findsOneWidget,
      );
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

      await tester.ensureVisible(find.text(AppStrings.forgotPassword));
      await tester.pumpAndSettle();
      expect(
        find.text(AppStrings.forgotPassword).hitTestable(),
        findsOneWidget,
      );
    });
  }
}
