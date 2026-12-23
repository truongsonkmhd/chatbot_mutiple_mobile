import 'package:chatbot_mutiple_mobile/core/failure.dart';
import 'package:chatbot_mutiple_mobile/data/zalo_mappers.dart';
import 'package:chatbot_mutiple_mobile/models/zalo.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Map<String, Object?> draft([Map<String, Object?> extra = const {}]) => {
    'id': 'nhap-1',
    'author': 'ai',
    'intent': 'faq',
    'status': 'pending',
    'text': 'Bản gốc',
    'edited_text': null,
    'revision': 2,
    'created_at': '2026-01-01T02:05:00Z',
    ...extra,
  };
  Map<String, Object?> send([Map<String, Object?> extra = const {}]) => {
    'command_id': 'lenh-1',
    'draft_id': null,
    'author': 'human',
    'status': 'sent',
    'last_error': null,
    'created_at': '2026-01-01T02:05:00',
    'sent_at': '2026-01-01T02:05:02Z',
    'text': 'Chào',
    'image_count': 0,
    'chat_message_id': 9,
    ...extra,
  };
  Map<String, Object?> state([Map<String, Object?> extra = const {}]) => {
    'owner': 'ai',
    'attention': null,
    'allowed': true,
    'mode': 'draft',
    'send_blocked': null,
    'may_send': true,
    'drafts': <Object?>[],
    'sends': <Object?>[],
    ...extra,
  };

  test('đọc đủ trường, bỏ trường lạ', () {
    final result = zaloStateFromJson(
      state({
        'owner': 'human',
        'attention': 'media',
        'drafts': [draft()],
        'sends': [send()],
        'truong_la': 1,
      }),
    );
    expect(result.maySend, isTrue);
    expect(result.humanOwns, isTrue);
    expect(result.attention, 'media');
    expect(result.mode, 'draft');
    expect(result.complete, isTrue);
    final d = result.drafts.single;
    expect(
      (d.id, d.text, d.revision, d.fromAi, d.intent),
      ('nhap-1', 'Bản gốc', 2, true, 'faq'),
    );
    final s = result.sends.single;
    expect(
      (s.commandId, s.status, s.text, s.chatMessageId, s.fromAi),
      ('lenh-1', ZaloSendStatus.sent, 'Chào', 9, false),
    );
    expect(s.createdAt, DateTime.utc(2026, 1, 1, 2, 5));
  });

  test('nháp đã sửa: chữ sẽ gửi là bản sửa', () {
    ZaloDraft? read(Map<String, Object?> extra) => zaloStateFromJson(
      state({
        'drafts': [draft(extra)],
      }),
    ).drafts.firstOrNull;
    expect(read({'edited_text': 'Bản sửa'})?.text, 'Bản sửa');
    expect(read({'edited_text': ''})?.text, 'Bản gốc');
  });

  test('nháp không rõ sẽ gửi gì thì bỏ', () {
    for (final extra in <Map<String, Object?>>[
      {'edited_text': 5},
      {'status': 'approved'},
      {'status': null},
      {'id': null},
      {'revision': '2'},
      {'text': '  '},
      {'text': null},
    ]) {
      final result = zaloStateFromJson(
        state({
          'drafts': [null, 'x', draft(extra), draft()],
        }),
      );
      expect(result.drafts, hasLength(1), reason: '$extra');
    }
    expect(zaloStateFromJson(state({'drafts': 'hỏng'})).drafts, isEmpty);
  });

  test('may_send thiếu, sai kiểu hoặc trái với lý do chặn: không gửi', () {
    for (final extra in <Map<String, Object?>>[
      {'may_send': null},
      {'may_send': 'true'},
      {'may_send': false},
      {'send_blocked': 'mode_off'},
      {'send_blocked': 'ly_do_la'},
    ]) {
      expect(
        zaloStateFromJson(state(extra)).maySend,
        isFalse,
        reason: '$extra',
      );
    }
  });

  test('lệnh hỏng: bỏ dòng đó và không coi danh sách là đủ', () {
    final result = zaloStateFromJson(
      state({
        'sends': [
          send({'command_id': null}),
          7,
          send({'text': 3, 'chat_message_id': 'x', 'created_at': 'hôm qua'}),
        ],
      }),
    );
    expect(result.complete, isFalse);
    expect(result.sends.single.text, '');
    expect(result.sends.single.createdAt, isNull);
    expect(result.sends.single.chatMessageId, isNull);
  });

  test('trạng thái lạ hoặc thiếu là chưa rõ, không bao giờ là chưa gửi', () {
    for (final wire in ['trang_thai_la', null, 3, 'SENT']) {
      expect(
        zaloCommandFromJson(send({'status': wire})).status,
        ZaloSendStatus.unknown,
      );
    }
    for (final status in ZaloSendStatus.values) {
      expect(zaloCommandFromJson(send({'status': status.wire})).status, status);
    }
  });

  test('thiếu sends hoặc command_id: lỗi chưa rõ kết quả', () {
    for (final read in <void Function()>[
      () => zaloStateFromJson(state({'sends': null})),
      () => zaloStateFromJson(null),
      () => zaloStateFromJson([]),
      () => zaloCommandFromJson(null),
      () => zaloCommandFromJson(send({'command_id': ' '})),
    ]) {
      expect(
        read,
        throwsA(
          isA<UnexpectedResponseFailure>().having(
            (f) => f.outcomeUnknown,
            'outcomeUnknown',
            isTrue,
          ),
        ),
      );
    }
  });
}
