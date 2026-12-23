/// F009: thông báo tin mới. App, repository, kho lưu thật; server và máy giả.
library;

import 'dart:async';

import 'package:chatbot_mutiple_mobile/repositories/push_device.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import '../../support/fake_push.dart';
import '../support/qa_push.dart';
import '../support/qa_server.dart';

const _prompt = 'Bật thông báo để biết ngay khi khách nhắn';

void main() {
  setUpAll(loadRealFont);

  late QaApp app;
  late QaPush push;
  late FakePushDevice device;

  /// Hai hội thoại An đang giữ.
  Future<void> setUpApp(WidgetTester tester) async {
    app = QaApp(tester);
    push = QaPush(app.server);
    device = FakePushDevice(granted: PushPermission.askable);
    app.pushDevice = device;
    app.server.an.rows = [
      for (final n in [1, 2])
        qaRow(n, clock: app.clock, userId: 'user-an', userName: 'An'),
    ];
    for (final n in [1, 2]) {
      app.server.messages['hoi-thoai-$n'] = [
        app.server.message('user', 'Khách hỏi $n'),
      ];
    }
  }

  Future<void> signIn({bool on = false}) async {
    await app.launch(realConversation: true);
    await app.submitLogin();
    if (on) await app.press('Bật');
  }

  Future<void> tapPush(int n) async {
    device.tap('hoi-thoai-$n');
    await app.settle();
  }

  /// Đang ở đúng hội thoại [n].
  void expectIn(int n) => expect(app.bubbles(), ['Khách hỏi $n']);

  testWidgets('F009 bật từ hộp thư, mở lại app đăng ký lại, đăng xuất gỡ mã', (
    tester,
  ) async {
    await setUpApp(tester);
    await signIn();
    expect(find.text(_prompt), findsOneWidget);
    expect(device.calls, isNot(contains('request')));
    await app.press('Bật');
    expect(find.text(_prompt), findsNothing);
    expect(push.tokens, {'ma-1': app.server.an});

    await app.launch(realConversation: true);
    expect(push.tokens.keys, ['ma-1', 'ma-2']);
    expect(find.text(_prompt), findsNothing);

    await app.signOut();
    expect(push.tokens.keys, ['ma-1']);
    expect(device.receiving, isFalse);
    expect(app.server.to(qaLogout).single.body, contains('ma-2'));

    // Người khác vào: không dính lựa chọn của An.
    await app.submitLogin(app.server.binh);
    expect(find.text(_prompt), findsOneWidget);
    expect(push.tokens.values, isNot(contains(app.server.binh)));
  });

  testWidgets('F009 server treo khi đăng ký: đăng xuất vẫn ngay, kèm mã', (
    tester,
  ) async {
    await setUpApp(tester);
    await signIn();
    final answer = Completer<http.Response>();
    app.server.intercepts[qaPushToken] = (_) => answer.future;
    await app.press('Bật');
    await app.signOut();
    expect(find.text(signInTitle), findsOneWidget);
    expect(app.server.to(qaLogout).single.body, contains('ma-1'));
    answer.complete(QaServer.json(200, null));
    await app.settle();
    expect(device.receiving, isFalse);
  });

  testWidgets('F009 để sau: 7 ngày mới nhắc lại', (tester) async {
    await setUpApp(tester);
    await signIn();
    await app.press('Để sau');
    await app.launch(realConversation: true);
    expect(find.text(_prompt), findsNothing);
    await app.clock.elapse(const Duration(days: 7, minutes: 1));
    await app.launch(realConversation: true);
    expect(find.text(_prompt), findsOneWidget);
  });

  testWidgets('F009 màn cài đặt: loại thông báo và gửi thử', (tester) async {
    await setUpApp(tester);
    await signIn(on: true);
    await tester.tap(find.byTooltip('Tài khoản'));
    await app.settle();
    await tester.tap(find.widgetWithText(ListTile, 'Thông báo'));
    await app.settle();
    await app.press('Gửi thử');
    expect(push.tests, 1);
    await tester.tap(find.text('Bạn được giao cuộc trò chuyện'));
    await app.settle();
    expect(push.kinds['notify_chat_assigned'], isTrue);
    expect(push.kinds['notify_new_chat'], isFalse);

    await tapPush(1);
    expectIn(1);
    await app.back();
    expect(app.visibleRows(), hasLength(2));
  });

  testWidgets('F009 khởi động lạnh từ thông báo; phiên chết thì bỏ', (
    tester,
  ) async {
    await setUpApp(tester);
    await signIn(on: true);
    device.opened = 'hoi-thoai-2';
    await app.launch(realConversation: true);
    expectIn(2);
    expect(device.visible.last, 'hoi-thoai-2');

    await app.back();
    await app.signOut();
    device.opened = 'hoi-thoai-1';
    await app.launch(realConversation: true);
    expect(find.text(signInTitle), findsOneWidget);
    await app.submitLogin();
    expect(app.visibleRows(), hasLength(2));
  });

  testWidgets('F009 đang gõ ở hội thoại khác: chuyển đúng, giữ nháp', (
    tester,
  ) async {
    await setUpApp(tester);
    await signIn();
    await app.open(1);
    await app.type('đang gõ dở');
    await tapPush(2);
    expectIn(2);
    expect(app.draft, isEmpty);
    await tapPush(1);
    expectIn(1);
    expect(app.draft, 'đang gõ dở');
    await app.back();
    expect(app.visibleRows(), hasLength(2));
  });

  testWidgets('F009 đang mở đúng hội thoại: chỉ tải lại, chữ còn nguyên', (
    tester,
  ) async {
    await setUpApp(tester);
    await signIn();
    await app.open(1);
    await app.type('đang gõ dở');
    final before = app.server.to(QaServer.detailPath(1)).length;
    app.server.messages['hoi-thoai-1']!.add(
      app.server.message('user', 'Tin vừa tới'),
    );
    await tapPush(1);
    expect(app.server.to(QaServer.detailPath(1)), hasLength(before + 1));
    expect(app.bubbles(), contains('Tin vừa tới'));
    expect(app.draft, 'đang gõ dở');
  });

  testWidgets('F009 đang viết ghi chú: đóng tấm, chữ còn khi mở lại', (
    tester,
  ) async {
    await setUpApp(tester);
    await signIn();
    await app.open(1);
    Future<void> openNote() async {
      await tester.tap(find.byTooltip('Thêm thao tác'));
      await app.settle();
      await app.press('Viết ghi chú nội bộ');
    }

    await openNote();
    await tester.enterText(find.byType(TextField).last, 'dặn dò dở');
    await tapPush(2);
    expectIn(2);
    await tapPush(1);
    await openNote();
    expect(
      tester.widget<TextField>(find.byType(TextField).last).controller!.text,
      'dặn dò dở',
    );
  });

  testWidgets('F009 đang lưu ghi chú mà bị chuyển màn: không đóng nhầm', (
    tester,
  ) async {
    await setUpApp(tester);
    await signIn();
    await app.open(1);
    await tester.tap(find.byTooltip('Thêm thao tác'));
    await app.settle();
    await app.press('Viết ghi chú nội bộ');
    await tester.enterText(find.byType(TextField).last, 'dặn dò');
    await tester.pump();
    final path = QaServer.actionPath(1, 'notes');
    final answer = Completer<void>();
    app.server.intercepts[path] = (request) async {
      await answer.future;
      return app.server.answer(request);
    };
    await app.press('Lưu');
    device.tap('hoi-thoai-2');
    await tester.pump();
    answer.complete();
    await app.settle();
    expectIn(2);
    expect(app.server.notes['hoi-thoai-1'], hasLength(1));
  });

  testWidgets('F009 đang đóng hội thoại mà bị chuyển màn: không đóng nhầm', (
    tester,
  ) async {
    await setUpApp(tester);
    await signIn();
    await app.open(1);
    final answer = Completer<void>();
    app.server.intercepts[QaServer.actionPath(1, 'close')] = (request) async {
      await answer.future;
      return app.server.answer(request);
    };
    await app.press('Đóng');
    await app.press('Đóng cuộc trò chuyện');
    device.tap('hoi-thoai-2');
    await tester.pump();
    answer.complete();
    await app.settle();
    expectIn(2);
    await app.back();
    expect(app.visibleRows(), isNotEmpty);
  });

  testWidgets('F009 hỏi xác nhận mà chạm thông báo: coi như huỷ', (
    tester,
  ) async {
    await setUpApp(tester);
    await signIn();
    await app.open(1);
    await app.press('Đóng');
    expect(find.byType(AlertDialog), findsOneWidget);
    await tapPush(1);
    expect(find.byType(AlertDialog), findsNothing);
    expect(app.server.to(QaServer.actionPath(1, 'close')), isEmpty);
    // Vẫn hỏi lại được.
    await app.press('Đóng');
    expect(find.byType(AlertDialog), findsOneWidget);
  });
}
