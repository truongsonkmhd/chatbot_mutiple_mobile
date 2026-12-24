/// F010 trên app thật: ảnh qua Zalo cá nhân tới khách đúng một lần, đúng ảnh.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:chatbot_mutiple_mobile/data/device_image_library.dart';
import 'package:chatbot_mutiple_mobile/models/outgoing_attachment.dart';
import 'package:chatbot_mutiple_mobile/repositories/image_library.dart';
import 'package:chatbot_mutiple_mobile/ui/conversation/attachment_strip.dart';
import 'package:chatbot_mutiple_mobile/ui/conversation/message_attachments.dart';
import 'package:chatbot_mutiple_mobile/ui/conversation/thread_notice.dart';
import 'package:chatbot_mutiple_mobile/ui/conversation/zalo_composer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

import '../support/qa_server.dart';
import '../support/qa_zalo.dart';

const _poll = Duration(seconds: 5);
const _mine = {'user_id': 'user-an', 'user_name': 'Nhân viên An'};

/// JPEG nhỏ, nhận ra được nhờ [tag] nằm trong dữ liệu ảnh.
Uint8List jpeg(String tag, {int padding = 0}) => Uint8List.fromList([
  ...[0xff, 0xd8, 0xff, 0xe0, 0, 4, 1, 2, 0xff, 0xda, 0, 2],
  ...'<$tag>'.codeUnits,
  ...List.filled(padding, 7),
  ...[0xff, 0xd9],
]);

String? tagOf(List<int> bytes) =>
    RegExp('<(.+?)>').firstMatch(latin1.decode(bytes))?.group(1);

/// Trình chọn ảnh của hệ điều hành.
final class RawPicker extends Fake implements ImagePicker {
  RawPicker(this.files);
  final List<List<int>> files;

  @override
  Future<List<XFile>> pickMultiImage({
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    int? limit,
    bool requestFullMetadata = true,
  }) async {
    expect((maxWidth, maxHeight, imageQuality), (1600, 1600, 80));
    expect(requestFullMetadata, isFalse);
    return [
      for (final bytes in files)
        XFile.fromData(
          Uint8List.fromList(bytes),
          name: 'IMG_ten-that.HEIC',
          path: 'IMG_ten-that.HEIC',
        ),
    ];
  }
}

void main() {
  setUpAll(loadRealFont);

  late QaZalo zalo;

  Future<QaApp> opened(WidgetTester tester, {ImageLibrary? library}) async {
    final app = QaApp(tester)..library = library;
    zalo = QaZalo(app.server);
    app.server.an.rows = [
      for (final n in [1, 2])
        qaRow(
          n,
          clock: app.clock,
          extra: {'channel': 'zalo_personal', ..._mine},
        ),
    ];
    app.server.messages['hoi-thoai-1'] = [app.server.message('user', 'Alo?')];
    await app.launchInto(1);
    addTearDown(() => expect(zalo.refusedImages, isEmpty));
    return app;
  }

  Future<void> choose(QaApp app, [String from = 'Chọn từ thư viện']) async {
    await app.tester.tap(find.byTooltip('Thêm ảnh'));
    await app.settle();
    await app.tester.tap(find.text(from));
    await app.settle();
  }

  Future<void> attach(QaApp app, List<String> tags) async {
    app.images.next = PickedImages([
      for (final tag in tags)
        OutgoingAttachment(
          bytes: jpeg(tag),
          filename: 'anh-1.jpg',
          contentType: 'image/jpeg',
        ),
    ]);
    await choose(app);
  }

  Future<void> tapSend(QaApp app) async {
    await app.tester.tap(find.byTooltip('Gửi'));
    await app.settle();
  }

  List<String?> shown(QaApp app, Type area) => [
    for (final photo in app.tester.widgetList<MemoryPhoto>(
      find.descendant(
        of: find.byType(area),
        matching: find.byType(MemoryPhoto),
      ),
    ))
      tagOf(photo.image.bytes),
  ];

  List<List<String?>> arrived() => [
    for (final photos in zalo.photos)
      [for (final bytes in photos) tagOf(bytes)],
  ];

  List<QaRow> bodies(QaApp app) => [
    for (final request in app.server.to(zaloSendPath(1)))
      jsonDecode(request.body) as QaRow,
  ];

  String? notice(QaApp app) =>
      app.tester.widget<ThreadNotice>(find.byType(ThreadNotice)).text;

  void loseReply(QaApp app, FutureOr<http.Response?> Function() lose) =>
      app.server.intercepts[zaloSendPath(1)] = (request) {
        app.server.answer(request);
        return lose();
      };

  testWidgets('5 ảnh kèm chú thích đi chung một lệnh, đúng thứ tự', (
    tester,
  ) async {
    final app = await opened(tester);
    await attach(app, ['a', 'b', 'c']);
    await attach(app, ['d', 'e']);
    expect(app.images.pickLimits, [5, 2]);
    expect(app.images.fits, everyElement(same(ImageLimits.zalo)));
    expect(shown(app, ZaloComposer), ['a', 'b', 'c', 'd', 'e']);
    expect(find.byTooltip('Đã đủ 5 ảnh cho một tin.'), findsOneWidget);
    await app.say('Phòng đây ạ');
    expect(zalo.received, ['Phòng đây ạ']);
    expect(arrived(), [
      ['a', 'b', 'c', 'd', 'e'],
    ]);
    expect(
      [
        for (final image in bodies(app).single['images']! as List<Object?>)
          (image! as QaRow)['filename'],
      ],
      ['anh-1.jpg', 'anh-2.jpg', 'anh-3.jpg', 'anh-4.jpg', 'anh-5.jpg'],
    );
    expect(find.byType(AttachmentStrip), findsNothing);
    expect(app.draft, isEmpty);
    await app.elapse(_poll);
    // Tin thật đã vào khung: ảnh tải từ server, không còn bản trong máy.
    expect(find.byType(AttachmentImage), findsNWidgets(5));
    expect(find.byType(MemoryPhoto), findsNothing);
    expect(find.text('Phòng đây ạ'), findsOneWidget);
  });

  testWidgets('chỉ ảnh, không chữ; chưa có gì thì không gửi được', (
    tester,
  ) async {
    final app = await opened(tester);
    await tapSend(app);
    expect(bodies(app), isEmpty);
    await attach(app, ['a']);
    await tapSend(app);
    expect(bodies(app).single['text'], '');
    expect(arrived(), [
      ['a'],
    ]);
    await app.elapse(_poll);
    expect(find.byType(AttachmentImage), findsOneWidget);
  });

  testWidgets('tin chỉ có chữ: thân gửi đi không có trường ảnh', (
    tester,
  ) async {
    final app = await opened(tester);
    await app.say('Chào');
    expect(bodies(app).single.keys, unorderedEquals(['text', 'client_id']));
  });

  testWidgets('chạm ảnh nhỏ thì bỏ đúng ảnh đó', (tester) async {
    final app = await opened(tester);
    await attach(app, ['a', 'b']);
    await tester.tap(find.byType(MemoryPhoto).first);
    await app.settle();
    expect(shown(app, ZaloComposer), ['b']);
  });

  final losses = <String, FutureOr<http.Response?> Function()>{
    'đứt mạng': () => throw http.ClientException('đứt'),
    '502': () => QaServer.json(502, null),
    'quá giờ': () => Completer<http.Response?>().future,
  };
  for (final MapEntry(key: name, value: lose) in losses.entries) {
    testWidgets('$name sau khi server nhận: tự nhận ra, khách nhận một', (
      tester,
    ) async {
      final app = await opened(tester);
      loseReply(app, lose);
      await attach(app, ['a']);
      await tapSend(app);
      if (name == 'quá giờ') await app.elapse(const Duration(seconds: 180));
      await app.elapse(_poll);
      expect(arrived(), [
        ['a'],
      ]);
      expect(find.text('Gửi lại'), findsNothing);
      expect(app.dependencies.unsentCount, 0);
    });
  }

  testWidgets('chưa rõ kết quả: không có Soạn lại, Gửi lại cùng client_id', (
    tester,
  ) async {
    final app = await opened(tester);
    loseReply(app, () => QaServer.json(502, null));
    for (final path in [zaloStatePath(1), QaServer.detailPath(1)]) {
      app.server.intercepts[path] = (_) => QaServer.json(500, null);
    }
    await attach(app, ['a']);
    await app.say('Ảnh ạ');
    expect(find.text('Chưa rõ kết quả'), findsOneWidget);
    expect(find.text('Soạn lại'), findsNothing);
    expect(shown(app, CustomScrollView), ['a']);
    app.server.intercepts
      ..clear()
      ..[zaloStatePath(1)] = (_) =>
          QaServer.json(200, {'may_send': true, 'sends': <Object>[]});
    app.server.intercepts[QaServer.detailPath(1)] = (_) =>
        QaServer.json(500, null);
    await app.elapse(_poll);
    await app.press('Gửi lại');
    app.server.intercepts.clear();
    await app.elapse(_poll);
    expect(bodies(app), hasLength(2));
    expect(bodies(app).map((body) => body['client_id']).toSet(), hasLength(1));
    expect(bodies(app).last, bodies(app).first);
    expect(arrived(), [
      ['a'],
    ]);
  });

  testWidgets('cùng chữ nhưng khác số ảnh thì không nhận nhầm lệnh', (
    tester,
  ) async {
    final app = await opened(tester);
    app.server.online = false;
    await attach(app, ['a']);
    await app.say('Dạ');
    app.server.online = true;
    // Đồng nghiệp dùng chung tài khoản gửi đúng chữ đó, không ảnh.
    app.server.intercepts.clear();
    zalo.outcome = 'sent';
    final other = app.server.message(
      'agent',
      'Dạ',
      extra: {
        'attributes': {'zalo_command_id': 'lenh-la'},
      },
    );
    app.server.messages['hoi-thoai-1']!.add(other);
    await app.elapse(_poll);
    expect(find.text('Gửi lại'), findsOneWidget);
    expect(app.dependencies.unsentCount, 1);
  });

  testWidgets('server báo gửi lỗi: Soạn lại trả cả chữ lẫn ảnh, lệnh mới', (
    tester,
  ) async {
    final app = await opened(tester);
    zalo.outcome = 'failed';
    await attach(app, ['a', 'b']);
    await app.say('Ảnh ạ');
    await app.elapse(_poll);
    expect(find.text('Gửi lỗi, khách chưa nhận'), findsOneWidget);
    expect(shown(app, CustomScrollView), ['a', 'b']);
    // Rời màn rồi quay lại vẫn còn.
    await app.back();
    await app.open(1);
    await app.press('Soạn lại');
    await app.press('Soạn lại');
    expect(app.draft, 'Ảnh ạ');
    expect(shown(app, ZaloComposer), ['a', 'b']);
    zalo.outcome = 'sent';
    await tapSend(app);
    expect(arrived(), [
      ['a', 'b'],
    ]);
    expect(bodies(app).map((body) => body['client_id']).toSet(), hasLength(2));
  });

  testWidgets('mở lại app: lệnh lỗi chỉ còn số ảnh, soạn lại nói ảnh đã mất', (
    tester,
  ) async {
    final app = await opened(tester);
    zalo.outcome = 'failed';
    await attach(app, ['a']);
    await app.say('Ảnh ạ');
    await app.launch(realConversation: true);
    await app.open(1);
    expect(find.text('Kèm 1 ảnh'), findsOneWidget);
    await app.press('Soạn lại');
    expect(app.draft, 'Ảnh ạ');
    expect(notice(app), contains('Ảnh không còn trong máy'));
    expect(find.byType(AttachmentStrip), findsNothing);
  });

  testWidgets('lệnh unknown ở server: không có nút nào', (tester) async {
    final app = await opened(tester);
    zalo.outcome = 'unknown';
    await attach(app, ['a']);
    await tapSend(app);
    await app.elapse(_poll);
    expect(find.text('Chưa rõ kết quả'), findsOneWidget);
    expect(find.text('Soạn lại'), findsNothing);
    expect(find.text('Gửi lại'), findsNothing);
  });

  testWidgets('server từ chối ảnh: nói bằng tiếng Việt, soạn lại còn ảnh', (
    tester,
  ) async {
    final app = await opened(tester);
    app.server.intercepts[zaloSendPath(1)] = (_) =>
        QaServer.json(422, {'detail': 'Picture refused'});
    await attach(app, ['a']);
    await tapSend(app);
    expect(find.textContaining('Máy chủ không nhận tin này'), findsOneWidget);
    expect(find.textContaining('Picture'), findsNothing);
    expect(find.text('Gửi lại'), findsNothing);
    await app.press('Soạn lại');
    expect(shown(app, ZaloComposer), ['a']);
    expect(app.dependencies.unsentCount, 0);
  });

  testWidgets('ảnh không dùng được bị loại, mỗi lý do một câu', (tester) async {
    final app = await opened(
      tester,
      library: DeviceImageLibrary(
        RawPicker([
          jpeg('ổn'),
          [...'GIF89a'.codeUnits, ...List.filled(20, 0)],
          [...'RIFF'.codeUnits, 0, 0, 0, 0, ...'WEBP'.codeUnits],
          List.filled(40, 1),
          [0xff, 0xd8, 0xff, 0xe0],
        ]),
      ),
    );
    await choose(app);
    expect(shown(app, ZaloComposer), hasLength(1));
    expect(
      notice(app),
      'Đã bỏ 3 ảnh: Zalo chỉ nhận ảnh JPG hoặc PNG. '
      'Đã bỏ 1 ảnh: không đọc được.',
    );
    await tapSend(app);
    expect(zalo.photos.single, hasLength(1));
  });

  testWidgets('kênh đang khoá: vẫn chọn được ảnh, giữ tới khi mở khoá', (
    tester,
  ) async {
    final app = await opened(tester);
    zalo.blocked = 'mode_off';
    await app.elapse(_poll);
    await attach(app, ['a']);
    await tester.tap(find.byTooltip('Đang dừng gửi qua Zalo.'));
    await app.settle();
    expect(bodies(app), isEmpty);
    zalo.blocked = null;
    await app.elapse(_poll);
    await tapSend(app);
    expect(arrived(), [
      ['a'],
    ]);
  });

  testWidgets('ảnh nháp nằm đúng hội thoại, đăng xuất thì mất', (tester) async {
    final app = await opened(tester);
    await attach(app, ['a']);
    await app.back();
    await app.open(2);
    expect(find.byType(AttachmentStrip), findsNothing);
    await app.back();
    await app.open(1);
    expect(shown(app, ZaloComposer), ['a']);
    await app.back();
    await app.signOut();
    await app.submitLogin();
    await app.open(1);
    expect(find.byType(AttachmentStrip), findsNothing);
  });

  for (final (size, text, keyboard) in [
    (const Size(320, 568), 2.0, 0.0),
    (const Size(320, 568), 2.0, 250.0),
    (const Size(640, 360), 1.0, 180.0),
    (const Size(390, 844), 1.0, 0.0),
  ]) {
    testWidgets('không tràn: ${size.width}x${size.height}, chữ x$text, '
        'bàn phím $keyboard', (tester) async {
      final app = await opened(tester);
      app.screen(size, text: text, keyboard: keyboard);
      await app.settle();
      await attach(app, ['a', 'b', 'c', 'd', 'e']);
      expect(tester.takeException(), isNull);
      expect(app.composer.hitTestable(), findsOneWidget);
      zalo.outcome = 'failed';
      await tapSend(app);
      await app.elapse(_poll);
      expect(tester.takeException(), isNull);
      final semantics = tester.ensureSemantics();
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      semantics.dispose();
    });
  }
}
