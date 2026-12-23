/// F006: giao cuộc trò chuyện cho đồng nghiệp. App và tầng dữ liệu thật;
/// server giả thu quyền xem của người giao ngay khi giao xong.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import '../support/qa_server.dart';

const _poll = Duration(seconds: 5);
const _gone = 'Cuộc trò chuyện này không còn hoặc bạn không có quyền xem.';
const _lost = 'Bạn không còn giữ cuộc trò chuyện này.';
const _done = 'Đã giao cho Nhân viên Bình';
const _unsure = 'Chưa rõ đã giao được chưa. Xem lại trước khi giao lại.';

void main() {
  setUpAll(loadRealFont);

  final path = QaServer.actionPath(1, 'reassign');
  final detail = QaServer.detailPath(1);
  const viewAll = {'view_all_chats', 'manage_all_chats'};

  Future<QaApp> opened(
    WidgetTester tester, {
    Set<String>? permissions,
    String? userId = 'user-an',
    Map<String, Object?> extra = const {},
  }) async {
    final app = QaApp(tester);
    if (permissions != null) app.server.an.permissions = permissions;
    app.server.an.rows = [
      qaRow(1, clock: app.clock, userId: userId, extra: extra),
      qaRow(2, clock: app.clock, userId: 'user-an'),
    ];
    await app.launchInto(1);
    return app;
  }

  Future<void> menu(QaApp app) async {
    await app.tester.tap(find.byTooltip('Thêm thao tác'));
    await app.settle();
  }

  Future<void> pick(QaApp app) async {
    await menu(app);
    await app.press('Giao cho…');
    await app.tester.tap(find.widgetWithText(ListTile, 'Nhân viên Bình'));
    await app.settle();
    expect(
      find.text('Giao cuộc trò chuyện này cho Nhân viên Bình?'),
      findsOneWidget,
    );
  }

  Future<void> assign(QaApp app) async {
    await pick(app);
    await app.press('Giao');
  }

  Object? holder(QaApp app) => app.server.binh.rows.firstOrNull?['user_id'];
  void inInbox() =>
      expect(find.byTooltip('Quay lại danh sách trò chuyện'), findsNothing);
  void inThread() =>
      expect(find.byTooltip('Quay lại danh sách trò chuyện'), findsOneWidget);
  void noAlarm() {
    expect(find.text(_gone), findsNothing);
    expect(find.text(_lost), findsNothing);
  }

  testWidgets(
    'giao xong: một lệnh, về hộp thư, dòng biến mất, người kia nhận',
    (tester) async {
      final app = await opened(tester);
      await menu(app);
      await app.press('Giao cho…');
      expect(find.text('Nhân viên An'), findsNothing);
      await tester.binding.handlePopRoute();
      await app.settle();
      app.server.requests.clear();
      await assign(app);
      inInbox();
      noAlarm();
      expect(find.text(_done), findsOneWidget);
      expect(app.server.to(path).single.url.queryParameters, {
        'to_user_id': 'user-binh',
      });
      expect(app.server.to(detail), isEmpty);
      expect(holder(app), 'user-binh');
      expect(app.server.to(qaRecent), isNotEmpty);
      expect(app.visibleRows(), ['Khách số 2.']);
      await app.elapse(const Duration(minutes: 1));
      noAlarm();
      expect(app.server.to(path), hasLength(1));

      await app.signOut();
      await app.submitLogin(app.server.binh);
      expect(app.visibleRows(), ['Khách số 1.']);
      await app.open(1);
      expect(app.composer, findsOneWidget);
    },
  );

  testWidgets('được xem tất cả: vẫn mở lại được để xem', (tester) async {
    final app = await opened(tester, permissions: viewAll);
    await assign(app);
    inInbox();
    noAlarm();
    await app.open(1);
    expect(
      find.textContaining('Nhân viên Bình đang xử lý', findRichText: true),
      findsOneWidget,
    );
    await menu(app);
    await app.press('Giao cho…');
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('Nhân viên Bình'),
      ),
      findsNothing,
      reason: 'đang giữ rồi',
    );
  });

  testWidgets('hội thoại Zalo cá nhân: giao được, không hứa báo khách', (
    tester,
  ) async {
    final app = await opened(
      tester,
      userId: null,
      extra: {'channel': 'zalo_personal'},
    );
    await pick(app);
    expect(find.textContaining('Khách có thể nhận tin'), findsNothing);
    await app.press('Giao');
    expect(find.text(_done), findsOneWidget);
    expect(holder(app), 'user-binh');
  });

  final unclear = <String, FutureOr<http.Response?> Function()>{
    'mất mạng': () => throw http.ClientException('đứt'),
    '502': () => QaServer.json(502, null),
    'quá giờ': () => Completer<http.Response?>().future,
  };
  for (final MapEntry(:key, :value) in unclear.entries) {
    Future<void> attempt(QaApp app) async {
      await assign(app);
      if (key == 'quá giờ') await app.elapse(const Duration(seconds: 60));
    }

    for (final permissions in [null, viewAll]) {
      final who = permissions == null ? '' : ', xem được tất cả';
      testWidgets('$key nhưng đã giao$who: coi là xong', (tester) async {
        final app = await opened(tester, permissions: permissions);
        app.server.intercepts[path] = (request) {
          app.server.answer(request);
          return value();
        };
        await attempt(app);
        inInbox();
        noAlarm();
        expect(find.text(_done), findsOneWidget);
        expect(app.server.to(path), hasLength(1));
      });
    }

    testWidgets('$key và chưa giao: ở lại, nói chưa rõ, không tự giao lại', (
      tester,
    ) async {
      final app = await opened(tester);
      app.server.intercepts[path] = (_) => value();
      await attempt(app);
      inThread();
      expect(find.text(_unsure), findsOneWidget);
      await app.elapse(const Duration(minutes: 2));
      expect(app.server.to(path), hasLength(1));
      expect(app.composer, findsOneWidget);
      app.server.intercepts.clear();
      await assign(app);
      inInbox();
      expect(holder(app), 'user-binh');
    });
  }

  testWidgets('đã giao rồi mất mạng hẳn: có mạng lại thì nói đã giao', (
    tester,
  ) async {
    final app = await opened(tester);
    app.server.intercepts[path] = (request) {
      app.server.answer(request);
      app.server.online = false;
      return QaServer.json(502, null);
    };
    await assign(app);
    inThread();
    expect(find.text(_unsure), findsOneWidget);
    app.server.online = true;
    await app.elapse(_poll);
    expect(find.text(_done), findsOneWidget);
    noAlarm();
    await app.press('Về danh sách');
    inInbox();
    expect(app.server.to(path), hasLength(1));
  });

  testWidgets('đồng nghiệp vừa giữ trước: 403, nói rõ, không giao', (
    tester,
  ) async {
    final app = await opened(tester);
    await pick(app);
    app.server.an.rows.first.addAll({
      'user_id': 'user-khac',
      'user_name': 'Nhân viên Chi',
    });
    await app.press('Giao');
    inThread();
    expect(find.textContaining('đồng nghiệp khác đang giữ'), findsOneWidget);
    expect(app.texts().join('\n'), isNot(contains('Not yours')));
    expect(holder(app), isNull);
    await menu(app);
    expect(find.text('Giao cho…'), findsNothing);
  });

  testWidgets('đã đóng trong lúc hỏi: 400, nói rõ', (tester) async {
    final app = await opened(tester);
    await pick(app);
    app.server.an.rows.first['status'] = 'closed';
    await app.press('Giao');
    inThread();
    expect(find.textContaining('đã đóng', findRichText: true), findsAtLeast(1));
    expect(holder(app), isNull);
  });

  testWidgets('access hết hạn khi giao: làm mới rồi giao', (tester) async {
    final app = await opened(tester);
    await pick(app);
    app.server.expireAccess();
    await app.press('Giao');
    expect(find.text(_done), findsOneWidget);
    expect(holder(app), 'user-binh');
  });

  testWidgets('hết phiên khi đang giao: về đăng nhập, kết quả muộn vô hại', (
    tester,
  ) async {
    final app = await opened(tester);
    final gate = Completer<http.Response?>();
    app.server.intercepts[path] = (_) => gate.future;
    await assign(app);
    app.server
      ..expireAccess()
      ..expireRefresh();
    // Token bị từ chối, làm mới cũng không được.
    gate.complete(QaServer.json(401, {'detail': 'Expired'}));
    await app.settle();
    expect(find.text(signInTitle), findsOneWidget);
    expect(find.text(_done), findsNothing);
    expect(find.text(_unsure), findsNothing);
    expect(app.server.to(path), hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('hết phiên khi bảng chọn đang mở: bảng mất theo', (tester) async {
    final app = await opened(tester);
    await menu(app);
    await app.press('Giao cho…');
    app.server
      ..expireAccess()
      ..expireRefresh();
    await app.elapse(_poll);
    expect(find.text(signInTitle), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);
    expect(app.server.to(path), isEmpty);
  });

  testWidgets('rời màn khi đang giao: báo ở hộp thư, mở hội thoại khác được', (
    tester,
  ) async {
    final app = await opened(tester);
    final gate = Completer<http.Response?>();
    app.server.intercepts[path] = (_) => gate.future;
    await assign(app);
    await app.back();
    await app.open(2);
    gate.complete(null);
    await app.settle();
    inThread();
    expect(find.text('Khách số 2.'), findsWidgets);
    expect(find.text(_done), findsOneWidget);
    noAlarm();
  });

  testWidgets('còn tin chưa gửi: chặn; gửi xong thì giao được', (tester) async {
    final app = await opened(tester);
    final messages = QaServer.actionPath(1, 'messages');
    app.server.intercepts[messages] = (_) => throw http.ClientException('đứt');
    await app.say('Chào');
    await menu(app);
    await app.press('Giao cho…');
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.textContaining('Còn 1 tin chưa gửi.'), findsOneWidget);
    expect(app.server.to(path), isEmpty);
    app.server.intercepts.clear();
    await app.press('Gửi lại');
    await assign(app);
    expect(find.text(_done), findsOneWidget);
    expect(app.server.delivered, ['Chào']);
  });

  testWidgets('không tải được danh sách: thử lại được', (tester) async {
    final app = await opened(tester);
    app.server.intercepts[qaTeammates] = (_) => QaServer.json(500, null);
    await menu(app);
    await app.press('Giao cho…');
    expect(
      find.text('Không tải được danh sách đồng nghiệp. Vui lòng thử lại.'),
      findsOneWidget,
    );
    app.server.intercepts.clear();
    await app.press('Thử lại');
    expect(find.widgetWithText(ListTile, 'Nhân viên Bình'), findsOneWidget);
  });

  testWidgets('nháp của hội thoại đã giao còn khi mở lại', (tester) async {
    final app = await opened(tester, permissions: viewAll);
    await app.type('đang soạn dở');
    await assign(app);
    app.server.an.rows.first.addAll({'user_id': 'user-an'});
    await app.open(1);
    expect(app.draft, 'đang soạn dở');
  });
}
