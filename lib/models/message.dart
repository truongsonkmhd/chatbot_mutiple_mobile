enum MessageType {
  user('user'),
  bot('bot'),
  agent('agent'),
  system('system'),
  product('product'),
  unknown('');

  const MessageType(this.wire);
  final String wire;

  /// Nhận cả tên cũ có đuôi `_message` (`user_message`, `bot_message`...).
  static MessageType fromWire(Object? value) {
    if (value is! String || value.isEmpty) return unknown;
    const suffix = '_message';
    final name = value.endsWith(suffix)
        ? value.substring(0, value.length - suffix.length)
        : value;
    return values.firstWhere((e) => e.wire == name, orElse: () => unknown);
  }
}

enum ChannelStatus {
  sent('sent'),
  delivered('delivered'),
  read('read'),
  failed('failed'),
  unknown('');

  const ChannelStatus(this.wire);
  final String wire;
  static ChannelStatus fromWire(Object? value) =>
      values.firstWhere((e) => e.wire == value, orElse: () => unknown);
}

final class Attachment {
  const Attachment({
    required this.id,
    required this.filename,
    required this.fileUrl,
    required this.contentType,
    required this.fileSize,
    this.caption,
  });

  final int id;
  final String filename;

  /// Mapper đã ghép với origin. URL ký có hạn: không lưu, không log.
  final Uri fileUrl;
  final String contentType;
  final int fileSize;
  final String? caption;
  bool get isImage => contentType.startsWith('image/');
}

/// Một dòng "tên · giá" trong tin loại `product`.
final class ProductLine {
  const ProductLine({required this.title, this.price});
  final String title;
  final String? price;
}

final class Message {
  const Message({
    required this.messageType,
    required this.createdAt,
    this.id,
    this.message,
    this.attributes = const {},
    this.channelStatus,
    this.agentName,
    this.userId,
    this.userName,
    this.attachments = const [],
    this.products = const [],
    this.clientId,
  });

  final int? id;
  final String? message;
  final MessageType messageType;
  final DateTime createdAt;
  final Map<String, Object?> attributes;
  final ChannelStatus? channelStatus;
  final String? agentName;
  final String? userId;
  final String? userName;
  final List<Attachment> attachments;
  final List<ProductLine> products;
  final String? clientId;

  bool get isUndelivered =>
      attributes['delivery_status'] != null ||
      channelStatus == ChannelStatus.failed;

  /// Kênh đang chặn mọi câu trả lời của tài khoản này.
  bool get isDeliveryBlocked => attributes['delivery_blocked'] == true;

  /// Vì sao tin không tới khách, và cách sửa (nếu server có ghi).
  String? get undeliveredReason => _advice('reason');
  String? get undeliveredFix => _advice('fix');

  /// Lệnh gửi Zalo đã thành tin này.
  String? get zaloCommandId => switch (attributes['zalo_command_id']) {
    final String id when id.isNotEmpty => id,
    _ => null,
  };

  /// Số ảnh lệnh Zalo đã gửi. Có thể có trước cả [attachments].
  int get zaloImageCount => switch (attributes['zalo_images']) {
    final int count when count > 0 => count,
    _ => 0,
  };

  bool get isFromPhone => attributes['source'] == 'phone';

  /// Ảnh hoặc tin thoại Zalo mà server không giữ nội dung.
  bool get isMissingZaloMedia =>
      attributes['zalo_media'] == true &&
      attributes['zalo_media_stored'] != true;

  String? _advice(String key) {
    final advice = attributes['delivery_advice'];
    if (advice is! Map) return null;
    final text = advice[key];
    return text is String && text.trim().isNotEmpty ? text.trim() : null;
  }
}

final class ReplyResult {
  const ReplyResult({
    required this.message,
    required this.canTemplate,
    this.deliveryError,
  });
  final Message message;
  final String? deliveryError;
  final bool canTemplate;
}
