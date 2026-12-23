/// Thao tác, quyền, thăm dò và hiển thị của màn hội thoại.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import '../support/qa_server.dart';

const _poll = Duration(seconds: 5);
const _tomorrow = '2026-01-02T03:00:00Z';

void main() {
  setUpAll(loadRealFont);

  final detail1 = QaServer.detailPath(1);

  Future<QaApp> opened(
    WidgetTester tester, {
    QaRow row = const {},
    Set<String>? permissions,
    List<QaRow> Function(QaServer server)? messages,
    List<QaRow> notes = const [],
  }) async {
    final app = QaApp(tester);
    app.server.an.rows = [qaRow(1, clock: app.clock, extra: row)];
    if (permissions != null) app.server.an.permissions = permissions;
    app.server.messages['hoi-thoai-1'] =
        messages?.call(app.server) ?? [app.server.message('user', 'Alo?')];
    app.server.notes['hoi-thoai-1'] = notes;
    await app.launch(realConversation: true);
    await app.submitLogin();
    if (row['status'] == 'closed') {
      await tester.ensureVisible(find.text('Mục'));
      await tester.tap(find.text('Mục'));
      await app.settle();
      await tester.tap(find.widgetWithText(ListTile, 'Đã đóng'));
      await app.settle();
    }
    await app.open(1);
    return app;
  }

  const mine = {'user_id': 'user-an', 'user_name': 'An'};
  const theirs = {'user_id': 'user-binh', 'user_name': 'Bình'};
  const waiting = {
    'status': 'transferred',
    'handed_over_at': '2026-01-01T02:00:00Z',
  };

  Finder dialogButton(String label) => find.descendant(
    of: find.byType(AlertDialog),
    matching: find.widgetWithText(FilledButton, label),
  );

  Future<void> confirm(QaApp app, String label) async {
    await app.tester.tap(dialogButton(label));
    await app.settle();
  }

  List<http.Request> actions(QaApp app, String name) =>
      app.server.to(QaServer.actionPath(1, name));

  testWidgets(
    'F003-1 Tiếp nhận: có hỏi, Huỷ thì không gọi, xong được trả lời',
    (tester) async {
      final app = await opened(tester);
      expect(find.text('Bot đang trả lời cuộc trò chuyện này'), findsOneWidget);
      expect(app.composer, findsNothing);
      await app.press('Tiếp nhận');
      expect(find.text('Tiếp nhận cuộc trò chuyện này?'), findsOneWidget);
      await app.press('Huỷ');
      expect(actions(app, 'takeover'), isEmpty);
      await app.press('Tiếp nhận');
      await confirm(app, 'Tiếp nhận');
      expect(actions(app, 'takeover'), hasLength(1));
      expect(find.text('Đã tiếp nhận cuộc trò chuyện'), findsOneWidget);
      expect(app.composer, findsOneWidget);
      expect(
        find.text('Bot tạm dừng khi bạn đang xử lý cuộc trò chuyện này'),
        findsOneWidget,
      );
    },
  );

  testWidgets('F003-9 đồng nghiệp nhanh tay hơn: 409, báo đúng, tải lại', (
    tester,
  ) async {
    final app = await opened(tester);
    app.server.an.rows.first.addAll(theirs);
    await app.press('Tiếp nhận');
    await confirm(app, 'Tiếp nhận');
    expect(
      find.text('Đồng nghiệp vừa tiếp nhận cuộc trò chuyện này.'),
      findsOneWidget,
    );
    expect(find.text('Bình đang xử lý cuộc trò chuyện này'), findsOneWidget);
    expect(app.composer, findsNothing);
    expect(find.text('Tiếp nhận'), findsNothing);
  });

  testWidgets('F003-9 409 vì chính mình đã giữ (web): coi là thành công', (
    tester,
  ) async {
    final app = await opened(tester);
    app.server.an.rows.first.addAll(mine);
    await app.press('Tiếp nhận');
    await confirm(app, 'Tiếp nhận');
    expect(find.text('Đã tiếp nhận cuộc trò chuyện'), findsOneWidget);
    expect(app.composer, findsOneWidget);
  });

  // Kết quả không rõ: server đã làm xong hoặc chưa.
  final cases = <(String, String, QaRow, String, String)>[
    (
      'takeover',
      'Tiếp nhận',
      {},
      'Đã tiếp nhận cuộc trò chuyện',
      'Mất kết nối. Kiểm tra mạng rồi thử lại.',
    ),
    (
      'release',
      'Trả lại cho AI',
      mine,
      'Đã trả lại cho Bot',
      'Mất kết nối. Kiểm tra mạng rồi thử lại.',
    ),
    (
      'close',
      'Đóng',
      mine,
      'Đã đóng cuộc trò chuyện',
      'Chưa đóng được. Kiểm tra kết nối và thử lại.',
    ),
    (
      'reopen',
      'Mở lại',
      {'status': 'closed'},
      'Đã mở lại cuộc trò chuyện',
      'Mất kết nối. Kiểm tra mạng rồi thử lại.',
    ),
  ];
  for (final (action, button, row, done, failed) in cases) {
    for (final saved in [true, false]) {
      testWidgets('F003 $action đứt mạng, server ${saved ? 'đã' : 'chưa'} làm: '
          'đối chiếu rồi mới báo, không gửi lại', (tester) async {
        final app = await opened(tester, row: row);
        app.server.intercepts[QaServer.actionPath(1, action)] = (request) {
          if (saved) app.server.answer(request);
          throw http.ClientException('đứt');
        };
        await app.press(button);
        if (action == 'takeover') await confirm(app, 'Tiếp nhận');
        if (action == 'close') await confirm(app, 'Đóng cuộc trò chuyện');
        expect(find.text(saved ? done : failed), findsOneWidget);
        expect(find.text(saved ? failed : done), findsNothing);
        expect(actions(app, action), hasLength(1));
      });
    }
  }

  testWidgets('F003 đang chờ kết quả: khóa mọi nút, không chồng thao tác', (
    tester,
  ) async {
    final app = await opened(tester, row: mine);
    await app.type('chữ');
    final gate = Completer<http.Response?>();
    app.server.intercepts[QaServer.actionPath(1, 'release')] = (_) =>
        gate.future;
    await app.press('Trả lại cho AI');
    await app.press('Trả lại cho AI');
    await app.press('Đóng');
    await tester.tap(find.byTooltip('Gửi'), warnIfMissed: false);
    await app.settle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(app.sent(1), isEmpty);
    expect(actions(app, 'release'), hasLength(1));
    gate.complete(null);
    await app.settle();
    expect(app.composer, findsNothing);
  });

  testWidgets('F003-4 Đóng: có hỏi, xong về danh sách', (tester) async {
    final app = await opened(tester, row: mine);
    await app.press('Đóng');
    expect(find.textContaining('được mời đánh giá'), findsOneWidget);
    await confirm(app, 'Đóng cuộc trò chuyện');
    expect(find.text('Đã đóng cuộc trò chuyện'), findsOneWidget);
    expect(find.byTooltip('Tài khoản'), findsOneWidget);
    expect(app.server.an.rows.first['status'], 'closed');
  });

  testWidgets('F003 Đóng chậm, đã sang hội thoại khác: không bị đá ra', (
    tester,
  ) async {
    final app = await opened(tester, row: mine);
    app.server.an.rows.add(qaRow(2, clock: app.clock, userId: 'user-an'));
    final gate = Completer<http.Response?>();
    app.server.intercepts[QaServer.actionPath(1, 'close')] = (_) => gate.future;
    await app.press('Đóng');
    await confirm(app, 'Đóng cuộc trò chuyện');
    await app.back();
    await app.open(2);
    await app.type('đang viết cho khách 2');
    gate.complete(null);
    await app.settle();
    expect(app.draft, 'đang viết cho khách 2');
  });

  testWidgets('F003-10 Đóng bị 403: đúng câu, ở lại', (tester) async {
    final app = await opened(tester, row: mine);
    app.server.an.rows.first.addAll(theirs);
    await app.press('Đóng');
    await confirm(app, 'Đóng cuộc trò chuyện');
    expect(
      find.text('Chỉ người đang xử lý cuộc trò chuyện này mới đóng được'),
      findsOneWidget,
    );
    expect(app.composer, findsNothing);
  });

  testWidgets('F003-13 Trả lại AI bị 409: không báo thành công, vẫn giữ', (
    tester,
  ) async {
    final app = await opened(tester, row: mine);
    app.server.intercepts[QaServer.actionPath(1, 'release')] = (_) =>
        QaServer.json(409, {'detail': 'AI is off for this channel'});
    await app.press('Trả lại cho AI');
    expect(find.text('Chưa trả lại được cho AI.'), findsOneWidget);
    expect(app.composer, findsOneWidget);
  });

  testWidgets('F003-7 Mở lại khi đồng nghiệp đã mở: 400, không nhận vơ', (
    tester,
  ) async {
    final app = await opened(tester, row: {'status': 'closed'});
    app.server.an.rows.first.addAll({'status': 'open', ...theirs});
    await app.press('Mở lại');
    expect(find.text('Chưa mở lại được cuộc trò chuyện.'), findsOneWidget);
    expect(find.text('Bình đang xử lý cuộc trò chuyện này'), findsOneWidget);
  });

  // Bảng nút: trạng thái × quyền. m: nằm trong menu ⋮.
  const all = {'view_all_chats', 'manage_all_chats'};
  const assigned = {'view_all_chats', 'manage_assigned_chats'};
  const view = {'view_all_chats'};
  const noAi = {
    'agent': {'id': 'x', 'name': 'Bot', 'ai_replies_enabled': false},
  };
  const release = 'Trả lại cho AI';
  final table = <String, (QaRow, Set<String>, Set<String>, Set<String>)>{
    // tên: (trạng thái, MANAGE, thêm khi manage_all, không bao giờ)
    'ai': ({}, {'Tiếp nhận'}, {}, {release, 'Đóng', 'Mở lại'}),
    'waiting': (waiting, {'Tiếp nhận', 'm:$release'}, {}, {'Đóng', 'Mở lại'}),
    'paused': (
      {'ai_paused_until': _tomorrow},
      {'Tiếp nhận', release},
      {},
      {'Đóng', 'Mở lại'},
    ),
    'mình giữ': (mine, {'Đóng', release}, {}, {'Tiếp nhận', 'Mở lại'}),
    'mình giữ, AI tắt': (
      {...mine, ...noAi},
      {'Đóng'},
      {},
      {release, 'Tiếp nhận'},
    ),
    'mình giữ, kênh tắt AI': (
      {...mine, 'channel_ai_enabled': false},
      {'Đóng'},
      {},
      {release},
    ),
    'người khác': (theirs, {}, {'m:$release'}, {'Tiếp nhận', 'Đóng', 'Mở lại'}),
    'đã đóng': (
      {'status': 'closed'},
      {'Mở lại'},
      {},
      {'Tiếp nhận', 'Đóng', release},
    ),
    'đã đóng, mình từng giữ': (
      {'status': 'closed', ...mine},
      {'Mở lại'},
      {},
      {'Tiếp nhận', 'Đóng', release},
    ),
    'zalo cá nhân, kênh tắt': (
      {...mine, 'channel': 'zalo_personal'},
      {},
      {},
      {'Tiếp nhận', 'Đóng', 'Mở lại', release},
    ),
  };
  for (final MapEntry(:key, :value) in table.entries) {
    for (final (role, permissions) in [
      ('chỉ xem', view),
      ('manage_assigned', assigned),
      ('manage_all', all),
    ]) {
      testWidgets('F003 nút: $key × $role', (tester) async {
        final (row, manage, extra, never) = value;
        final app = await opened(tester, row: row, permissions: permissions);
        final expected = {
          if (role != 'chỉ xem') ...manage,
          if (role == 'manage_all') ...extra,
        };
        final buttons = find.byWidgetPredicate((w) => w is ButtonStyleButton);
        Finder button(String label) =>
            find.descendant(of: buttons, matching: find.text(label));
        final known = {...manage, ...extra, ...never};
        for (final label in known.where((l) => !l.startsWith('m:'))) {
          expect(
            button(label),
            expected.contains(label) ? findsOneWidget : findsNothing,
            reason: label,
          );
        }
        final canReply = key.startsWith('mình giữ') && role != 'chỉ xem';
        expect(app.composer, canReply ? findsOneWidget : findsNothing);
        await tester.tap(find.byTooltip('Thêm thao tác'));
        await app.settle();
        expect(find.text('Làm mới cuộc trò chuyện'), findsOneWidget);
        expect(
          find.widgetWithText(PopupMenuItem<VoidCallback>, release),
          expected.contains('m:$release') ? findsOneWidget : findsNothing,
        );
        if (key.startsWith('zalo') && role != 'chỉ xem') {
          expect(find.textContaining('nên ở đây chỉ xem được.'), findsOne);
        } else if (role == 'chỉ xem') {
          expect(
            find.textContaining('chỉ xem được cuộc trò chuyện này.'),
            findsOneWidget,
          );
        }
      });
    }
  }

  testWidgets('F003 poll 5 giây; dừng khi nền và khi rời màn', (tester) async {
    final app = await opened(tester);
    int polls() => app.server.to(detail1).length;
    expect(polls(), 1);
    app.server.messages['hoi-thoai-1']!.add(
      app.server.message('user', 'Tin mới của khách'),
    );
    await app.elapse(const Duration(seconds: 4));
    expect(polls(), 1);
    await app.elapse(const Duration(seconds: 1));
    expect(polls(), 2);
    expect(find.text('Tin mới của khách'), findsOneWidget);

    await app.background();
    app.server.requests.clear();
    await app.clock.elapse(const Duration(minutes: 10));
    expect(app.server.requests, isEmpty);
    await app.foreground();
    expect(polls(), 1);

    await app.back();
    app.server.requests.clear();
    await app.elapse(const Duration(seconds: 60));
    expect(polls(), 0);
  });

  testWidgets('F003 poll lỗi: giữ tin, báo mất mạng; vẫn soạn được', (
    tester,
  ) async {
    final app = await opened(tester, row: mine);
    app.server.online = false;
    await app.elapse(_poll);
    expect(find.text('Alo?'), findsOneWidget);
    expect(find.textContaining('Mất kết nối. Đang hiện dữ liệu'), findsOne);
    await app.type('vẫn gõ được');
    app.server.online = true;
    await app.elapse(_poll);
    expect(find.textContaining('Mất kết nối.'), findsNothing);
    expect(app.draft, 'vẫn gõ được');
  });

  for (final status in [403, 404]) {
    testWidgets(
      'F003-14 chat ra khỏi phạm vi ($status): gỡ nội dung, có lối về',
      (tester) async {
        final app = await opened(tester);
        app.server.intercepts[detail1] = (_) =>
            QaServer.json(status, {'detail': 'Chat not found'});
        await app.elapse(_poll);
        expect(
          find.text(
            'Cuộc trò chuyện này không còn hoặc bạn không có quyền xem.',
          ),
          findsOneWidget,
        );
        expect(find.text('Alo?'), findsNothing);
        await app.press('Về danh sách');
        expect(find.byTooltip('Tài khoản'), findsOneWidget);
      },
    );
  }

  testWidgets('F003 mở lỗi 5xx/JSON hỏng: báo, Thử lại được', (tester) async {
    final app = QaApp(tester);
    app.server.an.rows = [qaRow(1, clock: app.clock)];
    app.server.intercepts[detail1] = (_) => http.Response('{"session', 200);
    await app.launchInto(1);
    expect(find.textContaining('Không mở được cuộc trò chuyện này.'), findsOne);
    app.server.intercepts.clear();
    await app.press('Thử lại');
    expect(find.text('Chưa có tin nhắn nào.'), findsOneWidget);
  });

  testWidgets('F003 500 tin: mở ở cuối; đang đọc giữa thì poll không xê dịch', (
    tester,
  ) async {
    final app = await opened(
      tester,
      row: mine,
      messages: (server) => [
        for (var i = 1; i <= 500; i++)
          server.message(i.isEven ? 'user' : 'bot', 'Tin số $i.\nDòng hai'),
      ],
    );
    expect(find.text('Tin số 500.\nDòng hai').hitTestable(), findsOneWidget);
    expect(app.bubbles().length, lessThan(60), reason: 'chỉ dựng phần thấy');

    final list = find.byType(CustomScrollView);
    await tester.drag(list, const Offset(0, 900));
    await app.settle();
    final reading = app.bubbles().firstWhere(
      (text) => find.text(text).hitTestable().evaluate().isNotEmpty,
    );
    final y = tester.getTopLeft(find.text(reading)).dy;
    app.server.messages['hoi-thoai-1']!.addAll([
      app.server.message('user', 'mới 1'),
      app.server.message('user', 'mới 2'),
    ]);
    await app.elapse(_poll);
    expect(tester.getTopLeft(find.text(reading)).dy, y);
    final down = find.byTooltip('Xuống tin mới nhất, 2 tin mới');
    expect(down, findsOneWidget);
    await tester.tap(down);
    await app.settle();
    expect(find.text('mới 2').hitTestable(), findsOneWidget);

    // Đang ở đáy thì tự theo.
    app.server.messages['hoi-thoai-1']!.add(
      app.server.message('user', 'mới 3'),
    );
    await app.elapse(_poll);
    expect(find.text('mới 3').hitTestable(), findsOneWidget);

    // Đang đọc giữa mà bấm gửi thì về đáy.
    await tester.drag(list, const Offset(0, 900));
    await app.settle();
    await app.say('tin của mình');
    expect(find.text('tin của mình').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('F003 có tin "Chưa gửi" ở cuối: khách nhắn thêm, dòng đang đọc '
      'không xê dịch', (tester) async {
    final app = await opened(
      tester,
      row: mine,
      messages: (server) => [
        for (var i = 1; i <= 60; i++) server.message('user', 'Tin số $i.'),
      ],
    );
    app.server.intercepts[QaServer.actionPath(1, 'messages')] = (_) =>
        QaServer.json(500, null);
    await app.say('tin hỏng');
    await app.back();
    await app.open(1);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 900));
    await app.settle();
    final reading = app.bubbles().firstWhere(
      (text) => find.text(text).hitTestable().evaluate().isNotEmpty,
    );
    final y = tester.getTopLeft(find.text(reading)).dy;
    app.server.messages['hoi-thoai-1']!.addAll([
      app.server.message('user', 'mới 1'),
      app.server.message('user', 'mới 2'),
    ]);
    await app.elapse(_poll);
    expect(find.byTooltip('Xuống tin mới nhất, 2 tin mới'), findsOneWidget);
    expect(tester.getTopLeft(find.text(reading)).dy, y);
  });

  for (final lines in [1, 3, 5]) {
    testWidgets('F003 màn ngang 640x360, chữ thường, soạn $lines dòng: nút Gửi '
        'bấm được', (tester) async {
      final app = await opened(tester, row: mine);
      app.screen(const Size(640, 360), keyboard: 180);
      await tester.showKeyboard(app.composer);
      await app.type(List.filled(lines, 'chữ').join('\n'));
      await app.settle();
      expect(tester.takeException(), isNull);
      final send = find.byTooltip('Gửi');
      expect(send.hitTestable(), findsOneWidget);
      expect(tester.getBottomLeft(send).dy, lessThanOrEqualTo(180));
    });
  }

  testWidgets('F003 loại tin: nhãn đúng, loại lạ và tin rỗng không văng', (
    tester,
  ) async {
    final app = await opened(
      tester,
      row: mine,
      messages: (s) => [
        s.message('user_message', 'khách nói'),
        s.message('bot', 'máy nói', extra: {'agent_name': 'Trợ Lý X'}),
        s.message('agent', 'mình nói', extra: {'user_id': 'user-an'}),
        s.message('agent', 'bạn nói', extra: {'user_name': 'Cúc'}),
        s.message(
          'agent',
          'từ điện thoại',
          extra: {
            'attributes': {'source': 'phone'},
          },
        ),
        s.message('system', 'hệ thống nói'),
        s.message('loai_moi_toanh', 'chữ lạ'),
        s.message('loai_moi_toanh', null),
        s.message('user', null),
        s.message('bot', 'thiếu id', extra: {'id': null, 'attributes': null}),
      ],
    );
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(500, 2400);
    addTearDown(tester.view.reset);
    await app.settle();
    for (final text in [
      'khách nói',
      '✦ Trợ Lý X · AI',
      'Cúc',
      'Nhóm của bạn',
      'hệ thống nói',
      'chữ lạ',
      'thiếu id',
      'Bạn',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    expect(find.text('Tin này chưa xem được trên app.'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('F003 ghi chú nội bộ: chỉ đọc, đúng chỗ theo giờ, ghi rõ nhãn', (
    tester,
  ) async {
    final app = await opened(
      tester,
      row: mine,
      messages: (s) => [
        s.message('user', 'A', extra: {'created_at': '2026-01-01T01:00:00Z'}),
        s.message('user', 'C', extra: {'created_at': '2026-01-01T02:00:00Z'}),
      ],
      notes: [
        {
          'id': 1,
          'body': 'B: khách khó tính',
          'user_id': 'user-binh',
          'user_name': 'Bình',
          'agent_name': null,
          'created_at': '2026-01-01T01:30:00Z',
        },
      ],
    );
    expect(app.bubbles(), unorderedEquals(['A', 'B: khách khó tính', 'C']));
    final ys = [
      for (final text in ['A', 'B: khách khó tính', 'C'])
        tester.getTopLeft(find.text(text)).dy,
    ];
    expect(ys, [...ys]..sort());
    expect(find.text('Ghi chú nội bộ · Bình'), findsOneWidget);
    expect(app.server.requests.where((r) => r.url.path.contains('notes')), []);
  });

  testWidgets('F003 giờ UTC: tin 23:30Z nằm đúng ngày và giờ của máy', (
    tester,
  ) async {
    final at = DateTime.utc(2025, 12, 31, 23, 30);
    await opened(
      tester,
      messages: (s) => [
        s.message(
          'user',
          'khuya',
          extra: {'created_at': '2025-12-31T23:30:00+00:00'},
        ),
      ],
    );
    final local = at.toLocal();
    final now = DateTime.utc(2026, 1, 1, 2, 10).toLocal();
    String two(int n) => '$n'.padLeft(2, '0');
    expect(
      find.text('${two(local.hour)}:${two(local.minute)}'),
      findsOneWidget,
    );
    expect(
      find.text(local.day == now.day ? 'Hôm nay' : 'Hôm qua'),
      findsOneWidget,
    );
  });

  testWidgets('F003 ảnh: không gửi Bearer/Cookie; hết hạn thì lấy link mới', (
    tester,
  ) async {
    final client = _ImageClient();
    debugNetworkImageHttpClientProvider = () => client;
    addTearDown(() => debugNetworkImageHttpClientProvider = null);
    QaRow file(int id, String url) => {
      'id': id,
      'filename': 'anh-$id.jpg',
      'file_url': url,
      'content_type': 'image/jpeg',
      'file_size': 1234,
      'caption': null,
    };
    late QaRow message;
    final app = await opened(
      tester,
      messages: (s) => [
        message = s.message(
          'user',
          '',
          extra: {
            'attachments': [
              file(1, '/api/v1/files/local/a.jpg?exp=1&sig=cu'),
              file(2, 'https://kho.example.net/b.jpg?sig=x'),
            ],
          },
        ),
      ],
    );
    expect(
      client.urls,
      contains('https://api.example.com/api/v1/files/local/a.jpg?exp=1&sig=cu'),
    );
    expect(client.urls, contains('https://kho.example.net/b.jpg?sig=x'));
    expect(find.text('Không tải được ảnh.'), findsNWidgets(2));

    message['attachments'] = [
      file(1, '/api/v1/files/local/a.jpg?exp=2&sig=moi'),
      file(2, 'https://kho.example.net/b.jpg?sig=y'),
    ];
    await tester.tap(find.text('Thử lại').first);
    await app.settle();
    expect(client.urls.last, contains('sig=moi'));
    expect(
      client.headers.map((name) => name.toLowerCase()),
      isNot(contains('authorization')),
    );
    expect(
      client.headers.map((name) => name.toLowerCase()),
      isNot(contains('cookie')),
    );
    debugNetworkImageHttpClientProvider = null;
  });

  for (final (size, keyboard) in const [
    (Size(360, 640), 0.0),
    (Size(360, 640), 260.0),
    (Size(320, 568), 250.0),
    (Size(640, 360), 180.0),
  ]) {
    for (final text in [1.0, 2.0]) {
      testWidgets('F003 không tràn: ${size.width}x${size.height} chữ $text '
          'phím $keyboard, ô soạn không bị che', (tester) async {
        final app = await opened(
          tester,
          row: {
            ...mine,
            'title': 'Tiêu đề rất dài của cuộc trò chuyện này',
            'transfer_reason': 'NEED_TO_CALL',
            'transfer_description': 'Khách muốn được gọi lại trong hôm nay',
          },
        );
        app.server.intercepts[QaServer.actionPath(1, 'messages')] = (_) =>
            QaServer.json(500, null);
        await app.say('Tin này sẽ hỏng ' * 5);
        app.screen(size, text: text, keyboard: keyboard);
        await tester.showKeyboard(app.composer);
        await app.type('một\nhai\nba\nbốn\nnăm\nsáu');
        await app.settle();
        expect(tester.takeException(), isNull, reason: 'có mạng');
        expect(
          tester.getBottomLeft(app.composer).dy,
          lessThanOrEqualTo(size.height - keyboard),
        );
        app.server.online = false;
        await app.elapse(_poll);
        expect(tester.takeException(), isNull, reason: 'có dải mất mạng');
      });
    }
  }
}

/// Ghi lại URL và tên header của mọi lần tải ảnh, rồi báo lỗi mạng.
final class _ImageClient implements HttpClient {
  final List<String> urls = [];
  final List<String> headers = [];

  @override
  Future<HttpClientRequest> getUrl(Uri url) async {
    urls.add(url.toString());
    return _ImageRequest(headers);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

final class _ImageRequest implements HttpClientRequest {
  _ImageRequest(this._names);
  final List<String> _names;

  @override
  HttpHeaders get headers => _ImageHeaders(_names);
  @override
  Future<HttpClientResponse> close() async =>
      throw const SocketException('hết hạn');
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

final class _ImageHeaders implements HttpHeaders {
  _ImageHeaders(this._names);
  final List<String> _names;

  @override
  void add(String name, Object value, {bool preserveHeaderCase = false}) =>
      _names.add(name);
  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) =>
      _names.add(name);
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}
