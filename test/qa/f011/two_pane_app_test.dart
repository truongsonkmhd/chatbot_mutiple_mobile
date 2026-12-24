/// F011 trên app thật: danh sách và hội thoại cạnh nhau ở máy tính bảng, xoay
/// máy không mất gì.
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:chatbot_mutiple_mobile/models/outgoing_attachment.dart';
import 'package:chatbot_mutiple_mobile/repositories/image_library.dart';
import 'package:chatbot_mutiple_mobile/repositories/push_device.dart';
import 'package:chatbot_mutiple_mobile/ui/conversation/attachment_strip.dart';
import 'package:chatbot_mutiple_mobile/ui/conversation/conversation_screen.dart';
import 'package:chatbot_mutiple_mobile/ui/inbox/conversation_tile.dart';
import 'package:chatbot_mutiple_mobile/ui/inbox/inbox_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_push.dart';
import '../support/qa_server.dart';

const _tablet = Size(1024, 768);
const _upright = Size(768, 1024);
const _nothingOpen = 'Chưa chọn cuộc trò chuyện';

/// Giữ kết quả chọn ảnh lại tới khi test cho về.
final class _HeldLibrary extends Fake implements ImageLibrary {
  final gate = Completer<PickedImages>();

  @override
  Future<PickedImages> pick({
    required int limit,
    ImageLimits fit = ImageLimits.standard,
  }) => gate.future;
}

void main() {
  setUpAll(loadRealFont);

  late FakePushDevice device;

  Future<QaApp> opened(
    WidgetTester tester, {
    Size size = _tablet,
    double text = 1,
    ImageLibrary? library,
    int messages = 1,
  }) async {
    final app = QaApp(tester)..library = library;
    app.screen(size, text: text);
    device = FakePushDevice(granted: PushPermission.askable);
    app.pushDevice = device;
    app.server.an.rows = [
      for (final n in [1, 2, 3])
        qaRow(n, clock: app.clock, userId: 'user-an', userName: 'An'),
    ];
    for (final n in [1, 2, 3]) {
      app.server.messages['hoi-thoai-$n'] = [
        for (var i = 0; i < messages; i++)
          app.server.message('user', messages == 1 ? 'Hỏi $n' : 'Hỏi $n.$i'),
      ];
    }
    await app.launch(realConversation: true);
    await app.submitLogin();
    return app;
  }

  Future<void> resize(QaApp app, Size size) async {
    app.tester.view.physicalSize = size;
    await app.settle();
  }

  List<bool> selected(QaApp app) => [
    for (final tile in app.tester.widgetList<ConversationTile>(
      find.byType(ConversationTile),
    ))
      tile.selected,
  ];

  double left(QaApp app, Type type) =>
      app.tester.getTopLeft(find.byType(type)).dx;

  testWidgets('hai cột: chọn, đổi, gửi, đóng; danh sách luôn thấy', (
    tester,
  ) async {
    final app = await opened(tester);
    expect(find.text(_nothingOpen), findsOneWidget);
    expect(selected(app), [false, false, false]);
    await app.open(1);
    expect(selected(app), [true, false, false]);
    expect(app.visibleRows(), containsAll(['Khách số 2.', 'Khách số 3.']));
    expect(tester.getSize(find.byType(InboxScreen)).width, 360);
    expect(left(app, ConversationScreen), 361);
    await app.type('nháp cho 1');
    await app.open(2);
    expect(selected(app), [false, true, false]);
    expect(app.bubbles(), ['Hỏi 2']);
    expect(app.draft, isEmpty);
    await app.say('Chào khách 2');
    expect(app.server.delivered, ['Chào khách 2']);
    expect(app.sent(2), hasLength(1));
    await app.open(1);
    expect(app.draft, 'nháp cho 1');
    await app.back();
    expect(find.text(_nothingOpen), findsOneWidget);
    expect(selected(app), [false, false, false]);
  });

  testWidgets('trả lại cho AI: dòng bên trái đổi ngay', (tester) async {
    final app = await opened(tester);
    await app.open(1);
    expect(find.text('Bạn'), findsNWidgets(3));
    await tester.tap(find.text('Trả lại cho AI'));
    await app.settle();
    final confirm = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.text('Trả lại cho AI'),
    );
    if (confirm.evaluate().isNotEmpty) {
      await tester.tap(confirm);
      await app.settle();
    }
    expect(find.text('Bạn'), findsNWidgets(2));
  });

  testWidgets('tìm trong danh sách khi hội thoại đang mở', (tester) async {
    final app = await opened(tester);
    await app.open(1);
    await tester.enterText(
      find.descendant(
        of: find.byType(InboxScreen),
        matching: find.byType(TextField),
      ),
      'Khách số 3',
    );
    await app.elapse(const Duration(milliseconds: 250));
    expect(find.byType(ConversationTile), findsOneWidget);
    expect(app.bubbles(), ['Hỏi 1']);
    expect(app.draft, isEmpty);
  });

  testWidgets('đóng hội thoại, giao đi: cột phải trống, có lời báo', (
    tester,
  ) async {
    final app = await opened(tester);
    await app.open(1);
    await app.press('Đóng');
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(FilledButton),
      ),
    );
    await app.settle();
    expect(app.server.an.rows.first['status'], 'closed');
    expect(find.text(_nothingOpen), findsOneWidget);
    expect(find.byType(SnackBar), findsOneWidget);
    await app.open(2);
    expect(app.bubbles(), ['Hỏi 2']);
  });

  testWidgets('xoay máy: còn chữ nháp, ảnh kèm, chỗ đang đọc, con trỏ', (
    tester,
  ) async {
    final app = await opened(tester, messages: 60);
    app.images.next = PickedImages([
      OutgoingAttachment(
        bytes: Uint8List.fromList([0xff, 0xd8, 0xff, 0xd9]),
        filename: 'anh-1.jpg',
        contentType: 'image/jpeg',
      ),
    ]);
    await app.open(1);
    await app.type('đang gõ dở');
    await tester.tap(find.byTooltip('Thêm ảnh hoặc tệp'));
    await app.settle();
    await tester.tap(find.text('Chọn từ thư viện'));
    await app.settle();
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 900));
    await app.settle();
    final state = tester.state(find.byType(ConversationScreen));
    final reading = app.bubbles().first;
    for (final size in [_upright, _tablet, _upright, _tablet]) {
      await resize(app, size);
      expect(tester.takeException(), isNull);
      expect(tester.state(find.byType(ConversationScreen)), same(state));
      expect(app.draft, 'đang gõ dở');
      expect(find.byType(AttachmentStrip), findsOneWidget);
      expect(app.bubbles(), contains(reading));
      expect(find.byTooltip('Xuống tin mới nhất'), findsOneWidget);
      expect(find.byType(InboxScreen), findsNWidgets(size == _tablet ? 1 : 0));
    }
    await tester.tap(find.byTooltip('Gửi'));
    await app.settle();
    expect(app.sent(1).single['message'], 'đang gõ dở');
    expect(app.sent(1).single['files'], hasLength(1));
  });

  testWidgets('xoay máy trong lúc chờ ảnh: ảnh vẫn vào nháp', (tester) async {
    final library = _HeldLibrary();
    final app = await opened(tester, library: library, size: _upright);
    await app.open(1);
    await tester.tap(find.byTooltip('Thêm ảnh hoặc tệp'));
    await app.settle();
    await tester.tap(find.text('Chọn từ thư viện'));
    await app.settle();
    await resize(app, _tablet);
    expect(find.text('Đang xử lý ảnh…'), findsOneWidget);
    library.gate.complete(
      PickedImages([
        OutgoingAttachment(
          bytes: Uint8List.fromList([0xff, 0xd8, 0xff, 0xd9]),
          filename: 'anh-1.jpg',
          contentType: 'image/jpeg',
        ),
      ]),
    );
    await app.settle();
    expect(find.byType(AttachmentStrip), findsOneWidget);
  });

  testWidgets('thông báo ra cột phải, "đang xem" đúng khi xoay và ẩn app', (
    tester,
  ) async {
    final app = await opened(tester);
    await app.open(1);
    expect(device.visible.last, 'hoi-thoai-1');
    device.tap('hoi-thoai-3');
    await app.settle();
    expect(app.bubbles(), ['Hỏi 3']);
    expect(selected(app), [false, false, true]);
    expect(device.visible.last, 'hoi-thoai-3');
    await resize(app, _upright);
    expect(device.visible.last, 'hoi-thoai-3');
    await app.background();
    expect(device.visible.last, isNull);
    await app.foreground();
    await resize(app, _tablet);
    expect(device.visible.last, 'hoi-thoai-3');
    await app.back();
    expect(device.visible.last, isNull);
  });

  testWidgets('tài khoản khác vào sau: không thấy hội thoại của người trước', (
    tester,
  ) async {
    final app = await opened(tester);
    await app.open(1);
    await app.type('nháp của An');
    await app.signOut();
    app.server.binh.rows = app.server.an.rows;
    await app.submitLogin(app.server.binh);
    expect(find.text(_nothingOpen), findsOneWidget);
    expect(find.text('nháp của An'), findsNothing);
  });

  for (final (size, text) in [
    (const Size(840, 600), 1.0),
    (const Size(840, 600), 2.0),
    (const Size(1280, 800), 1.0),
  ]) {
    for (final brightness in Brightness.values) {
      testWidgets('không tràn, đọc được: ${size.width}x${size.height}, '
          'chữ x$text, ${brightness.name}', (tester) async {
        final semantics = tester.ensureSemantics();
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        final app = await opened(tester, size: size, text: text);
        Future<void> check() async {
          expect(tester.takeException(), isNull);
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        }

        expect(find.bySemanticsLabel(RegExp(_nothingOpen)), findsOneWidget);
        await check();
        await app.open(1);
        await check();
        // Trình đọc màn hình thấy cả hai cột, không thấy chỗ trống phía sau.
        expect(find.bySemanticsLabel(RegExp(_nothingOpen)), findsNothing);
        expect(
          tester.getSemantics(find.byType(ConversationTile).first),
          isSemantics(isButton: true, isSelected: true),
        );
        semantics.dispose();
      });
    }
  }
}
