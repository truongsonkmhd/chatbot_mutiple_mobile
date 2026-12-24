/// F012 trên app thật: hội thoại 3000 tin.
library;

import 'package:chatbot_mutiple_mobile/ui/conversation/conversation_view_model.dart';
import 'package:chatbot_mutiple_mobile/ui/conversation/message_bubble.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/qa_server.dart';

const _count = 3000;

void main() {
  setUpAll(loadRealFont);

  /// Số lượt đọc chi tiết; mỗi lượt link ảnh ký một kiểu khác.
  late int reads;

  Future<QaApp> opened(WidgetTester tester) async {
    final app = QaApp(tester)..screen(const Size(360, 800));
    reads = 0;
    app.server.an.rows = [
      qaRow(1, clock: app.clock, userId: 'user-an', userName: 'An'),
    ];
    final start = app.clock.now().subtract(const Duration(days: 60));
    List<QaRow> thread(int read) => [
      for (var i = 0; i < _count; i++)
        app.server.message(
          i.isEven ? 'user' : 'bot',
          'Tin $i',
          extra: {
            'id': 100000 + i,
            'created_at': start
                .add(Duration(minutes: i * 28))
                .toUtc()
                .toIso8601String(),
            if (i % 10 == 9)
              'attachments': [
                {
                  'id': 200000 + i,
                  'filename': 'tep-$i.pdf',
                  'file_url': '/api/v1/files/local/tep-$i.pdf?sig=$read',
                  'content_type': 'application/pdf',
                  'file_size': 1000,
                  'caption': null,
                },
              ],
          },
        ),
    ];
    app.server.intercepts[QaServer.detailPath(1)] = (_) {
      reads++;
      app.server.messages['hoi-thoai-1'] = [
        ...thread(reads),
        ...app.server.messages['them'] ?? const [],
      ];
      return null;
    };
    await app.launch(realConversation: true);
    await app.submitLogin();
    await app.open(1);
    return app;
  }

  /// Giải mã chạy ở isolate thật nên cần thời gian thật.
  Future<void> decoded(QaApp app, {bool Function()? until}) async {
    for (var i = 0; i < 100; i++) {
      await app.tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await app.tester.pump();
      if (until?.call() ?? i > 15) break;
    }
    await app.settle();
  }

  int built() =>
      find.byType(ThreadItemView, skipOffstage: false).evaluate().length;

  testWidgets('giải mã ngoài luồng giao diện, chỉ dựng tin gần khung nhìn', (
    tester,
  ) async {
    final app = await opened(tester);
    // Isolate chưa trả lời: màn vẫn chạy và báo đang tải.
    expect(reads, 1);
    expect(find.byType(ThreadItemView), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await decoded(app, until: () => built() > 0);
    expect(app.bubbles(), contains('Tin ${_count - 1}'));
    expect(built(), lessThan(40));
    for (var i = 0; i < 5; i++) {
      await tester.fling(
        find.byType(CustomScrollView),
        const Offset(0, 600),
        5000,
      );
      await tester.pumpAndSettle();
      expect(built(), lessThan(40));
    }
    expect(app.bubbles(), isNot(contains('Tin ${_count - 1}')));
    await tester.tap(find.byTooltip('Xuống tin mới nhất'));
    await app.settle();
    expect(app.bubbles(), contains('Tin ${_count - 1}'));
    expect(built(), lessThan(40));
  });

  testWidgets('thăm dò không có gì mới thì không dựng lại; có tin thì hiện', (
    tester,
  ) async {
    final app = await opened(tester);
    await decoded(app, until: () => built() > 0);
    final before = tester.widget(find.byType(ThreadItemView).last);

    for (var i = 0; i < 3; i++) {
      final last = reads;
      await app.clock.elapse(ConversationViewModel.pollInterval);
      await decoded(app);
      expect(reads, last + 1);
      expect(
        tester.widget(find.byType(ThreadItemView).last),
        same(before),
        reason: 'link ký mới không phải là thay đổi',
      );
    }

    app.server.messages['them'] = [app.server.message('user', 'Tin vừa đến')];
    await app.clock.elapse(ConversationViewModel.pollInterval);
    await decoded(app, until: () => app.bubbles().contains('Tin vừa đến'));
    expect(app.bubbles(), contains('Tin vừa đến'));
    expect(built(), lessThan(40));
  });
}
