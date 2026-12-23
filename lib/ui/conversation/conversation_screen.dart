import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/strings.dart';
import '../../app/theme.dart';
import '../../app/zalo_strings.dart';
import '../../core/clock.dart';
import '../../core/failure.dart';
import '../../models/conversation.dart';
import '../../models/message.dart';
import '../../models/outgoing_image.dart';
import '../../models/outgoing_message.dart';
import '../../models/user.dart';
import '../../models/zalo.dart';
import '../../repositories/auth_repository.dart';
import '../../repositories/conversation_repository.dart';
import '../../repositories/image_library.dart';
import '../../repositories/outbox.dart';
import '../../repositories/zalo_repository.dart';
import '../common/failure_text.dart';
import '../common/stale_strip.dart';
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

enum _ImageSource { library, camera }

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
  });

  final String sessionId;
  final AuthRepository auth;
  final ConversationRepository conversations;
  final Outbox outbox;
  final ImageLibrary images;
  final Clock clock;

  /// null thì Zalo cá nhân chỉ xem.
  final ZaloChannel? zalo;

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

  /// Ảnh sẽ đi cùng tin đang soạn.
  late List<OutgoingImage> _images;

  /// Từ lúc mở bảng chọn tới khi có ảnh: chỉ một lượt mỗi lúc.
  bool _picking = false;

  /// Đang chờ ảnh từ máy: khoá Gửi để ảnh không rơi sang tin sau.
  bool _processingImages = false;

  /// Báo tạm, nằm dưới khung tin nên không che nút nào.
  String? _notice;
  Timer? _noticeTimer;

  @override
  void initState() {
    super.initState();
    _drafts = ConversationDrafts.of(widget.auth);
    _composer = TextEditingController(text: _drafts.read(widget.sessionId))
      ..addListener(_saveDraft);
    _images = _drafts.readImages(widget.sessionId);
    _viewModel = ConversationViewModel(
      sessionId: widget.sessionId,
      auth: widget.auth,
      conversations: widget.conversations,
      outbox: widget.outbox,
      clock: widget.clock,
      onNotice: _showMessage,
      zalo: widget.zalo,
    )..addListener(_onChanged);
    _viewModel.start();
    _lifecycle = AppLifecycleListener(
      onHide: _viewModel.hide,
      onShow: _viewModel.show,
    );
  }

  @override
  void dispose() {
    _noticeTimer?.cancel();
    _lifecycle.dispose();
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
    if (_processingImages) return;
    final wasFollowing = _follow;
    _follow = true;
    final sent = _viewModel.zalo != null
        ? _viewModel.sendZalo(_composer.text)
        : _viewModel.send(_composer.text, images: _images);
    if (!sent) {
      _follow = wasFollowing;
      return;
    }
    _composer.clear();
    _setImages(const []);
    WidgetsBinding.instance.addPostFrameCallback((_) => _jumpToEnd());
  }

  void _compose(
    String text, {
    List<OutgoingImage> images = const [],
    bool imagesGone = false,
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
    final trimmed = _addToDraft(images);
    if (discard != null) _viewModel.discard(discard);
    final canReply = _viewModel.actions.reply;
    if (canReply) _composerFocus.requestFocus();
    _showMessages([
      // Ô soạn đang ẩn: nói rõ tin đã đi đâu.
      if (!canReply) AppStrings.movedToDraft,
      if (imagesGone) AppStrings.imagesGone,
      if (trimmed) AppStrings.imagesTrimmed,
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

  void _composeZalo(String text, {ZaloOutgoing? discard}) {
    // Thẻ còn lại sau khi soạn: bấm hai lần không nhân đôi chữ.
    final draft = _composer.text.trimRight();
    final already =
        discard == null && (draft == text || draft.endsWith('\n$text'));
    _compose(already ? '' : text);
    if (discard != null) _viewModel.zalo?.discard(discard);
  }

  Future<void> _discardZalo(ZaloOutgoing message) async {
    if (_confirming) return;
    _confirming = true;
    final confirmed = await _ask(
      title: AppStrings.discardTitle,
      body: AppStrings.discardBody,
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

  // Ảnh

  void _setImages(List<OutgoingImage> images) {
    setState(() => _images = images);
    _drafts.writeImages(widget.sessionId, images);
  }

  /// Thêm sau ảnh đang chờ, giữ các ảnh đầu. true nếu có ảnh bị bỏ.
  bool _addToDraft(List<OutgoingImage> images) {
    if (images.isEmpty) return false;
    final all = [
      ..._images,
      // "Soạn lại" bấm hai lần không nhân đôi ảnh.
      for (final image in images)
        if (!_images.contains(image)) image,
    ];
    _setImages(List.unmodifiable(all.take(OutgoingImage.maxPerMessage)));
    return all.length > OutgoingImage.maxPerMessage;
  }

  Future<void> _addImages() async {
    if (_picking || _images.length >= OutgoingImage.maxPerMessage) return;
    _picking = true;
    final epoch = widget.auth.epoch;
    // Đã rời màn hoặc đổi phiên thì bỏ kết quả.
    bool abandoned() => !mounted || widget.auth.epoch != epoch;
    var camera = false;
    try {
      final choice = await _askImageSource();
      if (choice == null || abandoned()) return;
      camera = choice == _ImageSource.camera;
      // Nháp có thể đã nhận ảnh hoặc đã gửi trong lúc hỏi.
      final limit = OutgoingImage.maxPerMessage - _images.length;
      if (limit <= 0) return;
      final picked = await _fetchImages(camera: camera, limit: limit);
      if (abandoned()) return;
      final trimmed = _addToDraft(picked.images);
      _showMessages([
        if (picked.rejected > 0) AppStrings.imagesRejected(picked.rejected),
        if (trimmed) AppStrings.imagesTrimmed,
        if (picked.images.isNotEmpty && !_viewModel.actions.reply)
          AppStrings.movedToDraft,
      ]);
    } on ImagePickException catch (exception) {
      if (abandoned()) return;
      switch (exception.error) {
        case ImagePickError.permissionDenied:
          await _showImagePermission(camera: camera);
        case ImagePickError.unreadable:
          _showMessage(AppStrings.imagesUnreadable);
        case ImagePickError.unavailable:
          _showUnavailable(camera: camera);
      }
    } catch (_) {
      if (!abandoned()) _showUnavailable(camera: camera);
    } finally {
      _picking = false;
    }
  }

  Future<PickedImages> _fetchImages({
    required bool camera,
    required int limit,
  }) async {
    setState(() => _processingImages = true);
    try {
      return await (camera
          ? widget.images.capture()
          : widget.images.pick(limit: limit));
    } finally {
      if (mounted) setState(() => _processingImages = false);
    }
  }

  void _showUnavailable({required bool camera}) => _showMessage(
    camera ? AppStrings.cameraUnavailable : AppStrings.libraryUnavailable,
  );

  Future<_ImageSource?> _askImageSource() => showModalBottomSheet<_ImageSource>(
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
              onTap: () => Navigator.of(context).pop(_ImageSource.library),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text(AppStrings.fromCamera),
              onTap: () => Navigator.of(context).pop(_ImageSource.camera),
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
      body: message.images.isEmpty
          ? AppStrings.discardBody
          : AppStrings.discardBodyWithImages(message.images.length),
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
    if (mounted && route != null && !route.isFirst) {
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
      appBar: _appBar(context, detail),
      body: SafeArea(
        top: false,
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
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  c.customerLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  [
                    AppStrings.channelLabel(c.channel),
                    c.channelPageName?.trim() ?? '',
                    c.title?.trim() ?? '',
                  ].where((part) => part.isNotEmpty).join(' · '),
                  style: text.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
      actions: [
        if (actions.close && !largeText)
          TextButton(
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
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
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
          )
        else if (canReply)
          Composer(
            controller: _composer,
            focusNode: _composerFocus,
            enabled: _viewModel.running == null,
            maxHeight: height * (typingInShortSpace ? .75 : .5),
            onSend: _send,
            images: _images,
            processingImages: _processingImages,
            onAddImage: () => unawaited(_addImages()),
            onRemoveImage: (image) => _setImages(
              List.unmodifiable(_images.where((other) => other != image)),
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
                    itemAt: (index) => _items[historyLength - 1 - index],
                    indexOf: (index) => historyLength - 1 - index,
                  ),
                  _sliver(
                    detail,
                    key: _newSliver,
                    count: _items.length - historyLength,
                    itemAt: (index) => _items[historyLength + index],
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
                  backgroundColor: AppColors.of(context).accentSolid,
                  foregroundColor: AppColors.of(context).onAccentSolid,
                ),
                onPressed: _showLatest,
                icon: const Icon(Icons.arrow_downward),
              ),
            ),
          ),
      ],
    );
  }

  Widget _sliver(
    ConversationDetail detail, {
    Key? key,
    required int count,
    required ThreadItem Function(int index) itemAt,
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
        final item = itemAt(index);
        return ThreadItemView(
          key: ValueKey(item.key),
          item: item,
          conversation: detail,
          myUserId: myUserId,
          now: now,
          imageOf: _viewModel.image,
          onOpenImage: _openImage,
          onReloadImage: _viewModel.reloadImage,
          canReply: canReply,
          busy: _viewModel.running != null,
          onResend: _viewModel.resend,
          keptImages: widget.outbox.imagesOf,
          onCompose: _compose,
          onDiscard: (message) => unawaited(_discard(message)),
        );
      },
    );
  }
}
