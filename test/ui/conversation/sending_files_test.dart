import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:chatbot_mutiple_mobile/app/strings.dart';
import 'package:chatbot_mutiple_mobile/app/theme.dart';
import 'package:chatbot_mutiple_mobile/core/failure.dart';
import 'package:chatbot_mutiple_mobile/models/conversation.dart';
import 'package:chatbot_mutiple_mobile/models/outgoing_attachment.dart';
import 'package:chatbot_mutiple_mobile/models/outgoing_message.dart';
import 'package:chatbot_mutiple_mobile/repositories/image_library.dart';
import 'package:chatbot_mutiple_mobile/ui/conversation/conversation_drafts.dart';
import 'package:chatbot_mutiple_mobile/ui/conversation/conversation_screen.dart';
import 'package:chatbot_mutiple_mobile/ui/conversation/thread_notice.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_clock.dart';
import '../../support/fakes.dart';
import '../../support/fixtures.dart';

OutgoingAttachment pdf(String name, {int size = 1258291}) => OutgoingAttachment(
  bytes: Uint8List(size),
  filename: name,
  contentType: 'application/pdf',
);

OutgoingAttachment photo() => OutgoingAttachment(
  bytes: base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwAD'
    'hgGAWjR9awAAAABJRU5ErkJggg==',
  ),
  filename: 'anh-1.png',
  contentType: 'image/png',
);

/// Chỉ trả tệp khi test hoàn tất [result].
class _SlowLibrary extends Fake implements ImageLibrary {
  final result = Completer<PickedFiles>();

  @override
  Future<PickedFiles> pickFiles({required int limit}) => result.future;
}

void main() {
  late FakeAuthRepository auth;
  late FakeConversationRepository repo;
  late FakeOutbox outbox;
  late FakeImageLibrary library;

  void useChannel(String channel) =>
      repo.detail = testDetail(userId: myUserId, channel: channel);

  setUp(() {
    auth = FakeAuthRepository.signedIn();
    repo = FakeConversationRepository();
    outbox = FakeOutbox();
    library = FakeImageLibrary();
    useChannel('messenger');
  });

  Future<void> openScreen(
    WidgetTester tester, {
    ThemeData? theme,
    ImageLibrary? images,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: theme ?? AppTheme.light,
        home: ConversationScreen(
          sessionId: sessionId,
          auth: auth,
          conversations: repo,
          outbox: outbox,
          images: images ?? library,
          clock: FakeClock(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  final input = find.byType(TextField);
  final sendButton = find.byTooltip(AppStrings.send);
  Finder card(OutgoingAttachment file) => find.byWidgetPredicate(
    (widget) =>
        widget is Semantics &&
        widget.properties.label == AppStrings.removeFile(file),
  );
  String? notice(WidgetTester tester) =>
      tester.widget<ThreadNotice>(find.byType(ThreadNotice)).text;

  Future<void> addFiles(
    WidgetTester tester,
    List<OutgoingAttachment> files, {
    List<RejectedFile> rejected = const [],
  }) async {
    library.nextFiles = PickedFiles(files, rejected: rejected);
    await tester.tap(find.byTooltip(AppStrings.addAttachment));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(AppStrings.fromFiles));
    await tester.tap(find.text(AppStrings.fromFiles));
    await tester.pumpAndSettle();
  }

  for (final (channel, tooltip, files) in [
    ('web', AppStrings.addAttachment, true),
    ('messenger', AppStrings.addAttachment, true),
    ('instagram', AppStrings.addImage, false),
  ]) {
    testWidgets('$channel: nút và bảng chọn đúng thứ kênh nhận', (
      tester,
    ) async {
      useChannel(channel);
      await openScreen(tester);
      await tester.tap(find.byTooltip(tooltip));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.fromLibrary), findsOneWidget);
      expect(find.text(AppStrings.fromCamera), findsOneWidget);
      expect(
        find.text(AppStrings.fromFiles),
        files ? findsOneWidget : findsNothing,
      );
    });
  }

  for (final channel in ['whatsapp', 'line', 'sms', 'shopify', 'kenh-la']) {
    testWidgets('$channel: không có nút đính kèm', (tester) async {
      useChannel(channel);
      await openScreen(tester);
      expect(input, findsOneWidget);
      expect(find.byTooltip(AppStrings.addAttachment), findsNothing);
      expect(find.byTooltip(AppStrings.addImage), findsNothing);
    });
  }

  testWidgets('thẻ tệp: tên, dung lượng, chạm để bỏ; đủ 3 mục thì khoá', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final first = pdf('Báo giá.pdf');
    await openScreen(tester);
    await addFiles(tester, [first]);
    expect(find.text('Báo giá.pdf'), findsOneWidget);
    expect(find.text('PDF · 1,2 MB'), findsOneWidget);
    expect(find.bySemanticsLabel('Tệp Báo giá.pdf (1,2 MB), bỏ'), findsOne);

    library.next = PickedImages([photo()]);
    await tester.tap(find.byTooltip(AppStrings.addAttachment));
    await tester.pumpAndSettle();
    await tester.tap(find.text(AppStrings.fromLibrary));
    await tester.pumpAndSettle();
    expect(library.pickLimits, [2]);
    // Ảnh đếm riêng, không tính tệp đứng trước.
    expect(find.bySemanticsLabel('Ảnh 1, bỏ'), findsOne);

    await addFiles(tester, [pdf('b.pdf')]);
    expect(library.fileLimits, [3, 1]);
    expect(find.text(AppStrings.attachmentLimitReached), findsOneWidget);
    expect(find.byTooltip(AppStrings.addAttachment), findsNothing);

    await tester.tap(card(first));
    await tester.pumpAndSettle();
    expect(find.text('Báo giá.pdf'), findsNothing);
    await tester.tap(sendButton);
    await tester.pumpAndSettle();
    expect(
      [for (final a in outbox.sentAttachments.single) a.filename],
      ['anh-1.png', 'b.pdf'],
    );
    expect(outbox.sentApart.single, isTrue);
    semantics.dispose();
  });

  testWidgets('tệp bị loại: nêu tên, lý do; nhiều quá thì đếm', (tester) async {
    await openScreen(tester);
    await addFiles(
      tester,
      [pdf('tot.pdf')],
      rejected: [
        (name: 'a.zip', problem: FileProblem.wrongType),
        (name: '${'b' * 60}.pdf', problem: FileProblem.tooLarge),
        (name: 'c.txt', problem: FileProblem.empty),
        (name: 'd.pdf', problem: FileProblem.unreadable),
        (name: 'e.pdf', problem: FileProblem.overLimit),
      ],
    );
    expect(find.text('tot.pdf'), findsOneWidget);
    expect(
      notice(tester),
      'a.zip: chỉ gửi được PDF, Word, Excel, TXT và CSV. '
      '${'b' * 39}…: nặng quá 10 MB. c.txt: tệp rỗng. '
      'Và 2 tệp khác không thêm được.',
    );
  });

  testWidgets('đang đọc tệp: khoá Gửi; lỗi thì báo đúng chuyện tệp', (
    tester,
  ) async {
    for (final (error, text) in [
      (ImagePickError.unreadable, AppStrings.filesUnreadable),
      (ImagePickError.unavailable, AppStrings.filesUnavailable),
    ]) {
      final slow = _SlowLibrary();
      await openScreen(tester, images: slow);
      await tester.enterText(input, 'Chào');
      await tester.tap(find.byTooltip(AppStrings.addAttachment));
      await tester.pumpAndSettle();
      await tester.tap(find.text(AppStrings.fromFiles));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.readingFiles), findsOneWidget);
      await tester.tap(sendButton);
      await tester.pumpAndSettle();
      expect(outbox.sent, isEmpty);
      slow.result.completeError(ImagePickException(error));
      await tester.pumpAndSettle();
      expect(notice(tester), text);
      expect(find.text(AppStrings.readingFiles), findsNothing);
    }
  });

  for (final (channel, reason) in [
    (
      'whatsapp',
      AppStrings.unsupported([pdf('a.pdf')], AttachmentSupport.none),
    ),
    (
      'instagram',
      AppStrings.unsupported([pdf('a.pdf')], AttachmentSupport.images),
    ),
  ]) {
    testWidgets('$channel: nháp có tệp kênh không nhận: không gửi, không tự '
        'bỏ', (tester) async {
      useChannel(channel);
      final file = pdf('a.pdf');
      ConversationDrafts.of(auth).writeAttachments(sessionId, [file]);
      await openScreen(tester);
      await tester.enterText(input, 'Chào');
      await tester.pump();
      expect(find.text(reason!), findsOneWidget);
      await tester.tap(sendButton);
      await tester.pumpAndSettle();
      expect(outbox.sent, isEmpty);
      expect(notice(tester), reason);
      expect(card(file), findsOneWidget);

      await tester.tap(card(file));
      await tester.pumpAndSettle();
      await tester.tap(sendButton);
      await tester.pumpAndSettle();
      expect(outbox.sent.single.text, 'Chào');
      expect(outbox.sentAttachments.single, isEmpty);
    });
  }

  OutgoingMessage message(
    String id, {
    String text = '',
    List<OutgoingAttachment> attachments = const [],
    AppFailure? failure,
    String? after,
  }) => OutgoingMessage(
    clientId: id,
    sessionId: sessionId,
    text: text,
    createdAt: testNow,
    attachments: attachments,
    status: OutgoingStatus.notSent,
    failure: failure,
    after: after,
  );

  testWidgets('422: câu báo nói về tệp hoặc ảnh; Soạn lại trả cả tệp', (
    tester,
  ) async {
    final file = pdf('a.pdf');
    await openScreen(tester);
    outbox.put(
      message('1', attachments: [file], failure: const ValidationFailure()),
    );
    await tester.pumpAndSettle();
    expect(find.text('a.pdf (1,2 MB)'), findsOneWidget);
    expect(find.text(AppStrings.errorFileRejected), findsOneWidget);
    expect(find.text(AppStrings.resend), findsNothing);
    await tester.tap(find.text(AppStrings.compose));
    await tester.pumpAndSettle();
    expect(outbox.discarded, ['1']);
    expect(card(file), findsOneWidget);

    outbox.put(
      message('2', attachments: [photo()], failure: const ValidationFailure()),
    );
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.errorImageRejected), findsOneWidget);
  });

  testWidgets('tin chữ bị dừng: nói vì sao, gửi lại hoặc soạn lại được', (
    tester,
  ) async {
    await openScreen(tester);
    outbox.put(message('2', text: 'Chữ', after: '1'));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.notSent), findsOneWidget);
    expect(find.text(AppStrings.heldBack), findsOneWidget);
    expect(find.text(AppStrings.discard), findsNothing);
    await tester.tap(find.text(AppStrings.resend));
    expect(outbox.retried, ['2']);
    await tester.tap(find.text(AppStrings.compose));
    await tester.pumpAndSettle();
    expect(outbox.discarded, ['2']);
    expect(tester.widget<TextField>(input).controller!.text, 'Chữ');
  });

  testWidgets('"Bỏ tin" đếm đủ ảnh và tệp', (tester) async {
    await openScreen(tester);
    outbox.put(
      message(
        '1',
        attachments: [photo(), pdf('a.pdf')],
        failure: const TimeoutFailure(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(AppStrings.discard));
    await tester.pumpAndSettle();
    expect(find.textContaining('Tin và 1 ảnh và 1 tệp kèm theo'), findsOne);
  });

  for (final (name, theme) in [
    ('sáng', AppTheme.light),
    ('tối', AppTheme.dark),
  ]) {
    for (final (channel, size, keyboard) in [
      ('messenger', const Size(320, 568), 0.0),
      ('messenger', const Size(320, 568), 250.0),
      ('messenger', const Size(640, 360), 180.0),
      ('whatsapp', const Size(320, 568), 0.0),
      ('whatsapp', const Size(320, 568), 250.0),
    ]) {
      testWidgets('$channel, chữ 200%, ${size.width}x${size.height}, phím '
          '$keyboard, nền $name: không tràn, bỏ được từng tệp', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        useChannel(channel);
        final long = pdf('${'Bảng giá phòng dài '.trim()} ' * 6 + '.pdf');
        final files = [long, photo(), pdf('b.pdf')];
        if (channel == 'whatsapp') {
          ConversationDrafts.of(auth).writeAttachments(sessionId, files);
        }
        await openScreen(tester, theme: theme);
        if (channel == 'messenger') {
          await addFiles(
            tester,
            files,
            rejected: [(name: 'a.zip', problem: FileProblem.wrongType)],
          );
        }
        outbox
          ..put(
            message('1', attachments: files, failure: const NetworkFailure()),
          )
          ..put(message('2', text: 'Chữ', after: '1'));
        await tester.pumpAndSettle();
        if (keyboard > 0) {
          await tester.showKeyboard(input);
          tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
        }
        await tester.enterText(input, 'Một câu trả lời khá dài\n' * 5);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final field = tester.getRect(input);
        expect(field.height, greaterThanOrEqualTo(46));
        expect(field.width, greaterThanOrEqualTo(120));
        expect(field.bottom, lessThanOrEqualTo(size.height - keyboard));
        expect(sendButton.hitTestable(), findsOneWidget);
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

        if (channel == 'whatsapp') {
          await tester.tap(sendButton);
          await tester.pumpAndSettle();
          expect(outbox.sent, isEmpty);
          expect(notice(tester), startsWith(AppStrings.attachmentsUnsupported));
          expect(tester.takeException(), isNull);
        }
        for (final file in [files.last, long]) {
          await tester.ensureVisible(card(file));
          await tester.pumpAndSettle();
          await tester.tap(card(file));
          await tester.pumpAndSettle();
          expect(card(file), findsNothing);
        }
        expect(tester.takeException(), isNull);
      });
    }
  }
}
