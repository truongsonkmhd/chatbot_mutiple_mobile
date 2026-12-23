/// F007 trên app thật: khách nhận đúng một lần, nhân viên không tưởng nhầm là
/// đã gửi.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import '../support/qa_server.dart';
import '../support/qa_zalo.dart';

const _poll = Duration(seconds: 5);
const _mine = {'user_id': 'user-an', 'user_name': 'Nhân viên An'};

void main() {
  setUpAll(loadRealFont);

  late QaZalo zalo;

  Future<QaApp> opened(
    WidgetTester tester, {
    QaRow row = _mine,
    void Function(QaZalo zalo)? before,
  }) async {
    final app = QaApp(tester);
    zalo = QaZalo(app.server);
    app.server.an.rows = [
      for (final n in [1, 2])
        qaRow(n, clock: app.clock, extra: {'channel': 'zalo_personal', ...row}),
    ];
    app.server.messages['hoi-thoai-1'] = [app.server.message('user', 'Alo?')];
    before?.call(zalo);
    await app.launchInto(1);
    // Đường gửi chung không bao giờ được dùng cho Zalo cá nhân.
    addTearDown(() {
      for (final n in [1, 2]) {
        expect(app.sent(n), isEmpty);
      }
      expect(app.server.delivered, isEmpty);
    });
    return app;
  }

  Future<void> confirm(QaApp app, String label) async {
    await app.tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, label),
      ),
    );
    await app.settle();
  }

  int shown(QaApp app, String text) =>
      app.bubbles().where((bubble) => bubble == text).length;

  /// Server nhận lệnh rồi phản hồi mất theo [lose].
  void loseReply(
    QaApp app,
    String path,
    FutureOr<http.Response?> Function() lose,
  ) => app.server.intercepts[path] = (request) {
    app.server.answer(request);
    return lose();
  };

  final losses = <String, FutureOr<http.Response?> Function()>{
    'đứt mạng': () => throw http.ClientException('đứt'),
    '502': () => QaServer.json(502, null),
    '200 rỗng': () => QaServer.json(200, <String, Object?>{}),
    'quá giờ': () => Completer<http.Response?>().future,
  };

  testWidgets('tiếp nhận rồi trả lời: khách nhận một, app hiện một', (
    tester,
  ) async {
    final app = await opened(tester, row: {});
    expect(app.composer, findsNothing);
    await app.press('Tiếp nhận');
    await confirm(app, 'Tiếp nhận');
    expect(app.composer, findsOneWidget);
    await app.say('Dạ còn phòng ạ');
    expect(zalo.received, ['Dạ còn phòng ạ']);
    for (var i = 0; i < 3; i++) {
      expect(shown(app, 'Dạ còn phòng ạ'), 1);
      await app.elapse(_poll);
    }
    expect(app.draft, isEmpty);
  });

  for (final MapEntry(key: name, value: lose) in losses.entries) {
    testWidgets('$name sau khi server nhận: tự nhận ra, không gửi hai', (
      tester,
    ) async {
      final app = await opened(tester);
      loseReply(app, zaloSendPath(1), lose);
      await app.say('Chào');
      if (name == 'quá giờ') await app.elapse(const Duration(seconds: 60));
      await app.elapse(_poll);
      expect(zalo.received, ['Chào']);
      expect(shown(app, 'Chào'), 1);
      expect(find.text('Gửi lại'), findsNothing);
      expect(app.dependencies.unsentCount, 0);
    });

    testWidgets('$name, trạng thái cũng lỗi: Gửi lại vẫn chỉ một', (
      tester,
    ) async {
      final app = await opened(tester);
      loseReply(app, zaloSendPath(1), lose);
      app.server.intercepts[zaloStatePath(1)] = (_) => QaServer.json(500, null);
      app.server.intercepts[QaServer.detailPath(1)] = (_) =>
          QaServer.json(500, null);
      await app.say('Chào');
      if (name == 'quá giờ') await app.elapse(const Duration(seconds: 60));
      expect(find.text('Chưa rõ kết quả'), findsOneWidget);
      expect(find.text('Soạn lại'), findsNothing);
      // Trạng thái đọc được nhưng chưa có lệnh vừa gửi.
      app.server.intercepts[zaloStatePath(1)] = (_) =>
          QaServer.json(200, {'may_send': true, 'sends': <Object>[]});
      await app.elapse(_poll);
      app.server.intercepts.remove(zaloSendPath(1));
      await app.press('Gửi lại');
      app.server.intercepts.clear();
      await app.elapse(_poll);
      expect(app.server.to(zaloSendPath(1)), hasLength(2));
      expect(zalo.received, ['Chào']);
      expect(shown(app, 'Chào'), 1);
    });
  }

  testWidgets('mất mạng trước khi tới server: báo chưa gửi, gửi lại một', (
    tester,
  ) async {
    final app = await opened(tester);
    app.server.online = false;
    await app.say('Chào');
    expect(zalo.received, isEmpty);
    expect(find.textContaining('Đã gửi'), findsNothing);
    app.server.online = true;
    await app.elapse(_poll);
    expect(zalo.received, isEmpty, reason: 'không tự gửi');
    await app.press('Gửi lại');
    await app.elapse(_poll);
    expect(zalo.received, ['Chào']);
    expect(shown(app, 'Chào'), 1);
  });

  testWidgets('bấm Gửi hai lần liền: khách nhận một', (tester) async {
    final app = await opened(tester);
    await app.type('Chào');
    await tester.tap(find.byTooltip('Gửi'));
    await tester.tap(find.byTooltip('Gửi'), warnIfMissed: false);
    await app.settle();
    expect(zalo.received, ['Chào']);
  });

  testWidgets('đang chờ, rồi đã gửi: nói đúng từng bước', (tester) async {
    final app = await opened(tester, before: (z) => z.outcome = 'pending');
    await app.say('Chào');
    expect(find.textContaining('Đang chờ gửi'), findsOneWidget);
    await app.elapse(_poll);
    expect(shown(app, 'Chào'), 1);
    expect(find.textContaining('Đã gửi'), findsNothing);
    zalo.finish(zalo.commands.single, 'sent');
    await app.elapse(_poll);
    await app.elapse(_poll);
    expect(shown(app, 'Chào'), 1);
    expect(find.textContaining('Đang chờ gửi'), findsNothing);
    expect(zalo.received, ['Chào']);
  });

  testWidgets('chưa rõ kết quả ở server: không có cách gửi lại', (
    tester,
  ) async {
    final app = await opened(tester, before: (z) => z.outcome = 'unknown');
    await app.say('Chào');
    await app.elapse(_poll);
    expect(find.textContaining('không bao giờ tự gửi lại'), findsOneWidget);
    expect(find.text('Gửi lại'), findsNothing);
    expect(find.text('Soạn lại'), findsNothing);
    expect(app.server.to(zaloSendPath(1)), hasLength(1));
  });

  testWidgets('gửi lỗi: soạn lại là tin mới, khách nhận một', (tester) async {
    final app = await opened(tester, before: (z) => z.outcome = 'failed');
    await app.say('Chào');
    await app.elapse(_poll);
    expect(find.text('Gửi lỗi, khách chưa nhận'), findsOneWidget);
    await app.press('Soạn lại');
    expect(app.draft, 'Chào');
    zalo.outcome = 'sent';
    await tester.tap(find.byTooltip('Gửi'));
    await app.settle();
    expect(zalo.received, ['Chào']);
    expect(zalo.commands, hasLength(2));
  });

  testWidgets('sang hội thoại khác, ra nền: chữ còn, tin không lẫn', (
    tester,
  ) async {
    final app = await opened(tester);
    await app.type('đang soạn');
    await app.background();
    final before = app.server.to(zaloStatePath(1)).length;
    await app.clock.elapse(const Duration(minutes: 1));
    expect(app.server.to(zaloStatePath(1)), hasLength(before));
    await app.foreground();
    expect(app.draft, 'đang soạn');
    await app.back();
    await app.open(2);
    expect(app.draft, isEmpty);
    await app.back();
    await app.open(1);
    expect(app.draft, 'đang soạn');
  });

  testWidgets('còn tin chưa gửi: không Đóng, Đăng xuất có cảnh báo', (
    tester,
  ) async {
    final app = await opened(tester);
    app.server.intercepts[zaloSendPath(1)] = (_) =>
        throw http.ClientException('đứt');
    await app.say('Chào');
    await app.press('Đóng');
    expect(app.server.to(QaServer.actionPath(1, 'close')), isEmpty);
    expect(app.dependencies.unsentCount, 1);
    await app.back();
    await tester.tap(find.byTooltip('Tài khoản'));
    await app.settle();
    await tester.tap(find.widgetWithText(ListTile, 'Đăng xuất'));
    await app.settle();
    expect(find.textContaining('1 tin'), findsWidgets);
  });

  testWidgets('hết phiên: đúng người thì còn tin, người khác không thấy', (
    tester,
  ) async {
    final app = await opened(tester);
    app.server.intercepts[zaloSendPath(1)] = (_) =>
        throw http.ClientException('đứt');
    await app.say('tin riêng của An');
    app.server.intercepts.clear();
    Future<void> expire() async {
      app.server
        ..expireAccess()
        ..expireRefresh();
      await app.elapse(_poll);
      expect(find.text(signInTitle), findsOneWidget);
    }

    await expire();
    await app.submitLogin();
    await app.open(1);
    expect(shown(app, 'tin riêng của An'), 1);
    expect(zalo.received, isEmpty);
    await expire();
    app.server.binh.rows = app.server.an.rows;
    await app.submitLogin(app.server.binh);
    await app.open(1);
    expect(find.textContaining('tin riêng của An'), findsNothing);
    expect(app.dependencies.unsentCount, 0);
    expect(zalo.received, isEmpty);
  });

  testWidgets('kênh tắt: chỉ xem, bật lại thì dùng tiếp, chữ còn', (
    tester,
  ) async {
    final app = await opened(tester);
    await app.type('đang soạn');
    zalo.enabled = false;
    await app.elapse(_poll);
    expect(app.composer, findsNothing);
    expect(find.text('Alo?'), findsOneWidget);
    expect(find.textContaining('nên ở đây chỉ xem được.'), findsOneWidget);
    zalo.enabled = true;
    await app.elapse(_poll);
    expect(app.draft, 'đang soạn');
  });

  group('nháp AI', () {
    Future<QaApp> withDraft(WidgetTester tester) =>
        opened(tester, row: {}, before: (z) => z.draft('Dạ còn phòng ạ'));

    testWidgets('duyệt: khách nhận một, thẻ nháp thành tin', (tester) async {
      final app = await withDraft(tester);
      expect(find.text('Nháp của Bot · Chưa gửi'), findsOneWidget);
      expect(zalo.received, isEmpty);
      await app.press('Duyệt và gửi');
      expect(zalo.received, isEmpty, reason: 'chưa xác nhận');
      await confirm(app, 'Duyệt và gửi');
      expect(zalo.received, ['Dạ còn phòng ạ']);
      await app.elapse(_poll);
      expect(find.text('Nháp của Bot · Chưa gửi'), findsNothing);
      expect(shown(app, 'Dạ còn phòng ạ'), 1);
    });

    for (final MapEntry(key: name, value: lose) in losses.entries) {
      testWidgets('$name khi duyệt: không duyệt lần hai', (tester) async {
        final app = await withDraft(tester);
        final path = zaloDraftPath('nhap-1', 'approve');
        loseReply(app, path, lose);
        await app.press('Duyệt và gửi');
        await confirm(app, 'Duyệt và gửi');
        if (name == 'quá giờ') await app.elapse(const Duration(seconds: 60));
        await app.elapse(_poll);
        expect(app.server.to(path), hasLength(1));
        expect(zalo.received, ['Dạ còn phòng ạ']);
        expect(shown(app, 'Dạ còn phòng ạ'), 1);
      });
    }

    testWidgets('nháp đổi lúc đang hỏi: không gửi bản nào', (tester) async {
      final app = await withDraft(tester);
      await app.press('Duyệt và gửi');
      zalo.drafts.single.addAll({'text': 'Hết phòng ạ', 'revision': 2});
      await confirm(app, 'Duyệt và gửi');
      expect(zalo.received, isEmpty);
      expect(shown(app, 'Hết phòng ạ'), 1);
      expect(find.textContaining('Nháp vừa thay đổi'), findsOneWidget);
    });

    testWidgets('bỏ nháp: khách không nhận gì', (tester) async {
      final app = await withDraft(tester);
      await app.press('Bỏ nháp');
      await app.elapse(_poll);
      expect(find.text('Dạ còn phòng ạ'), findsNothing);
      expect(zalo.received, isEmpty);
    });

    testWidgets('đồng nghiệp tiếp nhận lúc đang hỏi: không gửi', (
      tester,
    ) async {
      final app = await withDraft(tester);
      await app.press('Duyệt và gửi');
      app.server.an.rows.first.addAll({
        'user_id': 'user-binh',
        'user_name': 'Bình',
      });
      await confirm(app, 'Duyệt và gửi');
      expect(zalo.received, isEmpty);
      expect(app.server.to(zaloDraftPath('nhap-1', 'approve')), isEmpty);
    });
  });
}
