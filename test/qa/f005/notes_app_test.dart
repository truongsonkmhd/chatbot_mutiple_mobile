/// F005: ghi chú nội bộ. App, repository và outbox thật; server giả lưu ghi
/// chú như API: mỗi lệnh là một ghi chú, không chống trùng.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import '../support/qa_server.dart';

const _poll = Duration(seconds: 5);
const _unsure = 'Chưa rõ ghi chú đã lưu chưa. Xem lại trước khi gửi lại.';
const _private = 'Khách không thấy ghi chú này';

void main() {
  setUpAll(loadRealFont);

  const id1 = 'hoi-thoai-1';
  final notes1 = QaServer.actionPath(1, 'notes');
  final detail1 = QaServer.detailPath(1);

  Future<QaApp> opened(WidgetTester tester) async {
    final app = QaApp(tester);
    app.server.an.rows = [
      for (final n in [1, 2])
        qaRow(n, clock: app.clock, userId: 'user-an', userName: 'An'),
    ];
    app.server.messages[id1] = [app.server.message('user', 'Chào')];
    await app.launchInto(1);
    return app;
  }

  final field = find.widgetWithText(TextField, 'Viết cho đồng nghiệp…');
  final save = find.widgetWithText(FilledButton, 'Lưu');
  bool canSave(QaApp app) =>
      app.tester.widget<FilledButton>(save).onPressed != null;
  String noteDraft(QaApp app) =>
      app.tester.widget<TextField>(field).controller!.text;
  List<String> stored(QaApp app, [int n = 1]) => [
    for (final note in app.server.notes['hoi-thoai-$n'] ?? <QaRow>[])
      note['body']! as String,
  ];
  int shown(QaApp app, String text) =>
      app.bubbles().where((bubble) => bubble == text).length;

  Future<void> menu(QaApp app) async {
    await app.tester.tap(find.byTooltip('Thêm thao tác'));
    await app.settle();
  }

  Future<void> openNote(QaApp app) async {
    await menu(app);
    await app.press('Viết ghi chú nội bộ');
    expect(field, findsOneWidget);
    expect(find.text(_private), findsOneWidget);
  }

  Future<void> tapSave(QaApp app) async {
    await app.tester.tap(save);
    await app.settle();
  }

  Future<void> write(QaApp app, String text) async {
    await openNote(app);
    await app.tester.enterText(field, text);
    await app.tester.pump();
    await tapSave(app);
  }

  Future<void> closeSheet(QaApp app) async {
    await app.tester.tap(find.byTooltip('Đóng ghi chú'));
    await app.settle();
    expect(field, findsNothing);
  }

  /// Không dấu vết nào của ghi chú trên đường tới khách.
  void neverToCustomer(QaApp app, [List<String> replies = const []]) {
    expect(app.sent(1).map((body) => body['message']), replies);
    expect(app.sent(2), isEmpty);
    expect(app.server.delivered, replies);
    expect(app.dependencies.outbox.unsentCount, 0);
  }

  testWidgets('lưu: đúng một lệnh, đóng tấm, hiện ngay, không tới khách', (
    tester,
  ) async {
    final app = await opened(tester);
    await app.type('nháp cho khách');
    app.server.requests.clear();
    await write(app, '  Khách hay huỷ,\nnhớ xin cọc  ');
    expect(field, findsNothing);
    final body = jsonDecode(app.server.to(notes1).single.body) as QaRow;
    expect(body, {'body': 'Khách hay huỷ,\nnhớ xin cọc', 'mentions': isEmpty});
    expect(shown(app, 'Khách hay huỷ,\nnhớ xin cọc'), 1);
    expect(find.textContaining('Nhân viên An'), findsWidgets);
    expect(app.draft, 'nháp cho khách');
    neverToCustomer(app);
    for (final request in app.server.requests) {
      expect(request.url.toString(), isNot(contains('nh%E1%BB%9B')));
    }
    await app.elapse(_poll);
    expect(shown(app, 'Khách hay huỷ,\nnhớ xin cọc'), 1);
    // Mở lại: tấm trống, không giữ chữ đã lưu.
    await openNote(app);
    expect(noteDraft(app), isEmpty);
    expect(find.text(_unsure), findsNothing);
  });

  testWidgets('hai nháp không lẫn nhau, mỗi hội thoại một nháp ghi chú', (
    tester,
  ) async {
    final app = await opened(tester);
    await app.type('cho khách');
    await openNote(app);
    expect(noteDraft(app), isEmpty);
    await tester.enterText(field, 'cho đồng nghiệp');
    await app.settle();
    await closeSheet(app);
    expect(app.draft, 'cho khách');
    await app.back();
    await app.open(2);
    expect(app.draft, isEmpty);
    await openNote(app);
    expect(noteDraft(app), isEmpty);
    await closeSheet(app);
    await app.back();
    await app.open(1);
    expect(app.draft, 'cho khách');
    await openNote(app);
    expect(noteDraft(app), 'cho đồng nghiệp');
    await closeSheet(app);
    await tester.tap(find.byTooltip('Gửi'));
    await app.settle();
    neverToCustomer(app, ['cho khách']);
    expect(app.server.to(notes1), isEmpty);
  });

  testWidgets('bấm đúp chỉ một lệnh; đang lưu thì không đóng được tấm', (
    tester,
  ) async {
    final app = await opened(tester);
    final gate = Completer<http.Response?>();
    app.server.intercepts[notes1] = (_) => gate.future;
    await openNote(app);
    await tester.enterText(field, 'một lần');
    await tester.pump();
    await tester.tap(save);
    await tester.tap(save, warnIfMissed: false);
    await app.settle();
    expect(find.text('Đang lưu…'), findsOneWidget);
    expect(canSave(app), isFalse);
    // Nút đóng, chạm ngoài, nút Back, kéo xuống.
    await tester.tap(find.byTooltip('Đóng ghi chú'), warnIfMissed: false);
    await tester.tapAt(const Offset(400, 4));
    await tester.binding.handlePopRoute();
    await tester.drag(find.text(_private), const Offset(0, 500));
    await app.settle();
    expect(field, findsOneWidget);
    expect(shown(app, 'một lần'), 0, reason: 'chưa lưu thì chưa hiện');
    gate.complete(null);
    await app.settle();
    expect(field, findsNothing);
    expect(stored(app), ['một lần']);
    expect(app.server.to(notes1), hasLength(1));
    neverToCustomer(app);
  });

  final unknown = <String, FutureOr<http.Response?> Function()>{
    'mất mạng': () => throw http.ClientException('đứt'),
    '500': () => QaServer.json(500, null),
    '201 nhưng thân hỏng': () => QaServer.json(201, {'id': 'x'}),
    'quá giờ': () => Completer<http.Response?>().future,
  };
  for (final MapEntry(:key, :value) in unknown.entries) {
    Future<void> attempt(QaApp app) async {
      await write(app, 'dặn dò');
      if (key == 'quá giờ') await app.elapse(const Duration(seconds: 15));
    }

    testWidgets('$key nhưng server đã lưu: coi là xong, không lưu lại', (
      tester,
    ) async {
      final app = await opened(tester);
      app.server.intercepts[notes1] = (request) {
        app.server.answer(request);
        return value();
      };
      await attempt(app);
      expect(field, findsNothing);
      expect(shown(app, 'dặn dò'), 1);
      expect(stored(app), ['dặn dò']);
      expect(app.server.to(notes1), hasLength(1));
      await openNote(app);
      expect(noteDraft(app), isEmpty);
      neverToCustomer(app);
    });

    testWidgets('$key và chưa lưu: giữ chữ, nói chưa rõ, không tự gửi lại', (
      tester,
    ) async {
      final app = await opened(tester);
      // Ghi chú cũ cùng nội dung, và của người khác: không được nhận nhầm.
      app.server.notes[id1] = [app.server.note('dặn dò', app.server.an)];
      await app.elapse(_poll);
      app.server.intercepts[notes1] = (_) {
        app.server.notes[id1]!.add(app.server.note('dặn dò', app.server.binh));
        return value();
      };
      await attempt(app);
      expect(field, findsOneWidget);
      expect(noteDraft(app), 'dặn dò');
      expect(find.text(_unsure), findsOneWidget);
      await app.elapse(const Duration(minutes: 5));
      expect(app.server.to(notes1), hasLength(1), reason: 'không tự gửi lại');
      // Đóng rồi mở lại: chữ và lời nhắc vẫn còn.
      await closeSheet(app);
      await openNote(app);
      expect(noteDraft(app), 'dặn dò');
      expect(find.text(_unsure), findsOneWidget);
      app.server.intercepts.clear();
      await tapSave(app);
      expect(field, findsNothing);
      expect(stored(app), hasLength(3));
      neverToCustomer(app);
    });
  }

  testWidgets('không đọc lại được để đối chiếu, sau đó thấy đã lưu: bấm Lưu '
      'không tạo ghi chú thứ hai', (tester) async {
    final app = await opened(tester);
    app.server.intercepts[notes1] = (request) {
      app.server.answer(request);
      app.server.online = false;
      return QaServer.json(502, null);
    };
    await write(app, 'dặn dò');
    expect(find.text(_unsure), findsOneWidget);
    expect(shown(app, 'dặn dò'), 0);
    app.server.online = true;
    app.server.intercepts.clear();
    await app.elapse(_poll);
    expect(shown(app, 'dặn dò'), 1);
    if (field.evaluate().isNotEmpty) await tapSave(app);
    expect(field, findsNothing);
    expect(app.server.to(notes1), hasLength(1));
    expect(stored(app), ['dặn dò']);
    await openNote(app);
    expect(noteDraft(app), isEmpty);
  });

  testWidgets('đã lưu (201) nhưng đọc lại lỗi: vẫn hiện, không báo hỏng', (
    tester,
  ) async {
    final app = await opened(tester);
    app.server.intercepts[detail1] = (_) => QaServer.json(500, null);
    await write(app, 'dặn dò');
    expect(field, findsNothing);
    expect(shown(app, 'dặn dò'), 1);
    expect(app.server.to(notes1), hasLength(1));
    app.server.intercepts.clear();
    await app.elapse(_poll);
    await app.elapse(_poll);
    expect(shown(app, 'dặn dò'), 1);
  });

  testWidgets('cố ý viết hai ghi chú giống nhau: lưu cả hai', (tester) async {
    final app = await opened(tester);
    await write(app, 'đã gọi');
    await write(app, 'đã gọi');
    expect(stored(app), ['đã gọi', 'đã gọi']);
    expect(shown(app, 'đã gọi'), 2);
  });

  testWidgets('access hết hạn: refresh rồi lưu đúng một ghi chú', (
    tester,
  ) async {
    final app = await opened(tester);
    app.server.expireAccess();
    await write(app, 'dặn dò');
    expect(field, findsNothing);
    expect(stored(app), ['dặn dò']);
    neverToCustomer(app);
  });

  for (final saved in [true, false]) {
    testWidgets('hết phiên giữa lúc lưu, cùng người vào lại, server '
        '${saved ? 'đã' : 'chưa'} lưu', (tester) async {
      final app = await opened(tester);
      final server = app.server;
      server.intercepts[notes1] = (request) {
        if (saved) server.answer(request);
        server
          ..expireAccess()
          ..expireRefresh();
        return QaServer.json(500, null);
      };
      await write(app, 'dặn dò');
      expect(find.text(expiredText), findsOneWidget);
      expect(field, findsNothing);
      server.intercepts.clear();
      await app.submitLogin();
      if (app.composer.evaluate().isEmpty) await app.open(1);
      await app.elapse(_poll);
      if (field.evaluate().isEmpty) await openNote(app);
      if (saved) {
        expect(noteDraft(app), isEmpty);
        expect(shown(app, 'dặn dò'), 1);
      } else {
        expect(noteDraft(app), 'dặn dò');
        expect(find.text(_unsure), findsOneWidget);
        await app.elapse(const Duration(minutes: 5));
        expect(stored(app), isEmpty, reason: 'không tự gửi');
        await tapSave(app);
      }
      expect(stored(app), ['dặn dò']);
      neverToCustomer(app);
    });
  }

  testWidgets('lệnh lưu treo qua lúc hết phiên, về muộn: không hỏng nháp mới '
      'của người khác', (tester) async {
    final app = await opened(tester);
    final server = app.server;
    final gate = Completer<http.Response?>();
    server
      ..intercepts[notes1] = ((_) => gate.future)
      ..binh.rows = server.an.rows;
    await write(app, 'bí mật của An');
    // Hộp thư hay lượt khác phát hiện hết phiên trong lúc lệnh còn treo.
    server
      ..expireAccess()
      ..expireRefresh();
    await app.elapse(const Duration(seconds: 15));
    expect(find.text(expiredText), findsOneWidget);
    server.intercepts.clear();
    await app.submitLogin(server.binh);
    await app.open(1);
    await openNote(app);
    expect(noteDraft(app), isEmpty);
    expect(find.text(_unsure), findsNothing);
    await tester.enterText(field, 'của Bình');
    await tester.pump();
    gate.complete(QaServer.json(201, server.note('bí mật của An', server.an)));
    await app.settle();
    expect(noteDraft(app), 'của Bình');
    expect(app.texts().join(), isNot(contains('bí mật')));
    await tapSave(app);
    expect(stored(app), ['của Bình']);
    expect(server.notes[id1]!.single['user_id'], 'user-binh');
    neverToCustomer(app);
  });

  testWidgets(
    'tự đăng xuất: nháp ghi chú mất cho cả người khác lẫn chính mình',
    (tester) async {
      final app = await opened(tester);
      app.server.binh.rows = app.server.an.rows;
      await openNote(app);
      await tester.enterText(field, 'bí mật của An');
      await app.settle();
      await closeSheet(app);
      await app.back();
      await app.signOut();
      for (final account in [app.server.binh, app.server.an]) {
        await app.submitLogin(account);
        await app.open(1);
        await openNote(app);
        expect(noteDraft(app), isEmpty);
        await closeSheet(app);
        await app.back();
        await app.signOut();
      }
    },
  );

  for (final (name, extra) in <(String, QaRow)>[
    ('đồng nghiệp giữ', {'user_id': 'user-binh', 'user_name': 'Bình'}),
    ('AI đang trả lời', {'user_id': null, 'user_name': null}),
    ('đã đóng', {'status': 'closed'}),
    ('Zalo cá nhân', {'channel': 'zalo_personal'}),
  ]) {
    testWidgets('$name: vẫn viết được ghi chú, trạng thái không đổi', (
      tester,
    ) async {
      // Đổi trạng thái sau khi mở: danh sách không hiện hội thoại đã đóng.
      final app = await opened(tester);
      app.server.an.rows.first.addAll(extra);
      await app.elapse(_poll);
      final before = {...app.server.an.rows.first};
      await write(app, 'dặn dò');
      expect(field, findsNothing);
      expect(shown(app, 'dặn dò'), 1);
      expect(app.server.an.rows.first, before);
      expect(app.composer, findsNothing);
      neverToCustomer(app);
    });
  }

  testWidgets('chỉ có quyền xem: không có mục viết, vẫn đọc được ghi chú', (
    tester,
  ) async {
    final app = QaApp(tester);
    app.server.an
      ..permissions = {'view_assigned_chats'}
      ..rows = [qaRow(1, clock: app.clock)];
    app.server.notes[id1] = [app.server.note('của Bình', app.server.binh)];
    await app.launchInto(1);
    await menu(app);
    expect(find.text('Làm mới cuộc trò chuyện'), findsOneWidget);
    expect(find.text('Viết ghi chú nội bộ'), findsNothing);
    expect(shown(app, 'của Bình'), 1);
  });

  for (final (status, detail, message) in [
    (403, 'Denied', 'Bạn không có quyền ghi chú trong cuộc trò chuyện này.'),
    (
      404,
      'Chat not found',
      'Cuộc trò chuyện này không còn hoặc bạn không có quyền xem.',
    ),
    (422, 'Bad note', null),
  ]) {
    testWidgets('$status: nói rõ chưa lưu, giữ chữ, không gửi lại', (
      tester,
    ) async {
      final app = await opened(tester);
      app.server.intercepts[notes1] = (_) =>
          QaServer.json(status, {'detail': detail});
      await write(app, 'dặn dò');
      expect(field, findsOneWidget);
      expect(noteDraft(app), 'dặn dò');
      // Từ chối chắc chắn thì không được nói "chưa rõ".
      expect(find.text(_unsure), findsNothing);
      expect(app.texts().join('\n'), isNot(contains(detail)));
      if (message != null) expect(find.text(message), findsOneWidget);
      expect(find.text('Đang lưu…'), findsNothing);
      await app.elapse(const Duration(minutes: 1));
      expect(app.server.to(notes1), hasLength(1));
      expect(shown(app, 'dặn dò'), 0);
      app.server.intercepts.clear();
      await tapSave(app);
      expect(stored(app), ['dặn dò']);
      neverToCustomer(app);
    });
  }

  testWidgets('hội thoại biến mất khi đang viết: lấy lại được chữ', (
    tester,
  ) async {
    final app = await opened(tester);
    await openNote(app);
    await tester.enterText(field, 'dặn dò');
    await tester.pump();
    final rows = app.server.an.rows;
    app.server.an.rows = [rows.last];
    await app.elapse(_poll);
    expect(noteDraft(app), 'dặn dò');
    await tapSave(app);
    expect(field, findsOneWidget, reason: 'chưa lưu thì không được đóng');
    expect(stored(app), isEmpty);
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.textContaining('không còn'),
      ),
      findsOneWidget,
      reason: 'bấm Lưu mà không được thì phải nói lý do',
    );
  });

  testWidgets('lượt làm mới cũ về muộn: ghi chú vừa lưu không biến mất', (
    tester,
  ) async {
    final app = await opened(tester);
    final gate = Completer<void>();
    app.server.intercepts[detail1] = (request) async {
      final stale = app.server.answer(request);
      app.server.intercepts.remove(detail1);
      await gate.future;
      return stale;
    };
    await app.elapse(_poll);
    await write(app, 'dặn dò');
    expect(shown(app, 'dặn dò'), 1);
    gate.complete();
    await app.settle();
    expect(shown(app, 'dặn dò'), 1);
    await app.elapse(_poll);
    expect(shown(app, 'dặn dò'), 1);
  });

  testWidgets('tin trả lời đang gửi cùng lúc: mỗi thứ đi đúng một đường', (
    tester,
  ) async {
    final app = await opened(tester);
    final path = QaServer.actionPath(1, 'messages');
    final reply = Completer<http.Response?>();
    final note = Completer<http.Response?>();
    app.server.intercepts[path] = (_) => reply.future;
    app.server.intercepts[notes1] = (_) => note.future;
    await app.say('chào khách');
    await write(app, 'khách khó tính');
    reply.complete(null);
    await app.settle();
    expect(find.text('Đang lưu…'), findsOneWidget);
    note.complete(null);
    await app.settle();
    expect(field, findsNothing);
    await app.elapse(_poll);
    expect(shown(app, 'chào khách'), 1);
    expect(shown(app, 'khách khó tính'), 1);
    expect(stored(app), ['khách khó tính']);
    neverToCustomer(app, ['chào khách']);
  });

  testWidgets('tin trả lời hỏng không kéo theo ghi chú khi Gửi lại', (
    tester,
  ) async {
    final app = await opened(tester);
    app.server.online = false;
    await app.say('chào khách');
    app.server.online = true;
    await write(app, 'khách khó tính');
    await app.press('Gửi lại');
    expect(app.server.delivered, ['chào khách']);
    expect(stored(app), ['khách khó tính']);
    expect(app.server.to(notes1), hasLength(1));
  });

  testWidgets('giới hạn 4000 tính theo ký tự, kể cả emoji', (tester) async {
    final app = await opened(tester);
    await openNote(app);
    for (final empty in ['', '   \n ']) {
      await tester.enterText(field, empty);
      await tester.pump();
      expect(canSave(app), isFalse);
    }
    await tester.enterText(field, '😀' * 4001);
    await tester.pump();
    expect(find.text('4001/4000'), findsOneWidget);
    expect(canSave(app), isFalse);
    expect(noteDraft(app).runes, hasLength(4001), reason: 'không tự cắt chữ');
    await tester.enterText(field, ' ${'😀' * 4000} ');
    await tester.pump();
    expect(find.text('4000/4000'), findsOneWidget);
    await tapSave(app);
    expect(field, findsNothing);
    expect(stored(app).single.runes, hasLength(4000));
  });

  testWidgets('trình đọc màn hình phân biệt hai ô; vùng chạm đủ', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final app = await opened(tester);
    await openNote(app);
    await tester.enterText(field, 'x');
    await app.settle();
    // Tìm trong cây trình đọc nhận được, không phải cây widget.
    expect(find.semantics.byLabel(RegExp('Ghi chú nội bộ')), findsAtLeast(1));
    expect(find.semantics.byLabel(RegExp('Trả lời khách hàng')), findsNothing);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
  });

  for (final (size, keyboard) in const [
    (Size(360, 640), 260.0),
    (Size(320, 568), 250.0),
    (Size(640, 360), 180.0),
  ]) {
    for (final text in [1.0, 2.0]) {
      testWidgets('không tràn: ${size.width}x${size.height} chữ $text có phím; '
          'gõ, lưu, đọc lỗi được', (tester) async {
        final app = await opened(tester);
        app.screen(size, text: text);
        await app.settle();
        await openNote(app);
        app.screen(size, text: text, keyboard: keyboard);
        await app.settle();
        final bottom = size.height - keyboard;
        await tester.enterText(field, List.filled(12, 'một dòng').join('\n'));
        await app.settle();
        app.server.intercepts[notes1] = (_) => QaServer.json(500, null);
        for (final button in [save, find.byTooltip('Đóng ghi chú')]) {
          expect(button.hitTestable(), findsOneWidget);
          expect(tester.getBottomLeft(button).dy, lessThanOrEqualTo(bottom));
        }
        await tapSave(app);
        expect(tester.takeException(), isNull);
        final error = tester.getRect(find.text(_unsure));
        final sheet = tester.getRect(find.byType(BottomSheet));
        expect(
          error.top < bottom && error.bottom > sheet.top,
          isTrue,
          reason: 'câu báo phải nằm trong phần nhìn thấy',
        );
        app.server.intercepts.clear();
        await tapSave(app);
        expect(field, findsNothing);
        expect(tester.takeException(), isNull);
        expect(stored(app), hasLength(1));
      });
    }
  }
}
