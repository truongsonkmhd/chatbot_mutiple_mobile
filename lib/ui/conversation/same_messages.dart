import '../../models/message.dart';

/// Hai lượt tải hiện ra giống hệt nhau. So từng phần thay vì ghép thành chuỗi,
/// vì chạy sau mỗi lượt tải trên cả hội thoại.
bool sameMessages(List<Message> a, List<Message> b) => _sameList(a, b, _same);

bool _same(Message a, Message b) =>
    a.id == b.id &&
    a.clientId == b.clientId &&
    a.messageType == b.messageType &&
    a.message == b.message &&
    a.createdAt == b.createdAt &&
    a.channelStatus == b.channelStatus &&
    a.agentName == b.agentName &&
    a.userId == b.userId &&
    a.userName == b.userName &&
    _sameJson(a.attributes, b.attributes) &&
    _sameList(a.attachments, b.attachments, _sameAttachment) &&
    _sameList(a.products, b.products, _sameProduct);

/// Bỏ qua link: link ký đổi mỗi lượt.
bool _sameAttachment(Attachment a, Attachment b) =>
    a.id == b.id &&
    a.filename == b.filename &&
    a.contentType == b.contentType &&
    a.fileSize == b.fileSize &&
    a.caption == b.caption;

bool _sameProduct(ProductLine a, ProductLine b) =>
    a.title == b.title && a.price == b.price;

bool _sameList<T>(List<T> a, List<T> b, bool Function(T a, T b) same) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (!same(a[i], b[i])) return false;
  }
  return true;
}

bool _sameJson(Object? a, Object? b) => switch ((a, b)) {
  (final Map<Object?, Object?> a, final Map<Object?, Object?> b) =>
    a.length == b.length &&
        a.entries.every(
          (entry) =>
              b.containsKey(entry.key) && _sameJson(entry.value, b[entry.key]),
        ),
  (final List<Object?> a, final List<Object?> b) => _sameList(a, b, _sameJson),
  _ => a == b,
};
