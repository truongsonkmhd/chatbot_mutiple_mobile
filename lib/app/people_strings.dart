import '../models/conversation.dart';
import '../models/person.dart';
import 'strings.dart';

/// Chữ của phần khách hàng.
abstract final class PeopleStrings {
  static const title = 'Khách hàng';

  // Danh sách
  static const searchHint = 'Tìm tên, SĐT hoặc email';
  static const searchLabel = 'Tìm khách hàng';
  static const loading = 'Đang tải khách hàng…';
  static const loadFailed = 'Không tải được danh sách khách hàng.';
  static const denied =
      'Tài khoản hoặc gói dịch vụ chưa được dùng phần này. Hãy nhờ quản trị '
      'viên.';
  static const filterGroup = 'Lọc theo nhóm';
  static const filters = 'Bộ lọc';
  static const filterStage = 'Lọc theo giai đoạn';
  static const allStages = 'Mọi giai đoạn';
  static String searchEmpty(String query) => 'Không tìm thấy khách "$query".';
  static const filterEmpty = 'Không có khách nào ở mục này.';
  static String groupEmpty(PeopleGroup group) => switch (group) {
    PeopleGroup.identified => 'Chưa có khách hàng nào.',
    PeopleGroup.anonymous => 'Không có khách ẩn danh nào.',
    PeopleGroup.signedIn => 'Chưa có khách nào đăng nhập.',
  };

  static String groupLabel(PeopleGroup group) => switch (group) {
    PeopleGroup.identified => 'Đã biết',
    PeopleGroup.anonymous => 'Ẩn danh',
    PeopleGroup.signedIn => 'Đã đăng nhập',
  };

  static String stageLabel(PersonStage stage) => switch (stage) {
    PersonStage.visitor => 'Mới ghé',
    PersonStage.lead => 'Tiềm năng',
    PersonStage.customer => 'Khách hàng',
    PersonStage.unknown => 'Chưa rõ',
  };

  static String stats(PeopleStats stats) =>
      'Tiềm năng mới trong 7 ngày: ${stats.newLeads}. '
      'Khách hàng: ${stats.customers}.';

  static const anonymous = 'Khách ẩn danh';
  static const qualified = 'Đạt chuẩn';

  /// Vài ký tự đầu của mã, để phân biệt khách ẩn danh.
  static String shortId(String id) =>
      '#${id.length <= 8 ? id : id.substring(0, 8)}';

  static String nameOf({String? name, String? email, String? phone}) =>
      name ?? email ?? phone ?? anonymous;

  static String? sourceLabel(PersonSource source) {
    final page = Uri.tryParse(source.pageUrl ?? '');
    if (page != null && page.host.isNotEmpty) {
      return page.path == '/' ? page.host : '${page.host}${page.path}';
    }
    final channel = source.channel;
    return channel == null ? null : AppStrings.channelLabel(channel);
  }

  static String rowLabel(List<String?> parts) => [
    for (final part in parts)
      if (part != null && part.isNotEmpty) part,
  ].join(', ');

  // Chi tiết
  static const personTitle = 'Thông tin khách';
  static const personLoading = 'Đang tải thông tin khách…';
  static const personLoadFailed = 'Không tải được thông tin khách.';
  static const personGone = 'Không còn khách này trong danh sách.';
  static const contact = 'Liên hệ';
  static const phone = 'Số điện thoại';
  static const email = 'Email';
  static const source = 'Nguồn';
  static const missing = 'Chưa có';
  static const copyPhone = 'Chép số điện thoại';
  static const copyEmail = 'Chép email';
  static const phoneCopied = 'Đã chép số điện thoại.';
  static const emailCopied = 'Đã chép email.';
  static const summary = 'Tóm tắt của AI';
  static const attributes = 'Thông tin thu được';
  static const attributesEmpty = 'Chưa thu được thông tin nào.';
  static const timeline = 'Dòng thời gian';
  static const timelineEmpty = 'Chưa có mốc nào.';
  static const conversations = 'Cuộc trò chuyện';
  static const conversationsEmpty = 'Chưa có cuộc trò chuyện nào.';
  static const noMessage = 'Chưa có tin nhắn';

  static String at(DateTime time, DateTime now) =>
      '${AppStrings.clockTime(time)}, ${AppStrings.dayLabel(time, now)}';

  static String status(ConversationStatus status) => switch (status) {
    ConversationStatus.open => 'Đang mở',
    ConversationStatus.transferred => 'Đang chờ nhân viên',
    ConversationStatus.closed => 'Đã đóng',
    ConversationStatus.unknown => AppStrings.chipUnknown,
  };

  static String attributeLabel(String key) => switch (key) {
    'name' || 'full_name' => 'Tên',
    'email' => email,
    'phone' => phone,
    'company' => 'Công ty',
    _ => key.replaceAll('_', ' ').trim(),
  };

  static String attributeValue(Object? value) => switch (value) {
    null || '' => missing,
    true => 'Có',
    false => 'Không',
    final List<Object?> items => items.map(attributeValue).join(', '),
    final Map<String, Object?> fields => [
      for (final MapEntry(:key, :value) in fields.entries)
        '${attributeLabel(key)}: ${attributeValue(value)}',
    ].join(', '),
    _ => '$value',
  };

  // Đánh dấu là khách
  static const mark = 'Đánh dấu là khách';
  static const marking = 'Đang đánh dấu…';
  static const markTitle = 'Đánh dấu người này là khách hàng?';
  static const markBody = 'App chưa có cách bỏ đánh dấu.';
  static const marked = 'Đã đánh dấu là khách hàng.';
  static const markFailed = 'Chưa đánh dấu được.';
  static const identifyFirst =
      'Hãy thêm số điện thoại trước khi đánh dấu là khách.';

  // Sửa
  static const edit = 'Sửa tên, số điện thoại';
  static const editTitle = 'Sửa thông tin khách';
  static const name = 'Tên khách';
  static const nameRequired = 'Hãy nhập tên khách.';
  static const phoneHelp =
      'Kèm mã nước, ví dụ +84 900 000 001. Để trống là xoá số.';
  static const phoneInvalid =
      'Số chưa đúng. Hãy nhập kèm mã nước, ví dụ +84 900 000 001.';
  static const phoneTaken = 'Số này đang là của một khách khác.';
  static const phoneLocked =
      'Không đổi được: WhatsApp dùng số này để nhận ra khách.';
  static const save = 'Lưu';
  static const saving = 'Đang lưu…';
  static const saved = 'Đã lưu thông tin khách.';
  static const saveFailed = 'Chưa lưu được.';
  static const writeDenied = 'Bạn không có quyền sửa thông tin khách.';
  static const outcomeUnknown =
      'Chưa rõ máy chủ đã lưu chưa. Hãy xem lại trước khi thử lại.';
}
