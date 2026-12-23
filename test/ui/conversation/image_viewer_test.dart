import 'package:chatbot_mutiple_mobile/app/strings.dart';
import 'package:chatbot_mutiple_mobile/app/theme.dart';
import 'package:chatbot_mutiple_mobile/models/conversation.dart';
import 'package:chatbot_mutiple_mobile/models/message.dart';
import 'package:chatbot_mutiple_mobile/ui/conversation/conversation_view_model.dart';
import 'package:chatbot_mutiple_mobile/ui/conversation/message_attachments.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_clock.dart';
import '../../support/fakes.dart';
import '../../support/fixtures.dart';

void main() {
  Attachment photo(String signature) => Attachment(
    id: 9,
    filename: 'anh.jpg',
    fileUrl: Uri.parse('https://example.com/a.jpg?s=$signature'),
    contentType: 'image/jpeg',
    fileSize: 1234,
  );
  ConversationDetail withPhoto(String signature) => testDetail(
    messages: [
      testMessage(attachments: [photo(signature)]),
    ],
  );

  testWidgets('ảnh toàn màn: mở bằng link mới nhất, lỗi thì thử lại', (
    tester,
  ) async {
    final repo = FakeConversationRepository(withPhoto('1'));
    final clock = FakeClock();
    final vm = ConversationViewModel(
      sessionId: sessionId,
      auth: FakeAuthRepository.signedIn(),
      conversations: repo,
      outbox: FakeOutbox(),
      clock: clock,
    )..start();
    addTearDown(vm.dispose);
    await FakeClock.flush();
    repo.detail = withPhoto('2');
    await clock.elapse(ConversationViewModel.pollInterval);
    expect(vm.image(photo('')).url, photo('1').fileUrl, reason: 'ảnh nhỏ');

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: ImageViewer(attachment: photo('1'), viewModel: vm),
      ),
    );
    await tester.pumpAndSettle();
    String shown() =>
        (tester.widget<Image>(find.byType(Image)).image as NetworkImage).url;
    expect(shown(), endsWith('s=2'));

    // Lượt poll không làm ảnh đang xem tải lại.
    repo.detail = withPhoto('3');
    await clock.elapse(ConversationViewModel.pollInterval);
    await tester.pumpAndSettle();
    expect(shown(), endsWith('s=2'));

    // Test không có mạng: ảnh luôn lỗi.
    expect(find.text(AppStrings.imageLoadFailed), findsOneWidget);
    await tester.tap(find.text(AppStrings.retry));
    await tester.pumpAndSettle();
    expect(shown(), endsWith('s=3'));
  });
}
