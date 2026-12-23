import 'package:flutter/widgets.dart' show WidgetBuilder;

import '../../models/conversation.dart';
import '../../models/message.dart';
import '../../models/outgoing_message.dart';

/// Một mục trong khung tin nhắn. [key] không đổi khi tin được server lưu.
sealed class ThreadItem {
  const ThreadItem(this.key);
  final String key;

  /// null khi không đứng theo giờ.
  DateTime? get time => null;

  /// Lệnh gửi Zalo và tin nó trở thành dùng chung một khoá.
  static String zaloKey(String commandId) => 'z$commandId';
}

final class EntryItem extends ThreadItem {
  const EntryItem(super.key, this.entry, {this.day});
  final ThreadEntry entry;

  /// Khác null khi mở đầu một ngày mới.
  final DateTime? day;

  @override
  DateTime get time => _timeOf(entry);
}

/// Mục tự vẽ, không phải tin trong hội thoại.
final class WidgetItem extends ThreadItem {
  const WidgetItem(super.key, this.builder, {this.time});
  final WidgetBuilder builder;

  @override
  final DateTime? time;
}

/// Thẻ tóm tắt chuyển giao.
final class HandoverItem extends ThreadItem {
  const HandoverItem({this.reason, this.description}) : super('handover');
  final String? reason;
  final String? description;
}

List<ThreadItem> buildThreadItems(
  List<ThreadEntry> entries,
  ConversationDetail detail,
) {
  final reason = detail.transferReason?.trim() ?? '';
  final description = detail.transferDescription?.trim() ?? '';
  final items = <ThreadItem>[];
  DateTime? previous;
  var handoverPending = reason.isNotEmpty || description.isNotEmpty;

  void addHandover() {
    handoverPending = false;
    items.add(
      HandoverItem(
        reason: reason.isEmpty ? null : reason,
        description: description.isEmpty ? null : description,
      ),
    );
  }

  for (final (index, entry) in entries.indexed) {
    if (handoverPending && _isAfterHandover(entry, detail.handedOverAt)) {
      addHandover();
    }
    final at = _timeOf(entry).toLocal();
    final sameDay =
        previous != null &&
        previous.year == at.year &&
        previous.month == at.month &&
        previous.day == at.day;
    items.add(EntryItem(_keyOf(entry, index), entry, day: sameDay ? null : at));
    previous = at;
  }
  if (handoverPending) addHandover();
  return items;
}

/// Không rõ giờ chuyển giao thì lấy câu trả lời đầu tiên của nhân viên.
bool _isAfterHandover(ThreadEntry entry, DateTime? handedOverAt) =>
    switch (entry) {
      ServerEntry(:final message) =>
        handedOverAt == null
            ? message.messageType == MessageType.agent
            : message.createdAt.isAfter(handedOverAt),
      OutgoingEntry() => true,
      NoteEntry() => false,
    };

DateTime _timeOf(ThreadEntry entry) => switch (entry) {
  ServerEntry(:final message) => message.createdAt,
  OutgoingEntry(:final outgoing) => outgoing.createdAt,
  NoteEntry(:final note) => note.createdAt,
};

String _keyOf(ThreadEntry entry, int index) => switch (entry) {
  ServerEntry(message: Message(:final zaloCommandId?)) => ThreadItem.zaloKey(
    zaloCommandId,
  ),
  ServerEntry(message: Message(:final clientId?)) => 'c$clientId',
  ServerEntry(message: Message(:final id?)) => 'm$id',
  ServerEntry() => 'i$index',
  OutgoingEntry(:final outgoing) => 'c${outgoing.clientId}',
  NoteEntry(:final note) => 'n${note.id}',
};
