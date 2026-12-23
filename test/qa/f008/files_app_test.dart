/// F008: gửi tệp và đính kèm theo kênh. App, repository và outbox thật; server
/// giả kiểm từng tệp và báo lỗi khi kênh nhận thứ nó không nhận.
library;

import 'dart:async';
import 'dart:convert';

import 'package:chatbot_mutiple_mobile/data/device_image_library.dart';
import 'package:chatbot_mutiple_mobile/models/outgoing_attachment.dart';
import 'package:chatbot_mutiple_mobile/repositories/image_library.dart';
import 'package:chatbot_mutiple_mobile/ui/conversation/composer.dart';
import 'package:chatbot_mutiple_mobile/ui/conversation/thread_notice.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import '../support/qa_server.dart';

const _poll = Duration(seconds: 5);
const _addAny = 'Thêm ảnh hoặc tệp';
const _heldBack = 'Tin này dừng lại vì ảnh, tệp gửi cùng bị lỗi.';

OutgoingAttachment pdf(String name) => OutgoingAttachment(
  bytes: Uint8List.fromList('%PDF-1.7 $name'.codeUnits),
  filename: name,
  contentType: 'application/pdf',
);

final photo = OutgoingAttachment(
  bytes: base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwAD'
    'hgGAWjR9awAAAABJRU5ErkJggg==',
  ),
  filename: 'anh-1.png',
  contentType: 'image/png',
);

XFile raw(String name, List<int> bytes) =>
    XFile.fromData(Uint8List.fromList(bytes), path: name);

void main() {
  setUpAll(loadRealFont);

  final messages1 = QaServer.actionPath(1, 'messages');

  Future<QaApp> holding(
    WidgetTester tester, {
    String channel = 'messenger',
    ImageLibrary? library,
  }) async {
    final app = QaApp(tester)..library = library;
    app.server.an.rows = [
      qaRow(
        1,
        clock: app.clock,
        userId: 'user-an',
        userName: 'An',
        extra: {'channel': channel},
      ),
    ];
    app.server.messages['hoi-thoai-1'] = [
      app.server.message('user', 'Cho xin báo giá'),
    ];
    await app.launchInto(1);
    return app;
  }

  Future<void> choose(
    QaApp app, {
    String from = 'Chọn tệp',
    String add = _addAny,
  }) async {
    await app.tester.tap(find.byTooltip(add));
    await app.settle();
    await app.tester.ensureVisible(find.text(from));
    await app.tester.tap(find.text(from));
    await app.settle();
  }

  Future<void> attach(QaApp app, List<String> names) async {
    app.images.nextFiles = PickedFiles([for (final name in names) pdf(name)]);
    await choose(app);
  }

  Future<void> tapSend(QaApp app) async {
    await app.tester.tap(find.byTooltip('Gửi'));
    await app.settle();
  }

  String? notice(QaApp app) =>
      app.tester.widget<ThreadNotice>(find.byType(ThreadNotice)).text;

  List<String> namesOf(Map<String, Object?> body) => [
    for (final file in (body['files']! as List<Object?>).cast<QaRow>())
      file['filename']! as String,
  ];

  /// "chữ|tên tệp,tên tệp" của từng lệnh gửi.
  List<String> sent(QaApp app) => [
    for (final body in app.sent(1))
      '${body['message']}|${namesOf(body).join(',')}',
  ];
  Finder card(String name) =>
      find.descendant(of: find.byType(Composer), matching: find.text(name));

  testWidgets('web: ảnh, tệp và chữ đi chung một tin; tên tệp giữ nguyên', (
    tester,
  ) async {
    final app = await holding(tester, channel: 'web');
    await attach(app, ['Báo giá tháng 1.pdf']);
    app.images.next = PickedImages([photo]);
    await choose(app, from: 'Chọn từ thư viện');
    expect(app.images.fileLimits, [3]);
    expect(app.images.pickLimits, [2]);
    await app.say('Gửi anh báo giá');
    expect(sent(app), ['Gửi anh báo giá|Báo giá tháng 1.pdf,anh-1.png']);
    expect(app.server.rejectedFiles, isEmpty);
    expect(find.byType(Composer), findsOneWidget);
    expect(card('Báo giá tháng 1.pdf'), findsNothing);

    await app.elapse(_poll);
    expect(find.textContaining('Báo giá tháng 1.pdf ('), findsOneWidget);
    expect(find.text('Gửi anh báo giá'), findsOneWidget);
  });

  testWidgets('messenger: tệp trước, chữ sau, chữ đợi tệp xong', (
    tester,
  ) async {
    final app = await holding(tester);
    final gate = Completer<http.Response?>();
    app.server.intercepts[messages1] = (request) =>
        namesOf(jsonDecode(request.body) as QaRow).isEmpty ? null : gate.future;
    await attach(app, ['a.pdf', 'b.pdf']);
    await app.say('Gửi anh ạ');
    expect(sent(app), ['|a.pdf,b.pdf']);
    expect(find.text('Đang gửi…'), findsNWidgets(2));
    gate.complete(null);
    await app.settle();
    expect(sent(app), ['|a.pdf,b.pdf', 'Gửi anh ạ|']);
    expect(app.server.delivered, ['', 'Gửi anh ạ']);
    expect({for (final b in app.sent(1)) b['client_id']}, hasLength(2));
    await app.elapse(_poll);
    expect(find.text('Gửi anh ạ'), findsOneWidget);
    expect(find.textContaining('a.pdf ('), findsOneWidget);
  });

  testWidgets('messenger: chỉ tệp hoặc chỉ chữ thì vẫn là một tin', (
    tester,
  ) async {
    final app = await holding(tester);
    await attach(app, ['a.pdf']);
    await tapSend(app);
    await app.say('xong');
    expect(sent(app), ['|a.pdf', 'xong|']);
  });

  testWidgets('messenger: rớt mạng rồi Gửi lại: đúng thứ tự, không nhân đôi', (
    tester,
  ) async {
    final app = await holding(tester);
    var lost = true;
    app.server.intercepts[messages1] = (request) {
      if (!lost) return null;
      lost = false;
      // Server đã nhận tệp nhưng phản hồi bị mất.
      app.server.answer(request);
      throw http.ClientException('đứt');
    };
    await attach(app, ['a.pdf']);
    await app.say('chữ');
    expect(sent(app), hasLength(1));
    expect(find.text(_heldBack), findsOneWidget);
    expect(find.text('Chưa gửi'), findsNWidgets(2));

    await app.press('Gửi lại');
    expect(sent(app).skip(1), ['|a.pdf', 'chữ|']);
    expect(app.server.delivered, ['', 'chữ']);
    expect(find.text('Chưa gửi'), findsNothing);
  });

  testWidgets('messenger: 422 vì tệp: chữ chưa đi; soạn lại được cả hai', (
    tester,
  ) async {
    final app = await holding(tester);
    app.server.intercepts[messages1] = (_) =>
        QaServer.json(422, {'detail': 'File rejected'});
    await attach(app, ['a.pdf']);
    await app.say('chữ');
    expect(
      find.text('Máy chủ không nhận tệp này. Hãy soạn lại, bỏ hoặc đổi tệp.'),
      findsOneWidget,
    );
    expect(find.text(_heldBack), findsOneWidget);
    expect(app.server.delivered, isEmpty);
    app.server.intercepts.clear();

    await app.press('Soạn lại');
    await app.press('Soạn lại');
    expect(app.draft, 'chữ');
    expect(card('a.pdf'), findsOneWidget);
    expect(find.text('Chưa gửi'), findsNothing);
    await tapSend(app);
    expect(app.server.delivered, ['', 'chữ']);
  });

  testWidgets('messenger: kênh từ chối tệp: chữ dừng, bấm thì đi một mình', (
    tester,
  ) async {
    final app = await holding(tester);
    app.server.channelRefuses = {'channel_status': 'failed'};
    await attach(app, ['a.pdf']);
    await app.say('chữ');
    expect(find.text('Không gửi được'), findsOneWidget);
    expect(find.text(_heldBack), findsOneWidget);
    app.server.channelRefuses = null;
    await app.elapse(_poll);
    expect(find.text(_heldBack), findsOneWidget);
    await app.press('Gửi lại');
    expect(app.server.delivered, ['chữ']);

    // Tệp vẫn còn trong máy để soạn lại.
    await app.elapse(_poll);
    await app.press('Soạn lại');
    expect(card('a.pdf'), findsOneWidget);
  });

  testWidgets('tin chữ bị dừng vẫn chặn Đóng', (tester) async {
    final app = await holding(tester);
    app.server.intercepts[messages1] = (_) => QaServer.json(422, null);
    await attach(app, ['a.pdf']);
    await app.say('chữ');
    await app.press('Đóng');
    expect(notice(app), startsWith('Còn 2 tin chưa gửi.'));
  });

  testWidgets('instagram: không có "Chọn tệp"; ảnh và chữ tách hai tin', (
    tester,
  ) async {
    final app = await holding(tester, channel: 'instagram');
    await tester.tap(find.byTooltip('Thêm ảnh'));
    await app.settle();
    expect(find.text('Chọn tệp'), findsNothing);
    app.images.next = PickedImages([photo]);
    await tester.tap(find.text('Chọn từ thư viện'));
    await app.settle();
    await app.say('Phòng đây ạ');
    expect(sent(app), ['|anh-1.png', 'Phòng đây ạ|']);
  });

  for (final channel in ['whatsapp', 'telegram', 'email', 'kenh-moi']) {
    testWidgets('$channel: không có nút đính kèm, chữ vẫn gửi được', (
      tester,
    ) async {
      final app = await holding(tester, channel: channel);
      expect(find.byTooltip(_addAny), findsNothing);
      expect(find.byTooltip('Thêm ảnh'), findsNothing);
      await app.say('Chào anh');
      expect(sent(app), ['Chào anh|']);
    });
  }

  testWidgets('whatsapp: soạn lại tin cũ có ảnh thì chỉ còn chữ và nói rõ', (
    tester,
  ) async {
    final app = await holding(tester, channel: 'whatsapp');
    app.server.messages['hoi-thoai-1']!.add(
      app.server.message(
        'agent',
        'tin cũ',
        extra: {
          'user_id': 'user-an',
          'client_id': 'ma-cu',
          'channel_status': 'failed',
          'attachments': [
            {
              'id': 900,
              'filename': 'cu.pdf',
              'file_url': '/tep/cu.pdf',
              'content_type': 'application/pdf',
              'file_size': 10,
              'caption': null,
            },
          ],
        },
      ),
    );
    await app.elapse(_poll);
    await app.press('Soạn lại');
    expect(app.draft, 'tin cũ');
    expect(notice(app), 'Kênh này không nhận ảnh, tệp.');
  });

  testWidgets('tệp sai bị nêu tên, tệp đúng cùng lượt vẫn gửi được', (
    tester,
  ) async {
    final app = await holding(
      tester,
      library: DeviceImageLibrary(
        null,
        () async => [
          raw('phim.mp4', [1, 2, 3]),
          raw('gia-mao.pdf', 'MZ'.codeUnits),
          raw('Bảng giá.CSV', 'a,b'.codeUnits),
          raw('phong.xlsx', [0x50, 0x4b, 3, 4, 1]),
        ],
      ),
    );
    await choose(app);
    expect(
      notice(app),
      'phim.mp4: chỉ gửi được PDF, Word, Excel, TXT và CSV. '
      'gia-mao.pdf: tệp hỏng hoặc không đúng loại.',
    );
    await tapSend(app);
    expect(sent(app), ['|Bảng giá.csv,phong.xlsx']);
    expect(app.server.rejectedFiles, isEmpty);
  });

  testWidgets('tệp gần 10 MB (mã hóa ở isolate riêng) tới nơi nguyên vẹn', (
    tester,
  ) async {
    final app = await holding(tester, channel: 'web');
    final bytes = Uint8List(10 * 1024 * 1024)
      ..setAll(0, '%PDF-1.7'.codeUnits)
      ..[10 * 1024 * 1024 - 1] = 7;
    app.images.nextFiles = PickedFiles([
      OutgoingAttachment(
        bytes: bytes,
        filename: 'lon.pdf',
        contentType: 'application/pdf',
      ),
    ]);
    await choose(app);
    await tester.runAsync(() async {
      await tester.tap(find.byTooltip('Gửi'));
      final until = DateTime.now().add(const Duration(seconds: 20));
      while (app.server.to(messages1).isEmpty &&
          DateTime.now().isBefore(until)) {
        await tester.pump();
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
    await app.settle();
    expect(app.server.rejectedFiles, isEmpty);
    final [file as QaRow] = app.sent(1).single['files']! as List<Object?>;
    expect(base64.decode(file['content']! as String), bytes);
  });
}
