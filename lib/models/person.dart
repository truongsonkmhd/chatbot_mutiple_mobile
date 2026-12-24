import 'conversation.dart';

/// Nhóm trong danh sách khách.
enum PeopleGroup {
  identified('identified'),
  anonymous('anonymous'),
  signedIn('signed_in');

  const PeopleGroup(this.wire);
  final String wire;
}

enum PersonStage {
  visitor('visitor'),
  lead('lead'),
  customer('customer'),
  unknown('');

  const PersonStage(this.wire);
  final String wire;
  static PersonStage fromWire(Object? value) =>
      values.firstWhere((e) => e.wire == value, orElse: () => unknown);
}

/// Khách đến từ đâu; cả hai có thể trống.
final class PersonSource {
  const PersonSource({this.channel, this.pageUrl});
  final String? channel;
  final String? pageUrl;
}

final class PersonSummary {
  const PersonSummary({
    required this.id,
    required this.stage,
    this.name,
    this.email,
    this.phone,
    this.qualified = false,
    this.source = const PersonSource(),
    this.lastActivity,
  });

  final String id;
  final String? name;
  final String? email;
  final String? phone;
  final PersonStage stage;
  final bool qualified;
  final PersonSource source;
  final DateTime? lastActivity;
}

final class PersonDetail {
  const PersonDetail({
    required this.id,
    required this.stage,
    this.name,
    this.email,
    this.phone,
    this.identified = false,
    this.qualified = false,
    this.source = const PersonSource(),
    this.summary,
    this.attributes = const {},
    this.timeline = const [],
    this.conversations = const [],
  });

  final String id;
  final String? name;
  final String? email;
  final String? phone;

  /// Có cách liên hệ hoặc nhận ra người này; chưa có thì chưa đánh dấu là
  /// khách được.
  final bool identified;
  final PersonStage stage;
  final bool qualified;
  final PersonSource source;
  final String? summary;

  /// Giá trị giữ nguyên kiểu JSON.
  final Map<String, Object?> attributes;
  final List<PersonMilestone> timeline;
  final List<PersonConversation> conversations;
}

final class PersonMilestone {
  const PersonMilestone({required this.stage, required this.at});
  final PersonStage stage;
  final DateTime at;
}

final class PersonConversation {
  const PersonConversation({
    required this.sessionId,
    required this.status,
    this.agentName,
    this.lastMessage,
    this.createdAt,
  });

  final String sessionId;
  final ConversationStatus status;
  final String? agentName;
  final String? lastMessage;
  final DateTime? createdAt;
}

final class PeopleStats {
  const PeopleStats({
    required this.identified,
    required this.anonymous,
    required this.signedIn,
    required this.newLeads,
    required this.customers,
  });

  final int identified;
  final int anonymous;
  final int signedIn;

  /// Trong 7 ngày qua.
  final int newLeads;
  final int customers;

  int of(PeopleGroup group) => switch (group) {
    PeopleGroup.identified => identified,
    PeopleGroup.anonymous => anonymous,
    PeopleGroup.signedIn => signedIn,
  };
}
