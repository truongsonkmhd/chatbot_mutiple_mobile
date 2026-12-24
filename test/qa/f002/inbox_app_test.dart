import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import '../support/qa_server.dart';

const _poll = Duration(seconds: 30);

void main() {
  setUpAll(loadRealFont);

  List<QaRow> rows(QaApp app, int count, {int from = 1}) => [
    for (var i = from; i < from + count; i++) qaRow(i, clock: app.clock),
  ];

  Finder row(int n) => find.textContaining('Khách số $n.');
  Finder quick(String label) => find.widgetWithText(TextButton, label);
  Finder scrollable() => find.descendant(
    of: find.byType(ListView),
    matching: find.byType(Scrollable),
  );
  Map<String, String> lastQuery(QaApp app) =>
      app.server.to(qaRecent).last.url.queryParameters;

  testWidgets('F002-1 có khách chờ: vào Chờ, lâu nhất ở đầu', (tester) async {
    final app = QaApp(tester);
    app.server.an.rows = [
      qaRow(1, clock: app.clock, status: 'transferred', minutesAgo: 3),
      qaRow(2, clock: app.clock, status: 'transferred', minutesAgo: 40),
      qaRow(3, clock: app.clock),
    ];
    await app.launchSignedIn();
    expect(lastQuery(app), {
      'view': 'waiting',
      'sort': 'waiting_longest',
      'skip': '0',
      'limit': '25',
    });
    expect(app.visibleRows().map((name) => name.substring(0, 11)), [
      'Khách số 2.',
      'Khách số 1.',
    ]);
    expect(quick('Chờ (2)'), findsOneWidget);
    expect(quick('Tất cả (3)'), findsOneWidget);
    expect(find.text('Đang chờ 40 phút · đã lâu'), findsOneWidget);
    expect(find.text('Đang chờ 3 phút'), findsOneWidget);
  });

  testWidgets('F002-1 không ai chờ: vào Tất cả, mới nhất trước', (
    tester,
  ) async {
    final app = QaApp(tester);
    app.server.an.rows = [
      qaRow(9, clock: app.clock),
      qaRow(2, clock: app.clock),
    ];
    await app.launchSignedIn();
    expect(lastQuery(app), containsPair('view', 'open'));
    expect(lastQuery(app), containsPair('sort', 'newest'));
    expect(app.visibleRows().first, startsWith('Khách số 2.'));
  });

  testWidgets('F002-2 cuộn tới hết: đủ mọi dòng, không trùng khi dòng bị đẩy', (
    tester,
  ) async {
    final app = QaApp(tester);
    app.server.an.rows = rows(app, 60);
    await app.launchSignedIn();
    expect(app.server.to(qaRecent).last.url.queryParameters['limit'], '25');

    // Chat mới chen vào đầu nên trang sau trả lại dòng cuối của trang trước.
    app.server.an.rows.add(qaRow(100, clock: app.clock, minutesAgo: 0));
    final seen = <String>{};
    for (var i = 0; i < 60; i++) {
      final now = app.visibleRows();
      expect(now.toSet(), hasLength(now.length), reason: 'trùng dòng');
      seen.addAll(now);
      await tester.drag(find.byType(ListView), const Offset(0, -300));
      await app.settle();
    }
    expect(tester.takeException(), isNull);
    expect(
      seen.where((name) => !name.startsWith('Khách số 100.')),
      hasLength(60),
    );
    final skips = [
      for (final request in app.server.to(qaRecent))
        request.url.queryParameters['skip'],
    ];
    expect(skips.toSet(), hasLength(skips.length), reason: 'tải lặp một trang');
    expect(find.text('Đang tải thêm…'), findsNothing);
  });

  testWidgets('F002-4 dưới 25 dòng: không tải thêm', (tester) async {
    final app = QaApp(tester);
    app.server.an.rows = rows(app, 24);
    await app.launchSignedIn();
    for (var i = 0; i < 8; i++) {
      await tester.drag(find.byType(ListView), const Offset(0, -500));
      await app.settle();
    }
    expect(row(24), findsOneWidget);
    expect(app.server.to(qaRecent), hasLength(1));
  });

  testWidgets('F002-2 tải thêm lỗi: giữ dòng cũ, Thử lại được', (tester) async {
    final app = QaApp(tester);
    app.server.an.rows = rows(app, 30);
    await app.launchSignedIn();
    app.server.intercepts[qaRecent] = (_) => QaServer.json(500, null);
    await tester.scrollUntilVisible(
      find.text('Thử lại'),
      300,
      scrollable: scrollable(),
    );
    await app.settle();
    final failed = app.server.to(qaRecent).length;
    expect(failed, 2, reason: 'không tự thử lại dồn dập');
    app.server.intercepts.clear();
    await tester.ensureVisible(find.text('Thử lại'));
    await tester.tap(find.text('Thử lại'));
    await app.settle();
    await tester.scrollUntilVisible(row(30), 300, scrollable: scrollable());
    expect(row(30), findsOneWidget);
  });

  testWidgets('F002-3 tìm theo SĐT, F002-5 không có kết quả', (tester) async {
    final app = QaApp(tester);
    app.server.an.rows = [
      ...rows(app, 3),
      qaRow(7, clock: app.clock, phone: '0900000007'),
    ];
    await app.launchSignedIn();
    await app.search(' 0900000007 ');
    expect(lastQuery(app), containsPair('q', '0900000007'));
    expect(app.visibleRows(), hasLength(1));

    await app.search('không ai');
    expect(
      find.text('Không có cuộc trò chuyện nào khớp với “không ai”.'),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('Xoá nội dung tìm'));
    await app.settle();
    expect(app.visibleRows(), hasLength(4));
  });

  testWidgets('F002-3 gõ nhanh: gộp request, kết quả cũ về muộn bị bỏ', (
    tester,
  ) async {
    final app = QaApp(tester);
    app.server.an.rows = [
      qaRow(1, clock: app.clock, phone: 'aaa'),
      qaRow(2, clock: app.clock, phone: 'aab'),
    ];
    await app.launchSignedIn();
    app.server.requests.clear();
    final gate = Completer<void>();
    app.server.intercepts[qaRecent] = (request) async {
      final response = app.server.answer(request);
      if (request.url.queryParameters['q'] == 'aa') await gate.future;
      return response;
    };
    final field = find.byType(TextField);
    for (final text in ['a', 'aa']) {
      await tester.enterText(field, text);
      await app.clock.elapse(const Duration(milliseconds: 100));
    }
    expect(app.server.to(qaRecent), isEmpty);
    await app.elapse(const Duration(milliseconds: 250));
    expect(app.server.to(qaRecent), hasLength(1));

    await app.search('aab');
    expect(app.visibleRows(), hasLength(1));
    gate.complete();
    await app.settle();
    expect(app.visibleRows().single, startsWith('Khách số 2.'));
  });

  testWidgets('F002-3 tìm chuỗi dài và ký tự đặc biệt: không bị server chê', (
    tester,
  ) async {
    final app = QaApp(tester);
    await app.launchSignedIn();
    for (final text in ['👍🏽' * 90, 'a&view=closed#x%20+b?']) {
      await app.search(text);
      expect(find.text(loadFailedText), findsNothing);
      expect(lastQuery(app)['view'], 'open');
    }
    expect(lastQuery(app)['q'], 'a&view=closed#x%20+b?');
  });

  testWidgets('F002 đổi mục nhanh: phản hồi muộn của mục cũ bị bỏ', (
    tester,
  ) async {
    final app = QaApp(tester);
    app.server.an.rows = [
      qaRow(1, clock: app.clock),
      qaRow(2, clock: app.clock, userId: 'user-an'),
    ];
    await app.launchSignedIn();
    final gate = Completer<void>();
    app.server.intercepts[qaRecent] = (request) async {
      final response = app.server.answer(request);
      if (request.url.queryParameters['view'] == 'mine') await gate.future;
      return response;
    };
    await tester.tap(quick('Của bạn (1)'));
    await app.settle();
    // Không để dòng của mục cũ dưới tiêu đề mục mới.
    expect(app.visibleRows(), isEmpty);
    await tester.tap(quick('Chờ (0)'));
    await app.settle();
    expect(find.text('Không có ai đang chờ nhân viên.'), findsOneWidget);
    gate.complete();
    await app.settle();
    expect(find.text('Không có ai đang chờ nhân viên.'), findsOneWidget);
    expect(app.visibleRows(), isEmpty);
  });

  final loadErrors = <String, (QaIntercept, String)>{
    '500': ((_) => QaServer.json(500, null), loadFailedText),
    '422 chuỗi': (
      (_) => QaServer.json(422, {'detail': 'Bad status'}),
      loadFailedText,
    ),
    'JSON hỏng': ((_) => http.Response('[{"session_id":', 200), loadFailedText),
    'sai dạng': ((_) => QaServer.json(200, {'a': 1}), loadFailedText),
    'mất mạng': ((_) => throw http.ClientException('đứt'), offlineText),
  };
  for (final MapEntry(:key, value: (answer, text)) in loadErrors.entries) {
    testWidgets('F002-6 tải lần đầu lỗi $key: báo và Thử lại', (tester) async {
      final app = QaApp(tester);
      app.server.an.rows = rows(app, 1);
      app.server.intercepts[qaRecent] = answer;
      await app.launchSignedIn();
      expect(find.text(text), findsOneWidget);
      app.server.intercepts.clear();
      await tester.tap(find.text('Thử lại'));
      await app.settle();
      expect(app.visibleRows(), hasLength(1));
    });

    testWidgets('F002-6 thăm dò lỗi $key: giữ dữ liệu cũ, có báo', (
      tester,
    ) async {
      final app = QaApp(tester);
      app.server.an.rows = rows(app, 1);
      await app.launchSignedIn();
      final loadedAt = app.clock.now().toLocal();
      app.server.intercepts[qaRecent] = answer;
      await app.elapse(_poll);
      expect(app.visibleRows(), hasLength(1));
      String two(int n) => '$n'.padLeft(2, '0');
      expect(
        find.text(
          text == offlineText
              ? 'Mất kết nối. Đang hiện dữ liệu lúc '
                    '${two(loadedAt.hour)}:${two(loadedAt.minute)}.'
              : loadFailedText,
        ),
        findsOneWidget,
      );
      expect(find.text(signInTitle), findsNothing);
    });
  }

  testWidgets('F002-6 riêng số đếm lỗi: không hiện số bịa, không văng', (
    tester,
  ) async {
    final app = QaApp(tester);
    app.server.intercepts[qaCounts] = (_) => QaServer.json(500, null);
    await app.launchSignedIn();
    expect(find.text('Thử lại'), findsOneWidget);
    expect(find.textContaining('(0)'), findsNothing);
  });

  testWidgets('F002-7 chat mới hiện sau 30 giây, không gọi dồn', (
    tester,
  ) async {
    final app = QaApp(tester);
    app.server.an.rows = rows(app, 2);
    await app.launchSignedIn();
    app.server.requests.clear();
    app.server.an.rows.add(qaRow(50, clock: app.clock, minutesAgo: 0));
    await app.elapse(const Duration(seconds: 29));
    expect(app.server.requests, isEmpty);
    await app.elapse(const Duration(seconds: 1));
    expect(row(50), findsOneWidget);
    expect(app.server.to(qaRecent), hasLength(1));
    expect(app.server.to(qaCounts), hasLength(1));
  });

  testWidgets('F002-7 chạy nền thì ngừng gọi, quay lại thì tải ngay', (
    tester,
  ) async {
    final app = QaApp(tester);
    app.server.an.rows = rows(app, 2);
    await app.launchSignedIn();
    await app.background();
    app.server.requests.clear();
    await app.clock.elapse(const Duration(minutes: 20));
    expect(app.server.requests, isEmpty);

    app.server.an.rows.add(qaRow(50, clock: app.clock, minutesAgo: 0));
    await app.foreground();
    expect(row(50), findsOneWidget);
    expect(app.server.to(qaRecent), hasLength(1));
    await app.elapse(_poll);
    expect(app.server.to(qaRecent), hasLength(2));
  });

  testWidgets('F002-7 ra nền khi vừa gõ tìm: chờ quay lại mới gọi', (
    tester,
  ) async {
    final app = QaApp(tester);
    app.server.an.rows = rows(app, 3);
    await app.launchSignedIn();
    app.server.requests.clear();
    await tester.enterText(find.byType(TextField), 'Khách số 2.');
    await app.background();
    await app.clock.elapse(const Duration(minutes: 2));
    expect(app.server.requests, isEmpty);
    await app.foreground();
    expect(app.visibleRows().single, startsWith('Khách số 2.'));
  });

  testWidgets('F002-7 ra nền đúng lúc đang tải thêm: không chạy ngầm tiếp', (
    tester,
  ) async {
    final app = QaApp(tester);
    app.server.an.rows = rows(app, 60);
    await app.launchSignedIn();
    final gate = Completer<void>();
    app.server.intercepts[qaRecent] = (_) async {
      await gate.future;
      return null;
    };
    await tester.drag(find.byType(ListView), const Offset(0, -5000));
    await tester.pump();
    await app.background();
    gate.complete();
    await app.clock.elapse(Duration.zero);
    app.server.requests.clear();
    await app.clock.elapse(const Duration(minutes: 5));
    expect(app.server.requests, isEmpty);
    await app.foreground();
    expect(app.server.to(qaCounts), hasLength(1));
  });

  testWidgets('F002 đang đọc giữa danh sách: poll không xáo dòng', (
    tester,
  ) async {
    final app = QaApp(tester);
    app.server.an.rows = rows(app, 20);
    await app.launchSignedIn();
    await tester.drag(find.byType(ListView), const Offset(0, -400));
    await app.settle();
    final before = app.visibleRows();
    final y = tester.getTopLeft(row(6)).dy;
    app.server.an.rows.add(qaRow(50, clock: app.clock, minutesAgo: 0));
    await app.elapse(_poll);
    expect(app.visibleRows(), before);
    expect(tester.getTopLeft(row(6)).dy, y);

    await tester.tap(find.text('Có cập nhật mới'));
    await app.settle();
    expect(app.visibleRows().first, startsWith('Khách số 50.'));
    expect(find.text('Có cập nhật mới'), findsNothing);
  });

  testWidgets('F002 mở chat rồi về: giữ mục, từ khóa, vị trí; tải lại', (
    tester,
  ) async {
    final app = QaApp(tester);
    app.server.an.rows = [
      for (var i = 1; i <= 20; i++)
        qaRow(i, clock: app.clock, userId: 'user-an', phone: '0900'),
    ];
    await app.launchSignedIn();
    await tester.tap(quick('Của bạn (20)'));
    await app.settle();
    await app.search('0900');
    await tester.drag(find.byType(ListView), const Offset(0, -400));
    await app.settle();
    final before = app.visibleRows();
    app.server.requests.clear();

    // Chạm nhanh hai lần chỉ mở một màn.
    await tester.tap(row(7));
    await tester.tap(row(7), warnIfMissed: false);
    await app.settle();
    expect(find.text('đang mở hoi-thoai-7'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await app.settle();
    expect(find.text('đang mở hoi-thoai-7'), findsNothing);
    expect(app.visibleRows(), before);
    expect(find.text('0900'), findsOneWidget);
    expect(app.server.to(qaRecent), hasLength(1));
    expect(lastQuery(app), containsPair('view', 'mine'));
    expect(lastQuery(app), containsPair('q', '0900'));
  });

  testWidgets('F002 Back khi đang tìm: xóa tìm chứ chưa thoát', (tester) async {
    final app = QaApp(tester);
    app.server.an.rows = rows(app, 3);
    await app.launchSignedIn();
    await app.search('Khách số 2.');
    expect(app.visibleRows(), hasLength(1));
    expect(await tester.binding.handlePopRoute(), isTrue);
    await app.settle();
    expect(app.visibleRows(), hasLength(3));
    expect(await tester.binding.handlePopRoute(), isFalse);
  });

  testWidgets('F002-9 mất quyền giữa chừng (403): gỡ dữ liệu khách', (
    tester,
  ) async {
    final app = QaApp(tester);
    app.server.an.rows = rows(app, 2);
    await app.launchSignedIn();
    app.server.an.permissions = {};
    await app.elapse(_poll);
    expect(find.text(deniedText), findsOneWidget);
    expect(app.visibleRows(), isEmpty);
    expect(find.textContaining('(2)'), findsNothing);
    expect(find.text('Đăng xuất'), findsOneWidget);

    app.server.an.permissions = {'view_all_chats'};
    await app.elapse(_poll);
    expect(app.visibleRows(), hasLength(2));
  });

  testWidgets('F002-9 403 khi tải thêm: cũng gỡ dữ liệu, không mời Thử lại', (
    tester,
  ) async {
    final app = QaApp(tester);
    app.server.an.rows = rows(app, 40);
    await app.launchSignedIn();
    app.server.an.permissions = {};
    await tester.drag(find.byType(ListView), const Offset(0, -5000));
    await app.settle();
    expect(find.text(deniedText), findsOneWidget);
    expect(app.visibleRows(), isEmpty);
  });

  testWidgets('F002 giờ UTC (Z và +00:00) đổi đúng sang giờ máy', (
    tester,
  ) async {
    final app = QaApp(tester);
    // Đồng hồ giả: 2026-01-01T02:10Z. 23:30Z đã sang ngày sau ở múi giờ dương.
    final old = DateTime.utc(2025, 12, 20, 23, 30);
    final until = DateTime.utc(2026, 1, 1, 3, 5);
    app.server.an.rows = [
      qaRow(1, clock: app.clock, extra: {'updated_at': '2026-01-01T02:04:00Z'}),
      qaRow(
        2,
        clock: app.clock,
        extra: {'updated_at': '2025-12-31T23:10:00+00:00'},
      ),
      qaRow(3, clock: app.clock, extra: {'updated_at': '2025-12-20T23:30:00Z'}),
      qaRow(
        4,
        clock: app.clock,
        extra: {
          'updated_at': '2026-01-01T02:09:30.123456+00:00',
          'snoozed_until': until.toIso8601String(),
        },
      ),
    ];
    await app.launchSignedIn();
    expect(find.text('6 phút'), findsOneWidget);
    expect(find.text('3 giờ'), findsOneWidget);
    expect(find.text('vừa xong'), findsOneWidget);
    final day = old.toLocal();
    expect(find.textContaining('${day.day} thg ${day.month}'), findsOneWidget);
    String two(int n) => '$n'.padLeft(2, '0');
    final local = until.toLocal();
    expect(
      find.textContaining('Đã hoãn · ${two(local.hour)}:${two(local.minute)}'),
      findsOneWidget,
    );

    final sent = app.server
        .to(qaCounts)
        .last
        .url
        .queryParameters['today_start']!;
    final now = app.clock.now().toLocal();
    expect(sent, endsWith('Z'));
    expect(
      DateTime.parse(sent),
      DateTime(now.year, now.month, now.day).toUtc(),
    );
  });

  testWidgets('F002 chip trạng thái theo đúng thứ tự ưu tiên', (tester) async {
    final app = QaApp(tester)..screen(const Size(400, 1400));
    const paused = '2026-01-01T05:00:00Z';
    const noAi = {'id': 'x', 'name': 'Bot', 'ai_replies_enabled': false};
    app.server.an.rows = [
      qaRow(1, clock: app.clock),
      qaRow(2, clock: app.clock, userId: 'user-an', userName: 'Nhân viên An'),
      qaRow(3, clock: app.clock, userId: 'khac', userName: 'Nhân viên Cúc'),
      qaRow(4, clock: app.clock, userId: 'khac'),
      qaRow(
        5,
        clock: app.clock,
        extra: {'ai_paused_until': paused, 'group_id': 'nhom'},
      ),
      qaRow(6, clock: app.clock, extra: {'agent': noAi}),
      qaRow(
        7,
        clock: app.clock,
        extra: {'channel_ai_enabled': false, 'sentiment_label': 'negative'},
      ),
    ];
    await app.launchSignedIn();
    for (final chip in [
      'AI · Bot',
      'Bạn',
      'Nhân viên Cúc',
      'Nhân viên khác',
      'AI đang tạm dừng',
      'Đang chờ 6 phút',
      'Đang chờ 7 phút',
      'Tiêu cực',
    ]) {
      expect(find.text(chip), findsOneWidget, reason: chip);
    }
  });

  testWidgets('F002 bảng Mục: Đã hoãn chỉ khi > 0, có nhóm Kênh', (
    tester,
  ) async {
    final app = QaApp(tester)..screen(const Size(400, 1200));
    app.server.extraCounts = {
      'channels': {'messenger': 1},
    };
    app.server.an.rows = [
      qaRow(1, clock: app.clock),
      qaRow(2, clock: app.clock, extra: {'channel': 'messenger'}),
    ];
    await app.launchSignedIn();
    await tester.ensureVisible(find.text('Mục'));
    await tester.tap(find.text('Mục'));
    await app.settle();
    expect(find.textContaining('Đã hoãn'), findsNothing);
    await tester.tap(find.text('Messenger (1)'));
    await app.settle();
    expect(lastQuery(app), containsPair('channel', 'messenger'));
    expect(app.visibleRows().single, startsWith('Khách số 2.'));

    app.server.extraCounts = {'snoozed': 3};
    await app.elapse(_poll);
    // Đang xem theo kênh: nút Mục mang tên kênh.
    expect(find.textContaining('Messenger ('), findsOneWidget);
    await tester.ensureVisible(find.byIcon(Icons.tune));
    await tester.tap(find.byIcon(Icons.tune));
    await app.settle();
    expect(find.text('Đã hoãn (3)'), findsOneWidget);
  });

  testWidgets('F002 một dòng: đọc thành một nút, vùng chạm đủ 48', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final app = QaApp(tester);
    app.server.an.rows = [qaRow(5, clock: app.clock)];
    await app.launchSignedIn();
    expect(
      find.bySemanticsLabel(
        'Cuộc trò chuyện với Khách số 5., Chat trên web, AI · Bot, '
        '5 phút, Tin cuối 5.',
      ),
      findsOneWidget,
    );
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
  });

  final longRow = <String, Object?>{
    'channel_page_name': 'Trang bán hàng có tên rất là dài ở thành phố',
    'title': 'Tiêu đề cũng dài không kém gì tên trang',
    'sentiment_label': 'negative',
    'snoozed_until': '2026-03-01T03:00:00Z',
    'imported_at': '2026-01-01T00:00:00Z',
  };
  for (final brightness in Brightness.values) {
    for (final (size, keyboard) in const [
      (Size(360, 800), 0.0),
      (Size(320, 568), 0.0),
      (Size(320, 568), 250.0),
      (Size(640, 360), 0.0),
      (Size(640, 360), 180.0),
    ]) {
      for (final text in [1.0, 2.0]) {
        testWidgets('F002 không tràn: ${size.width}x${size.height} chữ $text '
            'phím $keyboard ${brightness.name}', (tester) async {
          final app = QaApp(tester);
          app.server.an.rows = [
            for (var i = 1; i < 5; i++)
              qaRow(
                i,
                clock: app.clock,
                minutesAgo: 12,
                status: 'transferred',
                name: 'Khách hàng có họ tên đầy đủ rất dài số $i',
                extra: longRow,
              ),
          ];
          await app.launchSignedIn();
          tester.platformDispatcher.platformBrightnessTestValue = brightness;
          app.screen(size, text: text, keyboard: keyboard);
          await app.settle();
          expect(tester.takeException(), isNull, reason: 'có dữ liệu');
          app.server.online = false;
          await app.elapse(_poll);
          expect(tester.takeException(), isNull, reason: 'có dải mất mạng');
        });
      }
    }
  }
}
