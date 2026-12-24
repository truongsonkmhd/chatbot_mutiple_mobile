import 'dart:async';

import 'package:chatbot_mutiple_mobile/app/strings.dart';
import 'package:chatbot_mutiple_mobile/app/theme.dart';
import 'package:chatbot_mutiple_mobile/core/failure.dart';
import 'package:chatbot_mutiple_mobile/models/conversation.dart';
import 'package:chatbot_mutiple_mobile/models/message.dart';
import 'package:chatbot_mutiple_mobile/models/outgoing_message.dart';
import 'package:chatbot_mutiple_mobile/ui/conversation/composer.dart';
import 'package:chatbot_mutiple_mobile/ui/conversation/conversation_screen.dart';
import 'package:chatbot_mutiple_mobile/ui/conversation/conversation_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_clock.dart';
import '../../support/fakes.dart';
import '../../support/fixtures.dart';

const _noAi = ConversationAgent(
  id: agentId,
  name: 'Bot',
  aiRepliesEnabled: false,
);

/// Tin 0, Tin 1...; mỗi phút một tin.
List<Message> messages(int count, {int from = 0}) => [
  for (var i = from; i < from + count; i++)
    testMessage(
      id: i,
      text: 'Tin $i',
      createdAt: DateTime.utc(2026, 1, 1, 2).add(Duration(seconds: i)),
    ),
];

OutgoingMessage outgoing(
  OutgoingStatus status, {
  AppFailure? failure,
  Message? serverMessage,
}) => OutgoingMessage(
  clientId: 'client-9',
  sessionId: sessionId,
  text: 'Tin vừa gửi',
  createdAt: testNow,
  status: status,
  failure: failure,
  serverMessage: serverMessage,
);

void main() {
  late FakeAuthRepository auth;
  late FakeConversationRepository repo;
  late FakeOutbox outbox;
  late FakeClock clock;

  setUp(() {
    auth = FakeAuthRepository.signedIn();
    repo = FakeConversationRepository(testDetail(userId: myUserId));
    outbox = FakeOutbox();
    clock = FakeClock();
  });

  Future<void> openScreen(WidgetTester tester, {ThemeData? theme}) async {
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
                    images: FakeImageLibrary(),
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

  final list = find.byType(CustomScrollView);
  final input = find.byType(TextField);
  final sendButton = find.byTooltip(AppStrings.send);
  final downButton = find.byIcon(Icons.arrow_downward);

  ScrollPosition position(WidgetTester tester) =>
      tester.widget<CustomScrollView>(list).controller!.position;
  String draft(WidgetTester tester) =>
      tester.widget<TextField>(input).controller!.text;

  group('nội dung', () {
    testWidgets('đủ loại tin, ghi chú và thẻ chuyển giao', (tester) async {
      tester.view.physicalSize = const Size(500, 2600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final file = Attachment(
        id: 3,
        filename: 'bao-gia.pdf',
        fileUrl: Uri.parse('https://example.com/b.pdf'),
        contentType: 'application/pdf',
        fileSize: 1258291,
      );
      repo.detail = testDetail(
        userId: myUserId,
        transferReason: 'FRUSTRATED',
        transferDescription: 'Khách cần gấp',
        notes: [testNote()],
        messages: [
          testMessage(id: 1, text: 'Hỏi giá'),
          testMessage(
            id: 2,
            type: MessageType.bot,
            text: 'Dạ có',
            agentName: 'Mây',
          ),
          testMessage(
            id: 3,
            type: MessageType.product,
            text: null,
            products: const [ProductLine(title: 'Áo', price: '100k')],
          ),
          testMessage(
            id: 4,
            type: MessageType.agent,
            userId: myUserId,
            text: 'Của mình',
            channelStatus: ChannelStatus.read,
          ),
          testMessage(
            id: 5,
            type: MessageType.agent,
            userId: colleagueId,
            userName: 'Nhân Viên B',
            text: 'Của B',
          ),
          testMessage(
            id: 6,
            type: MessageType.agent,
            text: 'Từ máy',
            attributes: const {'source': 'phone'},
          ),
          testMessage(id: 7, type: MessageType.system, text: 'Đã chuyển'),
          testMessage(id: 8, type: MessageType.unknown, text: null),
          testMessage(id: 9, text: null, attachments: [file]),
          testMessage(
            id: 10,
            text: null,
            attributes: const {'zalo_media': true},
          ),
        ],
      );
      await openScreen(tester);

      for (final text in [
        AppStrings.today,
        'Hỏi giá',
        AppStrings.aiMessageLabel('Mây'),
        AppStrings.aiMessageLabel('Bot'),
        'Áo · 100k',
        'Nhân Viên B',
        AppStrings.yourTeam,
        'Đã chuyển',
        AppStrings.messageUnsupported,
        'bao-gia.pdf (1,2 MB)',
        AppStrings.zaloMediaMissing,
        'Khách quen',
        '${AppStrings.internalNote} · Nhân Viên B',
        AppStrings.handoverTitle,
        AppStrings.transferReason('FRUSTRATED'),
        'Khách cần gấp',
      ]) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      expect(find.textContaining(AppStrings.statusRead), findsOneWidget);
      // Tin của mình không cần nhãn trên màn, trình đọc màn hình vẫn đọc.
      expect(find.text(AppStrings.you), findsNothing);
      expect(
        find.bySemanticsLabel(RegExp('^${AppStrings.you}\\b')),
        findsWidgets,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('chưa có tin nào', (tester) async {
      await openScreen(tester);
      expect(find.text(AppStrings.conversationEmpty), findsOneWidget);
    });

    testWidgets('ảnh: không gửi header, lỗi thì tải lại lấy link mới', (
      tester,
    ) async {
      ConversationDetail withPhoto(String signature) => testDetail(
        messages: [
          testMessage(
            text: null,
            attachments: [
              Attachment(
                id: 9,
                filename: 'anh.jpg',
                fileUrl: Uri.parse('https://example.com/a.jpg?s=$signature'),
                contentType: 'image/jpeg',
                fileSize: 1234,
              ),
            ],
          ),
        ],
      );
      NetworkImage shown() {
        final provider = tester.widget<Image>(find.byType(Image)).image;
        return (provider as ResizeImage).imageProvider as NetworkImage;
      }

      repo.detail = withPhoto('1');
      await openScreen(tester);
      expect(shown().url, endsWith('s=1'));
      expect(shown().headers, isNull);

      repo.detail = withPhoto('2');
      await poll(tester);
      expect(shown().url, endsWith('s=1'));

      // Test không có mạng: mọi ảnh đều lỗi.
      expect(find.text(AppStrings.imageLoadFailed), findsOneWidget);
      await tester.tap(find.text(AppStrings.retry));
      await tester.pumpAndSettle();
      expect(shown().url, endsWith('s=2'));
    });

    testWidgets('mỗi bong bóng đọc gọn người gửi, nội dung, trạng thái', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final message = testMessage(
        type: MessageType.agent,
        userId: myUserId,
        text: 'Chào bạn',
        channelStatus: ChannelStatus.delivered,
      );
      repo.detail = testDetail(userId: myUserId, messages: [message]);
      await openScreen(tester);
      final time = AppStrings.clockTime(message.createdAt);
      expect(
        find.bySemanticsLabel(
          'Bạn, Chào bạn, $time · ${AppStrings.statusDelivered}',
        ),
        findsOneWidget,
      );
      semantics.dispose();
    });
  });

  group('tải', () {
    for (final failure in const <AppFailure>[
      ForbiddenFailure(),
      NotFoundFailure(),
    ]) {
      testWidgets('${failure.runtimeType} khi mở: về danh sách', (
        tester,
      ) async {
        repo.onFetch = (_) async => throw failure;
        await openScreen(tester);
        expect(find.text(AppStrings.conversationGone), findsOneWidget);
        expect(find.text(AppStrings.retry), findsNothing);
        await tester.tap(find.text(AppStrings.toList));
        await tester.pumpAndSettle();
        expect(find.byType(ConversationScreen), findsNothing);
      });
    }

    testWidgets('mất mạng khi mở: thử lại được', (tester) async {
      repo.onFetch = (_) async => throw const NetworkFailure();
      await openScreen(tester);
      expect(find.text(AppStrings.conversationLoadFailed), findsOneWidget);
      repo.onFetch = (_) async => repo.detail;
      await tester.tap(find.text(AppStrings.retry));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.conversationEmpty), findsOneWidget);
    });

    testWidgets('mất mạng khi đang xem: giữ tin, báo giờ, vẫn soạn được', (
      tester,
    ) async {
      repo.detail = testDetail(userId: myUserId, messages: messages(1));
      await openScreen(tester);
      repo.onFetch = (_) async => throw const NetworkFailure();
      await poll(tester);
      expect(find.text('Tin 0'), findsOneWidget);
      expect(find.text(AppStrings.offlineSince(testNow)), findsOneWidget);
      expect(input, findsOneWidget);

      repo.onFetch = (_) async => repo.detail;
      await poll(tester);
      expect(find.text(AppStrings.offlineSince(testNow)), findsNothing);
    });

    testWidgets('rời màn thì ngừng poll', (tester) async {
      await openScreen(tester);
      await tester.tap(find.byTooltip(AppStrings.backToList));
      await tester.pumpAndSettle();
      await clock.elapse(const Duration(minutes: 1));
      expect(repo.calls, hasLength(1));
      expect(clock.activeTimers, 0);
    });
  });

  group('cuộn', () {
    testWidgets('mở ra ở tin mới nhất và tự theo tin mới', (tester) async {
      repo.detail = testDetail(messages: messages(60));
      await openScreen(tester);
      expect(find.text('Tin 59').hitTestable(), findsOneWidget);
      expect(downButton, findsNothing);

      repo.detail = testDetail(messages: messages(65));
      await poll(tester);
      expect(find.text('Tin 64').hitTestable(), findsOneWidget);
      expect(position(tester).extentAfter, 0);
    });

    testWidgets('đang đọc tin cũ: thêm 2 tin, dòng đang đọc không dịch', (
      tester,
    ) async {
      repo.detail = testDetail(messages: messages(60));
      await openScreen(tester);
      await tester.drag(list, const Offset(0, 1500));
      await tester.pumpAndSettle();
      // Dòng nằm giữa màn hình lúc này.
      final reading = [
        for (var i = 0; i < 60; i++)
          if (find.text('Tin $i').hitTestable().evaluate().isNotEmpty) 'Tin $i',
      ].first;
      expect(reading, isNot('Tin 59'));
      final before = tester.getTopLeft(find.text(reading));

      repo.detail = testDetail(messages: messages(62));
      await poll(tester);
      expect(tester.getTopLeft(find.text(reading)), before);
      expect(find.byTooltip(AppStrings.scrollToLatest(2)), findsOneWidget);
      expect(find.text('2'), findsOneWidget);

      // Thêm lần nữa: vẫn đứng yên, đếm dồn.
      repo.detail = testDetail(messages: messages(63));
      await poll(tester);
      expect(tester.getTopLeft(find.text(reading)), before);
      expect(find.byTooltip(AppStrings.scrollToLatest(3)), findsOneWidget);

      await tester.tap(downButton);
      await tester.pumpAndSettle();
      expect(find.text('Tin 62').hitTestable(), findsOneWidget);
      expect(downButton, findsNothing);
    });

    testWidgets('đang ở tin cũ mà mình gửi thì xuống cuối', (tester) async {
      repo.detail = testDetail(userId: myUserId, messages: messages(60));
      await openScreen(tester);
      await tester.drag(list, const Offset(0, 1500));
      await tester.pumpAndSettle();
      await tester.enterText(input, 'Chào bạn');
      await tester.pump();
      await tester.tap(sendButton);
      await tester.pumpAndSettle();
      expect(find.text('Chào bạn').hitTestable(), findsOneWidget);
      expect(find.text(AppStrings.sending), findsOneWidget);
    });

    testWidgets('tin đang gửi thành đã lưu: giữ nguyên khoá', (tester) async {
      repo.detail = testDetail(userId: myUserId, messages: messages(2));
      await openScreen(tester);
      outbox.put(outgoing(OutgoingStatus.sending));
      await tester.pumpAndSettle();
      const key = ValueKey('cclient-9');
      expect(find.byKey(key), findsOneWidget);
      repo.detail = testDetail(
        userId: myUserId,
        messages: [
          ...messages(2),
          testMessage(
            id: 200,
            text: 'Tin vừa gửi',
            type: MessageType.agent,
            userId: myUserId,
            clientId: 'client-9',
          ),
        ],
      );
      await poll(tester);
      expect(find.byKey(key), findsOneWidget);
      expect(find.text('Tin vừa gửi'), findsOneWidget);
      expect(outbox.messagesFor(sessionId), isEmpty);
    });
  });

  group('gửi', () {
    testWidgets('nút mờ khi rỗng; bấm đúp chỉ gửi một tin', (tester) async {
      await openScreen(tester);
      IconButton button() => tester.widget<IconButton>(
        find.ancestor(
          of: find.byIcon(Icons.send),
          matching: find.byType(IconButton),
        ),
      );
      expect(button().onPressed, isNull);
      await tester.enterText(input, ' Chào ');
      await tester.pump();
      await tester.tap(sendButton);
      await tester.tap(sendButton);
      await tester.pumpAndSettle();
      expect(outbox.sent, [(sessionId: sessionId, text: 'Chào')]);
      expect(draft(tester), '');
    });

    testWidgets('Ctrl+Enter gửi; quá 20.000 ký tự thì khoá và hiện số', (
      tester,
    ) async {
      await openScreen(tester);
      await tester.enterText(input, 'Chào');
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(outbox.sent, hasLength(1));

      await tester.enterText(input, 'a' * 20001);
      await tester.pump();
      expect(find.text('20001/20000'), findsOneWidget);
      await tester.tap(sendButton);
      expect(outbox.sent, hasLength(1));
    });

    testWidgets('mất mạng: "Chưa gửi", "Gửi lại" giữ client_id', (
      tester,
    ) async {
      await openScreen(tester);
      outbox.put(
        outgoing(OutgoingStatus.notSent, failure: const TimeoutFailure()),
      );
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.notSent), findsOneWidget);
      expect(find.text(AppStrings.compose), findsNothing);
      await tester.tap(find.text(AppStrings.resend));
      expect(outbox.retried, ['client-9']);
      expect(outbox.sent, isEmpty);
    });

    testWidgets('422: chỉ có "Soạn lại", nối sau nháp đang có', (tester) async {
      await openScreen(tester);
      await tester.enterText(input, 'Đang gõ');
      outbox.put(
        outgoing(OutgoingStatus.notSent, failure: const ValidationFailure()),
      );
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.errorMessageRejected), findsOneWidget);
      expect(find.text(AppStrings.resend), findsNothing);
      await tester.tap(find.text(AppStrings.compose));
      await tester.pumpAndSettle();
      expect(draft(tester), 'Đang gõ\nTin vừa gửi');
      expect(outbox.discarded, ['client-9']);
    });

    testWidgets('từng không rõ kết quả rồi bị từ chối: không cho soạn lại', (
      tester,
    ) async {
      await openScreen(tester);
      outbox.put(
        OutgoingMessage(
          clientId: 'client-9',
          sessionId: sessionId,
          text: 'Tin vừa gửi',
          createdAt: testNow,
          status: OutgoingStatus.notSent,
          failure: const ForbiddenFailure(),
          maybeDelivered: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.compose), findsNothing);
      expect(find.text(AppStrings.discard), findsOneWidget);
    });

    testWidgets('kết quả không rõ: "Bỏ tin" hỏi lại, không đưa chữ về nháp', (
      tester,
    ) async {
      await openScreen(tester);
      outbox.put(
        outgoing(OutgoingStatus.notSent, failure: const ServerFailure(500)),
      );
      await tester.pumpAndSettle();
      Future<void> answer(String button) async {
        await tester.tap(find.text(AppStrings.discard));
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text(button),
          ),
        );
        await tester.pumpAndSettle();
      }

      await answer(AppStrings.cancel);
      expect(outbox.discarded, isEmpty);
      await answer(AppStrings.discard);
      expect(outbox.discarded, ['client-9']);
      expect(draft(tester), '');
    });

    testWidgets('gửi xong trong lúc đang hỏi "Bỏ tin": giữ tin', (
      tester,
    ) async {
      await openScreen(tester);
      outbox.put(
        outgoing(OutgoingStatus.notSent, failure: const NetworkFailure()),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(AppStrings.discard));
      await tester.pumpAndSettle();
      outbox.put(outgoing(OutgoingStatus.sent));
      await tester.tap(find.widgetWithText(FilledButton, AppStrings.discard));
      await tester.pumpAndSettle();
      expect(outbox.discarded, isEmpty);
    });

    for (final failure in const <AppFailure>[
      ForbiddenFailure(),
      ConflictFailure(),
    ]) {
      testWidgets('${failure.runtimeType}: lấy lại chữ được cả khi không giữ', (
        tester,
      ) async {
        repo.detail = testDetail(userId: colleagueId);
        await openScreen(tester);
        outbox.put(outgoing(OutgoingStatus.notSent, failure: failure));
        await tester.pumpAndSettle();
        expect(find.text(AppStrings.resend), findsNothing);
        expect(find.text(AppStrings.discard), findsNothing);
        await tester.tap(find.text(AppStrings.compose));
        await tester.pumpAndSettle();
        expect(outbox.discarded, ['client-9']);
        expect(find.text(AppStrings.movedToDraft), findsOneWidget);

        repo.detail = testDetail(userId: myUserId);
        await poll(tester);
        expect(draft(tester), 'Tin vừa gửi');
      });
    }

    testWidgets('kênh từ chối: "Không gửi được" kèm lý do, chỉ "Soạn lại"', (
      tester,
    ) async {
      const refused = {
        'delivery_status': 'failed',
        'delivery_advice': {'reason': 'Khách đã chặn', 'fix': 'Gọi điện'},
      };
      repo.detail = testDetail(
        userId: myUserId,
        messages: [
          testMessage(
            text: 'Tin cũ',
            type: MessageType.agent,
            userId: myUserId,
            attributes: refused,
          ),
        ],
      );
      await openScreen(tester);
      expect(find.text(AppStrings.notDelivered), findsOneWidget);
      expect(find.text('Khách đã chặn'), findsOneWidget);
      expect(find.text('Gọi điện'), findsOneWidget);
      expect(find.text(AppStrings.resend), findsNothing);
      await tester.tap(find.text(AppStrings.compose));
      await tester.pumpAndSettle();
      expect(draft(tester), 'Tin cũ');
      expect(outbox.discarded, isEmpty);

      outbox.put(
        outgoing(
          OutgoingStatus.undelivered,
          serverMessage: testMessage(
            attributes: const {'delivery_blocked': true},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.deliveryBlocked), findsOneWidget);
    });

    testWidgets('mất quyền giữ khi đang soạn: ẩn ô, báo, giữ nháp', (
      tester,
    ) async {
      await openScreen(tester);
      await tester.enterText(input, 'Đang soạn dở');
      repo.detail = testDetail(userId: colleagueId, userName: 'Nhân Viên B');
      outbox.put(
        outgoing(OutgoingStatus.notSent, failure: const ForbiddenFailure()),
      );
      await tester.pumpAndSettle();
      expect(input, findsNothing);
      // Một ở thanh báo, một ở tin chưa gửi.
      expect(find.text(AppStrings.errorNotHolder), findsNWidgets(2));
      expect(find.text(AppStrings.resend), findsNothing);
      expect(
        find.text(AppStrings.bannerColleague('Nhân Viên B')),
        findsOneWidget,
      );

      repo.detail = testDetail(userId: myUserId);
      await poll(tester);
      expect(draft(tester), 'Đang soạn dở');
      expect(find.text(AppStrings.resend), findsOneWidget);
    });

    testWidgets('nháp còn khi rời màn rồi mở lại', (tester) async {
      await openScreen(tester);
      await tester.enterText(input, 'Nháp');
      await tester.tap(find.byTooltip(AppStrings.backToList));
      await tester.pumpAndSettle();
      await tester.tap(find.text('danh sách'));
      await tester.pumpAndSettle();
      expect(draft(tester), 'Nháp');
    });
  });

  group('thao tác', () {
    Future<void> confirm(WidgetTester tester, String button) async {
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text(button),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    testWidgets('tiếp nhận: hỏi lại, khoá nút khi chờ, rồi có ô soạn', (
      tester,
    ) async {
      repo.detail = testDetail();
      await openScreen(tester);
      await tester.tap(find.text(AppStrings.takeOver));
      await tester.pumpAndSettle();
      expect(
        find.text(
          AppStrings.takeOverBody(
            agent: 'Bot',
            name: 'Khách B',
            fromAi: true,
            canHandBack: true,
          ),
        ),
        findsOneWidget,
      );
      await confirm(tester, AppStrings.cancel);
      expect(repo.calls, isNot(contains('takeOver')));

      final response = Completer<ConversationDetail>();
      repo.onTakeOver = (_) => response.future;
      await tester.tap(find.text(AppStrings.takeOver));
      await tester.pumpAndSettle();
      await confirm(tester, AppStrings.takeOver);
      final button = find.widgetWithText(FilledButton, AppStrings.takeOver);
      expect(tester.widget<FilledButton>(button).onPressed, isNull);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      response.complete(testDetail(userId: myUserId));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.takenOver), findsOneWidget);
      expect(input, findsOneWidget);
    });

    testWidgets('tiếp nhận 409: đồng nghiệp nhanh tay hơn', (tester) async {
      repo.detail = testDetail();
      await openScreen(tester);
      repo.detail = testDetail(userId: colleagueId, userName: 'Nhân Viên B');
      repo.onTakeOver = (_) async => throw const ConflictFailure('taken');
      await tester.tap(find.text(AppStrings.takeOver));
      await tester.pumpAndSettle();
      await confirm(tester, AppStrings.takeOver);
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.errorTaken), findsOneWidget);
      expect(
        find.text(AppStrings.bannerColleague('Nhân Viên B')),
        findsOneWidget,
      );
      expect(find.text(AppStrings.takeOver), findsNothing);
      expect(input, findsNothing);
    });

    testWidgets('đóng: hỏi lại, xong về danh sách và báo ở đó', (tester) async {
      await openScreen(tester);
      repo.onClose = (_) async => testDetail(status: ConversationStatus.closed);
      await tester.tap(find.text(AppStrings.close));
      await tester.pumpAndSettle();
      await confirm(tester, AppStrings.closeConversation);
      await tester.pumpAndSettle();
      expect(find.byType(ConversationScreen), findsNothing);
      expect(find.text(AppStrings.closed), findsOneWidget);
      expect(repo.lastRequestRating, isTrue);
    });

    testWidgets('đóng lỗi: ở lại, báo, tải lại', (tester) async {
      await openScreen(tester);
      repo.onClose = (_) async => throw const NetworkFailure();
      await tester.tap(find.text(AppStrings.close));
      await tester.pumpAndSettle();
      await confirm(tester, AppStrings.closeConversation);
      await tester.pumpAndSettle();
      expect(find.byType(ConversationScreen), findsOneWidget);
      expect(find.text(AppStrings.errorCloseFailed), findsOneWidget);
      expect(repo.calls, ['fetch', 'close', 'fetch']);
    });

    testWidgets('rời màn khi đang đóng: vẫn báo kết quả', (tester) async {
      await openScreen(tester);
      final response = Completer<ConversationDetail>();
      repo.onClose = (_) => response.future;
      await tester.tap(find.text(AppStrings.close));
      await tester.pumpAndSettle();
      await confirm(tester, AppStrings.closeConversation);
      await tester.tap(find.byTooltip(AppStrings.backToList));
      await tester.pumpAndSettle();
      response.completeError(const NetworkFailure());
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.errorCloseFailed), findsOneWidget);
      expect(find.text('danh sách'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    for (final status in [OutgoingStatus.sending, OutgoingStatus.notSent]) {
      testWidgets('còn tin ${status.name}: chặn Đóng và Trả lại AI', (
        tester,
      ) async {
        await openScreen(tester);
        outbox.put(outgoing(status));
        await tester.pumpAndSettle();
        for (final button in [AppStrings.close, AppStrings.release]) {
          await tester.tap(find.text(button));
          await tester.pumpAndSettle();
          expect(find.byType(AlertDialog), findsNothing);
          expect(find.text(AppStrings.errorUnsent(1)), findsOneWidget);
        }
        expect(
          repo.calls,
          isNot(anyOf(contains('close'), contains('release'))),
        );

        outbox.put(outgoing(OutgoingStatus.sent));
        await tester.pumpAndSettle();
        await tester.tap(find.text(AppStrings.release));
        await tester.pumpAndSettle();
        expect(repo.calls, contains('release'));
      });
    }

    testWidgets('trả lại AI và mở lại: làm ngay, không hỏi', (tester) async {
      await openScreen(tester);
      repo.onRelease = (_) async =>
          testDetail(status: ConversationStatus.closed);
      await tester.tap(find.text(AppStrings.release));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.released('Bot')), findsOneWidget);

      repo.onReopen = (_) async => testDetail(userId: myUserId);
      await tester.tap(find.text(AppStrings.reopen));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.reopened), findsOneWidget);
      expect(input, findsOneWidget);
    });
  });

  group('nút theo trạng thái và quyền', () {
    final states = <String, (ConversationDetail, String)>{
      'AI': (testDetail(), AppStrings.bannerAi('Bot')),
      'chờ': (
        testDetail(
          status: ConversationStatus.transferred,
          handedOverAt: testNow.subtract(const Duration(minutes: 6)),
        ),
        'Khách B đã chờ 6 phút. ${AppStrings.bannerHandedOver('Bot')}',
      ),
      'chờ, AI tắt': (
        testDetail(
          agent: _noAi,
          updatedAt: testNow.subtract(const Duration(minutes: 6)),
        ),
        'Khách B đã chờ 6 phút. ${AppStrings.bannerNobody}',
      ),
      'AI dừng': (
        testDetail(aiPausedUntil: DateTime.utc(9999)),
        '${AppStrings.bannerTeamAnswering('web')} '
            '${AppStrings.bannerPausedNoEnd('Bot')}',
      ),
      'mình giữ': (
        testDetail(userId: myUserId),
        AppStrings.bannerPausedWhileYou('Bot'),
      ),
      'mình giữ, AI tắt': (
        testDetail(userId: myUserId, agent: _noAi),
        AppStrings.bannerYou,
      ),
      'người khác': (
        testDetail(userId: colleagueId, userName: 'B'),
        AppStrings.bannerColleague('B'),
      ),
      'đã đóng': (
        testDetail(status: ConversationStatus.closed),
        AppStrings.bannerClosed,
      ),
      'Zalo cá nhân': (
        testDetail(channel: 'zalo_personal'),
        AppStrings.bannerAi('Bot'),
      ),
    };
    // T tiếp nhận, L trả lại trên banner, l trả lại trong menu,
    // S ô soạn, Đ đóng, M mở lại.
    const expected = {
      'AI': ('', 'T', 'T'),
      'chờ': ('', 'Tl', 'Tl'),
      'chờ, AI tắt': ('', 'T', 'T'),
      'AI dừng': ('', 'TL', 'TL'),
      'mình giữ': ('', 'LSĐ', 'LSĐ'),
      'mình giữ, AI tắt': ('', 'SĐ', 'SĐ'),
      'người khác': ('', '', 'l'),
      'đã đóng': ('', 'M', 'M'),
      'Zalo cá nhân': ('', '', ''),
    };

    for (final MapEntry(key: name, value: (detail, banner)) in states.entries) {
      final (view, assigned, all) = expected[name]!;
      for (final (role, permissions, buttons) in [
        ('chỉ xem', viewOnly, view),
        ('được giao', manageAssigned, assigned),
        ('tất cả', manageAll, all),
      ]) {
        testWidgets('$name × $role', (tester) async {
          auth = FakeAuthRepository.signedIn(permissions: permissions);
          repo.detail = detail;
          await openScreen(tester);

          final limit = detail.isReadOnlyChannel
              ? AppStrings.bannerZaloPersonal
              : permissions == viewOnly
              ? AppStrings.bannerViewOnly
              : null;
          expect(
            find.text(limit == null ? banner : '$banner\n$limit'),
            findsOneWidget,
          );
          final onScreen = [
            if (find.text(AppStrings.takeOver).evaluate().isNotEmpty) 'T',
            if (find.text(AppStrings.release).evaluate().isNotEmpty) 'L',
          ];
          final composer = find.byType(Composer).evaluate().isNotEmpty;
          final close = find.text(AppStrings.close).evaluate().isNotEmpty;
          final reopen = find.text(AppStrings.reopen).evaluate().isNotEmpty;
          await tester.tap(find.byTooltip(AppStrings.moreActions));
          await tester.pumpAndSettle();
          expect(find.text(AppStrings.refreshConversation), findsOneWidget);
          final inMenu =
              !onScreen.contains('L') &&
              find.text(AppStrings.release).evaluate().isNotEmpty;
          expect(
            [
              ...onScreen,
              if (inMenu) 'l',
              if (composer) 'S',
              if (close) 'Đ',
              if (reopen) 'M',
            ].join(),
            buttons,
          );
        });
      }
    }
  });

  for (final (name, theme) in [
    ('sáng', AppTheme.light),
    ('tối', AppTheme.dark),
  ]) {
    testWidgets('chữ 200% ở 360x640 có bàn phím, nền $name: không tràn', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      repo.detail = testDetail(
        userId: myUserId,
        customer: const Customer(
          id: customerId,
          fullName: 'Nguyễn Trần Hoàng Phương Thảo Vy',
        ),
        channelPageName: 'Trang bán hàng chính thức miền Bắc',
        transferReason: 'KNOWLEDGE_GAP',
        notes: [testNote()],
        messages: [
          ...messages(5),
          testMessage(
            id: 50,
            text: null,
            attachments: [
              Attachment(
                id: 9,
                filename: 'anh.jpg',
                fileUrl: Uri.parse('https://example.com/a.jpg'),
                contentType: 'image/jpeg',
                fileSize: 1,
              ),
            ],
          ),
          testMessage(id: 51, type: MessageType.unknown, text: null),
          testMessage(
            id: 52,
            type: MessageType.agent,
            userId: myUserId,
            text: 'Tin bị từ chối',
            attributes: const {'delivery_status': 'failed'},
          ),
        ],
      );
      await openScreen(tester, theme: theme);
      outbox.put(
        outgoing(OutgoingStatus.notSent, failure: const NetworkFailure()),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

      await tester.showKeyboard(input);
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      await tester.enterText(input, 'Một câu trả lời khá dài\n' * 5);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(sendButton.hitTestable(), findsOneWidget);
      expect(tester.getBottomRight(input).dy, lessThanOrEqualTo(360));
      expect(tester.getSize(list).height, greaterThan(40));
      expect(position(tester).extentAfter, 0);

      // Cuộn hết cả hội thoại để vẽ mọi loại tin.
      for (var i = 0; i < 12; i++) {
        await tester.drag(list, const Offset(0, 60));
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(AppStrings.moreActions));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.closeConversation), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
