import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import '../support/qa_server.dart';

void main() {
  setUpAll(loadRealFont);

  testWidgets('F001-1 đăng nhập đúng: lưu phiên, vào Hộp thư', (tester) async {
    final app = QaApp(tester);
    app.server.an.rows = [qaRow(1, clock: app.clock)];
    await app.launch();
    expect(find.text(signInTitle), findsOneWidget);
    expect(app.server.requests, isEmpty);

    await app.submitLogin();
    final login = app.server.to(qaLogin).single;
    expect(login.method, 'POST');
    expect(
      login.headers['content-type'],
      startsWith('application/x-www-form-urlencoded'),
    );
    expect(app.visibleRows(), hasLength(1));
    expect(await app.stored(), contains('bi-mat-refresh'));

    // Mở lại app: vào thẳng Hộp thư.
    await app.launch();
    expect(find.text(signInTitle), findsNothing);
    expect(app.visibleRows(), hasLength(1));
    expect(app.server.to(qaLogin), hasLength(1));
  });

  testWidgets('F001-6 sai mật khẩu: đúng câu, giữ chữ đã nhập, thử lại được', (
    tester,
  ) async {
    final app = QaApp(tester);
    await app.launch();
    await app.submitLogin(null, 'sai');
    expect(find.text('Email hoặc mật khẩu không đúng.'), findsOneWidget);
    expect(find.text('an@example.com'), findsOneWidget);
    expect(await app.stored(), isNull);
    // 401 khi đăng nhập không phải hết phiên.
    expect(app.server.to(qaRefresh), isEmpty);

    await app.submitLogin();
    expect(find.text(signInTitle), findsNothing);
  });

  const failures = <String, (int, Object?, String)>{
    '403 tiếng Việt: hiện lý do server': (
      403,
      {'detail': 'Tài khoản này phải đăng nhập qua cổng công ty.'},
      'Tài khoản này phải đăng nhập qua cổng công ty.',
    ),
    '403 tiếng Anh: câu của app': (
      403,
      {'detail': 'Password login is disabled'},
      'Tài khoản này không đăng nhập bằng mật khẩu được. '
          'Hãy nhờ quản trị viên.',
    ),
    '422 mảng': (
      422,
      {
        'detail': [
          {'loc': <String>[], 'msg': 'field required', 'type': 'x'},
        ],
      },
      'Đã xảy ra lỗi. Vui lòng thử lại.',
    ),
    '429': (429, null, 'Thử sai nhiều lần. Đợi 1 phút rồi thử lại.'),
    '500': (
      500,
      {'detail': 'Internal server error'},
      'Máy chủ đang gặp lỗi. Đợi một lát rồi thử lại.',
    ),
    '200 thiếu token': (200, {'ok': 1}, 'Đã xảy ra lỗi. Vui lòng thử lại.'),
  };
  for (final MapEntry(:key, value: (status, body, text)) in failures.entries) {
    testWidgets('F001-7 đăng nhập lỗi $key', (tester) async {
      final app = QaApp(tester);
      app.server.intercepts[qaLogin] = (_) => QaServer.json(status, body);
      await app.launch();
      await app.submitLogin();
      expect(find.text(text), findsOneWidget);
      expect(await app.stored(), isNull);
    });
  }

  testWidgets('F001-7 JSON hỏng, mất mạng, treo quá hạn khi đăng nhập', (
    tester,
  ) async {
    final app = QaApp(tester);
    await app.launch();
    app.server.intercepts[qaLogin] = (_) => http.Response('<html>', 200);
    await app.submitLogin();
    expect(find.text('Đã xảy ra lỗi. Vui lòng thử lại.'), findsOneWidget);

    app.server.online = false;
    await app.submitLogin();
    const network = 'Không kết nối được máy chủ, kiểm tra mạng rồi thử lại.';
    expect(find.text(network), findsOneWidget);

    app.server.online = true;
    app.server.intercepts[qaLogin] = (_) => Completer<http.Response?>().future;
    await app.submitLogin();
    expect(find.text('Đang đăng nhập…'), findsOneWidget);
    await app.elapse(const Duration(minutes: 1));
    expect(find.text(network), findsOneWidget);
  });

  testWidgets('F001 bấm đăng nhập nhanh nhiều lần chỉ gửi một request', (
    tester,
  ) async {
    final app = QaApp(tester);
    final gate = Completer<http.Response?>();
    app.server.intercepts[qaLogin] = (_) => gate.future;
    await app.launch();
    await tester.enterText(app.emailField, app.server.an.email);
    await tester.enterText(app.passwordField, app.server.an.password);
    final button = find.byType(FilledButton);
    await tester.tap(button);
    await tester.tap(button);
    await tester.showKeyboard(app.passwordField);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await app.settle();
    await tester.tap(button, warnIfMissed: false);
    await app.settle();
    expect(app.server.to(qaLogin), hasLength(1));
    gate.complete(null);
    await app.settle();
    expect(find.text(signInTitle), findsNothing);
  });

  testWidgets('F001 thiếu ô thì không gọi server', (tester) async {
    final app = QaApp(tester);
    await app.launch();
    await tester.tap(find.byType(FilledButton));
    await app.settle();
    expect(find.text('Hãy nhập email.'), findsOneWidget);
    expect(find.text('Hãy nhập mật khẩu.'), findsOneWidget);
    expect(app.server.requests, isEmpty);
  });

  testWidgets(
    'F001-2,3 access hết hạn: số đếm và danh sách chung một refresh',
    (tester) async {
      final app = QaApp(tester);
      app.server.an.rows = [qaRow(1, clock: app.clock)];
      await app.launchSignedIn();
      app.server
        ..requests.clear()
        ..expireAccess();
      await app.elapse(const Duration(seconds: 30));
      expect(app.server.to(qaRefresh), hasLength(1));
      // Mỗi request gửi đúng hai lần: bị từ chối, rồi thử lại.
      expect(app.server.to(qaCounts), hasLength(2));
      expect(app.server.to(qaRecent), hasLength(2));
      expect(app.visibleRows(), hasLength(1));
      expect(find.text(loadFailedText), findsNothing);
    },
  );

  testWidgets('F001-2 biết trước hạn thì làm mới sớm, không để dính 401', (
    tester,
  ) async {
    final app = QaApp(tester);
    app.server.announcedLifetime = 1800;
    await app.launchSignedIn();
    app.server.requests.clear();
    await app.elapse(const Duration(minutes: 29, seconds: 30));
    expect(app.server.to(qaRefresh), hasLength(1));
  });

  for (final reason in ['refresh hết hạn', 'tài khoản bị khóa']) {
    testWidgets('F001-8 $reason: về đăng nhập, xóa phiên, ngừng thăm dò', (
      tester,
    ) async {
      final app = QaApp(tester);
      app.server.an.rows = [qaRow(1, clock: app.clock)];
      await app.launchSignedIn();
      app.server.expireAccess();
      if (reason == 'refresh hết hạn') {
        app.server.expireRefresh();
      } else {
        app.server.an.active = false;
      }
      await app.elapse(const Duration(seconds: 30));
      expect(find.text(signInTitle), findsOneWidget);
      expect(find.text(expiredText), findsOneWidget);
      expect(app.visibleRows(), isEmpty);
      expect(await app.stored(), isNull);
      expect(app.server.to(qaRefresh), hasLength(1));

      app.server.requests.clear();
      await app.elapse(const Duration(minutes: 5));
      expect(app.server.requests, isEmpty);
    });
  }

  testWidgets('F001-4 mất mạng lúc refresh: giữ phiên, có mạng thì chạy tiếp', (
    tester,
  ) async {
    final app = QaApp(tester);
    app.server.an.rows = [qaRow(1, clock: app.clock)];
    await app.launchSignedIn();
    app.server
      ..expireAccess()
      ..intercepts[qaRefresh] = (_) => throw http.ClientException('đứt');
    await app.elapse(const Duration(seconds: 30));
    expect(find.text(signInTitle), findsNothing);
    expect(app.visibleRows(), hasLength(1));
    expect(find.textContaining('Mất kết nối. Đang hiện dữ liệu'), findsOne);
    expect(await app.stored(), isNotNull);

    app.server.intercepts.clear();
    await app.elapse(const Duration(seconds: 30));
    expect(find.textContaining('Mất kết nối.'), findsNothing);
  });

  for (final status in [500, 502, 429]) {
    testWidgets('F001-4 refresh trả $status: vẫn giữ phiên', (tester) async {
      final app = QaApp(tester);
      await app.launchSignedIn();
      app.server
        ..expireAccess()
        ..intercepts[qaRefresh] = (_) => QaServer.json(status, null);
      await app.elapse(const Duration(seconds: 30));
      expect(find.text(signInTitle), findsNothing);
      expect(await app.stored(), isNotNull);
    });
  }

  testWidgets('F001 mở app khi mất mạng: vẫn vào Hộp thư, không mất phiên', (
    tester,
  ) async {
    final app = QaApp(tester);
    app.server.an.rows = [qaRow(1, clock: app.clock)];
    await app.launchSignedIn();
    app.server.online = false;
    await app.launch();
    expect(find.text(signInTitle), findsNothing);
    expect(find.text(offlineText), findsOneWidget);

    app.server.online = true;
    await tester.tap(find.text('Thử lại'));
    await app.settle();
    expect(app.visibleRows(), hasLength(1));
  });

  testWidgets('F001 kho lưu hỏng: về đăng nhập, không treo', (tester) async {
    final app = QaApp(tester);
    await app.launchSignedIn();
    await writeRawSession('{"access_token": 5');
    await app.launch();
    expect(find.text(signInTitle), findsOneWidget);
    await app.submitLogin();
    expect(find.text(signInTitle), findsNothing);
  });

  testWidgets('F001-5 đăng xuất: thu hồi trên server, xóa máy, về đăng nhập', (
    tester,
  ) async {
    final app = QaApp(tester);
    await app.launchSignedIn();
    await app.signOut();
    expect(app.server.to(qaLogout), hasLength(1));
    expect(app.server.revoked, hasLength(1));
    expect(find.text(signInTitle), findsOneWidget);
    expect(find.text(localOnlyText), findsNothing);
    expect(await app.stored(), isNull);
    await app.launch();
    expect(find.text(signInTitle), findsOneWidget);
  });

  testWidgets('F001-5 đăng xuất khi access hết hạn: refresh rồi mới thu hồi', (
    tester,
  ) async {
    final app = QaApp(tester);
    await app.launchSignedIn();
    app.server.expireAccess();
    await app.signOut();
    expect(app.server.revoked, hasLength(1));
    expect(find.text(localOnlyText), findsNothing);
    expect(await app.stored(), isNull);
  });

  testWidgets('F001-5 đăng xuất khi mất mạng: xóa máy ngay và báo rõ', (
    tester,
  ) async {
    final app = QaApp(tester);
    await app.launchSignedIn();
    app.server.online = false;
    await app.signOut();
    expect(find.text(signInTitle), findsOneWidget);
    expect(find.text(localOnlyText), findsOneWidget);
    expect(await app.stored(), isNull);
    await app.launch();
    expect(find.text(signInTitle), findsOneWidget);
  });

  testWidgets('F001-5 server treo khi đăng xuất: vẫn về đăng nhập ngay', (
    tester,
  ) async {
    final app = QaApp(tester);
    await app.launchSignedIn();
    app.server.intercepts[qaLogout] = (_) => Completer<http.Response?>().future;
    await app.signOut();
    expect(find.text(signInTitle), findsOneWidget);
    expect(await app.stored(), isNull);
    await app.elapse(const Duration(minutes: 1));
    expect(find.text(localOnlyText), findsOneWidget);
  });

  testWidgets('F001 đổi tài khoản: không lộ dữ liệu, phản hồi muộn bị bỏ', (
    tester,
  ) async {
    final app = QaApp(tester);
    final server = app.server;
    server.an.rows = [qaRow(1, clock: app.clock, name: 'Khách riêng của An')];
    server.binh.rows = [
      qaRow(2, clock: app.clock, name: 'Khách riêng của Bình'),
    ];
    await app.launchSignedIn();
    expect(app.texts().join(), contains('Khách riêng của An'));

    // Danh sách và refresh của An còn đang bay khi An đăng xuất.
    final late = <Completer<void>>[];
    Future<http.Response?> hold(http.Request request) async {
      final response = server.answer(request);
      final gate = Completer<void>();
      late.add(gate);
      await gate.future;
      return response;
    }

    server
      ..intercepts[qaRecent] = hold
      ..intercepts[qaCounts] = hold;
    await app.elapse(const Duration(seconds: 30));
    expect(late, isNotEmpty);
    server.intercepts.clear();
    await app.signOut();
    expect(app.texts().join(), isNot(contains('Khách riêng')));

    await app.submitLogin(server.binh);
    expect(app.texts().join(), contains('Khách riêng của Bình'));
    for (final gate in late) {
      gate.complete();
    }
    await app.settle();
    expect(app.texts().join(), isNot(contains('Khách riêng của An')));
    expect(app.texts().join(), contains('Khách riêng của Bình'));
    expect(await app.stored(), contains('binh@example.com'));
    expect(await app.stored(), isNot(contains('an@example.com')));

    await app.elapse(const Duration(seconds: 30));
    final last = server.to(qaRecent).last;
    expect(server.sessionOf(last)?.account, same(server.binh));
  });

  testWidgets('F001 401 muộn và đăng xuất treo của An không đá Bình ra', (
    tester,
  ) async {
    final app = QaApp(tester);
    final server = app.server;
    server.binh.rows = [qaRow(2, clock: app.clock)];
    await app.launchSignedIn();
    final gate = Completer<void>();
    server.intercepts[qaRecent] = (_) async {
      await gate.future;
      return QaServer.json(401, {'detail': 'Expired'});
    };
    server.intercepts[qaLogout] = (_) => Completer<http.Response?>().future;
    await app.elapse(const Duration(seconds: 30));
    await app.signOut();
    server.intercepts.remove(qaRecent);
    await app.submitLogin(server.binh);
    server.requests.clear();
    gate.complete();
    await app.settle();
    expect(server.to(qaRefresh), isEmpty);
    await app.elapse(const Duration(minutes: 1));
    expect(find.text(signInTitle), findsNothing);
    expect(app.visibleRows(), hasLength(1));
    expect(await app.stored(), contains('binh@example.com'));
  });

  testWidgets('F001 refresh về muộn sau đăng xuất không dựng lại phiên cũ', (
    tester,
  ) async {
    final app = QaApp(tester);
    await app.launchSignedIn();
    final gate = Completer<void>();
    var held = false;
    app.server
      ..expireAccess()
      ..intercepts[qaRefresh] = (request) async {
        if (held) return null;
        held = true;
        final response = app.server.answer(request);
        await gate.future;
        return response;
      };
    await app.elapse(const Duration(seconds: 30));
    expect(held, isTrue);
    await app.signOut();
    gate.complete();
    await app.settle();
    expect(find.text(signInTitle), findsOneWidget);
    expect(await app.stored(), isNull);
  });

  for (final same in [true, false]) {
    testWidgets(
      'F001-8 hết phiên khi đang mở chat, ${same ? 'đúng người vào lại: mở lại chat' : 'người khác vào: không mở chat cũ'}',
      (tester) async {
        final app = QaApp(tester);
        app.server.an.rows = [qaRow(1, clock: app.clock)];
        await app.launchSignedIn();
        await tester.tap(find.textContaining('Khách số 1.'));
        await app.settle();
        expect(find.text('đang mở hoi-thoai-1'), findsOneWidget);
        app.server
          ..expireAccess()
          ..expireRefresh();
        await app.elapse(const Duration(seconds: 30));
        expect(find.text(expiredText), findsOneWidget);
        await app.submitLogin(same ? app.server.an : app.server.binh);
        expect(find.text(signInTitle), findsNothing);
        expect(
          find.text('đang mở hoi-thoai-1'),
          same ? findsOneWidget : findsNothing,
        );
      },
    );
  }

  testWidgets('F001/F002-9 không có quyền xem: ẩn Hộp thư, không gọi chat', (
    tester,
  ) async {
    final app = QaApp(tester);
    app.server.an.permissions = {'manage_all_chats'};
    await app.launchSignedIn();
    expect(find.text(deniedText), findsOneWidget);
    expect(find.text('Đăng xuất'), findsOneWidget);
    await app.elapse(const Duration(minutes: 2));
    expect(app.server.to(qaRecent), isEmpty);
    expect(app.server.to(qaCounts), isEmpty);
  });

  testWidgets('F001 mất quyền giữa chừng, biết qua refresh: gỡ mọi dữ liệu', (
    tester,
  ) async {
    final app = QaApp(tester);
    app.server.an.rows = [qaRow(1, clock: app.clock)];
    await app.launchSignedIn();
    await tester.tap(find.textContaining('Khách số 1.'));
    await app.settle();
    app.server
      ..an.permissions = {}
      ..expireAccess();
    await app.elapse(const Duration(seconds: 30));
    expect(find.text(deniedText), findsOneWidget);
    expect(find.text('đang mở hoi-thoai-1'), findsNothing);
  });

  for (final size in const [Size(320, 568), Size(568, 320)]) {
    testWidgets('F001 màn $size, chữ 200%, bàn phím mở, có lỗi: không tràn', (
      tester,
    ) async {
      final app = QaApp(tester)..screen(size, text: 2);
      await app.launch();
      expect(tester.takeException(), isNull);
      app.screen(size, text: 2, keyboard: size.height * .45);
      await tester.pump();
      await tester.enterText(app.emailField, 'an@example.com');
      await tester.enterText(app.passwordField, 'sai');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await app.settle();
      expect(tester.takeException(), isNull);
      app.screen(size, text: 2);
      await app.settle();
      expect(find.text('Email hoặc mật khẩu không đúng.'), findsOneWidget);
      await tester.ensureVisible(find.byType(FilledButton));
      await tester.pump();
      await tester.tap(find.byType(FilledButton));
      await app.settle();
      expect(app.server.to(qaLogin), hasLength(2));
      expect(tester.takeException(), isNull);
    });
  }
}
