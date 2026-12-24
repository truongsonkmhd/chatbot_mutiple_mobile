import 'dart:async';

import 'package:chatbot_mutiple_mobile/app/app.dart';
import 'package:chatbot_mutiple_mobile/app/two_pane.dart';
import 'package:chatbot_mutiple_mobile/app/two_pane_strings.dart';
import 'package:chatbot_mutiple_mobile/repositories/auth_repository.dart';
import 'package:chatbot_mutiple_mobile/ui/inbox/open_conversation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_push.dart';
import '../support/fakes.dart';
import '../support/fixtures.dart';

const _wide = Size(1024, 768);
const _narrow = Size(600, 1024);

void main() {
  late FakeAuthRepository auth;
  late FakePushDevice device;

  /// Hội thoại đã báo đóng cho hộp thư, và số State từng dựng.
  late List<String> closed;
  late List<String> built;

  setUp(() {
    auth = FakeAuthRepository.signedIn();
    device = FakePushDevice();
    closed = [];
    built = [];
  });

  void resize(WidgetTester tester, Size size) {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = size;
    addTearDown(tester.view.reset);
  }

  Widget opener(Future<void> Function(String) onOpen, String id) => TextButton(
    onPressed: () async {
      await onOpen(id);
      closed.add(id);
    },
    child: Text('mở $id'),
  );

  Future<void> pumpApp(WidgetTester tester, Size size) async {
    resize(tester, size);
    await tester.pumpWidget(
      ChatBotMultiApp(
        dependencies: fakeDependencies(auth: auth, pushDevice: device),
        loginBuilder: (_, _) => const Scaffold(body: Text('đăng nhập')),
        inboxBuilder: (context, _, onOpen) => Scaffold(
          body: Column(
            children: [
              Builder(
                builder: (context) =>
                    Text('tô ${OpenConversation.of(context) ?? '-'}'),
              ),
              opener(onOpen, 'A'),
              opener(onOpen, 'B'),
              TextButton(
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) => Scaffold(
                      appBar: AppBar(title: const Text('khách hàng')),
                      body: Column(
                        children: [opener(onOpen, 'A'), opener(onOpen, 'C')],
                      ),
                    ),
                  ),
                ),
                child: const Text('mở khách hàng'),
              ),
            ],
          ),
        ),
        conversationBuilder: (_, _, id) => _Conversation(id, built),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  Future<void> back(WidgetTester tester) async {
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
  }

  Finder conversation(String id) => find.text('hội thoại $id');
  Rect paneOf(WidgetTester tester, String id) => tester.getRect(
    find.ancestor(of: conversation(id), matching: find.byType(Scaffold)),
  );
  final empty = find.text(TwoPaneStrings.nothingOpen);
  const detail = Rect.fromLTRB(361, 0, 1024, 768);
  final fullScreen = Offset.zero & _wide;

  testWidgets('839 một cột, 840 hai cột', (tester) async {
    await pumpApp(tester, const Size(839, 900));
    expect(empty, findsNothing);
    expect(tester.getSize(find.byType(Scaffold)), const Size(839, 900));
    resize(tester, const Size(840, 900));
    await tester.pumpAndSettle();
    expect(empty, findsOneWidget);
    expect(tester.getSize(find.byType(Scaffold)).width, 360);
  });

  testWidgets('mở, đổi, bấm lại dòng đang mở, rồi đóng', (tester) async {
    await pumpApp(tester, _wide);
    await tap(tester, 'mở A');
    expect(paneOf(tester, 'A'), detail);
    expect(find.text('tô A'), findsOneWidget);
    await tap(tester, 'mở A');
    expect(built, ['A']);
    await tap(tester, 'mở B');
    expect(conversation('A'), findsNothing);
    expect(paneOf(tester, 'B'), detail);
    expect(find.text('tô B'), findsOneWidget);
    expect(closed, ['A', 'A'], reason: 'thay chỗ là đã rời A');
    await back(tester);
    expect(empty, findsOneWidget);
    expect(find.text('tô -'), findsOneWidget);
    expect(closed, ['A', 'A', 'B']);
    expect(device.visible, containsAllInOrder(['A', 'B', null]));
    expect(device.visible.last, isNull);
  });

  testWidgets('nút quay lại của máy: đóng hội thoại trước', (tester) async {
    await pumpApp(tester, _wide);
    await tap(tester, 'mở A');
    expect(await tester.binding.handlePopRoute(), isTrue);
    await tester.pumpAndSettle();
    expect(empty, findsOneWidget);
    expect(await tester.binding.handlePopRoute(), isFalse);
  });

  testWidgets('xoay qua lại: không dựng lại, danh sách không bị lệch', (
    tester,
  ) async {
    await pumpApp(tester, _narrow);
    await tap(tester, 'mở A');
    expect(paneOf(tester, 'A'), Offset.zero & _narrow);
    expect(find.text('tô A'), findsNothing);
    await tester.enterText(find.byType(TextField), 'đang gõ');
    for (var i = 0; i < 2; i++) {
      resize(tester, _wide);
      await tester.pumpAndSettle();
      expect(paneOf(tester, 'A'), detail);
      expect(tester.getTopLeft(find.text('tô A')).dx, lessThan(360));
      // Danh sách nằm yên ở mép trái, không dịch hay mờ như lúc bị che.
      expect(tester.getRect(find.byType(ListPane)), fullScreen);
      resize(tester, _narrow);
      await tester.pumpAndSettle();
      expect(paneOf(tester, 'A'), Offset.zero & _narrow);
      expect(find.text('tô -'), findsNothing, reason: 'đang bị che');
    }
    expect(find.text('đang gõ'), findsOneWidget);
    expect(built, ['A']);
    expect(device.visible.toSet(), {'A'});
    expect(device.visible.last, 'A');
    await back(tester);
    expect(find.text('tô -'), findsOneWidget);
    expect(closed, ['A']);
  });

  testWidgets('xoay giữa lúc đang chuyển cảnh', (tester) async {
    await pumpApp(tester, _narrow);
    await tester.tap(find.text('mở A'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    resize(tester, _wide);
    await tester.pumpAndSettle();
    expect(paneOf(tester, 'A'), detail);
    await tester.tap(find.byType(BackButton));
    await tester.pump(const Duration(milliseconds: 50));
    resize(tester, _narrow);
    await tester.pumpAndSettle();
    expect(find.text('tô -'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('thông báo: ra cột phải, đóng hộp thoại; đang xem thì thôi', (
    tester,
  ) async {
    await pumpApp(tester, _wide);
    Future<void> push(String id) async {
      device.tap(id);
      await tester.pumpAndSettle();
    }

    await push('A');
    expect(paneOf(tester, 'A'), detail);
    await push('A');
    expect(built, ['A']);
    unawaited(
      showDialog<void>(
        context: tester.element(conversation('A')),
        builder: (_) => const AlertDialog(content: Text('hộp thoại')),
      ),
    );
    await tester.pumpAndSettle();
    await push('B');
    expect(find.text('hộp thoại'), findsNothing);
    expect(paneOf(tester, 'B'), detail);
    expect(device.visible.last, 'B');
  });

  testWidgets('phần khác: hội thoại ra cả màn, quay về đúng phần đó', (
    tester,
  ) async {
    await pumpApp(tester, _wide);
    await tap(tester, 'mở A');
    await tap(tester, 'mở khách hàng');
    expect(device.visible.last, isNull);
    await tap(tester, 'mở C');
    expect(paneOf(tester, 'C'), fullScreen);
    expect(device.visible.last, 'C');
    // Xoay máy vẫn ở đúng chỗ.
    resize(tester, _narrow);
    await tester.pumpAndSettle();
    resize(tester, _wide);
    await tester.pumpAndSettle();
    expect(paneOf(tester, 'C'), fullScreen);
    await back(tester);
    expect(find.text('khách hàng'), findsOneWidget);
    expect(closed, ['A', 'C']);
    await back(tester);
    // Chỉ giữ một hội thoại mở: A đã nhường chỗ cho C.
    expect(empty, findsOneWidget);
    expect(find.text('tô -'), findsOneWidget);
  });

  testWidgets('phần khác mở đúng hội thoại đang ở cột phải: không mở hai', (
    tester,
  ) async {
    await pumpApp(tester, _wide);
    await tap(tester, 'mở A');
    await tap(tester, 'mở khách hàng');
    await tap(tester, 'mở A');
    expect(find.text('hội thoại A', skipOffstage: false), findsOneWidget);
    await back(tester);
    expect(find.text('khách hàng'), findsOneWidget);
  });

  testWidgets('xoay hẹp khi phần khác đang che cột phải: vẫn mở được', (
    tester,
  ) async {
    await pumpApp(tester, _wide);
    await tap(tester, 'mở A');
    await tap(tester, 'mở khách hàng');
    resize(tester, _narrow);
    await tester.pumpAndSettle();
    await tap(tester, 'mở C');
    expect(conversation('C'), findsOneWidget);
    await back(tester);
    expect(find.text('khách hàng'), findsOneWidget);
  });

  testWidgets('thông báo khi đang ở phần khác: về cột phải', (tester) async {
    await pumpApp(tester, _wide);
    await tap(tester, 'mở khách hàng');
    await tap(tester, 'mở C');
    device.tap('C');
    await tester.pumpAndSettle();
    expect(paneOf(tester, 'C'), fullScreen, reason: 'đang xem đúng nó');
    device.tap('B');
    await tester.pumpAndSettle();
    expect(paneOf(tester, 'B'), detail);
    expect(find.text('khách hàng', skipOffstage: false), findsNothing);
    expect(find.text('tô B'), findsOneWidget);
  });

  testWidgets(
    'hết phiên rồi vào lại: mở tiếp ở cột phải; đổi người thì trống',
    (tester) async {
      await pumpApp(tester, _wide);
      await tap(tester, 'mở A');
      auth.emit(const SignedOut(SignedOutReason.expired), newEpoch: true);
      await tester.pumpAndSettle();
      expect(find.text('đăng nhập'), findsOneWidget);
      expect(device.visible.last, isNull);
      auth.emit(SignedIn(testUser()), newEpoch: true);
      await tester.pumpAndSettle();
      expect(paneOf(tester, 'A'), detail);
      auth.emit(SignedIn(testUser(id: colleagueId)), newEpoch: true);
      await tester.pumpAndSettle();
      expect(empty, findsOneWidget);
    },
  );

  testWidgets('mất quyền xem: không còn cột nào', (tester) async {
    await pumpApp(tester, _wide);
    await tap(tester, 'mở A');
    auth.emit(SignedIn(testUser(permissions: const {})));
    await tester.pumpAndSettle();
    expect(conversation('A'), findsNothing);
    expect(empty, findsNothing);
    expect(device.visible.last, isNull);
  });
}

class _Conversation extends StatefulWidget {
  const _Conversation(this.id, this.built);
  final String id;
  final List<String> built;

  @override
  State<_Conversation> createState() => _ConversationState();
}

class _ConversationState extends State<_Conversation> {
  @override
  void initState() {
    super.initState();
    widget.built.add(widget.id);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(),
    body: Column(children: [Text('hội thoại ${widget.id}'), const TextField()]),
  );
}
