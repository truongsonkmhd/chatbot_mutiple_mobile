/// Dữ liệu bịa cho test: JSON như server trả, và model dựng sẵn.
library;

import 'dart:convert';

import 'package:chatbot_mutiple_mobile/models/conversation.dart';
import 'package:chatbot_mutiple_mobile/models/message.dart';
import 'package:chatbot_mutiple_mobile/models/user.dart';

const myUserId = '11111111-1111-4111-8111-111111111111';
const organizationId = '22222222-2222-4222-8222-222222222222';
const sessionId = '33333333-3333-4333-8333-333333333333';
const customerId = '44444444-4444-4444-8444-444444444444';
const agentId = '55555555-5555-4555-8555-555555555555';
const clientId = '66666666-6666-4666-8666-666666666666';
const colleagueId = '77777777-7777-4777-8777-777777777777';

const _customerJson =
    '{"id":"$customerId","email":null,"full_name":"Khách B",'
    '"meta_data":null,"phone":null}';
const _agentJson =
    '{"id":"$agentId","name":"Bot","display_name":null,'
    '"ai_replies_enabled":true}';

/// GET /users/me; cũng là `user` trong [loginJson].
const meJson =
    '''
{"id":"$myUserId","email":"nhanvien@example.com","full_name":"Nhân Viên A",
 "organization_id":"$organizationId","is_active":true,"is_online":true,
 "last_seen":"2026-01-01T02:00:00Z","profile_pic":null,"groups":null,
 "created_at":null,"updated_at":null,
 "role":{"id":2,"name":"Agent","description":null,"permissions":[
   {"id":1,"name":"view_assigned_chats","description":null},
   {"id":2,"name":"view_unassigned_chats","description":null},
   {"id":3,"name":"manage_assigned_chats","description":null}]}}
''';

/// POST /users/login và /users/refresh.
const loginJson =
    '{"access_token":"fake-access","refresh_token":"fake-refresh",'
    '"token_type":"bearer","user":$meJson}';

/// GET /chats/recent.
const listJson =
    '''
[{"session_id":"$sessionId","customer":$_customerJson,"agent":$_agentJson,
  "last_message":"Xin chào","updated_at":"2026-01-01T02:05:00Z",
  "message_count":1,"status":"transferred","channel":"web","group_id":null,
  "user_id":null,"user_name":null,"handed_over_at":"2026-01-01T02:04:00Z"}]
''';

/// GET /chats/counts.
const countsJson = '''
{"open":5,"waiting_for_human":1,"assigned_to_me":2,"ai_handling":2,
 "negative":1,"resolved_by_ai_today":3,"mentions":0,"snoozed":0,
 "channels":{"web":4,"messenger":1}}
''';

/// GET /chats/{session_id}: mình đang giữ, có ảnh và ghi chú nội bộ.
const detailJson =
    '''
{"session_id":"$sessionId","customer":$_customerJson,"agent":$_agentJson,
 "status":"open","channel":"web","group_id":null,
 "user_id":"$myUserId","user_name":"Nhân Viên A",
 "created_at":"2026-01-01T02:05:00+00:00",
 "updated_at":"2026-01-01T02:05:00+00:00",
 "notes":[{"id":7,"body":"Khách quen","user_id":"$colleagueId",
   "user_name":"Nhân Viên B","agent_id":null,"agent_name":null,
   "mentions":[],"created_at":"2026-01-01T02:05:30Z"}],
 "messages":[{"id":101,"message":"Xin chào","message_type":"user",
   "created_at":"2026-01-01T02:05:00+00:00","attributes":{},
   "user_id":null,"client_id":null,
   "attachments":[{"id":9,"filename":"anh.jpg",
     "file_url":"/tep/anh.jpg?exp=1&sig=fake",
     "content_type":"image/jpeg","file_size":1234,"caption":null}]}]}
''';

/// POST /sessions/{id}/messages.
const sendRequestJson =
    '{"message":"Chào bạn","client_id":"$clientId","files":[]}';
const sendResponseJson =
    '''
{"message":{"id":102,"message":"Chào bạn","message_type":"agent",
  "created_at":"2026-01-01T02:06:00+00:00","attributes":{},
  "user_id":"$myUserId","client_id":"$clientId","attachments":null},
 "delivery_error":null,"can_template":false}
''';

/// Lỗi thường: `detail` là chuỗi.
String errorJson(String detail) => jsonEncode({'detail': detail});

/// Lỗi kiểm dữ liệu 422: `detail` là mảng.
const validationErrorJson =
    '{"detail":[{"loc":["body","message"],"msg":"Field required",'
    '"type":"missing"}]}';

/// Bản mới mỗi lần gọi, sửa thoải mái trong test.
Map<String, dynamic> jsonMap(String source) =>
    jsonDecode(source) as Map<String, dynamic>;

/// Mốc giờ chung, khớp giờ bắt đầu mặc định của FakeClock.
final testNow = DateTime.utc(2026, 1, 1, 2, 10);

const viewOnly = {'view_assigned_chats', 'view_unassigned_chats'};
const manageAssigned = {...viewOnly, 'manage_assigned_chats'};
const manageAll = {'view_all_chats', 'manage_all_chats'};

AppUser testUser({
  String id = myUserId,
  String fullName = 'Nhân Viên A',
  Set<String> permissions = manageAssigned,
}) => AppUser(
  id: id,
  email: 'nhanvien@example.com',
  fullName: fullName,
  organizationId: organizationId,
  roleName: 'Agent',
  permissions: permissions,
);

const testCustomer = Customer(id: customerId, fullName: 'Khách B');
const testAgent = ConversationAgent(
  id: agentId,
  name: 'Bot',
  aiRepliesEnabled: true,
);

ConversationSummary testSummary({
  String id = sessionId,
  Customer customer = testCustomer,
  ConversationAgent agent = testAgent,
  ConversationStatus status = ConversationStatus.open,
  DateTime? updatedAt,
  String channel = 'web',
  String? groupId,
  String? userId,
  String? userName,
  DateTime? handedOverAt,
  String? channelPageName,
  bool? channelAiEnabled,
  String? title,
  String? sentimentLabel,
  DateTime? snoozedUntil,
  DateTime? aiPausedUntil,
  DateTime? importedAt,
  int messageCount = 1,
  String? lastMessage = 'Xin chào',
}) => ConversationSummary(
  sessionId: id,
  customer: customer,
  agent: agent,
  status: status,
  updatedAt: updatedAt ?? DateTime.utc(2026, 1, 1, 2, 5),
  channel: channel,
  groupId: groupId,
  userId: userId,
  userName: userName,
  handedOverAt: handedOverAt,
  channelPageName: channelPageName,
  channelAiEnabled: channelAiEnabled,
  title: title,
  sentimentLabel: sentimentLabel,
  snoozedUntil: snoozedUntil,
  aiPausedUntil: aiPausedUntil,
  importedAt: importedAt,
  messageCount: messageCount,
  lastMessage: lastMessage,
);

ConversationDetail testDetail({
  String id = sessionId,
  Customer customer = testCustomer,
  ConversationAgent agent = testAgent,
  ConversationStatus status = ConversationStatus.open,
  DateTime? updatedAt,
  String channel = 'web',
  String? groupId,
  String? userId,
  String? userName,
  DateTime? handedOverAt,
  String? channelPageName,
  bool? channelAiEnabled,
  String? title,
  DateTime? aiPausedUntil,
  String? transferReason,
  String? transferDescription,
  List<Message> messages = const [],
  List<ConversationNote> notes = const [],
}) => ConversationDetail(
  sessionId: id,
  customer: customer,
  agent: agent,
  status: status,
  createdAt: DateTime.utc(2026, 1, 1, 2),
  updatedAt: updatedAt ?? DateTime.utc(2026, 1, 1, 2, 5),
  channel: channel,
  groupId: groupId,
  userId: userId,
  userName: userName,
  handedOverAt: handedOverAt,
  channelPageName: channelPageName,
  channelAiEnabled: channelAiEnabled,
  title: title,
  aiPausedUntil: aiPausedUntil,
  transferReason: transferReason,
  transferDescription: transferDescription,
  messages: messages,
  notes: notes,
);

Message testMessage({
  int? id = 101,
  String? text = 'Xin chào',
  MessageType type = MessageType.user,
  DateTime? createdAt,
  Map<String, Object?> attributes = const {},
  ChannelStatus? channelStatus,
  String? agentName,
  String? userId,
  String? userName,
  List<Attachment> attachments = const [],
  List<ProductLine> products = const [],
  String? clientId,
}) => Message(
  id: id,
  message: text,
  messageType: type,
  createdAt: createdAt ?? DateTime.utc(2026, 1, 1, 2, 5),
  attributes: attributes,
  channelStatus: channelStatus,
  agentName: agentName,
  userId: userId,
  userName: userName,
  attachments: attachments,
  products: products,
  clientId: clientId,
);

ConversationNote testNote({
  int id = 7,
  String body = 'Khách quen',
  DateTime? createdAt,
  String? userName = 'Nhân Viên B',
  String? agentName,
}) => ConversationNote(
  id: id,
  body: body,
  createdAt: createdAt ?? DateTime.utc(2026, 1, 1, 2, 5, 30),
  userId: colleagueId,
  userName: userName,
  agentName: agentName,
);
