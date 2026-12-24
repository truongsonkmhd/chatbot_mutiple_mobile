import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/strings.dart';
import '../../app/theme.dart';
import '../../app/ticket_strings.dart';
import '../../app/zalo_image_strings.dart';
import '../../app/zalo_strings.dart';
import '../../core/clock.dart';
import '../../core/failure.dart';
import '../../models/conversation.dart';
import '../../models/message.dart';
import '../../models/outgoing_attachment.dart';
import '../../models/outgoing_message.dart';
import '../../models/user.dart';
import '../../models/zalo.dart';
import '../../repositories/auth_repository.dart';
import '../../repositories/conversation_repository.dart';
import '../../repositories/image_library.dart';
import '../../repositories/outbox.dart';
import '../../repositories/ticket_repository.dart';
import '../../repositories/zalo_repository.dart';
import '../common/failure_text.dart';
import '../common/stale_strip.dart';
import '../inbox/channel_avatar.dart';
import '../tickets/ticket_create_screen.dart';
import '../tickets/ticket_screen.dart';
import 'composer.dart';
import 'conversation_banner.dart';
import 'conversation_drafts.dart';
import 'conversation_view_model.dart';
import 'message_attachments.dart';
import 'message_bubble.dart';
import 'note_sheet.dart';
import 'teammate_sheet.dart';
import 'thread_items.dart';
import 'thread_notice.dart';
import 'zalo_composer.dart';
import 'zalo_thread_items.dart';

enum _Source { library, camera, files }

class ConversationScreen extends StatefulWidget {
  const ConversationScreen({
    super.key,
    required this.sessionId,
    required this.auth,
    required this.conversations,
    required this.outbox,
    required this.images,
    required this.clock,
    this.zalo,
    this.reloads,
    this.tickets,
    this.onHandled,
  });

  final String sessionId;
  final AuthRepository auth;
  final ConversationRepository conversations;
  final Outbox outbox;
  final ImageLibrary images;
  final Clock clock;

  /// null thì Zalo cá nhân chỉ xem.
  final ZaloChannel? zalo;

  /// Báo khi cần tải lại ngay.
  final Listenable? reloads;

  /// null thì không tạo được phiếu hỗ trợ từ đây.
  final TicketRepository? tickets;

  /// Vừa đổi tình trạng hội thoại xong.
  final VoidCallback? onHandled;

  @override
  State<ConversationScreen> createState() => _ConversationScreenState();
}

class _ConversationScreenState extends State<ConversationScreen> {
  /// Cách đáy trong khoảng này thì tự theo tin mới.
  static const _followDistance = 80.0;

  /// Thấp hơn mức này khi đang gõ thì ẩn banner, nhường chỗ cho tin nhắn.
  static const _shortBody = 400.0;
  static const _noticeDuration = Duration(seconds: 5);

  late final ConversationViewModel _viewModel;
  late final ConversationDrafts _drafts;
  late final AppLifecycleListener _lifecycle;
  late final TextEditingController _composer;
  final _composerFocus = FocusNode();
  final _scroll = ScrollController();
  final _newSliver = GlobalKey();

  List<ThreadItem> _items = const [];

  /// Các mục có lúc mở màn. Chúng nằm trên tâm cuộn, mục mới nằm dưới, nên
  /// thêm mục mới không đẩy phần đang đọc.
  /// Tin trong hàng gửi luôn đứng cuối nên không tính vào đây.
  Set<String>? _history;

  /// Các mục đã thấy; mục chưa thấy được đếm trên nút xuống cuối.
  Set<String> _seen = const {};
  bool _follow = true;
  bool _confirming = false;

  /// Ảnh và tệp sẽ đi cùng tin đang soạn.
  late List<OutgoingAttachment> _attachments;

  /// Từ lúc mở bảng chọn tới khi có kết quả: chỉ một lượt mỗi lúc.
  bool _picking = false;

  /// Khác null khi đang chờ ảnh hoặc tệp từ máy: khoá Gửi để chúng không rơi
  /// sang tin sau.
  String? _processing;

  /// Báo tạm, nằm dưới khung tin nên không che nút nào.
  String? _notice;
  Timer? _noticeTimer;

  @override
  void initState() {
    super.initState();
    _drafts = ConversationDrafts.of(widget.auth);
    _composer = TextEditingController(text: _drafts.read(widget.sessionId))
      ..addListener(_saveDraft);
    _attachments = _drafts.readAttachments(widget.sessionId);
    _viewModel = ConversationViewModel(
      sessionId: widget.sessionId,
      auth: widget.auth,
      conversations: widget.conversations,
      outbox: widget.outbox,
      clock: widget.clock,
      onNotice: _showMessage,
      zalo: widget.zalo,
      onHandled: widget.onHandled,
    )..addListener(_onChanged);
    _viewModel.start();
    widget.reloads?.addListener(_viewModel.reload);
    _lifecycle = AppLifecycleListener(
      onHide: _viewModel.hide,
      onShow: _viewModel.show,
    );
  }

  @override
  void dispose() {
    _noticeTimer?.cancel();
    _lifecycle.dispose();
    widget.reloads?.removeListener(_viewModel.reload);
    _viewModel.dispose();
    _composer.dispose();
    _composerFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _saveDraft() => _drafts.write(widget.sessionId, _composer.text);

  void _onChanged() => setState(() {
    final detail = _viewModel.detail;
    if (detail == null) {
      _items = const [];
      return;
    }
    _items = buildThreadItems(_viewModel.entries, detail);
    if (_viewModel.zalo case final zalo?) {
      _items = addZaloItems(
        _items,
        zalo,
        agent: detail.agentLabel,
        now: () => _viewModel.now,
        actions: _zaloActions,
      );
    }
    _history ??= {
      for (final item in _items)
        if (item
            case HandoverItem() ||
                EntryItem(entry: ServerEntry() || NoteEntry()))
          item.key,
    };
    if (_follow) _seen = _keys();
  });

  Set<String> _keys() => {for (final item in _items) item.key};

  /// Số mục đầu danh sách nằm trên tâm cuộn.
  int get _historyLength {
    final history = _history ?? const <String>{};
    var length =
        _items.lastIndexWhere(
          (item) => item is! HandoverItem && history.contains(item.key),
        ) +
        1;
    // Thẻ chuyển giao đứng cuối: đi cùng phần trên nếu có từ lúc mở.
    if (length < _items.length &&
        _items[length] is HandoverItem &&
        history.contains(_items[length].key)) {
      length++;
    }
    return length;
  }

  // Cuộn

  bool _onScroll(ScrollNotification notification) {
    if (notification.depth != 0 || notification is! ScrollUpdateNotification) {
      return false;
    }
    final follow = notification.metrics.extentAfter <= _followDistance;
    if (follow != _follow) {
      setState(() {
        _follow = follow;
        if (follow) _seen = _keys();
      });
    }
    return false;
  }

  bool _onMetrics(ScrollMetricsNotification notification) {
    if (notification.depth == 0 && _follow) _jumpToEnd();
    return false;
  }

  void _jumpToEnd() {
    if (!mounted || !_scroll.hasClients) return;
    final position = _scroll.position;
    if (position.extentAfter <= 0 || position.isScrollingNotifier.value) return;
    position.jumpTo(position.maxScrollExtent);
  }

  void _showLatest() {
    setState(() {
      _follow = true;
      _seen = _keys();
    });
    if (!_scroll.hasClients) return;
    // Dừng quán tính đang chạy, nếu có.
    _scroll.jumpTo(_scroll.position.maxScrollExtent);
  }

  // Gửi

  void _send() {
    if (_processing != null) return;
    if (AppStrings.unsupported(_attachments, _support) case final reason?) {
      _showMessage(reason);
      return;
    }
    final wasFollowing = _follow;
    _follow = true;
    final sent = _viewModel.zalo != null
        ? _viewModel.sendZalo(_composer.text, images: _attachments)
        : _viewModel.send(_composer.text, attachments: _attachments);
    if (!sent) {
      _follow = wasFollowing;
      return;
    }
    _composer.clear();
    _setAttachments(const []);
    WidgetsBinding.instance.addPostFrameCallback((_) => _jumpToEnd());
  }

  void _compose(
    String text, {
    List<OutgoingAttachment> attachments = const [],
    bool attachmentsGone = false,
    OutgoingMessage? discard,
  }) {
    if (text.isNotEmpty) {
      final draft = _composer.text.trimRight();
      final combined = draft.isEmpty ? text : '$draft\n$text';
      _composer.value = TextEditingValue(
        text: combined,
        selection: TextSelection.collapsed(offset: combined.length),
      );
    }
    final trimmed = _addToDraft(attachments);
    if (discard != null) _viewModel.discard(discard);
    final canReply = _viewModel.actions.reply;
    if (canReply) _composerFocus.requestFocus();
    _showMessages([
      // Ô soạn đang ẩn: nói rõ tin đã đi đâu.
      if (!canReply) AppStrings.movedToDraft,
      if (attachmentsGone)
        _forZalo
            ? ZaloImageStrings.gone
            : _support == AttachmentSupport.none
            ? AppStrings.attachmentsUnsupported
            : AppStrings.attachmentsGone,
      if (trimmed) _trimmedText,
    ]);
  }

  // Zalo cá nhân

  ZaloThreadActions _zaloActions() {
    final zalo = _viewModel.zalo;
    final canReply = _viewModel.actions.reply;
    final canSend = zalo?.canSend ?? false;
    final canHandleDrafts = _viewModel.canHandleDrafts;
    return (
      busy: _viewModel.running != null,
      onCompose: canReply ? _composeZalo : null,
      onResend: canReply && canSend ? zalo!.resend : null,
      onDiscard: (message) => unawaited(_discardZalo(message)),
      onApprove: canHandleDrafts && canSend
          ? (draft) => unawaited(_approve(draft))
          : null,
      onDiscardDraft: canHandleDrafts
          ? (draft) => unawaited(_onDraft(zalo!.discardDraft(draft)))
          : null,
    );
  }

  void _composeZalo(
    String text, {
    List<OutgoingAttachment> images = const [],
    bool imagesGone = false,
    ZaloOutgoing? discard,
  }) {
    // Thẻ còn lại sau khi soạn: bấm hai lần không nhân đôi chữ.
    final draft = _composer.text.trimRight();
    final already =
        discard == null && (draft == text || draft.endsWith('\n$text'));
    _compose(
      already ? '' : text,
      attachments: images,
      attachmentsGone: imagesGone,
    );
    if (discard != null) _viewModel.zalo?.discard(discard);
  }

  Future<void> _discardZalo(ZaloOutgoing message) async {
    if (_confirming) return;
    _confirming = true;
    final confirmed = await _ask(
      title: AppStrings.discardTitle,
      body: message.images.isEmpty
          ? AppStrings.discardBody
          : AppStrings.discardBodyWith(message.images),
      button: AppStrings.discard,
    );
    _confirming = false;
    if (confirmed && mounted) _viewModel.zalo?.discard(message);
  }

  /// Luôn hỏi lại, kèm nguyên văn sẽ gửi.
  Future<void> _approve(ZaloDraft draft) async {
    final zalo = _viewModel.zalo;
    final detail = _viewModel.detail;
    if (_confirming || zalo == null || detail == null) return;
    _confirming = true;
    final confirmed = await _ask(
      title: ZaloStrings.approveTitle(detail.customerLabel),
      body: draft.text,
      button: ZaloStrings.approve,
    );
    _confirming = false;
    if (!confirmed || !mounted) return;
    // Có người vừa tiếp nhận hoặc đóng trong lúc hỏi.
    if (!_viewModel.canHandleDrafts || _viewModel.running != null) {
      _showMessage(ZaloStrings.draftGone);
      return;
    }
    await _onDraft(zalo.approve(draft));
  }

  Future<void> _onDraft(Future<String?> result) async {
    // Người dùng có thể rời màn trước khi có kết quả.
    final messenger = ScaffoldMessenger.of(context);
    final message = await result;
    if (message == null) return;
    if (mounted) {
      _showMessage(message);
    } else if (messenger.mounted) {
      messenger.showSnackBar(SnackBar(content: Text(message)));
    }
  }

  /// Thôi giữ khi server còn tin chờ thì tin có thể bị huỷ: hỏi trước.
  Future<bool> _leaveWaiting(ThreadAction action) async {
    final count = _viewModel.zalo?.waitingCount ?? 0;
    final leaves =
        action == ThreadAction.close ||
        action == ThreadAction.release ||
        action == ThreadAction.assign;
    return !leaves ||
        count == 0 ||
        await _ask(
          title: ZaloStrings.waitingTitle,
          body: ZaloStrings.waitingBody(count),
          button: ZaloStrings.goOn,
        );
  }

  // Ghi chú nội bộ

  Future<void> _writeNote() async {
    if (_drafts.readNote(widget.sessionId).trim().isEmpty) {
      _drafts.clearNoteUnsure(widget.sessionId);
    }
    _forgetSavedNote();
    final saved = await showNoteSheet(
      context,
      draft: _drafts.readNote(widget.sessionId),
      onChanged: (text) => _drafts.writeNote(widget.sessionId, text),
      onSave: _saveNote,
      isUnsure: () => _drafts.unsureNoteAfter(widget.sessionId) != null,
    );
    if (saved && mounted) _showLatest();
  }

  Future<NoteResult> _saveNote(String text) async {
    final sessionId = widget.sessionId;
    // Lần trước chưa rõ, nay đã thấy trong hội thoại: không lưu lần hai.
    if (_forgetSavedNote()) return (saved: true, unsure: false, error: null);
    // Đánh dấu trước khi gửi: hết phiên giữa chừng thì dấu vẫn còn.
    final unsureAfter = _drafts.unsureNoteAfter(sessionId);
    _drafts.markNoteUnsure(sessionId, newestKnownId: _viewModel.newestNoteId);
    final result = await _viewModel.saveNote(text, unsureAfter: unsureAfter);
    // Tấm nhập có thể đã bị gỡ; ghi chú đã lưu thì nháp vẫn phải hết.
    if (result.saved) _drafts.writeNote(sessionId, '');
    // Lần này bị từ chối không nói gì về lần chưa rõ trước đó.
    if (result.saved || (!result.unsure && unsureAfter == null)) {
      _drafts.clearNoteUnsure(sessionId);
    }
    return result;
  }

  /// Xoá nháp nếu lần lưu chưa rõ hoá ra đã xong.
  bool _forgetSavedNote() {
    final sessionId = widget.sessionId;
    final afterId = _drafts.unsureNoteAfter(sessionId);
    if (afterId == null ||
        !_viewModel.hasMyNote(_drafts.readNote(sessionId), afterId: afterId)) {
      return false;
    }
    _drafts
      ..writeNote(sessionId, '')
      ..clearNoteUnsure(sessionId);
    return true;
  }

  // Ảnh và tệp

  bool get _forZalo => _viewModel.zalo != null;

  AttachmentSupport get _support => _forZalo
      ? AttachmentSupport.images
      : _viewModel.detail?.attachmentSupport ?? AttachmentSupport.none;

  ImageLimits get _limits => _forZalo ? ImageLimits.zalo : ImageLimits.standard;

  String get _trimmedText =>
      _forZalo ? ZaloImageStrings.trimmed : AppStrings.attachmentsTrimmed;

  void _setAttachments(List<OutgoingAttachment> attachments) {
    setState(() => _attachments = attachments);
    _drafts.writeAttachments(widget.sessionId, attachments);
  }

  void _removeAttachment(OutgoingAttachment attachment) => _setAttachments(
    List.unmodifiable(_attachments.where((other) => other != attachment)),
  );

  /// Thêm sau mục đang chờ, giữ các mục đầu. true nếu có mục bị bỏ.
  bool _addToDraft(List<OutgoingAttachment> attachments) {
    if (attachments.isEmpty) return false;
    final all = [
      ..._attachments,
      // "Soạn lại" bấm hai lần không nhân đôi.
      for (final attachment in attachments)
        if (!_attachments.contains(attachment)) attachment,
    ];
    _setAttachments(List.unmodifiable(all.take(_limits.maxCount)));
    return all.length > _limits.maxCount;
  }

  Future<void> _attach() async {
    if (_picking || _attachments.length >= _limits.maxCount) return;
    _picking = true;
    final epoch = widget.auth.epoch;
    // Đã rời màn hoặc đổi phiên thì bỏ kết quả.
    bool abandoned() => !mounted || widget.auth.epoch != epoch;
    _Source? source;
    try {
      source = await _askSource();
      if (source == null || abandoned()) return;
      // Nháp có thể đã nhận thêm hoặc đã gửi trong lúc hỏi.
      final limit = _limits.maxCount - _attachments.length;
      if (limit <= 0) return;
      final (picked, problem) = await _fetch(source, limit);
      if (abandoned()) return;
      final trimmed = _addToDraft(picked);
      _showMessages([
        ?problem,
        if (trimmed) _trimmedText,
        if (picked.isNotEmpty && !_viewModel.actions.reply)
          AppStrings.movedToDraft,
      ]);
    } on ImagePickException catch (exception) {
      if (abandoned()) return;
      switch (exception.error) {
        case ImagePickError.permissionDenied:
          await _showImagePermission(camera: source == _Source.camera);
        case ImagePickError.unreadable:
          _showMessage(
            source == _Source.files
                ? AppStrings.filesUnreadable
                : AppStrings.imagesUnreadable,
          );
        case ImagePickError.unavailable:
          _showUnavailable(source);
      }
    } catch (_) {
      if (!abandoned()) _showUnavailable(source);
    } finally {
      _picking = false;
    }
  }

  /// Những gì dùng được, và câu báo về phần bị bỏ.
  Future<(List<OutgoingAttachment>, String?)> _fetch(
    _Source source,
    int limit,
  ) async {
    setState(
      () => _processing = source == _Source.files
          ? AppStrings.readingFiles
          : AppStrings.processingImages,
    );
    try {
      if (source == _Source.files) {
        final picked = await widget.images.pickFiles(limit: limit);
        return (
          picked.files,
          picked.rejected.isEmpty
              ? null
              : AppStrings.filesRejected(picked.rejected),
        );
      }
      final picked = await (source == _Source.camera
          ? widget.images.capture(fit: _limits)
          : widget.images.pick(limit: limit, fit: _limits));
      return (
        picked.images,
        picked.rejected == 0
            ? null
            : _forZalo
            ? ZaloImageStrings.rejected(picked.rejected, picked.problems)
            : AppStrings.imagesRejected(picked.rejected),
      );
    } finally {
      if (mounted) setState(() => _processing = null);
    }
  }

  void _showUnavailable(_Source? source) => _showMessage(switch (source) {
    _Source.camera => AppStrings.cameraUnavailable,
    _Source.files => AppStrings.filesUnavailable,
    _ => AppStrings.libraryUnavailable,
  });

  bool get _canCreateTicket =>
      widget.tickets != null &&
      switch (widget.auth.state) {
        SignedIn(:final user) => user.canManageTickets,
        _ => false,
      };

  /// Tạo phiếu từ hội thoại này, hoặc mở phiếu nó đã có.
  Future<void> _createTicket() async {
    final tickets = widget.tickets!;
    final navigator = Navigator.of(context);
    FocusScope.of(context).unfocus();
    final ticketId = await navigator.push<String>(
      MaterialPageRoute(
        builder: (_) => TicketCreateScreen(
          auth: widget.auth,
          tickets: tickets,
          sessionId: widget.sessionId,
        ),
      ),
    );
    if (!mounted || ticketId == null) return;
    await navigator.push<void>(
      MaterialPageRoute(
        builder: (_) => TicketScreen(
          ticketId: ticketId,
          auth: widget.auth,
          tickets: tickets,
          loadTeammates: widget.conversations.teammates,
          clock: widget.clock,
        ),
      ),
    );
  }

  Future<_Source?> _askSource() => showModalBottomSheet<_Source>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text(AppStrings.fromLibrary),
              onTap: () => Navigator.of(context).pop(_Source.library),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text(AppStrings.fromCamera),
              onTap: () => Navigator.of(context).pop(_Source.camera),
            ),
            if (_support == AttachmentSupport.imagesAndFiles)
              ListTile(
                leading: const Icon(Icons.insert_drive_file_outlined),
                title: const Text(AppStrings.fromFiles),
                onTap: () => Navigator.of(context).pop(_Source.files),
              ),
          ],
        ),
      ),
    ),
  );

  Future<void> _showImagePermission({required bool camera}) => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      title: Text(
        camera
            ? AppStrings.cameraPermissionTitle
            : AppStrings.imagePermissionTitle,
      ),
      content: Text(
        camera
            ? AppStrings.cameraPermissionBody
            : AppStrings.imagePermissionBody,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text(AppStrings.understood),
        ),
      ],
    ),
  );

  Future<void> _discard(OutgoingMessage message) async {
    if (_confirming) return;
    _confirming = true;
    final confirmed = await _ask(
      title: AppStrings.discardTitle,
      body: message.attachments.isEmpty
          ? AppStrings.discardBody
          : AppStrings.discardBodyWith(message.attachments),
      button: AppStrings.discard,
    );
    _confirming = false;
    if (confirmed && mounted) _viewModel.discard(message);
  }

  void _openImage(Attachment attachment) => unawaited(
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) =>
            ImageViewer(attachment: attachment, viewModel: _viewModel),
      ),
    ),
  );

  // Thao tác

  void _showMessages(List<String> messages) {
    if (messages.isNotEmpty) _showMessage(messages.join(' '));
  }

  void _showMessage(String message) {
    if (!mounted) return;
    _noticeTimer?.cancel();
    _noticeTimer = Timer(_noticeDuration, () => setState(() => _notice = null));
    setState(() => _notice = message);
  }

  Future<void> _run(ThreadAction action) async {
    final detail = _viewModel.detail;
    if (detail == null || _confirming) return;
    if (_viewModel.blockedReason(action) case final reason?) {
      _showMessage(reason);
      return;
    }
    _confirming = true;
    final confirmed =
        await _leaveWaiting(action) &&
        mounted &&
        await _confirm(action, detail);
    _confirming = false;
    if (confirmed && mounted) await _perform(action);
  }

  Future<void> _assign() async {
    if (_confirming) return;
    if (_viewModel.blockedReason(ThreadAction.assign) case final reason?) {
      _showMessage(reason);
      return;
    }
    _confirming = true;
    final epoch = widget.auth.epoch;
    final to = await _leaveWaiting(ThreadAction.assign) && mounted
        ? await _askAssignee()
        : null;
    _confirming = false;
    if (to == null || !mounted || widget.auth.epoch != epoch) return;
    await _perform(ThreadAction.assign, assignee: to);
  }

  /// Chọn người rồi xác nhận; null là thôi.
  Future<Teammate?> _askAssignee() async {
    final to = await showTeammateSheet(
      context,
      load: _viewModel.assignableTeammates,
    );
    if (to == null || !mounted) return null;
    // Có thể đã đổi trong lúc chọn.
    final detail = _viewModel.detail;
    if (detail == null) return null;
    final body = [
      if (detail.userId == null && !detail.isReadOnlyChannel)
        AppStrings.assignCustomerNotified,
      if (!(_viewModel.user?.canViewAllChats ?? false))
        AppStrings.assignLosesAccess,
    ];
    final confirmed = await _ask(
      title: AppStrings.assignTitle(to.label),
      body: body.isEmpty ? null : body.join(' '),
      button: AppStrings.assignButton,
    );
    return confirmed ? to : null;
  }

  Future<void> _perform(ThreadAction action, {Teammate? assignee}) async {
    // Người dùng có thể rời màn trước khi có kết quả.
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final route = ModalRoute.of(context);
    final result = await _viewModel.perform(action, assignee: assignee);
    if (result == null) return;
    final leave =
        result.succeeded &&
        (action == ThreadAction.close || action == ThreadAction.assign);
    if (mounted && !leave) {
      _showMessage(result.message);
      return;
    }
    // Chạm thông báo có thể đã thay màn này bằng hội thoại khác.
    if (mounted && route != null && route.isActive && !route.isFirst) {
      navigator
        ..popUntil((other) => other == route)
        ..pop();
    }
    if (messenger.mounted) {
      messenger.showSnackBar(SnackBar(content: Text(result.message)));
    }
  }

  Future<bool> _confirm(ThreadAction action, ConversationDetail detail) async {
    final (title, body, button) = switch (action) {
      ThreadAction.takeOver => (
        AppStrings.takeOverTitle,
        AppStrings.takeOverBody(
          agent: detail.agentLabel,
          name: detail.customerLabel,
          fromAi:
              detail.handlerFor(_viewModel.user?.id ?? '', _viewModel.now) ==
              ConversationHandler.ai,
          canHandBack: detail.aiAvailable,
        ),
        AppStrings.takeOver,
      ),
      ThreadAction.close => (
        AppStrings.closeTitle,
        detail.isReadOnlyChannel
            ? ZaloStrings.closeBody
            : AppStrings.closeBody(
                detail.customerLabel,
                asksForRating: detail.channel == 'web',
              ),
        AppStrings.closeConversation,
      ),
      ThreadAction.release ||
      ThreadAction.reopen ||
      ThreadAction.assign => (null, null, null),
    };
    if (title == null || body == null || button == null) return true;
    return _ask(title: title, body: body, button: button);
  }

  Future<bool> _ask({
    required String title,
    required String? body,
    required String button,
  }) async {
    // Chạm nhanh hai lần không được đóng luôn màn bên dưới.
    void answer(BuildContext context, bool value) {
      if (ModalRoute.of(context)?.isCurrent ?? false) {
        Navigator.of(context).pop(value);
      }
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(title),
        content: body == null ? null : Text(body),
        actions: [
          TextButton(
            onPressed: () => answer(context, false),
            child: const Text(AppStrings.cancel),
          ),
          FilledButton(
            onPressed: () => answer(context, true),
            child: Text(button),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }

  // Giao diện

  @override
  Widget build(BuildContext context) {
    final detail = _viewModel.detail;
    return Scaffold(
      backgroundColor: AppColors.of(context).threadBackground,
      appBar: _appBar(context, detail),
      body: SafeArea(
        top: false,
        // Phần dưới do [_content] tô, liền màu với ô soạn tin.
        bottom: detail == null,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppSizes.maxContentWidth,
            ),
            child: detail == null
                ? _placeholder()
                : LayoutBuilder(
                    builder: (context, constraints) =>
                        _content(context, detail, constraints.maxHeight),
                  ),
          ),
        ),
      ),
    );
  }

  PreferredSizeWidget _appBar(BuildContext context, ConversationDetail? c) {
    final text = Theme.of(context).textTheme;
    final onHeader = AppColors.of(context).onHeader;
    final actions = _viewModel.actions;
    final busy = _viewModel.running != null;
    final largeText = MediaQuery.textScalerOf(context).scale(10) >= 13;
    final releaseInMenu =
        c != null &&
        actions.release &&
        !ConversationBanner.showsRelease(
          c.handlerFor(_viewModel.user?.id ?? '', _viewModel.now),
        );
    return AppBar(
      leading: IconButton(
        tooltip: AppStrings.backToList,
        onPressed: () => unawaited(Navigator.of(context).maybePop()),
        icon: const BackButtonIcon(),
      ),
      titleSpacing: 0,
      title: c == null
          ? null
          : Row(
              spacing: AppSpacing.sm,
              children: [
                ChannelAvatar(
                  name: c.customerLabel,
                  seed: c.sessionId,
                  channel: c.channel,
                  radius: 18,
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        c.customerLabel,
                        style: text.titleMedium?.copyWith(color: onHeader),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        [
                          AppStrings.channelLabel(c.channel),
                          c.channelPageName?.trim() ?? '',
                          c.title?.trim() ?? '',
                        ].where((part) => part.isNotEmpty).join(' · '),
                        style: text.bodySmall?.copyWith(color: onHeader),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
      actions: [
        if (actions.close && !largeText)
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: onHeader,
              disabledForegroundColor: onHeader,
            ),
            onPressed: busy ? null : () => unawaited(_run(ThreadAction.close)),
            child: ActionLabel(
              AppStrings.close,
              busy: _viewModel.running == ThreadAction.close,
            ),
          ),
        if (c != null)
          PopupMenuButton<VoidCallback>(
            tooltip: AppStrings.moreActions,
            icon: _viewModel.running == ThreadAction.assign
                ? SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: onHeader,
                      semanticsLabel: AppStrings.assigning,
                    ),
                  )
                : null,
            onSelected: (run) => run(),
            itemBuilder: (context) => [
              PopupMenuItem(
                value: _viewModel.reload,
                child: const Text(AppStrings.refreshConversation),
              ),
              if (_viewModel.canWriteNote)
                PopupMenuItem(
                  enabled: !busy,
                  value: () => unawaited(_writeNote()),
                  child: const Text(AppStrings.writeNote),
                ),
              if (actions.assign)
                PopupMenuItem(
                  enabled: !busy,
                  value: () => unawaited(_assign()),
                  child: const Text(AppStrings.assign),
                ),
              if (_canCreateTicket)
                PopupMenuItem(
                  value: () => unawaited(_createTicket()),
                  child: const Text(TicketStrings.create),
                ),
              if (releaseInMenu)
                PopupMenuItem(
                  enabled: !busy,
                  value: () => unawaited(_run(ThreadAction.release)),
                  child: const Text(AppStrings.release),
                ),
              if (actions.close && largeText)
                PopupMenuItem(
                  enabled: !busy,
                  value: () => unawaited(_run(ThreadAction.close)),
                  child: const Text(AppStrings.closeConversation),
                ),
            ],
          ),
      ],
    );
  }

  /// Khi chưa có gì để hiện: đang tải, lỗi, hoặc không xem được.
  Widget _placeholder() {
    final loading = _viewModel.failure == null;
    final gone = _viewModel.gone;
    final handedOverTo = _viewModel.handedOverTo;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: AppSpacing.lg,
          children: [
            if (loading) const CircularProgressIndicator(),
            Semantics(
              container: true,
              liveRegion: true,
              child: Text(
                loading
                    ? AppStrings.conversationsLoading
                    : handedOverTo != null
                    ? AppStrings.assigned(handedOverTo.label)
                    : gone
                    ? AppStrings.conversationGone
                    : AppStrings.conversationLoadFailed,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyLarge,
              ),
            ),
            if (!loading && !gone)
              FilledButton(
                onPressed: _viewModel.retry,
                child: const Text(AppStrings.retry),
              ),
            if (!loading)
              OutlinedButton(
                onPressed: () => unawaited(Navigator.of(context).maybePop()),
                child: const Text(AppStrings.toList),
              ),
          ],
        ),
      ),
    );
  }

  Widget _content(
    BuildContext context,
    ConversationDetail detail,
    double height,
  ) {
    final user = _viewModel.user;
    final canReply = _viewModel.actions.reply;
    // Bàn phím cũng có thể đang mở cho tấm ghi chú nằm trên màn này.
    final typing =
        _composerFocus.hasFocus ||
        MediaQuery.viewInsetsOf(this.context).bottom > 0;
    final typingInShortSpace = canReply && typing && height < _shortBody;
    return Column(
      children: [
        Expanded(
          child: StaleStrip(
            text: _staleText,
            child: ThreadNotice(
              text: _notice,
              child: _items.isEmpty
                  ? const Center(child: Text(AppStrings.conversationEmpty))
                  : _thread(detail),
            ),
          ),
        ),
        if (user != null && !typingInShortSpace)
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: height * (canReply ? .4 : .5),
            ),
            child: SingleChildScrollView(
              child: ConversationBanner(
                conversation: detail,
                user: user,
                actions: _viewModel.actions,
                running: _viewModel.running,
                now: _viewModel.now,
                onAction: (action) => unawaited(_run(action)),
                channelNote: _viewModel.channelNote,
              ),
            ),
          ),
        if (_viewModel.zalo case final zalo? when canReply)
          ZaloComposer(
            controller: _composer,
            focusNode: _composerFocus,
            enabled: _viewModel.running == null,
            lockReason: zalo.lockReason,
            maxHeight: height * (typingInShortSpace ? .75 : .5),
            onSend: _send,
            images: _attachments,
            processing: _processing,
            onAdd: () => unawaited(_attach()),
            onRemove: _removeAttachment,
          )
        else if (canReply)
          Composer(
            controller: _composer,
            focusNode: _composerFocus,
            enabled: _viewModel.running == null,
            maxHeight: height * (typingInShortSpace ? .75 : .5),
            onSend: _send,
            attachments: _attachments,
            support: detail.attachmentSupport,
            processing: _processing,
            onAdd: () => unawaited(_attach()),
            onRemove: _removeAttachment,
          ),
        ColoredBox(
          color: Theme.of(context).colorScheme.surface,
          child: SizedBox(
            width: double.infinity,
            height: MediaQuery.paddingOf(context).bottom,
          ),
        ),
      ],
    );
  }

  /// Dải báo khi còn dữ liệu cũ mà lượt tải gần nhất lỗi.
  String? get _staleText => switch ((_viewModel.failure, _viewModel.loadedAt)) {
    (null, _) => null,
    (NetworkFailure() || TimeoutFailure(), final loadedAt?) =>
      AppStrings.offlineSince(loadedAt),
    (final failure?, _) => failureText(failure),
  };

  Widget _thread(ConversationDetail detail) {
    final historyLength = _historyLength;
    final unseen = _items.where((item) => !_seen.contains(item.key)).length;
    return Stack(
      children: [
        NotificationListener<ScrollMetricsNotification>(
          onNotification: _onMetrics,
          child: NotificationListener<ScrollNotification>(
            onNotification: _onScroll,
            child: Semantics(
              container: true,
              explicitChildNodes: true,
              label: AppStrings.messages,
              child: CustomScrollView(
                controller: _scroll,
                anchor: 1,
                center: _newSliver,
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                slivers: [
                  // Trên tâm: mọc ngược lên, mục 0 nằm sát tâm.
                  _sliver(
                    detail,
                    count: historyLength,
                    at: (index) => historyLength - 1 - index,
                    indexOf: (index) => historyLength - 1 - index,
                  ),
                  _sliver(
                    detail,
                    key: _newSliver,
                    count: _items.length - historyLength,
                    at: (index) => historyLength + index,
                    indexOf: (index) => index - historyLength,
                  ),
                ],
              ),
            ),
          ),
        ),
        if (!_follow)
          Positioned(
            right: AppSpacing.lg,
            bottom: AppSpacing.md,
            child: Badge(
              isLabelVisible: unseen > 0,
              label: ExcludeSemantics(child: Text('$unseen')),
              child: IconButton.filled(
                tooltip: AppStrings.scrollToLatest(unseen),
                style: IconButton.styleFrom(
                  minimumSize: const Size.square(AppSizes.minTouch),
                  backgroundColor: Theme.of(context).colorScheme.surface,
                  foregroundColor: Theme.of(context).colorScheme.primary,
                ),
                onPressed: _showLatest,
                icon: const Icon(Icons.arrow_downward),
              ),
            ),
          ),
      ],
    );
  }

  /// Tin khách ngay sau một tin khách nữa thì không lặp lại ảnh đại diện.
  bool _startsGroup(int itemIndex) {
    bool fromCustomer(ThreadItem item) => switch (item) {
      EntryItem(entry: ServerEntry(:final message)) =>
        message.messageType == MessageType.user,
      _ => false,
    };
    return switch (_items[itemIndex]) {
      EntryItem(day: null) =>
        itemIndex == 0 || !fromCustomer(_items[itemIndex - 1]),
      _ => true,
    };
  }

  Widget _sliver(
    ConversationDetail detail, {
    Key? key,
    required int count,
    required int Function(int index) at,
    required int Function(int itemIndex) indexOf,
  }) {
    final canReply = _viewModel.actions.reply;
    final myUserId = _viewModel.user?.id ?? '';
    final now = _viewModel.now;
    return SliverList.builder(
      key: key,
      itemCount: count,
      findChildIndexCallback: (key) {
        final itemIndex = _items.indexWhere(
          (item) => ValueKey(item.key) == key,
        );
        if (itemIndex < 0) return null;
        final index = indexOf(itemIndex);
        return index < 0 || index >= count ? null : index;
      },
      itemBuilder: (context, index) {
        final item = _items[at(index)];
        return ThreadItemView(
          key: ValueKey(item.key),
          item: item,
          startsGroup: _startsGroup(at(index)),
          conversation: detail,
          myUserId: myUserId,
          now: now,
          imageOf: _viewModel.image,
          onOpenImage: _openImage,
          onReloadImage: _viewModel.reloadImage,
          canReply: canReply,
          busy: _viewModel.running != null,
          onResend: _viewModel.resend,
          keptAttachments: widget.outbox.attachmentsOf,
          onCompose: _compose,
          onDiscard: (message) => unawaited(_discard(message)),
        );
      },
    );
  }
}
