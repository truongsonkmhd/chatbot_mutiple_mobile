import 'package:chatbot_mutiple_mobile/models/message.dart';
import 'package:chatbot_mutiple_mobile/models/outgoing_message.dart';
import 'package:chatbot_mutiple_mobile/ui/conversation/same_messages.dart';
import 'package:chatbot_mutiple_mobile/ui/conversation/thread_items.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixtures.dart';

/// Đếm số lần đổi sang giờ máy.
final class _Time extends Fake implements DateTime {
  _Time(this._time);
  final DateTime _time;
  static int conversions = 0;

  @override
  DateTime toLocal() {
    conversions++;
    return _time.toLocal();
  }

  @override
  bool isBefore(DateTime other) => _time.isBefore(other);
}

void main() {
  List<EntryItem> build(List<DateTime> times) => buildThreadItems([
    for (final (index, time) in times.indexed)
      ServerEntry(testMessage(id: index, createdAt: time)),
  ], testDetail()).cast();

  test('mở đầu mỗi ngày theo giờ máy, kể cả khi tin không theo thứ tự', () {
    final midnight = DateTime(2026, 3, 2);
    final times = [
      midnight.subtract(const Duration(seconds: 1)),
      midnight,
      midnight.add(const Duration(hours: 23, minutes: 59)),
      DateTime(2026, 3, 3),
      // Lùi lại một ngày.
      midnight.add(const Duration(hours: 5)),
      DateTime(2026, 4, 3),
    ];
    for (final all in [
      times,
      [for (final time in times) time.toUtc()],
    ]) {
      final items = build(all);
      expect([for (final item in items) item.day?.day], [1, 2, null, 3, 2, 3]);
      expect(items.first.day!.isUtc, isFalse);
    }
  });

  test('3000 tin trong 3 ngày: chỉ đổi giờ khi sang ngày', () {
    _Time.conversions = 0;
    final start = DateTime(2026, 3, 2);
    final items = build([
      for (var i = 0; i < 3000; i++)
        _Time(start.add(Duration(seconds: i * 80))),
    ]);
    expect(items.where((item) => item.day != null), hasLength(3));
    expect(_Time.conversions, lessThanOrEqualTo(6));
  });

  group('hai lượt tải giống nhau', () {
    Attachment image({int id = 1, String sig = 'a', String? caption}) =>
        Attachment(
          id: id,
          filename: 'a.jpg',
          fileUrl: Uri.parse('https://api.example.com/a.jpg?sig=$sig'),
          contentType: 'image/jpeg',
          fileSize: 10,
          caption: caption,
        );
    Message base({
      Attachment? attachment,
      Map<String, Object?> attributes = const {
        'delivery_advice': {'reason': 'x'},
        'ids': [1, 2],
      },
    }) => testMessage(
      attributes: attributes,
      attachments: [attachment ?? image()],
      products: const [ProductLine(title: 'Áo', price: '100k')],
    );

    test('chỉ khác link ảnh thì coi là giống', () {
      expect(
        sameMessages(
          [base()],
          [
            base(
              attachment: image(sig: 'b'),
              attributes: {
                'delivery_advice': {'reason': 'x'},
                'ids': [1, 2],
              },
            ),
          ],
        ),
        isTrue,
      );
    });

    test('khác bất cứ gì đang hiện thì phải vẽ lại', () {
      final plain = testMessage();
      final changed = <(Message, Message)>[
        (plain, testMessage(id: 102)),
        (plain, testMessage(text: 'Khác')),
        (plain, testMessage(type: MessageType.agent)),
        (plain, testMessage(createdAt: DateTime.utc(2026, 1, 1, 2, 6))),
        (plain, testMessage(channelStatus: ChannelStatus.failed)),
        (plain, testMessage(agentName: 'AI')),
        (plain, testMessage(userId: 'u')),
        (plain, testMessage(userName: 'An')),
        (plain, testMessage(clientId: 'c')),
        (plain, testMessage(attachments: [image()])),
        (plain, testMessage(products: const [ProductLine(title: 'Áo')])),
        (base(), base(attachment: image(id: 2))),
        (base(), base(attachment: image(caption: 'Mới'))),
        (
          base(),
          base(
            attributes: const {
              'delivery_advice': {'reason': 'y'},
              'ids': [1, 2],
            },
          ),
        ),
        (
          base(),
          base(
            attributes: const {
              'delivery_advice': {'reason': 'x'},
              'ids': [1, 3],
            },
          ),
        ),
      ];
      for (final (index, (before, after)) in changed.indexed) {
        expect(sameMessages([before], [after]), isFalse, reason: '$index');
        expect(sameMessages([after], [before]), isFalse, reason: '$index');
      }
      expect(sameMessages([plain], [plain, plain]), isFalse);
    });
  });
}
