/// Trả lời khách: không trùng, không báo nhầm, không gửi nhầm chỗ.
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import '../support/qa_server.dart';

const _poll = Duration(seconds: 5);
const _notHolder = 'Bạn không còn giữ cuộc trò chuyện này.';

void main() {
  setUpAll(loadRealFont);

  final messages1 = QaServer.actionPath(1, 'messages');

  /// Mở hội thoại 1 do An giữ; An còn giữ hội thoại 2.
  Future<QaApp> holding(WidgetTester tester) async {
    final app = QaApp(tester);
    app.server.an.rows = [
      for (final n in [1, 2])
        qaRow(n, clock: app.clock, userId: 'user-an', userName: 'An'),
    ];
    app.server.messages['hoi-thoai-1'] = [
      app.server.message('user', 'Còn hàng không?'),
    ];
    await app.launchInto(1);
    return app;
  }

  void expectOnce(QaApp app, String text) {
    expect(app.server.delivered.where((t) => t == text), hasLength(1));
    expect(app.bubbles().where((t) => t == text), hasLength(1));
    expect(find.text('Chưa gửi'), findsNothing);
    expect(find.text('Gửi lại'), findsNothing);
    expect(find.text('Đang gửi…'), findsNothing);
  }

  testWidgets('F003-2 gửi: hiện "Đang gửi…" rồi thành đã gửi, ô soạn trống', (
    tester,
  ) async {
    final app = await holding(tester);
    final gate = Completer<http.Response?>();
    app.server.intercepts[messages1] = (_) => gate.future;
    await app.say('  Còn bạn nhé  ');
    expect(find.text('Đang gửi…'), findsOneWidget);
    expect(app.draft, isEmpty);
    gate.complete(null);
    await app.settle();
    expect(find.textContaining('Đã gửi'), findsOneWidget);
    await app.elapse(_poll);
    expectOnce(app, 'Còn bạn nhé');
    expect(app.sent(1).single['client_id'], isNotEmpty);
    expect(app.sent(1).single['files'], isEmpty);
  });

  testWidgets('F003 bấm đúp Gửi, Ctrl+Enter liên tiếp: chỉ một tin', (
    tester,
  ) async {
    final app = await holding(tester);
    await app.type('Một lần thôi');
    await tester.tap(find.byTooltip('Gửi'));
    await tester.tap(find.byTooltip('Gửi'), warnIfMissed: false);
    await app.settle();
    await tester.showKeyboard(app.composer);
    await app.type('Bàn phím rời');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await app.settle();
    expect(app.server.delivered, ['Một lần thôi', 'Bàn phím rời']);
    expect(app.sent(1), hasLength(2));
  });

  testWidgets('F003 toàn khoảng trắng hoặc quá 20.000 ký tự: không gửi được', (
    tester,
  ) async {
    final app = await holding(tester);
    await app.say('  \n ');
    await app.say('a' * 20001);
    expect(app.sent(1), isEmpty);
    expect(find.text('20001/20000'), findsOneWidget);
    await app.say('b' * 20000);
    expect(app.server.delivered.single, hasLength(20000));
  });

  // Server đã lưu và giao, nhưng app không nhận được câu trả lời.
  final lost = <String, FutureOr<http.Response?> Function()>{
    'mất mạng': () => throw http.ClientException('đứt'),
    '500': () => QaServer.json(500, null),
    '504': () => http.Response('<html>', 504),
    '200 JSON hỏng': () => http.Response('{"message":', 200),
    'quá 60 giây': () => Completer<http.Response?>().future,
  };
  for (final MapEntry(:key, :value) in lost.entries) {
    testWidgets('F003-5 đã lưu nhưng $key: Gửi lại cùng mã, một tin', (
      tester,
    ) async {
      final app = await holding(tester);
      // Không cho poll tới được, để người dùng kịp bấm Gửi lại.
      app.server.intercepts[QaServer.detailPath(1)] = (_) =>
          throw http.ClientException('đứt');
      app.server.intercepts[messages1] = (request) {
        app.server.answer(request);
        return value();
      };
      await app.say('Chốt đơn');
      if (key == 'quá 60 giây') {
        await app.elapse(const Duration(seconds: 59));
        expect(find.text('Đang gửi…'), findsOneWidget);
        await app.elapse(const Duration(seconds: 1));
      }
      expect(find.text('Chưa gửi'), findsOneWidget);
      app.server.intercepts.remove(messages1);
      await app.press('Gửi lại');
      final ids = [for (final body in app.sent(1)) body['client_id']];
      expect(ids, hasLength(2));
      expect(ids.toSet(), hasLength(1));
      app.server.intercepts.clear();
      await app.elapse(_poll);
      expectOnce(app, 'Chốt đơn');
    });

    testWidgets('F003-5 đã lưu nhưng $key: poll tự thấy, hết "Chưa gửi"', (
      tester,
    ) async {
      final app = await holding(tester);
      app.server.intercepts[messages1] = (request) {
        app.server.answer(request);
        return value();
      };
      await app.say('Chốt đơn');
      await app.elapse(_poll);
      expectOnce(app, 'Chốt đơn');
      await app.elapse(const Duration(minutes: 2));
      expectOnce(app, 'Chốt đơn');
      expect(app.sent(1), hasLength(1), reason: 'app không tự gửi lại');
    });
  }

  testWidgets('F003-5 mất mạng thật, chưa lưu: không tự gửi, Gửi lại một tin', (
    tester,
  ) async {
    final app = await holding(tester);
    app.server.online = false;
    await app.say('Lát nữa nhé');
    await app.elapse(const Duration(minutes: 1));
    expect(find.text('Chưa gửi'), findsOneWidget);
    expect(app.sent(1), hasLength(1));
    app.server.online = true;
    final gate = Completer<http.Response?>();
    app.server.intercepts[messages1] = (_) => gate.future;
    await app.press('Gửi lại');
    // Đang gửi thì không còn nút để bấm chồng.
    expect(find.text('Gửi lại'), findsNothing);
    gate.complete(null);
    await app.settle();
    await app.elapse(_poll);
    expectOnce(app, 'Lát nữa nhé');
    expect({for (final body in app.sent(1)) body['client_id']}, hasLength(1));
  });

  testWidgets('F003 access hết hạn khi gửi: refresh, gửi lại cùng mã', (
    tester,
  ) async {
    final app = await holding(tester);
    app.server.expireAccess();
    await app.say('Xin chào');
    await app.elapse(_poll);
    expectOnce(app, 'Xin chào');
    expect({for (final body in app.sent(1)) body['client_id']}, hasLength(1));
  });

  testWidgets('F003 poll cũ về sau khi gửi xong: tin không biến mất', (
    tester,
  ) async {
    final app = await holding(tester);
    final gate = Completer<void>();
    var first = true;
    app.server.intercepts[QaServer.detailPath(1)] = (request) async {
      if (!first) return null;
      first = false;
      final response = app.server.answer(request);
      await gate.future;
      return response;
    };
    await app.elapse(_poll);
    await app.say('Tin mới');
    gate.complete();
    await app.settle();
    expect(app.bubbles().where((t) => t == 'Tin mới'), hasLength(1));
    await app.elapse(_poll);
    expectOnce(app, 'Tin mới');
  });

  testWidgets('F003 hai tin liên tiếp: đúng thứ tự, mã khác nhau', (
    tester,
  ) async {
    final app = await holding(tester);
    final gate = Completer<http.Response?>();
    var first = true;
    app.server.intercepts[messages1] = (_) {
      if (!first) return null;
      first = false;
      return gate.future;
    };
    await app.say('một');
    await app.say('hai');
    await app.settle();
    expect(app.sent(1), hasLength(1), reason: 'tin sau chờ tin trước');
    gate.complete(null);
    await app.settle();
    expect(app.server.delivered, ['một', 'hai']);
    expect({for (final body in app.sent(1)) body['client_id']}, hasLength(2));
  });

  const advice = {
    'reason': 'Khách đã chặn trang.',
    'fix': 'Hãy gọi điện cho khách.',
  };
  final refusals = <String, QaRow>{
    'attributes.delivery_status': {
      'attributes': {'delivery_status': 'failed', 'delivery_advice': advice},
    },
    'channel_status failed': {'channel_status': 'failed'},
  };
  for (final MapEntry(:key, :value) in refusals.entries) {
    testWidgets('F003-6 kênh từ chối ($key): "Không gửi được", không báo gửi', (
      tester,
    ) async {
      final app = await holding(tester);
      app.server.channelRefuses = value;
      await app.say('Alo');
      for (var i = 0; i < 2; i++) {
        expect(find.text('Không gửi được'), findsOneWidget);
        expect(find.textContaining('Đã gửi'), findsNothing);
        expect(find.text('Gửi lại'), findsNothing);
        expect(find.text('Soạn lại'), findsOneWidget);
        await app.elapse(_poll);
      }
      if (key.startsWith('attributes')) {
        expect(find.text(advice['reason']!), findsOneWidget);
        expect(find.text(advice['fix']!), findsOneWidget);
      }

      // Soạn lại là tin mới, mã mới.
      app.server.channelRefuses = null;
      await app.press('Soạn lại');
      expect(app.draft, 'Alo');
      await tester.tap(find.byTooltip('Gửi'));
      await app.settle();
      await app.elapse(_poll);
      expect({for (final b in app.sent(1)) b['client_id']}, hasLength(2));
      expect(app.server.delivered, ['Alo']);
      // Tin hỏng vẫn được ghi rõ là hỏng.
      expect(find.text('Không gửi được'), findsOneWidget);
    });
  }

  testWidgets('F003-6 chỉ có delivery_error trong phản hồi: không báo đã gửi', (
    tester,
  ) async {
    final app = await holding(tester);
    app.server.channelRefuses = {};
    await app.say('Alo');
    expect(find.text('Không gửi được'), findsOneWidget);
    expect(find.textContaining('Đã gửi'), findsNothing);
  });

  testWidgets('F003-6 Gửi lại một tin đã lưu mà kênh từ chối: vẫn báo hỏng', (
    tester,
  ) async {
    final app = await holding(tester);
    app.server.channelRefuses = refusals.values.first;
    app.server.intercepts[QaServer.detailPath(1)] = (_) =>
        throw http.ClientException('đứt');
    app.server.intercepts[messages1] = (request) {
      app.server.answer(request);
      throw http.ClientException('đứt');
    };
    await app.say('Alo');
    app.server.intercepts.remove(messages1);
    await app.press('Gửi lại');
    expect(find.text('Không gửi được'), findsOneWidget);
    expect(find.textContaining('Đã gửi'), findsNothing);
  });

  testWidgets('F003 Meta chặn, và kênh báo hỏng muộn sau khi đã nhận', (
    tester,
  ) async {
    final app = await holding(tester);
    await app.say('Alo');
    final saved = app.server.messages['hoi-thoai-1']!.last;
    for (final (status, text) in [
      ('sent', 'Đã gửi'),
      ('delivered', 'Đã nhận'),
      ('read', 'Đã xem'),
    ]) {
      saved['channel_status'] = status;
      await app.elapse(_poll);
      expect(find.textContaining(text), findsOneWidget);
    }
    saved['channel_status'] = 'failed';
    await app.elapse(_poll);
    expect(find.text('Không gửi được'), findsOneWidget);
    expect(find.textContaining('Đã xem'), findsNothing);
    saved['attributes'] = {
      'delivery_status': 'failed',
      'delivery_blocked': true,
    };
    await app.elapse(_poll);
    expect(
      find.text('Chưa gửi được: Meta đã chặn câu trả lời này'),
      findsOneWidget,
    );
  });

  testWidgets('F003 422: không mời Gửi lại y nguyên; Soạn lại dùng mã mới', (
    tester,
  ) async {
    final app = await holding(tester);
    app.server.intercepts[messages1] = (_) =>
        QaServer.json(422, {'detail': 'Unsafe content'});
    await app.say('chữ bị chê');
    expect(
      find.text('Không gửi được tin này. Hãy kiểm tra rồi thử lại.'),
      findsOneWidget,
    );
    expect(find.text('Gửi lại'), findsNothing);
    app.server.intercepts.clear();
    await app.type('đang gõ dở');
    await app.press('Soạn lại');
    expect(app.draft, contains('chữ bị chê'));
    expect(app.draft, contains('đang gõ dở'), reason: 'không đè chữ đang gõ');
    expect(app.bubbles(), isNot(contains('chữ bị chê')));
    await tester.tap(find.byTooltip('Gửi'));
    await app.settle();
    expect({for (final b in app.sent(1)) b['client_id']}, hasLength(2));
  });

  testWidgets('F003 chuyển hội thoại khi đang gửi: tin và nháp đúng chỗ', (
    tester,
  ) async {
    final app = await holding(tester);
    final gate = Completer<http.Response?>();
    app.server.intercepts[messages1] = (_) => gate.future;
    await app.say('Cho khách 1');
    await app.type('nháp khách 1');
    await app.back();
    await app.open(2);
    expect(app.draft, isEmpty);
    expect(app.bubbles(), isEmpty);
    await app.type('nháp khách 2');
    gate.complete(null);
    await app.settle();
    expect(app.draft, 'nháp khách 2');
    expect(app.sent(2), isEmpty);
    await app.back();
    await app.open(1);
    expect(app.draft, 'nháp khách 1');
    await app.elapse(_poll);
    expectOnce(app, 'Cho khách 1');
    await app.back();
    await app.open(2);
    expect(app.draft, 'nháp khách 2');
  });

  testWidgets('F003 rời màn, tin lỗi: quay lại vẫn thấy "Chưa gửi"', (
    tester,
  ) async {
    final app = await holding(tester);
    app.server.intercepts[messages1] = (_) => QaServer.json(500, null);
    await app.say('Dở dang');
    await app.back();
    await app.open(1);
    expect(find.text('Chưa gửi'), findsOneWidget);
    app.server.intercepts.clear();
    await app.press('Gửi lại');
    await app.elapse(_poll);
    expectOnce(app, 'Dở dang');
  });

  testWidgets('F003-10 mất quyền giữ giữa chừng: báo, ẩn ô soạn, giữ nháp', (
    tester,
  ) async {
    final app = await holding(tester);
    await app.type('đang gõ');
    final row = app.server.an.rows.first;
    row.addAll({'user_id': 'user-binh', 'user_name': 'Bình'});
    await app.elapse(_poll);
    expect(find.text(_notHolder), findsOneWidget);
    expect(app.composer, findsNothing);
    expect(find.text('Bình đang xử lý cuộc trò chuyện này'), findsOneWidget);
    expect(find.text('Tiếp nhận'), findsNothing);
    row.addAll({'user_id': 'user-an', 'user_name': 'An'});
    await app.elapse(_poll);
    expect(app.draft, 'đang gõ');
  });

  for (final (status, change, text) in [
    (403, {'user_id': 'user-binh', 'user_name': 'Bình'}, _notHolder),
    (409, {'status': 'closed'}, 'Cuộc trò chuyện này đã đóng'),
  ]) {
    testWidgets('F003-10,11 gửi bị $status: đúng câu, không tới khách, '
        'chữ còn lấy lại được', (tester) async {
      final app = await holding(tester);
      final row = app.server.an.rows.first;
      row.addAll(change);
      await app.say('Gửi muộn');
      expect(find.textContaining(text), findsWidgets);
      expect(app.server.delivered, isEmpty);
      expect(app.composer, findsNothing);
      expect(find.text('Gửi lại'), findsNothing);
      // Spec: trả chữ về nháp. Giữ lại chat thì chữ phải còn đó.
      row.addAll({'user_id': 'user-an', 'user_name': 'An', 'status': 'open'});
      await app.elapse(_poll);
      final kept =
          app.draft.contains('Gửi muộn') || app.bubbles().contains('Gửi muộn');
      expect(kept, isTrue);
      expect(app.server.delivered, isEmpty, reason: 'không tự gửi');
    });
  }

  testWidgets('F003 đổi tài khoản khi còn tin chờ: không gửi bằng người mới', (
    tester,
  ) async {
    final app = await holding(tester);
    final server = app.server;
    server.binh.rows = server.an.rows;
    final gate = Completer<void>();
    server.intercepts[messages1] = (_) async {
      await gate.future;
      return QaServer.json(500, null);
    };
    await app.say('bí mật một');
    await app.say('bí mật hai');
    await app.type('nháp của An');
    await app.back();
    await app.signOut();
    await app.submitLogin(server.binh);
    server.an.rows.first.addAll({'user_id': 'user-binh', 'user_name': 'B'});
    await app.elapse(const Duration(seconds: 30));
    await app.open(1);
    server.intercepts.clear();
    gate.complete();
    await app.settle();
    await app.elapse(_poll);
    expect(app.sent(1), hasLength(1));
    expect(server.delivered, isEmpty);
    expect(app.bubbles(), isNot(contains('bí mật một')));
    expect(app.bubbles(), isNot(contains('bí mật hai')));
    expect(app.draft, isEmpty);
  });

  for (final same in [true, false]) {
    testWidgets('F003 hết phiên trong hội thoại, ${same ? 'cùng' : 'khác'} '
        'người vào lại: ${same ? 'mở lại, còn nháp' : 'không lộ gì'}', (
      tester,
    ) async {
      final app = await holding(tester);
      await app.type('đang gõ dở');
      app.server
        ..expireAccess()
        ..expireRefresh();
      await app.elapse(_poll);
      expect(find.text(expiredText), findsOneWidget);
      expect(find.text('Còn hàng không?'), findsNothing);
      app.server.binh.rows = app.server.an.rows;
      await app.submitLogin(same ? app.server.an : app.server.binh);
      if (same) {
        expect(find.text('Còn hàng không?'), findsOneWidget);
        expect(app.draft, 'đang gõ dở');
        await app.back();
        expect(find.text('Hộp thư của bạn'), findsNothing);
        expect(app.visibleRows(), hasLength(2));
      } else {
        expect(find.text('Còn hàng không?'), findsNothing);
        app.server.an.rows.first['user_id'] = 'user-binh';
        await app.open(1);
        expect(app.draft, isEmpty);
      }
    });
  }

  testWidgets('F003 hết phiên đúng lúc gửi: vào lại không mất chữ âm thầm', (
    tester,
  ) async {
    final app = await holding(tester);
    app.server
      ..expireAccess()
      ..expireRefresh();
    await app.say('Câu trả lời dài công phu');
    expect(find.text(expiredText), findsOneWidget);
    expect(app.server.delivered, isEmpty);
    await app.submitLogin();
    await app.elapse(_poll);
    final kept =
        app.draft.contains('Câu trả lời dài công phu') ||
        app.bubbles().contains('Câu trả lời dài công phu');
    expect(kept, isTrue, reason: 'chữ chưa tới khách phải còn trên máy');
  });
}
