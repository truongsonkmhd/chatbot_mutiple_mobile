import 'dart:typed_data';

import 'package:chatbot_mutiple_mobile/models/conversation.dart';
import 'package:chatbot_mutiple_mobile/models/outgoing_attachment.dart';
import 'package:chatbot_mutiple_mobile/models/user.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fixtures.dart';

void main() {
  final later = testNow.add(const Duration(hours: 1));
  final earlier = testNow.subtract(const Duration(hours: 1));
  const aiOff = ConversationAgent(
    id: agentId,
    name: 'Bot',
    aiRepliesEnabled: false,
  );

  group('đính kèm theo kênh', () {
    OutgoingAttachment item(String contentType) => OutgoingAttachment(
      bytes: Uint8List(1),
      filename: 'x',
      contentType: contentType,
    );
    final support = {
      'web': (image: true, file: true, apart: false),
      'messenger': (image: true, file: true, apart: true),
      'instagram': (image: true, file: false, apart: true),
      for (final channel in [
        'whatsapp',
        'telegram',
        'slack',
        'line',
        'email',
        'sms',
        'shopify',
        'api',
        'zalo_personal',
        'kenh-moi-la',
        'Web',
        '',
      ])
        channel: (image: false, file: false, apart: false),
    };
    for (final MapEntry(key: channel, value: expected) in support.entries) {
      test('"$channel"', () {
        final conversation = testSummary(channel: channel);
        final accepts = conversation.attachmentSupport.accepts;
        expect((
          image: accepts(item('image/png')),
          file: accepts(item('application/pdf')),
          apart: conversation.sendsTextApart,
        ), expected);
      });
    }
  });

  group('handlerFor', () {
    ConversationHandler handler(Conversation c) =>
        c.handlerFor(myUserId, testNow);

    test('đã đóng thắng mọi thứ khác', () {
      expect(
        handler(
          testSummary(
            status: ConversationStatus.closed,
            userId: myUserId,
            aiPausedUntil: later,
          ),
        ),
        ConversationHandler.closed,
      );
    });

    test('người giữ: mình hoặc đồng nghiệp, kể cả khi AI tạm dừng', () {
      expect(
        handler(testSummary(userId: myUserId, aiPausedUntil: later)),
        ConversationHandler.me,
      );
      expect(
        handler(
          testSummary(
            userId: colleagueId,
            status: ConversationStatus.transferred,
          ),
        ),
        ConversationHandler.colleague,
      );
    });

    test('tạm dừng chỉ tính khi chưa hết hạn', () {
      expect(
        handler(
          testSummary(
            aiPausedUntil: later,
            status: ConversationStatus.transferred,
          ),
        ),
        ConversationHandler.aiPaused,
      );
      for (final until in [earlier, testNow]) {
        expect(
          handler(testSummary(aiPausedUntil: until)),
          ConversationHandler.ai,
        );
      }
    });

    test('chờ nhân viên', () {
      final waiting = {
        'đã chuyển': testSummary(status: ConversationStatus.transferred),
        'vào nhóm': testSummary(groupId: 'nhom-1'),
        'trợ lý tắt AI': testSummary(agent: aiOff),
        'kênh tắt AI': testSummary(channelAiEnabled: false),
        'chưa gán trợ lý': testSummary(
          agent: const ConversationAgent(name: '', aiRepliesEnabled: true),
        ),
      };
      waiting.forEach((reason, conversation) {
        expect(
          handler(conversation),
          ConversationHandler.waiting,
          reason: reason,
        );
      });
    });

    test('còn lại là AI; trạng thái lạ thì không đoán', () {
      expect(handler(testSummary()), ConversationHandler.ai);
      expect(
        handler(testSummary(channelAiEnabled: true)),
        ConversationHandler.ai,
      );
      expect(
        handler(testSummary(status: ConversationStatus.unknown)),
        ConversationHandler.unknown,
      );
    });
  });

  group('ConversationActions', () {
    Set<String> actions(Conversation c, Set<String> permissions) {
      final a = ConversationActions.of(
        c,
        testUser(permissions: permissions),
        testNow,
      );
      return {
        if (a.takeOver) 'takeOver',
        if (a.reply) 'reply',
        if (a.release) 'release',
        if (a.close) 'close',
        if (a.reopen) 'reopen',
        if (a.assign) 'assign',
      };
    }

    final byState = {
      'ai': testSummary(),
      'waiting': testSummary(status: ConversationStatus.transferred),
      'paused': testSummary(aiPausedUntil: later),
      'me': testSummary(userId: myUserId),
      'colleague': testSummary(userId: colleagueId),
      'closed': testSummary(status: ConversationStatus.closed),
      'unknown': testSummary(status: ConversationStatus.unknown),
      'zalo_personal': testSummary(channel: 'zalo_personal', userId: myUserId),
    };
    const manage = {
      'ai': {'takeOver', 'assign'},
      'waiting': {'takeOver', 'release', 'assign'},
      'paused': {'takeOver', 'release', 'assign'},
      'me': {'reply', 'release', 'close', 'assign'},
      'colleague': <String>{},
      'closed': {'reopen'},
      'unknown': <String>{},
      'zalo_personal': {'assign'},
    };

    for (final MapEntry(key: name, value: conversation) in byState.entries) {
      test('$name: nút theo từng quyền', () {
        expect(actions(conversation, viewOnly), isEmpty);
        expect(actions(conversation, manageAssigned), manage[name]);
        final all = name == 'colleague' ? {'release', 'assign'} : manage[name];
        expect(actions(conversation, manageAll), all);
        expect(actions(conversation, const {'super_admin'}), all);
      });
    }

    test('không có nút trả lại khi AI không dùng được', () {
      for (final conversation in [
        testSummary(userId: myUserId, agent: aiOff),
        testSummary(userId: myUserId, channelAiEnabled: false),
        testSummary(userId: colleagueId, agent: aiOff),
        testSummary(agent: aiOff),
      ]) {
        expect(actions(conversation, manageAll), isNot(contains('release')));
      }
    });

    test('đã đóng nhưng còn người giữ thì không tiếp nhận được', () {
      final closed = testSummary(
        status: ConversationStatus.closed,
        userId: colleagueId,
      );
      expect(actions(closed, manageAll), {'reopen'});
    });
  });

  test('quyền xem hộp thư', () {
    AppUser user(Set<String> permissions) => testUser(permissions: permissions);
    expect(user(viewOnly).canViewChats, isTrue);
    expect(user(const {'super_admin'}).canViewChats, isTrue);
    expect(user(const {'manage_all_chats'}).canViewChats, isFalse);
    expect(user(manageAssigned).canManageAllChats, isFalse);
    expect(user(manageAssigned).canViewAllChats, isFalse);
    expect(user(const {'manage_all_chats'}).canViewAllChats, isFalse);
    expect(user(manageAll).canViewAllChats, isTrue);
    expect(user(const {'super_admin'}).canViewAllChats, isTrue);
  });

  test('tạm dừng không hạn và tên trợ lý', () {
    expect(
      testSummary(aiPausedUntil: DateTime.utc(9999, 12, 31)).aiPauseHasNoEnd,
      isTrue,
    );
    expect(testSummary(aiPausedUntil: later).aiPauseHasNoEnd, isFalse);
    expect(
      const ConversationAgent(
        name: 'Bot',
        displayName: ' ',
        aiRepliesEnabled: true,
      ).label,
      'Bot',
    );
  });
}
