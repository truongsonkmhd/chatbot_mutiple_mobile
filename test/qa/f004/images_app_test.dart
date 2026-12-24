/// F004: gửi ảnh. App, repository và outbox thật; server giả kiểm từng tệp.
library;

import 'dart:async';
import 'dart:convert';

import 'package:chatbot_mutiple_mobile/data/device_image_library.dart';
import 'package:chatbot_mutiple_mobile/models/outgoing_attachment.dart';
import 'package:chatbot_mutiple_mobile/repositories/image_library.dart';
import 'package:chatbot_mutiple_mobile/ui/conversation/composer.dart';
import 'package:chatbot_mutiple_mobile/ui/conversation/thread_notice.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

import '../support/qa_server.dart';

const _poll = Duration(seconds: 5);
const _magicPng = [0x89, 0x50, 0x4e, 0x47, 13, 10, 26, 10];

/// JPEG nhỏ, nhận ra được nhờ [tag] nằm trong dữ liệu ảnh.
Uint8List jpeg(
  String tag, {
  List<int> segments = const [],
  List<int> trailer = const [],
  int padding = 0,
}) => Uint8List.fromList([
  ...[0xff, 0xd8],
  ...[0xff, 0xe0, 0, 4, 1, 2],
  ...segments,
  ...[0xff, 0xda, 0, 2],
  ...'<$tag>'.codeUnits,
  ...List.filled(padding, 7),
  ...[0xff, 0xd9],
  ...trailer,
]);

OutgoingAttachment photo(String tag, {int padding = 0}) => OutgoingAttachment(
  bytes: jpeg(tag, padding: padding),
  filename: 'anh-1.jpg',
  contentType: 'image/jpeg',
);

String? tagOf(List<int> bytes) =>
    RegExp('<(.+?)>').firstMatch(latin1.decode(bytes))?.group(1);

/// Giữ kết quả chọn ảnh lại tới khi test cho về.
final class HeldLibrary extends Fake implements ImageLibrary {
  final gate = Completer<PickedImages>();
  int calls = 0;

  @override
  Future<PickedImages> pick({
    required int limit,
    ImageLimits fit = ImageLimits.standard,
  }) {
    calls++;
    return gate.future;
  }

  @override
  Future<PickedImages> capture({ImageLimits fit = ImageLimits.standard}) =>
      pick(limit: 1);
}

/// Trình chọn ảnh của hệ điều hành, trả tệp thô.
final class RawPicker extends Fake implements ImagePicker {
  RawPicker(this.files);
  final List<XFile> files;

  @override
  Future<List<XFile>> pickMultiImage({
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    int? limit,
    bool requestFullMetadata = true,
  }) async {
    expect((maxWidth, maxHeight, imageQuality), (2048, 2048, 85));
    expect(requestFullMetadata, isFalse);
    return files;
  }
}

XFile raw(List<int> bytes, [String name = 'IMG_ten-that.HEIC']) =>
    XFile.fromData(Uint8List.fromList(bytes), name: name, path: name);

void main() {
  setUpAll(loadRealFont);

  final messages1 = QaServer.actionPath(1, 'messages');
  final detail1 = QaServer.detailPath(1);

  Future<QaApp> holding(WidgetTester tester, {ImageLibrary? library}) async {
    final app = QaApp(tester)..library = library;
    app.server.an.rows = [
      for (final n in [1, 2])
        qaRow(n, clock: app.clock, userId: 'user-an', userName: 'An'),
    ];
    app.server.messages['hoi-thoai-1'] = [
      app.server.message('user', 'Cho xem ảnh'),
    ];
    await app.launchInto(1);
    return app;
  }

  Future<void> choose(QaApp app, [String from = 'Chọn từ thư viện']) async {
    await app.tester.tap(find.byTooltip('Thêm ảnh hoặc tệp'));
    await app.settle();
    await app.tester.tap(find.text(from));
    await app.settle();
  }

  Future<void> attach(QaApp app, List<String> tags) async {
    app.images.next = PickedImages([for (final tag in tags) photo(tag)]);
    await choose(app);
  }

  Future<void> tapSend(QaApp app) async {
    await app.tester.tap(find.byTooltip('Gửi'));
    await app.settle();
  }

  String? notice(QaApp app) =>
      app.tester.widget<ThreadNotice>(find.byType(ThreadNotice)).text;

  /// Chờ báo tạm tự tắt.
  Future<void> noticeGone(QaApp app) async {
    await app.tester.pump(const Duration(seconds: 6));
    await app.settle();
    expect(notice(app), isNull);
  }

  /// Ảnh lấy từ bộ nhớ đang vẽ bên trong [area], trái sang phải.
  List<String?> shown(QaApp app, Type area) {
    final found = find.descendant(
      of: find.byType(area),
      matching: find.byWidgetPredicate((widget) {
        if (widget is! Image) return false;
        final provider = widget.image;
        return (provider is ResizeImage ? provider.imageProvider : provider)
            is MemoryImage;
      }),
    );
    final items =
        [
          for (final image in app.tester.widgetList<Image>(found))
            (
              at: app.tester.getTopLeft(find.byWidget(image)),
              tag: tagOf(
                ((image.image is ResizeImage
                            ? (image.image as ResizeImage).imageProvider
                            : image.image)
                        as MemoryImage)
                    .bytes,
              ),
            ),
        ]..sort((a, b) {
          final byRow = a.at.dy.compareTo(b.at.dy);
          return byRow != 0 ? byRow : a.at.dx.compareTo(b.at.dx);
        });
    return [for (final item in items) item.tag];
  }

  List<String?> drafts(QaApp app) => shown(app, Composer);
  List<String?> waiting(QaApp app) => shown(app, CustomScrollView);

  List<QaRow> filesOf(Map<String, Object?> body) =>
      (body['files']! as List<Object?>).cast<QaRow>();
  List<String?> tagsOf(Map<String, Object?> body) => [
    for (final file in filesOf(body))
      tagOf(base64.decode(file['content']! as String)),
  ];
  List<QaRow> saved(QaApp app, [int n = 1]) => [
    for (final message in app.server.messages['hoi-thoai-$n'] ?? <QaRow>[])
      if (message['message_type'] == 'agent') message,
  ];

  testWidgets('chữ và 3 ảnh đi chung một tin, đúng thứ tự, tên không lộ', (
    tester,
  ) async {
    final app = await holding(tester);
    await attach(app, ['a', 'b']);
    await attach(app, ['c']);
    expect(app.images.pickLimits, [3, 1]);
    expect(drafts(app), ['a', 'b', 'c']);
    await app.say('Ảnh đây ạ');
    final body = app.sent(1).single;
    expect(body['message'], 'Ảnh đây ạ');
    expect(tagsOf(body), ['a', 'b', 'c']);
    expect(filesOf(body).map((file) => file['filename']), [
      'anh-1.jpg',
      'anh-2.jpg',
      'anh-3.jpg',
    ]);
    expect(app.server.rejectedFiles, isEmpty);
    expect(drafts(app), isEmpty);
    expect(app.draft, isEmpty);

    // Bản server thay bản trong máy, không hiện hai lần.
    await app.elapse(_poll);
    expect(waiting(app), isEmpty);
    expect(saved(app), hasLength(1));
    expect(app.bubbles().where((text) => text == 'Ảnh đây ạ'), hasLength(1));
  });

  testWidgets('chỉ ảnh, không chữ: gửi được, hiện ảnh lúc đang gửi', (
    tester,
  ) async {
    final app = await holding(tester);
    final gate = Completer<http.Response?>();
    app.server.intercepts[messages1] = (_) => gate.future;
    app.images.next = PickedImages([photo('may-anh')]);
    await choose(app, 'Chụp ảnh');
    expect(app.images.captureCalls, 1);
    await tapSend(app);
    expect(find.text('Đang gửi…'), findsOneWidget);
    expect(waiting(app), ['may-anh']);
    gate.complete(null);
    await app.settle();
    await app.elapse(_poll);
    expect(app.sent(1).single['message'], '');
    expect(saved(app), hasLength(1));
    expect(find.text('Tin này chưa xem được trên app.'), findsNothing);
  });

  testWidgets('đủ 3 ảnh: khóa nút thêm và nói lý do; bỏ một ảnh thì mở lại', (
    tester,
  ) async {
    final app = await holding(tester);
    await attach(app, ['a', 'b', 'c']);
    expect(find.text('Đã đủ 3 ảnh, tệp cho một tin.'), findsOneWidget);
    expect(find.byTooltip('Thêm ảnh hoặc tệp'), findsNothing);
    final thumbs = find.descendant(
      of: find.byType(Composer),
      matching: find.byType(Image),
    );
    await tester.tap(thumbs.at(1));
    await app.settle();
    expect(drafts(app), ['a', 'c']);
    // Máy trả nhiều hơn số còn thiếu: giữ đúng 3 cái đầu.
    await attach(app, ['d', 'e', 'f']);
    expect(app.images.pickLimits.last, 1);
    expect(drafts(app), ['a', 'c', 'd']);
    await tapSend(app);
    expect(tagsOf(app.sent(1).single), ['a', 'c', 'd']);
  });

  testWidgets('bấm đúp Gửi và bấm đúp Thêm ảnh: không nhân đôi', (
    tester,
  ) async {
    final app = await holding(tester);
    final add = find.byTooltip('Thêm ảnh hoặc tệp');
    app.images.next = PickedImages([photo('a')]);
    await tester.tap(add);
    await tester.tap(add, warnIfMissed: false);
    await app.settle();
    expect(find.text('Chọn từ thư viện'), findsOneWidget);
    await tester.tap(find.text('Chọn từ thư viện'));
    await app.settle();
    expect(app.images.pickLimits, hasLength(1));
    await tester.tap(find.byTooltip('Gửi'));
    await tester.tap(find.byTooltip('Gửi'), warnIfMissed: false);
    await app.settle();
    expect(app.sent(1), hasLength(1));
    expect(saved(app), hasLength(1));
  });

  final lost = <String, FutureOr<http.Response?> Function()>{
    'mất mạng': () => throw http.ClientException('đứt'),
    '500': () => QaServer.json(500, null),
    'quá 180 giây': () => Completer<http.Response?>().future,
  };
  for (final MapEntry(:key, :value) in lost.entries) {
    testWidgets('server đã lưu ảnh nhưng $key: Gửi lại cùng mã, một tin', (
      tester,
    ) async {
      final app = await holding(tester);
      app.server.intercepts[detail1] = (_) => throw http.ClientException('đứt');
      app.server.intercepts[messages1] = (request) {
        app.server.answer(request);
        return value();
      };
      await attach(app, ['a', 'b']);
      await tapSend(app);
      if (key == 'quá 180 giây') {
        await app.elapse(const Duration(seconds: 179));
        expect(find.text('Đang gửi…'), findsOneWidget);
        await app.elapse(const Duration(seconds: 1));
      }
      expect(find.text('Chưa gửi'), findsOneWidget);
      // Soạn lại sẽ có mã mới, khách nhận hai lần.
      expect(find.text('Soạn lại'), findsNothing);
      expect(find.text('Bỏ tin'), findsOneWidget);
      app.server.intercepts.remove(messages1);
      await app.press('Gửi lại');
      final bodies = app.sent(1);
      expect(bodies, hasLength(2));
      expect({for (final body in bodies) body['client_id']}, hasLength(1));
      expect(tagsOf(bodies.last), ['a', 'b']);
      app.server.intercepts.clear();
      await app.elapse(_poll);
      expect(saved(app), hasLength(1));
      expect(waiting(app), isEmpty);
      expect(find.text('Chưa gửi'), findsNothing);
    });
  }

  testWidgets('access hết hạn khi gửi ảnh: refresh rồi gửi lại đủ ảnh', (
    tester,
  ) async {
    final app = await holding(tester);
    await attach(app, ['a', 'b']);
    app.server.expireAccess();
    await tapSend(app);
    expect(saved(app), hasLength(1));
    expect(tagsOf(app.sent(1).last), ['a', 'b']);
    expect({for (final b in app.sent(1)) b['client_id']}, hasLength(1));
  });

  testWidgets('Bỏ tin: hỏi lại có nhắc ảnh; Huỷ thì còn nguyên', (
    tester,
  ) async {
    final app = await holding(tester);
    app.server.online = false;
    await attach(app, ['a', 'b']);
    await tapSend(app);
    await app.press('Bỏ tin');
    expect(find.textContaining('2 ảnh'), findsOneWidget);
    await app.press('Huỷ');
    expect(waiting(app), ['a', 'b']);
    await app.press('Bỏ tin');
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, 'Bỏ tin'),
      ),
    );
    await app.settle();
    expect(waiting(app), isEmpty);
    expect(drafts(app), isEmpty);
  });

  testWidgets('422: Soạn lại trả cả chữ lẫn ảnh, đúng thứ tự, mã mới', (
    tester,
  ) async {
    final app = await holding(tester);
    app.server.intercepts[messages1] = (_) =>
        QaServer.json(422, {'detail': 'File rejected'});
    await attach(app, ['a', 'b']);
    await app.say('kèm chữ');
    expect(find.text('Gửi lại'), findsNothing);
    expect(app.server.messages['hoi-thoai-1'], hasLength(1));
    app.server.intercepts.clear();
    await app.press('Soạn lại');
    expect(app.draft, 'kèm chữ');
    expect(drafts(app), ['a', 'b']);
    expect(waiting(app), isEmpty);
    await tapSend(app);
    expect(tagsOf(app.sent(1).last), ['a', 'b']);
    expect({for (final b in app.sent(1)) b['client_id']}, hasLength(2));
    expect(saved(app), hasLength(1));
  });

  testWidgets('Soạn lại khi đang chờ sẵn 2 ảnh: giữ 3 cái đầu và báo', (
    tester,
  ) async {
    final app = await holding(tester);
    app.server.intercepts[messages1] = (_) => QaServer.json(422, null);
    await attach(app, ['cu-1', 'cu-2']);
    await tapSend(app);
    await attach(app, ['moi-1', 'moi-2']);
    await app.press('Soạn lại');
    expect(drafts(app), ['moi-1', 'moi-2', 'cu-1']);
    expect(find.textContaining('tối đa 3 ảnh'), findsOneWidget);
  });

  testWidgets('kênh từ chối tin ảnh: báo hỏng, Soạn lại trả đủ ảnh', (
    tester,
  ) async {
    final app = await holding(tester);
    app.server.channelRefuses = {'channel_status': 'failed'};
    await attach(app, ['a', 'b']);
    await app.say('hỏng rồi');
    expect(find.text('Không gửi được'), findsOneWidget);
    expect(find.textContaining('Đã gửi'), findsNothing);
    app.server.channelRefuses = null;
    await app.press('Soạn lại');
    expect(app.draft, 'hỏng rồi');
    expect(drafts(app), ['a', 'b']);
  });

  for (final words in ['kèm chữ', '']) {
    testWidgets('làm mới chen giữa lúc gửi rồi kênh từ chối, '
        '${words.isEmpty ? 'chỉ ảnh' : 'chữ và ảnh'}: Soạn lại trả đủ ảnh', (
      tester,
    ) async {
      final app = await holding(tester);
      final server = app.server..channelRefuses = {'channel_status': 'failed'};
      final gate = Completer<void>();
      server.intercepts[messages1] = (request) async {
        final answer = server.answer(request);
        await gate.future;
        return answer;
      };
      await attach(app, ['a', 'b']);
      if (words.isEmpty) {
        await tapSend(app);
      } else {
        await app.say(words);
      }
      final reads = server.to(detail1).length;
      await app.elapse(_poll);
      expect(server.to(detail1).length, greaterThan(reads));
      gate.complete();
      await app.settle();
      await app.elapse(_poll);
      expect(find.text('Không gửi được'), findsOneWidget);
      server
        ..channelRefuses = null
        ..intercepts.clear();
      await app.press('Soạn lại');
      expect(app.draft, words);
      expect(drafts(app), ['a', 'b']);
      await tapSend(app);
      expect(tagsOf(app.sent(1).last), ['a', 'b']);
      expect({for (final b in app.sent(1)) b['client_id']}, hasLength(2));
    });
  }

  testWidgets('403 khi đang gửi ảnh: ảnh lấy lại được sau khi giữ lại chat', (
    tester,
  ) async {
    final app = await holding(tester);
    final row = app.server.an.rows.first;
    await attach(app, ['a']);
    row.addAll({'user_id': 'user-binh', 'user_name': 'Bình'});
    await app.say('muộn');
    expect(saved(app), isEmpty);
    await noticeGone(app);
    await app.press('Soạn lại');
    expect(find.textContaining('Đã đưa tin về nháp'), findsOneWidget);
    row.addAll({'user_id': 'user-an', 'user_name': 'An'});
    await app.elapse(_poll);
    expect(app.draft, 'muộn');
    expect(drafts(app), ['a']);
    expect(saved(app), isEmpty, reason: 'không tự gửi');
  });

  testWidgets('rời màn: nháp ảnh theo hội thoại, tin đang tải lên đúng khách', (
    tester,
  ) async {
    final app = await holding(tester);
    final gate = Completer<http.Response?>();
    app.server.intercepts[messages1] = (_) => gate.future;
    await attach(app, ['gui-1']);
    await tapSend(app);
    await attach(app, ['nhap-1']);
    await app.back();
    await app.open(2);
    expect(drafts(app), isEmpty);
    expect(waiting(app), isEmpty);
    await attach(app, ['nhap-2']);
    gate.complete(null);
    await app.settle();
    expect(drafts(app), ['nhap-2']);
    await tapSend(app);
    expect(tagsOf(app.sent(2).single), ['nhap-2']);
    await app.back();
    await app.open(1);
    expect(drafts(app), ['nhap-1']);
    expect(tagsOf(app.sent(1).single), ['gui-1']);
  });

  testWidgets('đang chọn ảnh mà sang hội thoại khác: ảnh không rơi nhầm', (
    tester,
  ) async {
    final library = HeldLibrary();
    final app = await holding(tester, library: library);
    await choose(app);
    expect(library.calls, 1);
    await app.back();
    await app.open(2);
    library.gate.complete(PickedImages([photo('lac')]));
    await app.settle();
    expect(drafts(app), isEmpty);
    await app.back();
    await app.open(1);
    expect(drafts(app), isEmpty);
    expect(tester.takeException(), isNull);
  });

  for (final same in [true, false]) {
    testWidgets('đang chọn ảnh thì hết phiên, ${same ? 'cùng' : 'khác'} người '
        'vào lại: bỏ kết quả', (tester) async {
      final library = HeldLibrary();
      final app = await holding(tester, library: library);
      await choose(app);
      app.server
        ..expireAccess()
        ..expireRefresh()
        ..binh.rows = [
          qaRow(1, clock: app.clock, userId: 'user-binh', userName: 'Bình'),
        ];
      await app.elapse(_poll);
      expect(find.text(expiredText), findsOneWidget);
      await app.submitLogin(same ? app.server.an : app.server.binh);
      if (!same) await app.open(1);
      library.gate.complete(PickedImages([photo('lac')]));
      await app.settle();
      expect(app.composer, findsOneWidget);
      expect(drafts(app), isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('đang tải ảnh lên thì hết phiên, ${same ? 'cùng' : 'khác'} '
        'người vào lại', (tester) async {
      final app = await holding(tester);
      final server = app.server;
      server.intercepts[messages1] = (_) => Completer<http.Response?>().future;
      await attach(app, ['a', 'b']);
      await app.say('đang bay');
      await attach(app, ['nhap']);
      server
        ..expireAccess()
        ..expireRefresh()
        ..binh.rows = server.an.rows;
      await app.elapse(_poll);
      expect(find.text(expiredText), findsOneWidget);
      server.intercepts.clear();
      if (same) {
        await app.submitLogin();
        expect(find.text('Chưa gửi'), findsOneWidget);
        expect(waiting(app), ['a', 'b']);
        expect(drafts(app), ['nhap']);
        await app.elapse(const Duration(minutes: 5));
        expect(app.sent(1), hasLength(1), reason: 'không tự gửi');
        await app.press('Gửi lại');
        expect({for (final b in app.sent(1)) b['client_id']}, hasLength(1));
        expect(tagsOf(app.sent(1).last), ['a', 'b']);
        expect(saved(app), hasLength(1));
      } else {
        await app.submitLogin(server.binh);
        server.an.rows.first.addAll({'user_id': 'user-binh'});
        await app.open(1);
        expect(waiting(app), isEmpty);
        expect(drafts(app), isEmpty);
        expect(app.bubbles(), isNot(contains('đang bay')));
        await app.elapse(const Duration(minutes: 5));
        expect(app.sent(1), hasLength(1));
        expect(saved(app), isEmpty);
      }
    });
  }

  testWidgets(
    'đăng xuất khi ảnh đang tải lên: cảnh báo; người sau không thấy',
    (tester) async {
      final app = await holding(tester);
      app.server.binh.rows = app.server.an.rows;
      app.server.intercepts[messages1] = (_) =>
          Completer<http.Response?>().future;
      await attach(app, ['a']);
      await tapSend(app);
      await attach(app, ['nhap']);
      await app.back();
      await tester.tap(find.byTooltip('Tài khoản'));
      await app.settle();
      await tester.tap(find.widgetWithText(ListTile, 'Đăng xuất'));
      await app.settle();
      expect(find.textContaining('Còn 1 tin chưa gửi.'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Đăng xuất'));
      await app.settle();
      await app.submitLogin(app.server.binh);
      app.server.an.rows.first.addAll({'user_id': 'user-binh'});
      await app.open(1);
      expect(drafts(app), isEmpty);
      expect(waiting(app), isEmpty);
      // An vào lại sau khi tự đăng xuất: cũng đã xóa.
      await app.back();
      await app.signOut();
      app.server.an.rows.first.addAll({'user_id': 'user-an'});
      await app.submitLogin();
      await app.open(1);
      expect(drafts(app), isEmpty);
      expect(waiting(app), isEmpty);
    },
  );

  testWidgets('ảnh đang tải lên hoặc chưa gửi: chặn Đóng và Trả lại AI', (
    tester,
  ) async {
    final app = await holding(tester);
    final gate = Completer<http.Response?>();
    app.server.intercepts[messages1] = (_) => gate.future;
    await attach(app, ['a']);
    await tapSend(app);
    const reason =
        'Còn 1 tin chưa gửi. '
        'Hãy đợi gửi xong, gửi lại hoặc bỏ tin trước.';
    Future<void> blocked() async {
      for (final action in ['Đóng', 'Trả lại cho AI']) {
        await app.press(action);
        expect(find.text(reason), findsOneWidget);
        expect(find.byType(AlertDialog), findsNothing);
      }
      expect(app.server.to(QaServer.actionPath(1, 'close')), isEmpty);
      expect(app.server.to(QaServer.actionPath(1, 'release')), isEmpty);
    }

    await blocked();
    gate.complete(QaServer.json(500, null));
    await app.settle();
    await blocked();
    app.server.intercepts.clear();
    // Báo tạm còn hiện cũng không được che nút của tin cuối.
    expect(notice(app), reason);
    await app.press('Gửi lại');
    expect(saved(app), hasLength(1));
    await app.press('Đóng');
    expect(find.byType(AlertDialog), findsOneWidget);
  });

  for (final (from, title) in [
    ('Chọn từ thư viện', 'Chưa có quyền dùng ảnh'),
    ('Chụp ảnh', 'Chưa có quyền dùng máy ảnh'),
  ]) {
    testWidgets('$from bị từ chối quyền hoặc lỗi: báo rõ, nháp còn nguyên', (
      tester,
    ) async {
      final app = await holding(tester);
      await app.type('đang gõ');
      await attach(app, ['a']);
      app.images.error = const ImagePickException(
        ImagePickError.permissionDenied,
      );
      await choose(app, from);
      expect(find.text(title), findsOneWidget);
      expect(find.textContaining('Cài đặt'), findsOneWidget);
      await app.press('Đã hiểu');
      app.images.error = const ImagePickException(ImagePickError.unavailable);
      await choose(app, from);
      expect(find.textContaining('Không mở được'), findsOneWidget);
      expect(app.draft, 'đang gõ');
      expect(drafts(app), ['a']);
      // Cấp quyền rồi thì chọn lại được ngay.
      app.images.error = null;
      app.images.next = PickedImages([photo('b')]);
      await choose(app, from);
      expect(drafts(app), ['a', 'b']);
    });
  }

  testWidgets('HEIC, tệp hỏng, quá nặng, không phải ảnh: bỏ và báo số ảnh', (
    tester,
  ) async {
    final app = await holding(
      tester,
      library: DeviceImageLibrary(
        RawPicker([
          raw('\x00\x00\x00\x18ftypheic'.codeUnits),
          raw(Uint8List(5 * 1024 * 1024 + 1)..setAll(0, jpeg('nang'))),
          raw([0xff, 0xd8, 0xff], 'cut.jpg'),
          raw('%PDF-1.7'.codeUnits, 'gia.jpg'),
          raw(jpeg('tot')),
          raw([..._magicPng, ...'<png>'.codeUnits], 'that-ra-la-png.jpg'),
        ]),
      ),
    );
    await choose(app);
    expect(drafts(app), ['tot', 'png']);
    expect(find.text('Đã bỏ 4 ảnh vì quá nặng hoặc sai loại.'), findsOneWidget);
    await tapSend(app);
    expect(app.server.rejectedFiles, isEmpty);
    final files = filesOf(app.sent(1).single);
    expect(files.map((f) => (f['filename'], f['content_type'])), [
      ('anh-1.jpg', 'image/jpeg'),
      ('anh-2.png', 'image/png'),
    ]);
    expect(jsonEncode(app.sent(1)), isNot(contains('IMG_')));
  });

  // Nơi chụp có thể nằm ở nhiều chỗ trong tệp ảnh.
  const secret = 'GPS:20.9500,107.0800';
  List<int> segment(int marker, String body) => [
    ...[0xff, marker, 0, body.length + 2],
    ...body.codeUnits,
  ];
  List<int> be32(int n) => [n >> 24, n >> 16 & 255, n >> 8 & 255, n & 255];
  final places = <String, List<int>>{
    'JPEG: EXIF': jpeg('x', segments: segment(0xe1, 'Exif\x00\x00$secret')),
    'JPEG: XMP': jpeg(
      'x',
      segments: segment(0xe1, 'http://ns.adobe.com/xap/1.0/\x00$secret'),
    ),
    'JPEG: IPTC và ghi chú': jpeg(
      'x',
      segments: [...segment(0xed, secret), ...segment(0xfe, secret)],
    ),
    'JPEG: ảnh thứ hai nối sau ảnh chính': jpeg(
      'x',
      trailer: jpeg('y', segments: segment(0xe1, 'Exif\x00\x00$secret')),
    ),
    'PNG: eXIf': [
      ..._magicPng,
      ...be32(secret.length),
      ...'eXIf$secret'.codeUnits,
      ...be32(0),
      ...be32(0),
      ...'IEND'.codeUnits,
      ...[0xae, 0x42, 0x60, 0x82],
    ],
    'WebP: EXIF': [
      ...'RIFF'.codeUnits,
      ...[12 + secret.length, 0, 0, 0],
      ...'WEBPEXIF'.codeUnits,
      ...[secret.length, 0, 0, 0],
      ...secret.codeUnits,
    ],
  };
  for (final MapEntry(:key, :value) in places.entries) {
    testWidgets('không gửi nơi chụp cho khách. $key', (tester) async {
      final app = await holding(
        tester,
        library: DeviceImageLibrary(RawPicker([raw(value)])),
      );
      await choose(app);
      await app.say('ảnh');
      for (final file in filesOf(app.sent(1).single)) {
        final bytes = base64.decode(file['content']! as String);
        expect(latin1.decode(bytes).contains('GPS:'), isFalse);
      }
      expect(app.server.rejectedFiles, isEmpty);
    });
  }

  testWidgets('ảnh lớn (mã hóa ở isolate riêng): nguyên vẹn, đúng thứ tự', (
    tester,
  ) async {
    final app = await holding(tester);
    app.images.next = PickedImages([
      photo('a', padding: 300000),
      photo('b', padding: 200000),
    ]);
    await choose(app);
    await tester.tap(find.byTooltip('Gửi'));
    for (var i = 0; i < 50 && app.sent(1).isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump();
    }
    await app.settle();
    expect(app.server.rejectedFiles, isEmpty);
    expect(saved(app), hasLength(1));
    expect(tagsOf(app.sent(1).single), ['a', 'b']);
    expect(filesOf(app.sent(1).single).map((file) => file['size']), [
      for (final image in app.images.next.images) image.bytes.length,
    ]);
  });

  testWidgets('đăng xuất lúc còn đang mã hóa ảnh lớn: không gửi gì đi', (
    tester,
  ) async {
    final app = await holding(tester);
    app.images.next = PickedImages([photo('a', padding: 300000)]);
    await choose(app);
    await tester.tap(find.byTooltip('Gửi'));
    await tester.pump();
    unawaited(app.dependencies.auth.signOut());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(seconds: 2)),
    );
    await app.settle();
    expect(find.text(signInTitle), findsOneWidget);
    expect(app.sent(1), isEmpty);
  });

  testWidgets('ảnh trong máy không tạo request nào ngoài lệnh gửi', (
    tester,
  ) async {
    final app = await holding(tester);
    app.server.intercepts[messages1] = (_) =>
        Completer<http.Response?>().future;
    await attach(app, ['a']);
    app.server.requests.clear();
    await tapSend(app);
    expect(waiting(app), ['a']);
    expect(app.server.requests.map((r) => r.url.path), [messages1]);
    expect(app.server.requests.single.url.hasQuery, isFalse);
    for (final image in tester.widgetList<Image>(find.byType(Image))) {
      final provider = image.image;
      expect(
        provider is ResizeImage ? provider.imageProvider : provider,
        isA<MemoryImage>(),
      );
    }
  });

  testWidgets('ảnh đúng byte đầu nhưng không giải mã được: không văng', (
    tester,
  ) async {
    final app = await holding(tester);
    app.server.online = false;
    await attach(app, ['hong']);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await app.settle();
    await tapSend(app);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await app.settle();
    expect(tester.takeException(), isNull);
    expect(find.text('Chưa gửi'), findsOneWidget);
  });

  testWidgets('ảnh nhỏ có nhãn, vùng chạm đủ 48', (tester) async {
    final handle = tester.ensureSemantics();
    final app = await holding(tester);
    await attach(app, ['a', 'b', 'c']);
    expect(find.bySemanticsLabel(RegExp(r'^Ảnh \d, bỏ$')), findsNWidgets(3));
    final targets = [
      find.byTooltip('Đã đủ 3 ảnh, tệp cho một tin.'),
      find.byTooltip('Gửi'),
      for (final image
          in find
              .descendant(
                of: find.byType(Composer),
                matching: find.byType(Image),
              )
              .evaluate())
        find
            .ancestor(
              of: find.byWidget(image.widget),
              matching: find.byType(InkWell),
            )
            .first,
    ];
    expect(targets, hasLength(5));
    for (final target in targets) {
      final size = tester.getSize(target);
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
    }
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
  });

  for (final (size, keyboard) in const [
    (Size(360, 640), 0.0),
    (Size(360, 640), 260.0),
    (Size(320, 568), 250.0),
    (Size(640, 360), 180.0),
  ]) {
    for (final text in [1.0, 2.0]) {
      testWidgets('không tràn: ${size.width}x${size.height} chữ $text phím '
          '$keyboard, đủ 3 ảnh; vẫn bỏ được ảnh và gửi được', (tester) async {
        final app = await holding(tester);
        app.server.intercepts[messages1] = (_) => QaServer.json(500, null);
        await attach(app, ['x', 'y', 'z']);
        await app.say('Tin hỏng');
        await attach(app, ['a', 'b', 'c']);
        app.screen(size, text: text, keyboard: keyboard);
        await tester.showKeyboard(app.composer);
        await app.type('một\nhai\nba\nbốn\nnăm\nsáu');
        await app.settle();
        expect(tester.takeException(), isNull);
        app.server.intercepts[detail1] = (_) =>
            throw http.ClientException('đứt');
        await app.elapse(_poll);
        expect(tester.takeException(), isNull, reason: 'dải mất mạng');

        final bottom = size.height - keyboard;
        final send = find.byTooltip('Gửi');
        expect(send.hitTestable(), findsOneWidget);
        expect(tester.getBottomLeft(send).dy, lessThanOrEqualTo(bottom));
        final first = find
            .descendant(of: find.byType(Composer), matching: find.byType(Image))
            .first;
        expect(tester.getBottomLeft(first).dy, lessThanOrEqualTo(bottom));
        await tester.tap(first);
        await app.settle();
        expect(drafts(app), ['b', 'c']);
        await tester.tap(send);
        await app.settle();
        expect(app.sent(1).length, greaterThanOrEqualTo(2));
        expect(tester.takeException(), isNull);
      });
    }
  }
}
