/// F014: trang cá nhân và đang trực. App, repository, kho lưu thật; server giả.
library;

import 'package:chatbot_mutiple_mobile/models/outgoing_attachment.dart';
import 'package:chatbot_mutiple_mobile/repositories/image_library.dart';
import 'package:chatbot_mutiple_mobile/ui/profile/user_avatar.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import '../support/qa_profile.dart';
import '../support/qa_server.dart';

void main() {
  setUpAll(loadRealFont);

  late QaApp app;
  late QaProfile profile;

  Future<void> setUpApp(WidgetTester tester) async {
    app = QaApp(tester);
    profile = QaProfile(app.server);
    app.server.an.online = true;
    app.screen(const Size(400, 1000));
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await app.settle();
  }

  Future<void> openAccount(WidgetTester tester) =>
      tap(tester, find.byTooltip('Tài khoản'));

  Future<void> openProfile(WidgetTester tester) async {
    await openAccount(tester);
    await tap(tester, find.widgetWithText(ListTile, 'Trang cá nhân'));
  }

  Uri? shownPicture(WidgetTester tester) =>
      tester.widget<UserAvatar>(find.byType(UserAvatar).last).picture;

  int beats() => app.server.to(qaHeartbeat).length;

  testWidgets('F014 đổi tên và ảnh: bảng tài khoản theo kịp, cả khi mở lại', (
    tester,
  ) async {
    await setUpApp(tester);
    await app.launchSignedIn();
    await openProfile(tester);
    await tester.enterText(find.byType(TextField), 'An Đổi Tên');
    await tester.pump();
    await app.press('Lưu tên');
    app.images.next = PickedImages([
      OutgoingAttachment(
        bytes: Uint8List.fromList([0xff, 0xd8, 0xff]),
        filename: 'anh-1.jpg',
        contentType: 'image/jpeg',
      ),
    ]);
    await app.press('Đổi ảnh');
    await tap(tester, find.text('Chọn từ thư viện'));
    expect(find.text('Đã đổi ảnh đại diện.'), findsOneWidget);
    await tester.tap(find.byType(BackButton).last);
    await app.settle();
    await openAccount(tester);
    expect(find.text('An Đổi Tên'), findsOneWidget);
    expect(shownPicture(tester)!.path, endsWith('anh-1.webp'));

    // Mở lại khi mất mạng: đọc từ máy.
    app.server.online = false;
    await app.launch();
    await openAccount(tester);
    expect(find.text('An Đổi Tên'), findsOneWidget);
    expect(shownPicture(tester)!.path, endsWith('anh-1.webp'));
  });

  testWidgets('F014 đổi mật khẩu: máy khác bị đăng xuất, máy này thì không', (
    tester,
  ) async {
    await setUpApp(tester);
    final logs = <String>[];
    final print = debugPrint;
    debugPrint = (message, {wrapWidth}) => logs.add('$message');
    addTearDown(() => debugPrint = print);
    // Phiên của máy khác.
    final other = await app.server.client.post(
      Uri.parse('https://api.example.com$qaLogin'),
      body: {
        'username': app.server.an.email,
        'password': app.server.an.password,
      },
    );
    expect(other.statusCode, 200);
    app.server.violations.clear();
    await app.launchSignedIn();
    await openProfile(tester);
    await tap(tester, find.text('Đổi mật khẩu'));
    const next = 'Mat-khau-moi-1';
    for (final (i, text) in ['mat-khau-gia', next, next].indexed) {
      await tester.enterText(find.byType(TextField).at(i), text);
    }
    await app.press('Đổi mật khẩu');
    expect(find.textContaining('Đã đổi mật khẩu.'), findsOneWidget);
    expect(app.server.an.password, next);
    expect(app.server.revoked, hasLength(1));
    expect(await app.stored(), isNot(contains(next)));
    expect(logs.join(), isNot(contains(next)));
    debugPrint = print;

    // Phiên này vẫn làm mới được.
    app.server.expireAccess();
    await tester.tap(find.byType(BackButton).last);
    await app.settle();
    await openProfile(tester);
    expect(find.text('Đang trực'), findsOneWidget);
  });

  testWidgets('F014 mất phản hồi khi đổi mật khẩu: nói chưa chắc, một lần', (
    tester,
  ) async {
    await setUpApp(tester);
    await app.launchSignedIn();
    await openProfile(tester);
    await tap(tester, find.text('Đổi mật khẩu'));
    app.server.intercepts[qaMe] = (_) async => http.Response('', 504);
    for (final (i, text) in [
      'mat-khau-gia',
      'Mat-khau-moi-1',
      'Mat-khau-moi-1',
    ].indexed) {
      await tester.enterText(find.byType(TextField).at(i), text);
    }
    await app.press('Đổi mật khẩu');
    expect(find.textContaining('Chưa rõ mật khẩu đã đổi chưa'), findsOneWidget);
    expect(
      app.server.to(qaMe).where((request) => request.method == 'PATCH'),
      hasLength(1),
    );
  });

  testWidgets('F014 nhịp báo: theo server, dừng khi ra nền, nghỉ, đăng xuất', (
    tester,
  ) async {
    await setUpApp(tester);
    profile.interval = 30;
    await app.launchSignedIn();
    expect(beats(), 1);
    await app.elapse(const Duration(seconds: 30));
    expect(beats(), 2);
    await app.background();
    await app.clock.elapse(const Duration(minutes: 5));
    expect(beats(), 2);
    await app.foreground();
    expect(beats(), 3);

    await openProfile(tester);
    await tap(tester, find.byType(SwitchListTile));
    expect(app.server.an.online, isFalse);
    await app.elapse(const Duration(minutes: 5));
    expect(beats(), 3);
    // Mở lại app: vẫn nghỉ, app không tự bật.
    await app.launch();
    await app.elapse(const Duration(minutes: 5));
    expect(beats(), 3);
    await openProfile(tester);
    await tap(tester, find.byType(SwitchListTile));
    expect(app.server.an.online, isTrue);
    expect(beats(), 4);
    await tester.tap(find.byType(BackButton).last);
    await app.settle();
    await app.signOut();
    await app.elapse(const Duration(minutes: 5));
    expect(beats(), 4);
  });

  testWidgets('F014 nhịp báo lỗi thì im lặng', (tester) async {
    await setUpApp(tester);
    app.server.intercepts[qaHeartbeat] = (_) async => http.Response('', 500);
    await app.launchSignedIn();
    await app.elapse(const Duration(minutes: 1));
    expect(beats(), 2);
    expect(find.byType(SnackBar), findsNothing);
    expect(find.text(signInTitle), findsNothing);
  });
}
