import 'package:chatbot_mutiple_mobile/models/message.dart';
import 'package:chatbot_mutiple_mobile/models/outgoing_message.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fixtures.dart';

void main() {
  DateTime at(int minute) => DateTime.utc(2026, 1, 1, 2, minute);
  OutgoingMessage outgoing(String id, int minute) => OutgoingMessage(
    clientId: id,
    sessionId: sessionId,
    text: id,
    createdAt: at(minute),
  );
  List<String> keys(List<ThreadEntry> entries) => [
    for (final entry in entries)
      switch (entry) {
        ServerEntry(:final message) => 'm${message.id}',
        NoteEntry(:final note) => 'n${note.id}',
        OutgoingEntry(:final outgoing) => outgoing.clientId,
      },
  ];

  group('mergeThread', () {
    test('bản server thay tin cùng client_id, phần còn lại nằm cuối', () {
      final entries = mergeThread(
        [
          testMessage(id: 1, createdAt: at(1)),
          testMessage(id: 2, createdAt: at(5), clientId: 'a'),
        ],
        [outgoing('a', 5), outgoing('b', 0)],
      );
      expect(keys(entries), ['m1', 'm2', 'b']);
    });

    test('ghi chú xen theo giờ, tin chưa gửi vẫn nằm cuối', () {
      final entries = mergeThread(
        [
          testMessage(id: 1, createdAt: at(2)),
          testMessage(id: 2, createdAt: at(4)),
        ],
        [outgoing('a', 0)],
        notes: [
          testNote(id: 4, createdAt: at(9)),
          testNote(id: 1, createdAt: at(1)),
          testNote(id: 3, createdAt: at(2)),
          testNote(id: 2, createdAt: at(3)),
        ],
      );
      expect(keys(entries), ['n1', 'm1', 'n3', 'n2', 'm2', 'n4', 'a']);
    });

    test('giữ nguyên thứ tự tin của server dù giờ bị lệch', () {
      final entries = mergeThread([
        testMessage(id: 1, createdAt: at(5)),
        testMessage(id: 2, createdAt: at(3)),
      ], const []);
      expect(keys(entries), ['m1', 'm2']);
    });

    test('chưa có tin nào', () {
      expect(mergeThread(const [], const []), isEmpty);
      expect(keys(mergeThread(const [], const [], notes: [testNote()])), [
        'n7',
      ]);
    });
  });

  test('loại tin: tên cũ và loại lạ', () {
    expect(MessageType.fromWire('user'), MessageType.user);
    expect(MessageType.fromWire('agent_message'), MessageType.agent);
    expect(MessageType.fromWire('bot_message'), MessageType.bot);
    for (final value in ['hoa_don', '', '_message', null, 3]) {
      expect(MessageType.fromWire(value), MessageType.unknown);
    }
  });

  test('tin không tới khách', () {
    expect(testMessage().isUndelivered, isFalse);
    expect(
      testMessage(channelStatus: ChannelStatus.failed).isUndelivered,
      isTrue,
    );
    final refused = testMessage(
      attributes: const {
        'delivery_status': 'failed',
        'delivery_advice': {'reason': 'Khách đã chặn', 'fix': ' '},
      },
    );
    expect(refused.isUndelivered, isTrue);
    expect(refused.undeliveredReason, 'Khách đã chặn');
    expect(refused.undeliveredFix, isNull);
  });
}
