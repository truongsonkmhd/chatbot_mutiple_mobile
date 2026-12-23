import 'package:chatbot_mutiple_mobile/models/conversation.dart';

import '../../support/fixtures.dart';

InboxCounts testCounts({
  int open = 0,
  int waiting = 0,
  int mine = 0,
  int snoozed = 0,
  Map<String, int> channels = const {},
}) => InboxCounts(
  open: open,
  waitingForHuman: waiting,
  assignedToMe: mine,
  aiHandling: 0,
  negative: 0,
  resolvedByAiToday: 0,
  mentions: 0,
  snoozed: snoozed,
  channels: channels,
);

/// Các hội thoại s0, s1, s2...; khách tên "Khách 0", "Khách 1"...
List<ConversationSummary> summaries(int count, {int from = 0}) => [
  for (var i = from; i < from + count; i++)
    testSummary(
      id: 's$i',
      customer: Customer(id: 'c$i', fullName: 'Khách $i'),
    ),
];
