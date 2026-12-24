import 'package:chatbot_mutiple_mobile/app/home_tabs.dart';
import 'package:chatbot_mutiple_mobile/app/sections.dart';
import 'package:chatbot_mutiple_mobile/repositories/auth_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/fixtures.dart';

void main() {
  testWidgets('mất quyền khi đang mở một phần thì về hộp thư', (tester) async {
    final auth = FakeAuthRepository.signedIn(permissions: {'view_analytics'});
    await tester.pumpWidget(
      MaterialApp(
        home: HomeTabs(
          auth: auth,
          onOpenConversation: (_) async {},
          inbox: const Text('hộp thư'),
          sections: [
            AppSection(
              icon: Icons.abc,
              title: 'Báo cáo đầy đủ',
              tab: 'Số liệu',
              visible: (user) => user.canViewAnalytics,
              builder: (_, _) => const Text('trang số liệu'),
            ),
            AppSection(
              icon: Icons.abc,
              title: 'Chỉ trong bảng tài khoản',
              visible: (_) => true,
              builder: (_, _) => const SizedBox(),
            ),
          ],
        ),
      ),
    );
    expect(find.byType(NavigationDestination), findsNWidgets(2));
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(400, 800);
    addTearDown(tester.view.reset);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Số liệu'));
    await tester.pumpAndSettle();
    expect(find.text('trang số liệu'), findsOneWidget);
    expect(find.text('hộp thư'), findsNothing);

    auth.emit(SignedIn(testUser(permissions: const {})));
    await tester.pumpAndSettle();
    expect(find.text('trang số liệu'), findsNothing);
    expect(find.text('hộp thư'), findsOneWidget);
    // Còn mỗi hộp thư thì không cần thanh dưới.
    expect(find.byType(NavigationBar), findsNothing);
  });
}
