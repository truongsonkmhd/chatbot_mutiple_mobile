import 'dart:async';
import 'dart:convert';

import 'package:chatbot_mutiple_mobile/app/app.dart';
import 'package:chatbot_mutiple_mobile/app/strings.dart';
import 'package:chatbot_mutiple_mobile/app/theme.dart';
import 'package:chatbot_mutiple_mobile/core/failure.dart';
import 'package:chatbot_mutiple_mobile/models/message.dart';
import 'package:chatbot_mutiple_mobile/models/outgoing_attachment.dart';
import 'package:chatbot_mutiple_mobile/models/outgoing_message.dart';
import 'package:chatbot_mutiple_mobile/repositories/auth_repository.dart';
import 'package:chatbot_mutiple_mobile/repositories/image_library.dart';
import 'package:chatbot_mutiple_mobile/ui/conversation/conversation_screen.dart';
import 'package:chatbot_mutiple_mobile/ui/conversation/conversation_view_model.dart';
import 'package:chatbot_mutiple_mobile/ui/conversation/message_attachments.dart';
import 'package:chatbot_mutiple_mobile/ui/conversation/thread_notice.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_clock.dart';
import '../../support/fakes.dart';
import '../../support/fixtures.dart';

/// PNG 1x1. Mỗi ảnh một vùng nhớ riêng.
OutgoingAttachment photo(int number) => OutgoingAttachment(
  bytes: base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwAD'
    'hgGAWjR9awAAAABJRU5ErkJggg==',
  ),
  filename: 'anh-$number.png',
  contentType: 'image/png',
);

/// Chỉ trả lời khi test hoàn tất [result].
class _SlowLibrary extends Fake implements ImageLibrary {
  final result = Completer<PickedImages>();
  int calls = 0;

  @override
  Future<PickedImages> pick({
    required int limit,
    ImageLimits fit = ImageLimits.standard,
  }) {
    calls++;
    return result.future;
  }

  @override
  Future<PickedImages> capture({ImageLimits fit = ImageLimits.standard}) =>
      pick(limit: 1);
}

void main() {
  late FakeAuthRepository auth;
  late FakeConversationRepository repo;
  late FakeOutbox outbox;
  late FakeImageLibrary library;
  late FakeClock clock;

  setUp(() {
    auth = FakeAuthRepository.signedIn();
    repo = FakeConversationRepository(testDetail(userId: myUserId));
    outbox = FakeOutbox();
    library = FakeImageLibrary();
    clock = FakeClock();
  });

  Future<void> openScreen(
    WidgetTester tester, {
    ThemeData? theme,
    ImageLibrary? images,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: theme ?? AppTheme.light,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => ConversationScreen(
                    sessionId: sessionId,
                    auth: auth,
                    conversations: repo,
                    outbox: outbox,
                    images: images ?? library,
                    clock: clock,
                  ),
                ),
              ),
              child: const Text('danh sách'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('danh sách'));
    await tester.pumpAndSettle();
  }

  Future<void> poll(WidgetTester tester) async {
    await clock.elapse(ConversationViewModel.pollInterval);
    await tester.pumpAndSettle();
  }

  final input = find.byType(TextField);
  final sendButton = find.byTooltip(AppStrings.send);
  final addButton = find.byTooltip(AppStrings.addAttachment);
  final fullButton = find.byTooltip(AppStrings.attachmentLimitReached);
  Finder thumb(int number) => find.byWidgetPredicate(
    (widget) =>
        widget is Semantics &&
        widget.properties.label == AppStrings.removeImage(number),
  );
  String draft(WidgetTester tester) =>
      tester.widget<TextField>(input).controller!.text;
  bool canSend(WidgetTester tester) =>
      tester
          .widget<IconButton>(
            find.ancestor(
              of: find.byIcon(Icons.send),
              matching: find.byType(IconButton),
            ),
          )
          .onPressed !=
      null;

  Future<void> add(
    WidgetTester tester,
    List<OutgoingAttachment> images, {
    int rejected = 0,
    String source = AppStrings.fromLibrary,
  }) async {
    library.next = PickedImages(images, rejected: rejected);
    await tester.tap(addButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text(source));
    await tester.pumpAndSettle();
  }

  OutgoingMessage message(
    OutgoingStatus status, {
    String text = '',
    List<OutgoingAttachment>? images,
    AppFailure? failure,
  }) => OutgoingMessage(
    clientId: 'client-9',
    sessionId: sessionId,
    text: text,
    createdAt: testNow,
    attachments: images ?? [photo(1), photo(2)],
    status: status,
    failure: failure,
  );

  group('chọn ảnh', () {
    testWidgets('thư viện: đúng số còn thiếu, gửi được khi chỉ có ảnh', (
      tester,
    ) async {
      final first = photo(1);
      final second = photo(2);
      await openScreen(tester);
      expect(
        tester.getCenter(addButton).dx,
        lessThan(tester.getTopLeft(input).dx),
      );
      expect(canSend(tester), isFalse);
      await add(tester, [first]);
      await add(tester, [second]);
      expect(library.pickLimits, [3, 2]);
      expect(thumb(2), findsOneWidget);

      expect(canSend(tester), isTrue);
      await tester.tap(sendButton);
      await tester.pumpAndSettle();
      expect(outbox.sent, [(sessionId: sessionId, text: '')]);
      expect(outbox.sentAttachments.single, [first, second]);
      expect(thumb(1), findsNothing);
      expect(canSend(tester), isFalse);
    });

    testWidgets('máy ảnh; chữ và ảnh đi chung một tin', (tester) async {
      await openScreen(tester);
      await add(tester, [photo(1)], source: AppStrings.fromCamera);
      expect(library.captureCalls, 1);
      expect(library.pickLimits, isEmpty);
      await tester.enterText(input, 'Phòng đây ạ');
      await tester.pump();
      await tester.tap(sendButton);
      await tester.pumpAndSettle();
      expect(outbox.sent.single.text, 'Phòng đây ạ');
      expect(outbox.sentAttachments.single, hasLength(1));
    });

    testWidgets('đủ 3 thì khoá và nói lý do; bỏ một ảnh thì mở lại', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final images = [photo(1), photo(2), photo(3)];
      await openScreen(tester);
      await add(tester, images);
      expect(addButton, findsNothing);
      expect(
        tester
            .widget<IconButton>(
              find.ancestor(
                of: find.byIcon(Icons.attach_file),
                matching: find.byType(IconButton),
              ),
            )
            .onPressed,
        isNull,
      );
      expect(find.text(AppStrings.attachmentLimitReached), findsOneWidget);
      expect(tester.getSize(thumb(1)).shortestSide, greaterThanOrEqualTo(48));
      expect(find.bySemanticsLabel('Ảnh 3, bỏ'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Ảnh 1, bỏ'));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.attachmentLimitReached), findsNothing);
      expect(addButton, findsOneWidget);
      await tester.tap(sendButton);
      await tester.pumpAndSettle();
      expect(outbox.sentAttachments.single, images.sublist(1));
      semantics.dispose();
    });

    testWidgets('bỏ qua bảng chọn hoặc không chọn ảnh nào: không báo gì', (
      tester,
    ) async {
      await openScreen(tester);
      await tester.tap(addButton);
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.fromLibrary), findsNothing);
      expect(library.pickLimits, isEmpty);

      await add(tester, const []);
      expect(library.pickLimits, [3]);
      expect(thumb(1), findsNothing);
      expect(
        tester.widget<ThreadNotice>(find.byType(ThreadNotice)).text,
        isNull,
      );
    });

    testWidgets('bấm nhanh hai lần chỉ mở một bảng chọn', (tester) async {
      await openScreen(tester);
      // Lần hai tới trước khi bảng chọn kịp che nút.
      final press = tester
          .widget<IconButton>(
            find.ancestor(
              of: find.byIcon(Icons.attach_file),
              matching: find.byType(IconButton),
            ),
          )
          .onPressed!;
      press();
      press();
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.fromLibrary), findsOneWidget);
      await tester.tap(find.text(AppStrings.fromLibrary));
      await tester.pumpAndSettle();
      expect(library.pickLimits, [3]);
      expect(find.text(AppStrings.fromLibrary), findsNothing);
    });

    testWidgets('đang chờ thư viện mà bấm nữa: không mở thêm', (tester) async {
      final slow = _SlowLibrary();
      await openScreen(tester, images: slow);
      await tester.tap(addButton);
      await tester.pumpAndSettle();
      await tester.tap(find.text(AppStrings.fromLibrary));
      await tester.pumpAndSettle();
      await tester.enterText(input, 'Chào');
      await tester.pump();
      expect(find.text(AppStrings.processingImages), findsOneWidget);
      expect(canSend(tester), isFalse);
      expect(addButton, findsNothing);
      await tester.tap(find.byTooltip(AppStrings.processingImages));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.fromLibrary), findsNothing);
      expect(slow.calls, 1);
      slow.result.complete(PickedImages([photo(1)]));
      await tester.pumpAndSettle();
      expect(thumb(1), findsOneWidget);
      expect(find.text(AppStrings.processingImages), findsNothing);
      expect(addButton, findsOneWidget);
      expect(canSend(tester), isTrue);
    });

    testWidgets('không được trả lời thì không có nút thêm ảnh', (tester) async {
      repo.detail = testDetail(userId: colleagueId);
      await openScreen(tester);
      expect(find.byIcon(Icons.attach_file), findsNothing);
    });
  });

  group('lỗi', () {
    for (final (source, title, body, unavailable) in [
      (
        AppStrings.fromLibrary,
        AppStrings.imagePermissionTitle,
        AppStrings.imagePermissionBody,
        AppStrings.libraryUnavailable,
      ),
      (
        AppStrings.fromCamera,
        AppStrings.cameraPermissionTitle,
        AppStrings.cameraPermissionBody,
        AppStrings.cameraUnavailable,
      ),
    ]) {
      testWidgets('$source: chưa cấp quyền, rồi không mở được', (tester) async {
        library.error = const ImagePickException(
          ImagePickError.permissionDenied,
        );
        await openScreen(tester);
        await add(tester, const [], source: source);
        expect(find.text(title), findsOneWidget);
        expect(find.text(body), findsOneWidget);
        await tester.tap(find.text(AppStrings.understood));
        await tester.pumpAndSettle();

        // Lỗi xong vẫn chọn lại được.
        library.error = const ImagePickException(ImagePickError.unavailable);
        await add(tester, const [], source: source);
        expect(find.text(unavailable), findsOneWidget);
      });
    }

    for (final (error, text) in [
      (
        const ImagePickException(ImagePickError.unreadable),
        AppStrings.imagesUnreadable,
      ),
      (StateError('lạ'), AppStrings.libraryUnavailable),
    ]) {
      testWidgets('${error.runtimeType} khi đang xử lý: báo và mở khoá', (
        tester,
      ) async {
        final slow = _SlowLibrary();
        await openScreen(tester, images: slow);
        await tester.enterText(input, 'Chào');
        await tester.tap(addButton);
        await tester.pumpAndSettle();
        await tester.tap(find.text(AppStrings.fromLibrary));
        await tester.pumpAndSettle();
        expect(canSend(tester), isFalse);
        slow.result.completeError(error);
        await tester.pumpAndSettle();
        expect(find.text(text), findsOneWidget);
        expect(find.text(AppStrings.processingImages), findsNothing);
        expect(canSend(tester), isTrue);
        expect(addButton, findsOneWidget);
        await tester.pump(const Duration(seconds: 6));
        expect(find.text(text), findsNothing);
      });
    }

    testWidgets('ảnh bị bỏ: nói số ảnh, giữ ảnh dùng được', (tester) async {
      await openScreen(tester);
      await add(tester, [photo(1)], rejected: 2);
      expect(find.text(AppStrings.imagesRejected(2)), findsOneWidget);
      expect(thumb(1), findsOneWidget);
    });
  });

  group('nháp và đua', () {
    testWidgets('nháp ảnh còn khi rời màn rồi mở lại', (tester) async {
      await openScreen(tester);
      await add(tester, [photo(1), photo(2)]);
      await tester.tap(find.byTooltip(AppStrings.backToList));
      await tester.pumpAndSettle();
      await tester.tap(find.text('danh sách'));
      await tester.pumpAndSettle();
      expect(thumb(2), findsOneWidget);
      expect(canSend(tester), isTrue);
    });

    testWidgets('hết phiên: đúng người thì còn ảnh; đăng xuất thì xoá', (
      tester,
    ) async {
      await openScreen(tester);
      await add(tester, [photo(1)]);
      await tester.tap(find.byTooltip(AppStrings.backToList));
      await tester.pumpAndSettle();
      auth
        ..emit(const SignedOut(SignedOutReason.expired), newEpoch: true)
        ..emit(SignedIn(testUser()), newEpoch: true);
      await tester.tap(find.text('danh sách'));
      await tester.pumpAndSettle();
      expect(thumb(1), findsOneWidget);
      await tester.tap(find.byTooltip(AppStrings.backToList));
      await tester.pumpAndSettle();

      auth
        ..emit(const SignedOut(), newEpoch: true)
        ..emit(SignedIn(testUser()), newEpoch: true);
      await tester.tap(find.text('danh sách'));
      await tester.pumpAndSettle();
      expect(thumb(1), findsNothing);
    });

    for (final fails in [false, true]) {
      testWidgets('rời màn khi đang chọn (${fails ? 'lỗi' : 'có ảnh'}): '
          'bỏ kết quả', (tester) async {
        final slow = _SlowLibrary();
        await openScreen(tester, images: slow);
        await tester.tap(addButton);
        await tester.pumpAndSettle();
        await tester.tap(find.text(AppStrings.fromLibrary));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip(AppStrings.backToList));
        await tester.pumpAndSettle();
        if (fails) {
          slow.result.completeError(
            const ImagePickException(ImagePickError.permissionDenied),
          );
        } else {
          slow.result.complete(PickedImages([photo(1)], rejected: 1));
        }
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.byType(SnackBar), findsNothing);
        await tester.tap(find.text('danh sách'));
        await tester.pumpAndSettle();
        expect(thumb(1), findsNothing);
      });
    }

    testWidgets('đổi phiên khi đang chọn: bỏ kết quả', (tester) async {
      final slow = _SlowLibrary();
      await openScreen(tester, images: slow);
      await tester.tap(addButton);
      await tester.pumpAndSettle();
      await tester.tap(find.text(AppStrings.fromLibrary));
      await tester.pumpAndSettle();
      auth.emit(SignedIn(testUser()), newEpoch: true);
      slow.result.complete(PickedImages([photo(1)]));
      await tester.pumpAndSettle();
      expect(thumb(1), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('mất quyền giữ khi đang chọn: ảnh vào nháp và báo rõ', (
      tester,
    ) async {
      final slow = _SlowLibrary();
      await openScreen(tester, images: slow);
      await tester.tap(addButton);
      await tester.pumpAndSettle();
      await tester.tap(find.text(AppStrings.fromLibrary));
      await tester.pumpAndSettle();
      repo.detail = testDetail(userId: colleagueId);
      await poll(tester);
      slow.result.complete(PickedImages([photo(1)]));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.movedToDraft), findsOneWidget);
      repo.detail = testDetail(userId: myUserId);
      await poll(tester);
      expect(thumb(1), findsOneWidget);
    });

    testWidgets('cả app: hết phiên khi bảng chọn đang mở thì bảng mất', (
      tester,
    ) async {
      await tester.pumpWidget(
        ChatBotMultiApp(
          dependencies: fakeDependencies(
            auth: auth,
            conversations: repo,
            outbox: outbox,
            images: library,
            clock: clock,
          ),
          loginBuilder: (_, _) => const Scaffold(body: Text('đăng nhập')),
          inboxBuilder: (_, _, onOpen) => Scaffold(
            body: TextButton(
              onPressed: () => onOpen(sessionId),
              child: const Text('hộp thư'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('hộp thư'));
      await tester.pumpAndSettle();
      await add(tester, [photo(1)]);
      expect(library.pickLimits, [3]);
      await tester.tap(addButton);
      await tester.pumpAndSettle();
      auth.emit(const SignedOut(SignedOutReason.expired), newEpoch: true);
      await tester.pumpAndSettle();
      expect(find.text('đăng nhập'), findsOneWidget);
      expect(find.text(AppStrings.fromLibrary), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('tin đang chờ', () {
    testWidgets('ảnh lấy từ bộ nhớ, có cacheWidth, không giải mã lại; '
        'không có bong bóng rỗng', (tester) async {
      final semantics = tester.ensureSemantics();
      final images = [photo(1), photo(2)];
      await openScreen(tester);
      outbox.put(message(OutgoingStatus.sending, images: images));
      await tester.pumpAndSettle();

      List<ImageProvider> providers() => [
        for (final image in tester.widgetList<Image>(
          find.descendant(
            of: find.byType(MemoryPhoto),
            matching: find.byType(Image),
          ),
        ))
          image.image,
      ];
      final before = providers();
      expect(before, hasLength(2));
      for (final (index, provider) in before.indexed) {
        final resized = provider as ResizeImage;
        expect(resized.width, isNotNull);
        expect(
          (resized.imageProvider as MemoryImage).bytes,
          same(images[index].bytes),
        );
      }
      expect(find.byType(SelectableText), findsNothing);
      expect(find.text(AppStrings.you), findsOneWidget);
      expect(
        find.bySemanticsLabel(
          '${AppStrings.you}, ${AppStrings.imageCount(2)}, '
          '${AppStrings.sending}',
        ),
        findsOneWidget,
      );

      final keys = [
        for (final provider in before)
          await provider.obtainKey(ImageConfiguration.empty),
      ];
      expect(keys.every((key) => imageCache.statusForKey(key).tracked), isTrue);
      final entries = imageCache.liveImageCount + imageCache.pendingImageCount;
      outbox.put(message(OutgoingStatus.sent, images: images));
      await tester.pumpAndSettle();
      final after = [
        for (final provider in providers())
          await provider.obtainKey(ImageConfiguration.empty),
      ];
      expect(after, keys);
      expect(imageCache.liveImageCount + imageCache.pendingImageCount, entries);
      semantics.dispose();
    });

    testWidgets('bản server thay ảnh trong máy, cũng không có bong bóng rỗng', (
      tester,
    ) async {
      await openScreen(tester);
      outbox.put(message(OutgoingStatus.sent, images: [photo(1)]));
      await tester.pumpAndSettle();
      expect(find.byType(MemoryPhoto), findsOneWidget);
      repo.detail = testDetail(
        userId: myUserId,
        messages: [
          testMessage(
            type: MessageType.agent,
            userId: myUserId,
            text: '',
            clientId: 'client-9',
            attachments: [
              Attachment(
                id: 9,
                filename: 'anh-1.png',
                fileUrl: Uri.parse('https://example.com/a.png'),
                contentType: 'image/png',
                fileSize: 1,
              ),
            ],
          ),
        ],
      );
      await poll(tester);
      expect(find.byType(MemoryPhoto), findsNothing);
      expect(find.byType(AttachmentImage), findsOneWidget);
      expect(find.byType(SelectableText), findsNothing);
      expect(find.text(AppStrings.you), findsOneWidget);
    });
  });

  group('soạn lại và bỏ tin', () {
    testWidgets('bị từ chối: trả cả chữ và ảnh, giữ 3 ảnh đầu và báo', (
      tester,
    ) async {
      final waiting = [photo(1), photo(2)];
      final returned = [photo(3), photo(4)];
      await openScreen(tester);
      await add(tester, waiting);
      await tester.enterText(input, 'Đang gõ');
      outbox.put(
        message(
          OutgoingStatus.notSent,
          text: 'Tin cũ',
          images: returned,
          failure: const ValidationFailure(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(AppStrings.compose));
      await tester.pumpAndSettle();
      expect(draft(tester), 'Đang gõ\nTin cũ');
      expect(find.text(AppStrings.attachmentsTrimmed), findsOneWidget);
      expect(outbox.discarded, ['client-9']);
      await tester.tap(sendButton);
      await tester.pumpAndSettle();
      expect(outbox.sentAttachments.single, [...waiting, returned.first]);
    });

    testWidgets(
      'tin chỉ có ảnh, kênh từ chối: trả ảnh, bấm lại không nhân đôi',
      (tester) async {
        final images = [photo(1), photo(2)];
        await openScreen(tester);
        await tester.enterText(input, 'Đang gõ');
        outbox.put(message(OutgoingStatus.undelivered, images: images));
        await tester.pumpAndSettle();
        for (var i = 0; i < 2; i++) {
          await tester.ensureVisible(find.text(AppStrings.compose));
          await tester.pumpAndSettle();
          await tester.tap(find.text(AppStrings.compose));
          await tester.pumpAndSettle();
        }
        expect(draft(tester), 'Đang gõ');
        expect(thumb(2), findsOneWidget);
        expect(thumb(3), findsNothing);
        expect(find.text(AppStrings.attachmentsTrimmed), findsNothing);
        expect(outbox.discarded, isEmpty);
      },
    );

    Message rejected({String text = '', String? userId = myUserId}) =>
        testMessage(
          type: MessageType.agent,
          userId: userId,
          text: text,
          clientId: 'client-9',
          attributes: const {'delivery_status': 'failed'},
          attachments: [
            Attachment(
              id: 9,
              filename: 'anh-1.png',
              fileUrl: Uri.parse('https://example.com/a.png'),
              contentType: 'image/png',
              fileSize: 1,
            ),
          ],
        );

    testWidgets('bản server, tin chỉ có ảnh: lấy ảnh còn giữ, không nhân đôi', (
      tester,
    ) async {
      final images = [photo(1), photo(2)];
      outbox.keptAttachments['client-9'] = images;
      repo.detail = testDetail(userId: myUserId, messages: [rejected()]);
      await openScreen(tester);
      for (var i = 0; i < 2; i++) {
        await tester.tap(find.text(AppStrings.compose));
        await tester.pumpAndSettle();
      }
      expect(find.text(AppStrings.attachmentsGone), findsNothing);
      await tester.tap(sendButton);
      await tester.pumpAndSettle();
      expect(outbox.sentAttachments.single, images);
    });

    testWidgets('bản server, ảnh không còn: trả chữ và báo', (tester) async {
      repo.detail = testDetail(
        userId: myUserId,
        messages: [rejected(text: 'Tin cũ')],
      );
      await openScreen(tester);
      await tester.tap(find.text(AppStrings.compose));
      await tester.pumpAndSettle();
      expect(draft(tester), 'Tin cũ');
      expect(find.text(AppStrings.attachmentsGone), findsOneWidget);
      expect(thumb(1), findsNothing);
    });

    testWidgets('bản server của đồng nghiệp: không có "Soạn lại"', (
      tester,
    ) async {
      repo.detail = testDetail(
        userId: myUserId,
        messages: [rejected(text: 'Tin cũ', userId: colleagueId)],
      );
      await openScreen(tester);
      expect(find.text(AppStrings.compose), findsNothing);
    });

    testWidgets('báo tạm không che nút của tin cuối', (tester) async {
      await openScreen(tester);
      outbox.put(
        message(OutgoingStatus.notSent, failure: const TimeoutFailure()),
      );
      await tester.pumpAndSettle();
      await add(tester, const [], rejected: 1);
      final notice = find.text(AppStrings.imagesRejected(1));
      expect(notice, findsOneWidget);
      expect(
        tester.getBottomLeft(find.text(AppStrings.resend)).dy,
        lessThanOrEqualTo(tester.getTopLeft(notice).dy),
      );
      await tester.tap(find.text(AppStrings.resend));
      expect(outbox.retried, ['client-9']);
      await tester.tap(find.text(AppStrings.discard));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
    });

    testWidgets('không còn giữ: ảnh vào nháp và báo rõ', (tester) async {
      repo.detail = testDetail(userId: colleagueId);
      await openScreen(tester);
      outbox.put(
        message(OutgoingStatus.notSent, failure: const ForbiddenFailure()),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(AppStrings.compose));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.movedToDraft), findsOneWidget);
      repo.detail = testDetail(userId: myUserId);
      await poll(tester);
      expect(thumb(2), findsOneWidget);
    });

    testWidgets('"Bỏ tin" nêu số ảnh', (tester) async {
      await openScreen(tester);
      outbox.put(
        message(OutgoingStatus.notSent, failure: const TimeoutFailure()),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(AppStrings.discard));
      await tester.pumpAndSettle();
      expect(
        find.text(AppStrings.discardBodyWith([photo(1), photo(2)])),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(FilledButton, AppStrings.discard));
      await tester.pumpAndSettle();
      expect(outbox.discarded, ['client-9']);
      expect(thumb(1), findsNothing);
    });
  });

  for (final (name, theme) in [
    ('sáng', AppTheme.light),
    ('tối', AppTheme.dark),
  ]) {
    for (final (size, keyboard) in [
      (const Size(640, 360), 180.0),
      (const Size(320, 568), 0.0),
      (const Size(320, 568), 250.0),
    ]) {
      testWidgets('3 ảnh, chữ 200%, ${size.width}x${size.height}, '
          'phím $keyboard, nền $name', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        await openScreen(tester, theme: theme);
        await tester.tap(addButton);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        library.next = PickedImages([
          photo(1),
          photo(2),
          photo(3),
        ], rejected: 1);
        await tester.ensureVisible(find.text(AppStrings.fromLibrary));
        await tester.tap(find.text(AppStrings.fromLibrary));
        await tester.pumpAndSettle();
        outbox.put(
          message(OutgoingStatus.notSent, failure: const NetworkFailure()),
        );
        await tester.pumpAndSettle();

        if (keyboard > 0) {
          await tester.showKeyboard(input);
          tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
        }
        await tester.enterText(input, 'Một câu trả lời khá dài\n' * 5);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // Báo tạm đang hiện cũng không tràn.
        expect(find.text(AppStrings.imagesRejected(1)), findsOneWidget);
        final bottom = size.height - keyboard;
        final field = tester.getRect(input);
        // Đủ một dòng chữ 200% và nằm trọn trên bàn phím.
        expect(field.height, greaterThanOrEqualTo(46));
        expect(field.width, greaterThanOrEqualTo(120));
        expect(field.bottom, lessThanOrEqualTo(bottom));
        expect(sendButton.hitTestable(), findsOneWidget);
        expect(fullButton.hitTestable(), findsOneWidget);
        expect(thumb(1).hitTestable(), findsOneWidget);
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

        // Mọi ảnh đều cuộn tới và bỏ được.
        await tester.ensureVisible(thumb(3));
        await tester.pumpAndSettle();
        await tester.tap(thumb(3));
        await tester.pumpAndSettle();
        expect(thumb(3), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final scale in [.85, 1.0, 2.0]) {
    testWidgets('ô chữ cao tối thiểu 48 ở cỡ chữ $scale', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await openScreen(tester);
      expect(tester.getSize(input).height, greaterThanOrEqualTo(48));
    });
  }

  testWidgets('hướng dẫn cấp quyền không tràn ở 320x568, chữ 200%', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    library.error = const ImagePickException(ImagePickError.permissionDenied);
    await openScreen(tester);
    await add(tester, const []);
    expect(find.text(AppStrings.imagePermissionBody), findsOneWidget);
    expect(find.text(AppStrings.understood).hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
