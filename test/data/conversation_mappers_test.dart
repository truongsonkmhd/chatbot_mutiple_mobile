import 'dart:convert';

import 'package:chatbot_mutiple_mobile/app/config.dart';
import 'package:chatbot_mutiple_mobile/core/failure.dart';
import 'package:chatbot_mutiple_mobile/data/json_mappers.dart';
import 'package:chatbot_mutiple_mobile/models/conversation.dart';
import 'package:chatbot_mutiple_mobile/models/message.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fixtures.dart';

void main() {
  final malformed = throwsA(isA<UnexpectedResponseFailure>());
  final resolve = AppConfig.tryParse('https://api.example.com')!.resolveFile;

  Map<String, dynamic> row() =>
      (jsonDecode(listJson) as List).single as Map<String, dynamic>;
  Map<String, dynamic> messageJson([Map<String, Object?> changes = const {}]) =>
      {
        'message_type': 'user',
        'created_at': '2026-01-01T02:05:00Z',
        ...changes,
      };
  Message message([Map<String, Object?> changes = const {}]) =>
      messageFromJson(messageJson(changes), resolveFile: resolve);
  ConversationDetail detail(Map<String, dynamic> json) =>
      detailFromJson(json, resolveFile: resolve);

  group('dòng hộp thư', () {
    test('đủ trường', () {
      final summary = summaryFromJson(
        row()..addAll({
          'group_id': 'nhom',
          'user_id': myUserId,
          'user_name': 'Nhân Viên A',
          'channel': 'messenger',
          'channel_page_id': 'p1',
          'channel_page_name': 'Trang A',
          'channel_ai_enabled': false,
          'title': 'Hỏi giá',
          'sentiment_label': 'negative',
          'snoozed_until': '2026-01-02T02:00:00Z',
          'ai_paused_until': '9999-12-31T23:59:59.999999+00:00',
          'imported_at': '2026-01-01T00:00:00Z',
          'moi': {'x': 1},
        }),
      );
      expect(summary.status, ConversationStatus.transferred);
      expect(summary.customer.fullName, 'Khách B');
      expect(summary.agent.aiRepliesEnabled, isTrue);
      expect(summary.updatedAt, DateTime.utc(2026, 1, 1, 2, 5));
      expect(summary.handedOverAt, DateTime.utc(2026, 1, 1, 2, 4));
      expect(summary.messageCount, 1);
      expect(summary.groupId, 'nhom');
      expect(summary.userId, myUserId);
      expect(summary.userName, 'Nhân Viên A');
      expect(summary.channel, 'messenger');
      expect(summary.channelPageId, 'p1');
      expect(summary.channelPageName, 'Trang A');
      expect(summary.channelAiEnabled, isFalse);
      expect(summary.title, 'Hỏi giá');
      expect(summary.sentimentLabel, 'negative');
      expect(summary.snoozedUntil, DateTime.utc(2026, 1, 2, 2));
      expect(summary.aiPauseHasNoEnd, isTrue);
      expect(summary.importedAt, DateTime.utc(2026));
    });

    test('chỉ có trường bắt buộc; giá trị lạ', () {
      final summary = summaryFromJson({
        'session_id': sessionId,
        'customer': {'id': customerId},
        'agent': {'name': ''},
        'updated_at': '2026-01-01T02:05:00Z',
        'message_count': 0,
        'status': 'trang_thai_moi',
        'handed_over_at': 'hôm qua',
        'user_id': 5,
      });
      expect(summary.status, ConversationStatus.unknown);
      expect(summary.channel, 'web');
      expect(summary.agent.id, isNull);
      expect(summary.handedOverAt, isNull);
      expect(summary.userId, isNull);
      expect(summary.channelAiEnabled, isNull);
    });

    test('hỏng trường bắt buộc', () {
      for (final key in [
        'session_id',
        'customer',
        'agent',
        'updated_at',
        'message_count',
        'status',
      ]) {
        expect(
          () => summaryFromJson(row()..remove(key)),
          malformed,
          reason: key,
        );
        expect(
          () => summaryFromJson(row()..[key] = true),
          malformed,
          reason: key,
        );
      }
    });
  });

  test('giờ: Z, +00:00, múi giờ khác, thiếu múi giờ đều ra UTC', () {
    for (final raw in [
      '2026-01-01T02:05:00Z',
      '2026-01-01T02:05:00+00:00',
      '2026-01-01T09:05:00+07:00',
      '2026-01-01T02:05:00',
    ]) {
      expect(
        message({'created_at': raw}).createdAt,
        DateTime.utc(2026, 1, 1, 2, 5),
        reason: raw,
      );
    }
  });

  test('số đếm: thiếu mục phụ thì 0, thiếu mục chính thì lỗi', () {
    final counts = countsFromJson({
      'open': 1,
      'waiting_for_human': 2,
      'assigned_to_me': 3,
      'channels': {'web': 1, 'la': 'x'},
    });
    expect(counts.mentions, 0);
    expect(counts.channels, {'web': 1});
    expect(countsFromJson(jsonMap(countsJson)..remove('channels')).open, 5);
    expect(
      () => countsFromJson(jsonMap(countsJson)..remove('open')),
      malformed,
    );
  });

  group('chi tiết', () {
    test('tin, ảnh, ghi chú', () {
      final result = detail(
        jsonMap(detailJson)..addAll({
          'transfer_reason': 'khach_yeu_cau',
          'transfer_description': 'Khách muốn gặp người',
          'channel_account_id': 'k1',
        }),
      );
      expect(result.userId, myUserId);
      expect(result.createdAt, DateTime.utc(2026, 1, 1, 2, 5));
      expect(result.transferReason, 'khach_yeu_cau');
      expect(result.transferDescription, 'Khách muốn gặp người');
      expect(result.channelAccountId, 'k1');

      final note = result.notes.single;
      expect(
        (note.id, note.body, note.userName, note.userId, note.agentName),
        (7, 'Khách quen', 'Nhân Viên B', colleagueId, null),
      );
      expect(note.createdAt, DateTime.utc(2026, 1, 1, 2, 5, 30));

      final image = result.messages.single.attachments.single;
      expect(image.isImage, isTrue);
      expect(image.fileSize, 1234);
      expect(
        image.fileUrl.toString(),
        'https://api.example.com/tep/anh.jpg?exp=1&sig=fake',
      );
    });

    test('thiếu ghi chú thì rỗng; messages bắt buộc', () {
      expect(detail(jsonMap(detailJson)..remove('notes')).notes, isEmpty);
      expect(detail(jsonMap(detailJson)..['notes'] = null).notes, isEmpty);
      for (final value in [null, 'x', <String, Object?>{}]) {
        expect(
          () => detail(jsonMap(detailJson)..['messages'] = value),
          malformed,
          reason: '$value',
        );
      }
      expect(
        () => detail(jsonMap(detailJson)..remove('created_at')),
        malformed,
      );
    });
  });

  test('tin hỏng giữ chỗ như loại lạ; ghi chú hỏng bị bỏ', () {
    final json = jsonMap(detailJson);
    final result = detail(
      json
        ..['messages'] = [
          3,
          messageJson({'id': 1, 'created_at': '2026-01-01T03:00:00Z'}),
          {
            'id': 2,
            'message_type': 'agent',
            'message': 'Chào',
            'client_id': clientId,
          },
          messageJson({'message_type': null, 'id': 'x'}),
        ]
        ..['notes'] = [
          null,
          {'id': 1},
          ...(json['notes'] as List),
        ],
    );
    expect(result.messages, hasLength(4));
    final [first, good, noTime, noType] = result.messages;
    expect(first.messageType, MessageType.unknown);
    expect(first.createdAt, result.createdAt);
    expect(good.messageType, MessageType.user);
    expect(noTime.messageType, MessageType.unknown);
    expect(noTime.message, 'Chào');
    expect(noTime.clientId, clientId, reason: 'để gỡ tin chờ gửi');
    expect(noTime.createdAt, good.createdAt);
    expect(noType.messageType, MessageType.unknown);
    expect(noType.createdAt, DateTime.utc(2026, 1, 1, 2, 5));
    expect(result.notes.single.id, 7);
  });

  group('tin nhắn', () {
    test('chỉ có trường bắt buộc; loại lạ', () {
      final result = message({'message_type': 'hoa_don', 'attributes': 'x'});
      expect(result.messageType, MessageType.unknown);
      expect(result.id, isNull);
      expect(result.message, isNull);
      expect(result.attributes, isEmpty);
      expect(result.channelStatus, isNull);
      expect(result.attachments, isEmpty);
      expect(result.products, isEmpty);
      expect(result.isUndelivered, isFalse);
    });

    test('trạng thái kênh và dấu vết không giao được', () {
      expect(
        message({'channel_status': 'read'}).channelStatus,
        ChannelStatus.read,
      );
      expect(
        message({'channel_status': 'moi'}).channelStatus,
        ChannelStatus.unknown,
      );
      expect(message({'channel_status': 'failed'}).isUndelivered, isTrue);
      final refused = message({
        'attributes': {
          'delivery_status': 'failed',
          'delivery_blocked': true,
          'delivery_advice': {'reason': 'Lý do', 'fix': 'Cách sửa'},
        },
      });
      expect(refused.isUndelivered, isTrue);
      expect(refused.isDeliveryBlocked, isTrue);
      expect(refused.undeliveredReason, 'Lý do');
      expect(refused.undeliveredFix, 'Cách sửa');
    });

    test('tệp: link tuyệt đối giữ nguyên, tệp hỏng thì bỏ', () {
      const cdn = 'https://cdn.example.com/a%20b.pdf?X-Sig=a%2Fb';
      final files = message({
        'attachments': [
          {'id': 1, 'file_url': cdn},
          {'id': 2},
          {'file_url': '/a'},
          {'id': 3, 'file_url': ' '},
          {'id': 4, 'file_url': 'javascript:alert(1)'},
          {'id': 5, 'file_url': 'http://[hỏng'},
          null,
          'x',
        ],
      }).attachments;
      expect(files.single.fileUrl.toString(), cdn);
      expect(files.single.filename, '');
      expect(files.single.isImage, isFalse);
    });

    test('sản phẩm: tên và giá', () {
      final products = message({
        'message_type': 'product',
        'shopify_output': {
          'products': [
            {'title': 'Áo', 'price': '10.0', 'price_formatted': '10,00 €'},
            {'title': 'Mũ', 'price': '5.0', 'currency': 'USD'},
            {'title': 'Tất', 'price': '1'},
            {'title': 'Khăn', 'price': null},
            {'title': ' '},
            {'price': '3'},
            null,
          ],
        },
      }).products;
      expect(
        [for (final p in products) (p.title, p.price)],
        [('Áo', '10,00 €'), ('Mũ', '5.0 USD'), ('Tất', '1'), ('Khăn', null)],
      );
      for (final value in [
        null,
        'x',
        <String, Object?>{},
        {'products': null},
      ]) {
        expect(message({'shopify_output': value}).products, isEmpty);
      }
    });
  });

  test('kết quả gửi', () {
    final result = replyResultFromJson(
      jsonMap(sendResponseJson),
      resolveFile: resolve,
    );
    expect(result.message.clientId, clientId);
    expect(result.deliveryError, isNull);
    expect(result.canTemplate, isFalse);
    expect(() => replyResultFromJson({}, resolveFile: resolve), malformed);
    expect(
      () => replyResultFromJson({
        'message': {'message': 'Chào'},
      }, resolveFile: resolve),
      malformed,
      reason: 'chưa chắc đã gửi thì không được coi là xong',
    );
  });
}
