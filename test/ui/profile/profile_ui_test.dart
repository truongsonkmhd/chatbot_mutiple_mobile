import 'dart:async';
import 'dart:typed_data';

import 'package:chatbot_mutiple_mobile/app/profile_strings.dart';
import 'package:chatbot_mutiple_mobile/app/strings.dart';
import 'package:chatbot_mutiple_mobile/app/theme.dart';
import 'package:chatbot_mutiple_mobile/core/failure.dart';
import 'package:chatbot_mutiple_mobile/models/outgoing_attachment.dart';
import 'package:chatbot_mutiple_mobile/repositories/auth_repository.dart';
import 'package:chatbot_mutiple_mobile/repositories/image_library.dart';
import 'package:chatbot_mutiple_mobile/ui/common/section_card.dart';
import 'package:chatbot_mutiple_mobile/ui/profile/profile_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../qa/support/qa_server.dart' show loadRealFont;
import '../../support/fake_profile.dart';
import '../../support/fakes.dart';
import '../../support/fixtures.dart';

void main() {
  setUpAll(loadRealFont);

  late FakeAuthRepository auth;
  late FakeProfileRepository profile;
  late FakeImageLibrary images;

  setUp(() {
    auth = FakeAuthRepository.signedIn();
    profile = FakeProfileRepository(auth);
    images = FakeImageLibrary();
  });

  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        home: ProfileScreen(auth: auth, profile: profile, images: images),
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

  final nameField = find.widgetWithText(TextField, ProfileStrings.fullName);
  String nameText(WidgetTester tester) =>
      tester.widget<TextField>(nameField).controller!.text;

  testWidgets('đổi tên: nút chỉ hiện khi khác, lỗi giữ chữ', (tester) async {
    await pump(tester);
    expect(profile.calls, ['reload']);
    expect(find.text(ProfileStrings.save), findsNothing);
    await tester.enterText(nameField, '  ');
    await tester.pump();
    await tap(tester, find.text(ProfileStrings.save));
    expect(find.text(ProfileStrings.nameRequired), findsOneWidget);
    profile.onCall = (_) async => throw const TimeoutFailure();
    await tester.enterText(nameField, ' Tên Mới ');
    await tester.pump();
    await tap(tester, find.text(ProfileStrings.save));
    expect(find.text(ProfileStrings.outcomeUnknown), findsOneWidget);
    expect(nameText(tester), ' Tên Mới ');
    expect(profile.calls.skip(1), ['rename Tên Mới']);
    profile.onCall = (_) async {};
    await tap(tester, find.text(ProfileStrings.save));
    expect(find.text(ProfileStrings.nameSaved), findsOneWidget);
    expect(nameText(tester), 'Tên Mới');
    expect(find.text(ProfileStrings.save), findsNothing);
  });

  testWidgets('hồ sơ mới từ server không đè tên đang gõ dở', (tester) async {
    await pump(tester);
    auth.emit(SignedIn(testUser(fullName: 'Tên Web')));
    await tester.pump();
    expect(nameText(tester), 'Tên Web');
    await tester.enterText(nameField, 'Đang gõ');
    auth.emit(SignedIn(testUser(fullName: 'Tên Web 2')));
    await tester.pump();
    expect(nameText(tester), 'Đang gõ');
  });

  testWidgets('không tải được bản mới: báo và cho thử lại', (tester) async {
    profile.onCall = (_) async => throw const NetworkFailure();
    await pump(tester);
    expect(find.text(ProfileStrings.reloadFailed), findsOneWidget);
    profile.onCall = (_) async {};
    await tap(tester, find.text(AppStrings.retry));
    expect(find.text(ProfileStrings.reloadFailed), findsNothing);
  });

  testWidgets('công tắc trực: khoá khi đang gửi, lỗi thì giữ nguyên', (
    tester,
  ) async {
    await pump(tester);
    bool isOn() =>
        tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value;
    expect(isOn(), isFalse);
    final answer = Completer<void>();
    profile.onCall = (_) => answer.future;
    await tap(tester, find.byType(SwitchListTile));
    await tap(tester, find.byType(SwitchListTile));
    expect(profile.calls.skip(1), ['online true']);
    answer.completeError(const ForbiddenFailure());
    await tester.pumpAndSettle();
    expect(isOn(), isFalse);
    expect(find.textContaining(ProfileStrings.onDutyFailed), findsOneWidget);
    profile.onCall = (_) async {};
    await tap(tester, find.byType(SwitchListTile));
    expect(isOn(), isTrue);
    expect(find.text(ProfileStrings.onDutyOn), findsOneWidget);
  });

  testWidgets('ảnh: chọn, hỏng, thiếu quyền, chụp, xoá', (tester) async {
    await pump(tester);
    expect(find.text(ProfileStrings.removePicture), findsNothing);
    Future<void> choose(String from) async {
      await tap(tester, find.text(ProfileStrings.changePicture));
      await tap(tester, find.text(from));
    }

    await choose(AppStrings.fromLibrary);
    expect(images.pickLimits, [1]);
    images.next = const PickedImages([], rejected: 1);
    await choose(AppStrings.fromLibrary);
    expect(find.text(ProfileStrings.pictureRejected), findsOneWidget);
    images.error = const ImagePickException(ImagePickError.permissionDenied);
    await choose(AppStrings.fromCamera);
    expect(find.text(AppStrings.cameraPermissionBody), findsOneWidget);
    expect(profile.calls, ['reload']);

    images
      ..error = null
      ..next = PickedImages([
        OutgoingAttachment(
          bytes: Uint8List.fromList([1]),
          filename: 'anh.jpg',
          contentType: 'image/jpeg',
        ),
      ]);
    profile.onCall = (_) async => throw const BadRequestFailure('Invalid');
    await choose(AppStrings.fromCamera);
    expect(find.text(ProfileStrings.pictureRejected), findsOneWidget);
    profile.onCall = (_) async {};
    await choose(AppStrings.fromCamera);
    expect(find.text(ProfileStrings.pictureSaved), findsOneWidget);

    await tap(tester, find.text(ProfileStrings.removePicture));
    await tap(tester, find.text(AppStrings.cancel));
    expect(profile.calls, isNot(contains('remove')));
    await tap(tester, find.text(ProfileStrings.removePicture));
    await tap(
      tester,
      find.widgetWithText(FilledButton, ProfileStrings.removePicture),
    );
    expect(profile.calls.last, 'remove');
    expect(find.text(ProfileStrings.removePicture), findsNothing);
  });

  group('mật khẩu', () {
    Future<void> open(WidgetTester tester) async {
      await pump(tester);
      await tester.scrollUntilVisible(
        find.text(ProfileStrings.changePassword),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tap(tester, find.text(ProfileStrings.changePassword));
      expect(find.text(ProfileStrings.othersSignedOut), findsOneWidget);
    }

    Future<void> submit(
      WidgetTester tester,
      String current,
      String next, [
      String? again,
    ]) async {
      for (final (i, text) in [current, next, again ?? next].indexed) {
        await tester.enterText(find.byType(TextField).at(i), text);
      }
      await tap(
        tester,
        find.widgetWithText(FilledButton, ProfileStrings.changePassword),
      );
    }

    List<String> fields(WidgetTester tester) => [
      for (final field in tester.widgetList<TextField>(find.byType(TextField)))
        field.controller!.text,
    ];

    testWidgets('kiểm trước khi gửi', (tester) async {
      await open(tester);
      for (final (current, next, again, text) in [
        ('', 'Moi-12345', 'Moi-12345', ProfileStrings.currentRequired),
        ('cu', 'Moi-123', 'Moi-123', ProfileStrings.passwordWeak),
        ('cu', 'matkhau12', 'matkhau12', ProfileStrings.passwordWeak),
        ('cu', 'Moi-12345', 'Moi-12346', ProfileStrings.passwordMismatch),
      ]) {
        await submit(tester, current, next, again);
        expect(find.text(text), findsOneWidget);
      }
      expect(profile.calls, ['reload']);
      expect(
        tester.widgetList<TextField>(find.byType(TextField)).map((f) {
          return f.obscureText;
        }),
        everyElement(isTrue),
      );
      await tap(tester, find.text(AppStrings.showPassword));
      expect(
        tester.widget<TextField>(find.byType(TextField).first).obscureText,
        isFalse,
      );
    });

    testWidgets('sai mật khẩu hiện tại: chỉ xoá ô đó', (tester) async {
      await open(tester);
      profile.onCall = (_) async =>
          throw const BadRequestFailure('Incorrect current password');
      await submit(tester, 'sai', 'Moi-12345');
      expect(find.text(ProfileStrings.currentWrong), findsOneWidget);
      expect(fields(tester), ['', 'Moi-12345', 'Moi-12345']);
    });

    testWidgets('không rõ kết quả: xoá hết, nói rõ, không gửi lại', (
      tester,
    ) async {
      await open(tester);
      profile.onCall = (_) async => throw const TimeoutFailure();
      await submit(tester, 'cu', 'Moi-12345');
      expect(find.text(ProfileStrings.passwordUnknown), findsOneWidget);
      expect(fields(tester), ['', '', '']);
      expect(profile.calls, hasLength(2));
    });

    testWidgets('xong thì về trang cá nhân', (tester) async {
      await open(tester);
      await submit(tester, 'cu', 'Moi-12345');
      expect(profile.calls.last, 'password cu Moi-12345');
      expect(find.text(ProfileStrings.passwordChanged), findsOneWidget);
      expect(find.byType(SwitchListTile), findsOneWidget);
    });
  });

  testWidgets('màn rộng: không quá 720', (tester) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(1200, 800);
    addTearDown(tester.view.reset);
    await pump(tester);
    expect(tester.getSize(find.byType(SwitchListTile)).width, lessThan(720));
    expect(tester.getSize(find.byType(SectionCard).first).width, 720);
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

      auth.emit(
        SignedIn(
          testUser(fullName: 'Nhân viên có cái tên rất dài')
              .withProfile(isOnline: true, profilePic: () => '/anh'),
        ),
      );
      profile.onCall = (_) async => throw const NetworkFailure();
      await pump(tester);
      await check();
      await tester.dragUntilVisible(
        nameField,
        find.byType(ListView),
        const Offset(0, -100),
      );
      await tester.pumpAndSettle();
      await tester.enterText(nameField, 'Tên khác');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      for (var i = 0; i < 4; i++) {
        await check();
        await tester.drag(find.byType(ListView).first, const Offset(0, -350));
        await tester.pumpAndSettle();
      }
      await tap(tester, find.text(ProfileStrings.changePassword));
      await check();
      final submit = find.widgetWithText(
        FilledButton,
        ProfileStrings.changePassword,
      );
      await tester.dragUntilVisible(
        submit,
        find.byType(ListView).last,
        const Offset(0, -100),
      );
      await tap(tester, submit);
      await check();
      semantics.dispose();
    });
  }
}
