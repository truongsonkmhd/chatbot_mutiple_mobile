import '../models/conversation.dart';
import '../models/outgoing_attachment.dart';

/// Toàn bộ chữ tiếng Việt của app, gom một chỗ để sau này dịch.
abstract final class AppStrings {
  static const appName = 'ChatBotMulti';

  // Chung
  static const retry = 'Thử lại';
  static const cancel = 'Huỷ';
  static const close = 'Đóng';
  static const you = 'Bạn';
  static const visitor = 'Khách';
  static const aiAgent = 'Trợ lý AI';
  static const loading = 'Đang tải…';
  static const errorNetwork = 'Mất kết nối. Kiểm tra mạng rồi thử lại.';
  static const errorStorage =
      'Máy này chưa lưu được phiên đăng nhập. Hãy mở khoá máy rồi thử lại.';
  static const errorUnknown = 'Đã xảy ra lỗi. Vui lòng thử lại.';

  /// Đã có dữ liệu cũ trên màn hình.
  static String offlineSince(DateTime loadedAt) =>
      'Mất kết nối. Đang hiện dữ liệu lúc ${clockTime(loadedAt)}.';

  // Màn hình cấu hình
  static const configTitle = 'Chưa đặt địa chỉ máy chủ';
  static const configBody =
      'Bản cài này thiếu địa chỉ máy chủ hoặc địa chỉ không hợp lệ. '
      'Hãy nhờ người phát hành app gửi bản cài khác.';
  static const configHint =
      'Khi build, thêm --dart-define=API_BASE_URL=https://ten-may-chu. '
      'Chỉ ghi tên máy chủ, không thêm đường dẫn.';

  // Đăng nhập
  static const loginTitle = 'Chào mừng trở lại';
  static const loginSubtitle = 'Đăng nhập để tiếp tục vào Hộp thư';
  static const email = 'Email';
  static const emailHint = 'email@vidu.com';
  static const password = 'Mật khẩu';
  static const showPassword = 'Hiện mật khẩu';
  static const hidePassword = 'Ẩn mật khẩu';
  static const signIn = 'Đăng nhập';
  static const signingIn = 'Đang đăng nhập…';
  static const forgotPassword = 'Quên mật khẩu? Hãy nhờ quản trị viên đặt lại.';
  static const emailRequired = 'Hãy nhập email.';
  static const passwordRequired = 'Hãy nhập mật khẩu.';
  static const loginWrongCredentials = 'Email hoặc mật khẩu không đúng.';
  static const loginTooMany = 'Thử sai nhiều lần. Đợi 1 phút rồi thử lại.';
  static const loginServerError =
      'Máy chủ đang gặp lỗi. Đợi một lát rồi thử lại.';
  static const loginNetwork =
      'Không kết nối được máy chủ, kiểm tra mạng rồi thử lại.';
  static const loginForbidden =
      'Tài khoản này không đăng nhập bằng mật khẩu được. '
      'Hãy nhờ quản trị viên.';
  static const sessionExpired =
      'Phiên đăng nhập đã hết hạn. Hãy đăng nhập lại.';
  static const signedOutLocallyOnly =
      'Đã đăng xuất trên máy này, nhưng chưa báo được cho máy chủ.';

  // Tài khoản và đăng xuất
  static const account = 'Tài khoản';
  static const signOut = 'Đăng xuất';
  static const signOutTitle = 'Đăng xuất khỏi máy này?';
  static const signOutBody =
      'Tài khoản của bạn sẽ hiện ngoại tuyến, kể cả khi bản web đang mở.';
  static String signOutUnsent(int count) =>
      'Còn $count tin chưa gửi. Đăng xuất sẽ làm mất các tin này.';
  static const noAccess =
      'Tài khoản của bạn không có quyền xem Hộp thư. '
      'Hãy nhờ quản trị viên.';

  // Hộp thư
  static const inbox = 'Hộp thư';
  static const sort = 'Sắp xếp';
  static const sortNewest = 'Mới nhất';
  static const sortWaitingLongest = 'Chờ lâu nhất';
  static const views = 'Mục';
  static const channels = 'Kênh';
  static const quickViews = 'Lối tắt mục hay dùng';
  static const quickWaiting = 'Chờ';
  static const quickMine = 'Của bạn';
  static const quickAll = 'Tất cả';
  static const searchHint = 'Tìm tên khách, SĐT hoặc tin nhắn';
  static const searchLabel = 'Tìm cuộc trò chuyện';
  static const clearSearch = 'Xoá nội dung tìm';
  static const conversationsLoading = 'Đang tải cuộc trò chuyện…';
  static const loadingMore = 'Đang tải thêm…';
  static const inboxLoadFailed = 'Không tải được cuộc trò chuyện.';
  static const newUpdates = 'Có cập nhật mới';

  static String withCount(String label, int count) => '$label ($count)';
  static String searchEmpty(String query) =>
      'Không có cuộc trò chuyện nào khớp với “$query”.';
  static String waitingAnnounce(int count) =>
      'Có $count khách đang chờ nhân viên';

  static String sortLabel(InboxSort sort) => switch (sort) {
    InboxSort.newest => sortNewest,
    InboxSort.waitingLongest => sortWaitingLongest,
  };

  static String viewLabel(InboxView view) => switch (view) {
    InboxView.mine => 'Hộp thư của bạn',
    InboxView.mentions => 'Nhắc đến bạn',
    InboxView.waiting => 'Chờ nhân viên',
    InboxView.open => 'Tất cả đang mở',
    InboxView.ai => 'AI đang xử lý',
    InboxView.resolvedByAi => 'AI đã giải quyết',
    InboxView.closed => 'Đã đóng',
    InboxView.negative => 'Cảm xúc tiêu cực',
    InboxView.snoozed => 'Đã hoãn',
  };

  static String viewEmpty(InboxView view) => switch (view) {
    InboxView.mine => 'Chưa có gì được giao cho bạn.',
    InboxView.mentions => 'Chưa ai nhắc đến bạn trong cuộc trò chuyện đang mở.',
    InboxView.waiting => 'Không có ai đang chờ nhân viên.',
    InboxView.open => 'Không có cuộc trò chuyện đang mở.',
    InboxView.ai => 'AI không có cuộc trò chuyện nào đang diễn ra.',
    InboxView.resolvedByAi => 'Hôm nay AI chưa giải quyết cuộc trò chuyện nào.',
    InboxView.closed => 'Không có cuộc trò chuyện đã đóng.',
    InboxView.negative => 'Hiện không có khách hàng không hài lòng.',
    InboxView.snoozed => 'Không có cuộc trò chuyện nào đang hoãn.',
  };

  static String channelEmpty(String channel) =>
      'Không có cuộc trò chuyện ${channelLabel(channel)} đang mở.';

  /// Kênh lạ giữ tên gốc.
  static String channelLabel(String channel) => switch (channel) {
    '' || 'web' => 'Chat trên web',
    'zalo_personal' => 'Zalo cá nhân',
    'whatsapp' => 'WhatsApp',
    'messenger' => 'Messenger',
    'instagram' => 'Instagram',
    'telegram' => 'Telegram',
    'slack' => 'Slack',
    'email' => 'Email',
    'sms' => 'SMS',
    'line' => 'LINE',
    'shopify' => 'Shopify',
    'api' => 'API',
    _ => channel,
  };

  static String customerName(Customer customer) {
    for (final name in [customer.fullName, customer.email, customer.phone]) {
      if (name != null && name.trim().isNotEmpty) return name.trim();
    }
    return visitor;
  }

  // Chip trạng thái
  static const chipClosed = 'Đã đóng';
  static const chipPaused = 'AI đang tạm dừng';
  static const chipSomeoneElse = 'Nhân viên khác';
  static const chipImported = 'Đã nhập';
  static const chipNegative = 'Tiêu cực';
  static const chipUnknown = 'Chưa rõ trạng thái';

  /// Chờ từ chừng này phút trở lên là lâu.
  static const waitingLateMinutes = 8;

  static const ai = 'AI';
  static String chipAi(String agent) => 'AI · $agent';
  static String chipWaiting(DateTime since, DateTime now) {
    final minutes = minutesSince(since, now);
    final text = minutes < 1 ? 'Đang chờ' : 'Đang chờ ${elapsed(since, now)}';
    return minutes >= waitingLateMinutes ? '$text · đã lâu' : text;
  }

  static String chipSnoozed(DateTime until, DateTime now) =>
      'Đã hoãn · ${_snoozeTime(until, now)}';

  /// Nhãn đọc cho cả dòng hội thoại.
  static String conversationLabel({
    required String name,
    required String channel,
    required String status,
    required String time,
    required String preview,
  }) => [
    'Cuộc trò chuyện với $name',
    channel,
    status,
    time,
    preview,
  ].where((part) => part.isNotEmpty).join(', ');

  // Chi tiết hội thoại
  static const backToList = 'Quay lại danh sách trò chuyện';
  static const toList = 'Về danh sách';
  static const moreActions = 'Thêm thao tác';
  static const refreshConversation = 'Làm mới cuộc trò chuyện';
  static const messages = 'Tin nhắn';
  static const conversationEmpty = 'Chưa có tin nhắn nào.';
  static const conversationLoadFailed =
      'Không mở được cuộc trò chuyện này. Kiểm tra mạng rồi thử lại.';
  static const conversationGone =
      'Cuộc trò chuyện này không còn hoặc bạn không có quyền xem.';
  static const pickConversation = 'Chọn một cuộc trò chuyện để đọc tại đây.';
  static const today = 'Hôm nay';
  static const yesterday = 'Hôm qua';
  static String scrollToLatest(int count) =>
      count > 0 ? 'Xuống tin mới nhất, $count tin mới' : 'Xuống tin mới nhất';

  // Tin nhắn
  static const yourTeam = 'Nhóm của bạn';
  static const colleague = 'Đồng nghiệp';
  static const messageUnsupported = 'Tin này chưa xem được trên app.';
  static const imageLoadFailed = 'Không tải được ảnh.';
  static const zaloMediaMissing =
      'Ảnh hoặc tin thoại: mở ứng dụng Zalo để xem.';
  static const internalNote = 'Ghi chú nội bộ';
  static const noteAuthorUnknown = 'Một đồng nghiệp';
  static const handoverTitle = 'Tóm tắt chuyển giao';
  static const sending = 'Đang gửi…';
  static const statusSent = 'Đã gửi';
  static const statusDelivered = 'Đã nhận';
  static const statusRead = 'Đã xem';
  static const notSent = 'Chưa gửi';
  static const resend = 'Gửi lại';
  static const compose = 'Soạn lại';
  static const discard = 'Bỏ tin';
  static const discardTitle = 'Bỏ tin chưa gửi này?';
  static const discardBody =
      'Tin sẽ bị xoá khỏi máy. Nếu máy chủ đã nhận được thì tin vẫn hiện '
      'trong cuộc trò chuyện.';
  static String discardBodyWith(List<OutgoingAttachment> attachments) =>
      'Tin và ${attachmentCount(attachments)} kèm theo sẽ bị xoá khỏi máy. '
      'Nếu máy chủ đã nhận được thì tin vẫn hiện trong cuộc trò chuyện.';
  static const movedToDraft =
      'Đã đưa tin về nháp. Nháp hiện lại khi bạn giữ cuộc trò chuyện này.';
  static const notDelivered = 'Không gửi được';
  static const deliveryBlocked = 'Chưa gửi được: Meta đã chặn câu trả lời này';

  // Ghi chú nội bộ
  static const noteMaxLength = 4000;
  static const writeNote = 'Viết ghi chú nội bộ';
  static const notePrivate = 'Khách không thấy ghi chú này';
  static const noteHint = 'Viết cho đồng nghiệp…';
  static const closeNote = 'Đóng ghi chú';
  static const saveNote = 'Lưu';
  static const savingNote = 'Đang lưu…';
  static const noteOutcomeUnknown =
      'Chưa rõ ghi chú đã lưu chưa. Xem lại trước khi gửi lại.';
  static const errorNoteForbidden =
      'Bạn không có quyền ghi chú trong cuộc trò chuyện này.';

  // Gửi ảnh và tệp
  static const addImage = 'Thêm ảnh';
  static const addAttachment = 'Thêm ảnh hoặc tệp';
  static const fromLibrary = 'Chọn từ thư viện';
  static const fromCamera = 'Chụp ảnh';
  static const fromFiles = 'Chọn tệp';
  static const imageLimitReached =
      'Đã đủ ${OutgoingAttachment.maxPerMessage} ảnh cho một tin.';
  static const attachmentLimitReached =
      'Đã đủ ${OutgoingAttachment.maxPerMessage} ảnh, tệp cho một tin.';
  static const attachmentsTrimmed =
      'Mỗi tin tối đa ${OutgoingAttachment.maxPerMessage} ảnh, tệp nên một số '
      'đã bị bỏ.';
  static const imagePermissionTitle = 'Chưa có quyền dùng ảnh';
  static const imagePermissionBody =
      'Mở ứng dụng Cài đặt của máy, tìm $appName trong danh sách ứng dụng, '
      'bật quyền Ảnh rồi quay lại đây thử lại.';
  static const cameraPermissionTitle = 'Chưa có quyền dùng máy ảnh';
  static const cameraPermissionBody =
      'Mở ứng dụng Cài đặt của máy, tìm $appName trong danh sách ứng dụng, '
      'bật quyền Máy ảnh rồi quay lại đây thử lại.';
  static const processingImages = 'Đang xử lý ảnh…';
  static const readingFiles = 'Đang đọc tệp…';
  static const imagesUnreadable =
      'Có ảnh không đọc được. Hãy chọn lại, bỏ ảnh đó ra.';
  static const filesUnreadable =
      'Có tệp không đọc được. Hãy tải tệp về máy rồi chọn lại, hoặc bỏ tệp '
      'đó ra.';
  static const attachmentsGone =
      'Ảnh hoặc tệp không còn trong máy. Hãy chọn lại.';
  static const attachmentsUnsupported = 'Kênh này không nhận ảnh, tệp.';
  static const _removeFiles = 'Kênh này chỉ nhận ảnh. Hãy bỏ tệp ra rồi gửi.';

  /// Vì sao kênh không nhận [attachments]; null là nhận hết.
  static String? unsupported(
    List<OutgoingAttachment> attachments,
    AttachmentSupport support,
  ) => attachments.every(support.accepts)
      ? null
      : support == AttachmentSupport.none
      ? '$attachmentsUnsupported Hãy bỏ ra rồi gửi.'
      : _removeFiles;

  static const heldBack = 'Tin này dừng lại vì ảnh, tệp gửi cùng bị lỗi.';
  static const understood = 'Đã hiểu';
  static const libraryUnavailable = 'Không mở được thư viện ảnh. Thử lại sau.';
  static const cameraUnavailable = 'Không mở được máy ảnh. Thử lại sau.';
  static const filesUnavailable = 'Không mở được trình chọn tệp. Thử lại sau.';
  static String removeImage(int number) => 'Ảnh $number, bỏ';
  static String imageCount(int count) => '$count ảnh';
  static String imagesRejected(int count) =>
      'Đã bỏ $count ảnh vì quá nặng hoặc sai loại.';

  /// "PDF · 1,2 MB".
  static String fileInfo(OutgoingAttachment file) => [
    file.filename.split('.').last.toUpperCase(),
    fileSize(file.bytes.length),
  ].join(' · ');
  static String fileLabel(String name, int size) => '$name (${fileSize(size)})';
  static String removeFile(OutgoingAttachment file) =>
      'Tệp ${fileLabel(file.filename, file.bytes.length)}, bỏ';

  /// "2 ảnh", "1 tệp", "2 ảnh và 1 tệp".
  static String attachmentCount(List<OutgoingAttachment> attachments) {
    final photos = attachments.where((a) => a.isImage).length;
    final files = attachments.length - photos;
    return [
      if (photos > 0) imageCount(photos),
      if (files > 0) '$files tệp',
    ].join(' và ');
  }

  /// Nêu tên vài tệp đầu, còn lại chỉ đếm.
  static String filesRejected(List<RejectedFile> files) {
    const shown = 3;
    return [
      for (final (:name, :problem) in files.take(shown))
        '${_shortName(name)}: ${_fileProblem(problem)}.',
      if (files.length > shown)
        'Và ${files.length - shown} tệp khác không thêm được.',
    ].join(' ');
  }

  static String _shortName(String name) => name.runes.length <= 40
      ? name
      : '${String.fromCharCodes(name.runes.take(39))}…';

  static String _fileProblem(FileProblem problem) => switch (problem) {
    FileProblem.wrongType => 'chỉ gửi được PDF, Word, Excel, TXT và CSV',
    FileProblem.tooLarge =>
      'nặng quá ${fileSize(OutgoingAttachment.maxFileBytes)}',
    FileProblem.empty => 'tệp rỗng',
    FileProblem.unreadable => 'tệp hỏng hoặc không đúng loại',
    FileProblem.overLimit =>
      'đã đủ ${OutgoingAttachment.maxPerMessage} ảnh, tệp',
  };

  static String aiMessageLabel(String agent) => '✦ $agent · AI';

  static String noteAuthor(ConversationNote note) {
    final agent = note.agentName?.trim() ?? '';
    if (agent.isNotEmpty) return '$agent (AI)';
    final user = note.userName?.trim() ?? '';
    return user.isEmpty ? noteAuthorUnknown : user;
  }

  /// Lý do lạ hiện như server ghi.
  static String transferReason(String reason) => switch (reason) {
    'UNABLE_TO_ANSWER' => 'Không trả lời được',
    'NEED_MORE_INFO' => 'Cần thêm thông tin',
    'KNOWLEDGE_GAP' => 'Kho kiến thức không có câu trả lời',
    'NEED_TO_CALL' => 'Muốn được gọi điện',
    'NEED_TO_EMAIL' => 'Muốn nhận email',
    'NEED_TO_MEET' => 'Muốn hẹn gặp',
    'FRUSTRATED' => 'Khách hàng đang bực bội',
    'REPEAT_INSTRUCTIONS' => 'Liên tục phải lặp lại',
    'DIRECT_REQUEST' => 'Yêu cầu gặp nhân viên',
    'HIGH_PRIORITY_ISSUE' => 'Vấn đề ưu tiên cao',
    'COMPLIANCE_ISSUE' => 'Vấn đề tuân thủ',
    _ => reason,
  };

  /// "850 byte", "12 KB", "1,2 MB".
  static String fileSize(int bytes) {
    if (bytes < 1024) return '$bytes byte';
    var size = bytes / 1024;
    var unit = 'KB';
    if (size >= 1024) {
      size /= 1024;
      unit = 'MB';
    }
    final text = size
        .toStringAsFixed(1)
        .replaceFirst(RegExp(r'\.0$'), '')
        .replaceFirst('.', ',');
    return '$text $unit';
  }

  // Banner
  static const bannerYou = 'Bạn đang xử lý cuộc trò chuyện này';
  static const bannerNobody = 'Chưa ai tiếp nhận.';
  static const bannerClosed = 'Cuộc trò chuyện này đã đóng';
  static const bannerViewOnly =
      'Tài khoản của bạn chỉ xem được cuộc trò chuyện này.';
  static const bannerZaloPersonal =
      'Zalo cá nhân: app chỉ xem được. Hãy trả lời trên bản web.';

  static String bannerAi(String agent) =>
      '$agent đang trả lời cuộc trò chuyện này';
  static String bannerWaiting(String name, DateTime since, DateTime now) =>
      '$name đã chờ ${waitDuration(minutesSince(since, now))}.';
  static String bannerHandedOver(String agent) =>
      '$agent đã chuyển giao cuộc trò chuyện này.';
  static String bannerTeamAnswering(String channel) =>
      'Nhóm của bạn đang trả lời từ ${channelLabel(channel)}.';
  static String bannerPausedUntil(String agent, DateTime until, DateTime now) =>
      '$agent tạm dừng đến ${pausedUntil(until, now)}.';
  static String bannerPausedNoEnd(String agent) =>
      '$agent tạm dừng cho đến khi bạn trả lại.';
  static String bannerPausedWhileYou(String agent) =>
      'Bạn đang xử lý, $agent tạm dừng';
  static String bannerColleague(String name) =>
      '$name đang xử lý cuộc trò chuyện này';

  // Thao tác
  static const takeOver = 'Tiếp nhận';
  static const release = 'Trả lại cho AI';
  static const reopen = 'Mở lại';
  static const closeConversation = 'Đóng cuộc trò chuyện';
  static const takeOverTitle = 'Tiếp nhận cuộc trò chuyện này?';
  static const closeTitle = 'Đóng cuộc trò chuyện này?';
  static const takenOver = 'Đã tiếp nhận cuộc trò chuyện';
  static const closed = 'Đã đóng cuộc trò chuyện';
  static const reopened = 'Đã mở lại cuộc trò chuyện';
  static String released(String agent) => 'Đã trả lại cho $agent';

  /// [fromAi]: AI đang giữ. [canHandBack]: trợ lý còn bật AI.
  static String takeOverBody({
    required String agent,
    required String name,
    required bool fromAi,
    required bool canHandBack,
  }) => [
    fromAi
        ? '$agent ngừng trả lời và bạn sẽ trả lời $name thay thế.'
        : 'Bạn sẽ trả lời $name.',
    if (canHandBack) 'Bạn có thể trả lại cho AI bất cứ lúc nào.',
  ].join(' ');

  static String closeBody(String name, {required bool asksForRating}) =>
      asksForRating
      ? '$name sẽ được thông báo cuộc trò chuyện đã kết thúc '
            'và được mời đánh giá.'
      : '$name sẽ được thông báo cuộc trò chuyện đã kết thúc.';

  // Giao cho đồng nghiệp
  static const assign = 'Giao cho…';
  static const assignButton = 'Giao';
  static const assigning = 'Đang giao…';
  static const assignSheetTitle = 'Giao cho đồng nghiệp';
  static const teammateSearch = 'Tìm tên hoặc email';
  static const teammateOnline = 'Đang trực';
  static const teammatesLoading = 'Đang tải danh sách đồng nghiệp…';
  static const teammatesLoadFailed =
      'Không tải được danh sách đồng nghiệp. Vui lòng thử lại.';
  static const teammatesEmpty = 'Chưa có đồng nghiệp nào khác để giao.';
  static String teammatesNoMatch(String query) =>
      'Không có đồng nghiệp nào khớp với “$query”.';
  static String assignTitle(String name) =>
      'Giao cuộc trò chuyện này cho $name?';
  static const assignCustomerNotified =
      'Khách có thể nhận tin báo người tiếp nhận.';
  static const assignLosesAccess =
      'Sau khi giao, bạn có thể không xem được cuộc trò chuyện này nữa.';
  static String assigned(String name) => 'Đã giao cho $name';
  static const assignOutcomeUnknown =
      'Chưa rõ đã giao được chưa. Xem lại trước khi giao lại.';
  static const errorAssignForbidden =
      'Bạn không có quyền giao, hoặc đồng nghiệp khác đang giữ '
      'cuộc trò chuyện này.';
  static const errorAssignNotFound =
      'Chưa giao được: đồng nghiệp hoặc cuộc trò chuyện này không còn.';

  // Lỗi thao tác
  static String errorUnsent(int count) =>
      'Còn $count tin chưa gửi. '
      'Hãy đợi gửi xong, gửi lại hoặc bỏ tin trước.';
  static const errorTaken = 'Đồng nghiệp vừa tiếp nhận cuộc trò chuyện này.';
  static const errorNotHolder = 'Bạn không còn giữ cuộc trò chuyện này.';
  static const errorAlreadyClosed = bannerClosed;
  static const errorMessageRejected =
      'Không gửi được tin này. Hãy kiểm tra rồi thử lại.';
  static const errorImageRejected =
      'Máy chủ không nhận ảnh này. Hãy soạn lại, bỏ hoặc đổi ảnh.';
  static const errorFileRejected =
      'Máy chủ không nhận tệp này. Hãy soạn lại, bỏ hoặc đổi tệp.';
  static const errorCloseNotHolder =
      'Chỉ người đang xử lý cuộc trò chuyện này mới đóng được';
  static const errorCloseFailed =
      'Chưa đóng được. Kiểm tra kết nối và thử lại.';
  static const errorReleaseFailed = 'Chưa trả lại được cho AI.';
  static const errorReopenFailed = 'Chưa mở lại được cuộc trò chuyện.';

  // Ô soạn
  static const composerLabel = 'Trả lời khách hàng';
  static const composerHint = 'Nhập tin nhắn';
  static const send = 'Gửi';
  static const messageMaxLength = 20000;
  static const messageCounterFrom = 19000;

  // Thời gian. Luôn đổi sang giờ của máy trước khi hiện.
  static int minutesSince(DateTime from, DateTime now) {
    final minutes = now.difference(from).inMinutes;
    return minutes < 0 ? 0 : minutes;
  }

  /// "vừa xong", "6 phút", "3 giờ", "2 ngày", từ 7 ngày "15 thg 12".
  static String elapsed(DateTime from, DateTime now) {
    final minutes = minutesSince(from, now);
    if (minutes < 1) return 'vừa xong';
    if (minutes < 60) return '$minutes phút';
    final hours = minutes ~/ 60;
    if (hours < 24) return '$hours giờ';
    final days = hours ~/ 24;
    return days < 7 ? '$days ngày' : _date(from.toLocal(), now.toLocal());
  }

  /// "6 phút", "2 giờ 5 phút"; ít nhất 1 phút.
  static String waitDuration(int minutes) {
    if (minutes < 60) return '${minutes < 1 ? 1 : minutes} phút';
    final rest = minutes % 60;
    final hours = '${minutes ~/ 60} giờ';
    return rest == 0 ? hours : '$hours $rest phút';
  }

  /// "14:30".
  static String clockTime(DateTime at) {
    final local = at.toLocal();
    return '${_two(local.hour)}:${_two(local.minute)}';
  }

  /// "Hôm nay", "Hôm qua", "Thứ Hai, 15 thg 12".
  static String dayLabel(DateTime at, DateTime now) {
    final day = at.toLocal();
    final today = now.toLocal();
    return switch (_daysBetween(day, today)) {
      0 => AppStrings.today,
      1 => yesterday,
      _ => '${_weekdays[day.weekday - 1]}, ${_date(day, today)}',
    };
  }

  /// "14:30", "14:30 ngày mai", "14:30, Thứ Hai, 15 thg 12".
  static String pausedUntil(DateTime until, DateTime now) {
    final day = until.toLocal();
    final today = now.toLocal();
    final time = clockTime(until);
    return switch (_daysBetween(today, day)) {
      0 => time,
      1 => '$time ngày mai',
      _ => '$time, ${_weekdays[day.weekday - 1]}, ${_date(day, today)}',
    };
  }

  static const _weekdays = [
    'Thứ Hai',
    'Thứ Ba',
    'Thứ Tư',
    'Thứ Năm',
    'Thứ Sáu',
    'Thứ Bảy',
    'Chủ Nhật',
  ];

  static String _snoozeTime(DateTime until, DateTime now) {
    final day = until.toLocal();
    final time = clockTime(until);
    final days = _daysBetween(now.toLocal(), day);
    if (days == 0) return time;
    return days < 7
        ? '$time ${_weekdays[day.weekday - 1]}'
        : '$time, ${_date(day, now.toLocal())}';
  }

  static String _date(DateTime day, DateTime today) {
    final text = '${day.day} thg ${day.month}';
    return day.year == today.year ? text : '$text, ${day.year}';
  }

  /// Tính theo ngày lịch, không lệch khi đổi giờ mùa hè.
  static int _daysBetween(DateTime from, DateTime to) => DateTime.utc(
    to.year,
    to.month,
    to.day,
  ).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

  static String _two(int value) => value.toString().padLeft(2, '0');
}
