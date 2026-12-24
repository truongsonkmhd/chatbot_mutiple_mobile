import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../../app/app.dart' show confirmSignOut;
import '../../app/push_controller.dart';
import '../../app/push_strings.dart';
import '../../app/sections.dart';
import '../../app/strings.dart';
import '../../app/theme.dart';
import '../../core/clock.dart';
import '../../models/conversation.dart';
import '../../models/user.dart';
import '../../repositories/auth_repository.dart';
import '../../repositories/inbox_repository.dart';
import '../common/search_box.dart';
import '../common/stale_strip.dart';
import '../push/push_prompt_strip.dart';
import '../push/push_settings_screen.dart';
import 'conversation_tile.dart';
import 'inbox_view_model.dart';
import 'open_conversation.dart';

class InboxScreen extends StatefulWidget {
  const InboxScreen({
    super.key,
    required this.auth,
    required this.inbox,
    required this.clock,
    required this.onOpen,
    this.unsentCount,
    this.push,
    this.sections = const [],
    this.handled,
  });

  final AuthRepository auth;
  final InboxRepository inbox;
  final Clock clock;

  /// Hoàn tất khi người dùng quay về từ chi tiết.
  final Future<void> Function(String sessionId) onOpen;

  /// Số tin chưa gửi, để cảnh báo trước khi đăng xuất.
  final int Function()? unsentCount;

  /// null thì không có phần thông báo.
  final PushController? push;

  /// Các phần khác của app.
  final List<AppSection> sections;

  /// Báo khi tình trạng hội thoại ở cột bên cạnh vừa đổi.
  final Listenable? handled;

  @override
  State<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends State<InboxScreen> {
  /// Còn cách đáy chừng này thì tải tiếp.
  static const _loadMoreDistance = 400.0;

  late final InboxViewModel _viewModel;
  late final AppLifecycleListener _lifecycle;
  final _scroll = ScrollController();
  final _search = TextEditingController();
  int? _lastWaiting;

  @override
  void initState() {
    super.initState();
    _viewModel = InboxViewModel(inbox: widget.inbox, clock: widget.clock)
      ..addListener(_announceWaiting)
      ..start();
    _lifecycle = AppLifecycleListener(
      onHide: _viewModel.hide,
      onShow: _viewModel.show,
    );
    widget.handled?.addListener(_onHandled);
  }

  @override
  void dispose() {
    widget.handled?.removeListener(_onHandled);
    _lifecycle.dispose();
    _viewModel.dispose();
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  /// Hội thoại che danh sách thì thôi: đằng nào cũng tải lại khi quay về.
  void _onHandled() {
    if (OpenConversation.of(context) != null) _viewModel.reload();
  }

  void _announceWaiting() {
    final waiting = _viewModel.counts?.waitingForHuman;
    if (waiting == null) return;
    final before = _lastWaiting;
    _lastWaiting = waiting;
    if (before == null || waiting <= before) return;
    unawaited(
      SemanticsService.sendAnnouncement(
        View.of(context),
        AppStrings.waitingAnnounce(waiting),
        TextDirection.ltr,
      ),
    );
  }

  Future<void> _open(String sessionId) async {
    FocusScope.of(context).unfocus();
    await widget.onOpen(sessionId);
    if (mounted) _viewModel.reload();
  }

  void _clearSearch() {
    _search.clear();
    _viewModel.clearSearch();
  }

  void _showUpdates() {
    _viewModel.applyUpdates();
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  bool _onScroll(ScrollNotification notification) {
    if (notification.depth != 0) return false;
    _onMetrics(notification.metrics);
    return false;
  }

  void _onMetrics(ScrollMetrics metrics) {
    _viewModel.setAtTop(metrics.pixels <= 0);
    if (metrics.extentAfter < _loadMoreDistance && !_viewModel.loadMoreFailed) {
      unawaited(_viewModel.loadMore());
    }
  }

  Future<void> _showViews() async {
    FocusScope.of(context).unfocus();
    final picked = await showModalBottomSheet<_Selection>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => _ViewsSheet(
        counts: _viewModel.counts,
        selected: (view: _viewModel.view, channel: _viewModel.channel),
      ),
    );
    final view = picked?.view;
    if (!mounted || view == null) return;
    _viewModel.select(view, channel: picked?.channel);
  }

  Future<void> _showAccount() async {
    FocusScope.of(context).unfocus();
    final user = _user;
    if (user == null) return;
    final push = widget.push;
    final action = await showModalBottomSheet<_AccountChoice>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => _AccountSheet(
        user: user,
        hasPush: push != null,
        sections: [
          for (final section in widget.sections)
            if (section.tab == null && section.visible(user)) section,
        ],
      ),
    );
    if (!mounted) return;
    switch (action) {
      case _SignOut():
        await _signOut();
      case _OpenSection(:final section):
        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (context) => section.builder(context, widget.onOpen),
          ),
        );
      case _OpenPush() when push != null:
        await Navigator.of(context).push<void>(
          MaterialPageRoute(builder: (_) => PushSettingsScreen(push: push)),
        );
      default:
    }
  }

  Future<void> _signOut() => confirmSignOut(
    context,
    widget.auth,
    unsentCount: widget.unsentCount?.call() ?? 0,
  );

  Widget _accountIcon() {
    final user = _user;
    final avatar = widget.sections.firstOrNull?.leading;
    return user == null || avatar == null
        ? const Icon(Icons.account_circle_outlined)
        : avatar(user);
  }

  /// Chiều cao tối thiểu để còn hiện hàng lọc nhanh.
  static const double _quickBarNeeds = 120;

  AppUser? get _user => switch (widget.auth.state) {
    SignedIn(:final user) => user,
    _ => null,
  };

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_viewModel, widget.auth, _search]),
    builder: (context, _) => PopScope(
      // Back: đang tìm thì xoá tìm trước, sau đó mới thoát.
      canPop: _search.text.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _clearSearch();
      },
      child: Scaffold(
        backgroundColor: Theme.of(context).colorScheme.surface,
        appBar: AppBar(
          titleSpacing: 0,
          title: _searchField(),
          actions: [
            PopupMenuButton<InboxSort>(
              tooltip: AppStrings.sort,
              icon: const Icon(Icons.sort),
              initialValue: _viewModel.sort,
              onSelected: _viewModel.setSort,
              itemBuilder: (context) => [
                for (final sort in InboxSort.values)
                  CheckedPopupMenuItem(
                    value: sort,
                    checked: sort == _viewModel.sort,
                    child: Text(AppStrings.sortLabel(sort)),
                  ),
              ],
            ),
            IconButton(
              tooltip: AppStrings.account,
              onPressed: () => unawaited(_showAccount()),
              icon: _accountIcon(),
            ),
          ],
        ),
        body: SafeArea(
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppSizes.maxContentWidth,
              ),
              child: LayoutBuilder(
                builder: (context, box) => Column(
                  children: [
                    // Bàn phím che gần hết màn nằm ngang: nhường chỗ cho danh sách.
                    if (box.maxHeight >= _quickBarNeeds)
                      _QuickBar(
                        view: _viewModel.channel == null
                            ? _viewModel.view
                            : null,
                        counts: _viewModel.counts,
                        onSelect: _viewModel.select,
                        onMore: () => unawaited(_showViews()),
                        title: _title,
                      ),
                    Expanded(
                      child: PushPromptStrip(
                        push: widget.push,
                        child: StaleStrip(text: _staleText, child: _body()),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  String get _title {
    final view = _viewModel.view;
    if (view == null) return AppStrings.inbox;
    return _labelWithCount((
      view: view,
      channel: _viewModel.channel,
    ), _viewModel.counts);
  }

  /// Dải báo khi còn dữ liệu cũ mà lượt tải gần nhất lỗi.
  String? get _staleText {
    final loadedAt = _viewModel.loadedAt;
    if (_viewModel.rows == null || loadedAt == null) return null;
    return switch (_viewModel.problem) {
      null || InboxProblem.denied => null,
      InboxProblem.offline => AppStrings.offlineSince(loadedAt),
      InboxProblem.other => AppStrings.inboxLoadFailed,
    };
  }

  Widget _searchField() => SearchBox(
    controller: _search,
    label: AppStrings.searchLabel,
    hint: AppStrings.searchHint,
    maxLength: InboxViewModel.maxSearchLength,
    onChanged: _viewModel.searchChanged,
    onClear: _clearSearch,
  );

  Widget _body() {
    final rows = _viewModel.rows;
    if (_viewModel.problem == InboxProblem.denied) {
      return _Message(
        AppStrings.noAccess,
        action: AppStrings.signOut,
        onAction: () => unawaited(_signOut()),
      );
    }
    if (rows == null) {
      return switch (_viewModel.problem) {
        null => const _Loading(),
        final problem => _Message(
          problem == InboxProblem.offline
              ? AppStrings.errorNetwork
              : AppStrings.inboxLoadFailed,
          action: AppStrings.retry,
          onAction: _viewModel.retry,
        ),
      };
    }
    return RefreshIndicator(
      onRefresh: _viewModel.refresh,
      child: rows.isEmpty ? _Message(_emptyText) : _list(rows),
    );
  }

  String get _emptyText {
    if (_viewModel.search.isNotEmpty) {
      return AppStrings.searchEmpty(_viewModel.search);
    }
    if (_viewModel.channel case final channel?) {
      return AppStrings.channelEmpty(channel);
    }
    return AppStrings.viewEmpty(_viewModel.view ?? InboxView.open);
  }

  Widget _list(List<ConversationSummary> rows) {
    final now = widget.clock.now();
    final myUserId = _user?.id ?? '';
    final openSessionId = OpenConversation.of(context);
    final hasFooter = _viewModel.hasMore || _viewModel.loadingMore;
    return Stack(
      children: [
        // Màn cao: 25 dòng chưa đủ để cuộn thì vẫn tải tiếp.
        NotificationListener<ScrollMetricsNotification>(
          onNotification: (notification) {
            if (notification.depth == 0) _onMetrics(notification.metrics);
            return false;
          },
          child: NotificationListener<ScrollNotification>(
            onNotification: _onScroll,
            child: ListView.separated(
              controller: _scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              itemCount: rows.length + (hasFooter ? 1 : 0),
              separatorBuilder: (_, _) =>
                  const Divider(indent: ConversationTile.textInset),
              itemBuilder: (context, index) {
                if (index == rows.length) return _footer();
                final row = rows[index];
                return ConversationTile(
                  key: ValueKey(row.sessionId),
                  conversation: row,
                  myUserId: myUserId,
                  now: now,
                  selected: row.sessionId == openSessionId,
                  onTap: () => unawaited(_open(row.sessionId)),
                );
              },
            ),
          ),
        ),
        if (_viewModel.hasUpdates)
          Positioned(
            top: AppSpacing.sm,
            left: AppSpacing.lg,
            right: AppSpacing.lg,
            child: Center(
              child: Semantics(
                liveRegion: true,
                child: FilledButton.icon(
                  onPressed: _showUpdates,
                  icon: const Icon(Icons.arrow_upward, size: 18),
                  label: const Text(AppStrings.newUpdates),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _footer() => Padding(
    padding: const EdgeInsets.all(AppSpacing.lg),
    child: _viewModel.loadMoreFailed
        ? Column(
            children: [
              const Text(
                AppStrings.inboxLoadFailed,
                textAlign: TextAlign.center,
              ),
              TextButton(
                onPressed: () => unawaited(_viewModel.loadMore()),
                child: const Text(AppStrings.retry),
              ),
            ],
          )
        : const Text(AppStrings.loadingMore, textAlign: TextAlign.center),
  );
}

typedef _Selection = ({InboxView? view, String? channel});

int? _countOf(InboxView view, InboxCounts counts) => switch (view) {
  InboxView.mine => counts.assignedToMe,
  InboxView.mentions => counts.mentions,
  InboxView.waiting => counts.waitingForHuman,
  InboxView.open => counts.open,
  InboxView.ai => counts.aiHandling,
  InboxView.resolvedByAi => counts.resolvedByAiToday,
  InboxView.negative => counts.negative,
  InboxView.snoozed => counts.snoozed,
  InboxView.closed => null,
};

String _labelWithCount(
  ({InboxView view, String? channel}) selection,
  InboxCounts? counts,
) {
  final (:view, :channel) = selection;
  final label = channel == null
      ? AppStrings.viewLabel(view)
      : AppStrings.channelLabel(channel);
  final count = switch (counts) {
    null => null,
    _ when channel != null => counts.channels[channel] ?? 0,
    _ => _countOf(view, counts),
  };
  return count == null ? label : AppStrings.withCount(label, count);
}

class _QuickBar extends StatelessWidget {
  const _QuickBar({
    required this.view,
    required this.counts,
    required this.onSelect,
    required this.onMore,
    required this.title,
  });

  /// null khi đang xem theo kênh.
  final InboxView? view;
  final InboxCounts? counts;
  final ValueChanged<InboxView> onSelect;
  final VoidCallback onMore;

  /// Mục đang xem, hiện ra khi nó không có nút riêng.
  final String title;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final other = !const [
      InboxView.waiting,
      InboxView.mine,
      InboxView.open,
    ].contains(view);
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
      ),
      child: Semantics(
        container: true,
        explicitChildNodes: true,
        label: AppStrings.quickViews,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.sm,
            0,
            AppSpacing.sm,
            0,
          ),
          child: Row(
            children: [
              _item(context, InboxView.waiting, AppStrings.quickWaiting),
              _item(context, InboxView.mine, AppStrings.quickMine),
              _item(context, InboxView.open, AppStrings.quickAll),
              TextButton.icon(
                style: _style(
                  other ? scheme.onSurface : scheme.onSurfaceVariant,
                  line: other ? scheme.primary : null,
                ),
                onPressed: onMore,
                icon: const Icon(Icons.tune, size: 18),
                label: Text(other ? title : AppStrings.views),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _item(BuildContext context, InboxView item, String label) {
    final scheme = Theme.of(context).colorScheme;
    final colors = AppColors.of(context);
    final selected = item == view;
    final count = counts == null ? null : _countOf(item, counts!);
    final urgent = item == InboxView.waiting && (count ?? 0) > 0;
    return Semantics(
      selected: selected,
      child: TextButton(
        style: _style(
          selected
              ? scheme.onSurface
              : urgent
              ? colors.warn
              : scheme.onSurfaceVariant,
          line: selected ? scheme.primary : null,
        ),
        onPressed: () => onSelect(item),
        child: Text(count == null ? label : AppStrings.withCount(label, count)),
      ),
    );
  }

  /// [line]: vạch dưới của mục đang chọn.
  static ButtonStyle _style(Color foreground, {Color? line}) =>
      TextButton.styleFrom(
        foregroundColor: foreground,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
        minimumSize: const Size.square(AppSizes.minTouch),
        shape: LinearBorder.bottom(
          side: line == null
              ? BorderSide.none
              : BorderSide(color: line, width: 3),
        ),
        textStyle: TextStyle(
          fontSize: 15,
          fontWeight: line == null ? FontWeight.w500 : FontWeight.w700,
        ),
      );
}

class _ViewsSheet extends StatelessWidget {
  const _ViewsSheet({required this.counts, required this.selected});

  final InboxCounts? counts;
  final _Selection selected;

  @override
  Widget build(BuildContext context) {
    final channels = (counts?.channels.keys.toList() ?? [])
      ..sort(
        (a, b) =>
            AppStrings.channelLabel(a).compareTo(AppStrings.channelLabel(b)),
      );
    final showSnoozed =
        (counts?.snoozed ?? 0) > 0 || selected.view == InboxView.snoozed;
    return SafeArea(
      top: false,
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.only(bottom: AppSpacing.lg),
        children: [
          for (final view in const [
            InboxView.mine,
            InboxView.mentions,
            InboxView.waiting,
            InboxView.open,
            InboxView.snoozed,
            InboxView.ai,
            InboxView.resolvedByAi,
            InboxView.closed,
            InboxView.negative,
          ])
            if (view != InboxView.snoozed || showSnoozed) _tile(context, view),
          if (channels.isNotEmpty) ...[
            const Divider(),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.lg,
                AppSpacing.lg,
                AppSpacing.xs,
              ),
              child: Semantics(
                header: true,
                child: Text(
                  AppStrings.channels,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ),
            for (final channel in channels)
              _tile(context, InboxView.open, channel: channel),
          ],
        ],
      ),
    );
  }

  Widget _tile(BuildContext context, InboxView view, {String? channel}) {
    final isSelected = selected == (view: view, channel: channel);
    return ListTile(
      selected: isSelected,
      trailing: isSelected ? const Icon(Icons.check) : null,
      title: Text(_labelWithCount((view: view, channel: channel), counts)),
      onTap: () =>
          Navigator.of(context).pop<_Selection>((view: view, channel: channel)),
    );
  }
}

sealed class _AccountChoice {
  const _AccountChoice();
}

final class _OpenPush extends _AccountChoice {
  const _OpenPush();
}

final class _SignOut extends _AccountChoice {
  const _SignOut();
}

final class _OpenSection extends _AccountChoice {
  const _OpenSection(this.section);
  final AppSection section;
}

class _AccountSheet extends StatelessWidget {
  const _AccountSheet({
    required this.user,
    required this.hasPush,
    required this.sections,
  });

  final AppUser user;
  final bool hasPush;
  final List<AppSection> sections;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
      children: [
        ListTile(
          title: Text(
            user.fullName.isEmpty ? user.email : user.fullName,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          subtitle: user.fullName.isEmpty ? null : Text(user.email),
        ),
        const Divider(),
        for (final section in sections)
          ListTile(
            leading: section.leading?.call(user) ?? Icon(section.icon),
            title: Text(section.title),
            onTap: () => Navigator.of(context).pop(_OpenSection(section)),
          ),
        if (hasPush)
          ListTile(
            leading: const Icon(Icons.notifications_outlined),
            title: const Text(PushStrings.title),
            onTap: () => Navigator.of(context).pop(const _OpenPush()),
          ),
        ListTile(
          leading: const Icon(Icons.logout),
          title: const Text(AppStrings.signOut),
          onTap: () => Navigator.of(context).pop(const _SignOut()),
        ),
      ],
    ),
  );
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => const Center(
    child: SingleChildScrollView(
      padding: EdgeInsets.all(AppSpacing.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: AppSpacing.lg,
        children: [
          CircularProgressIndicator(),
          Text(AppStrings.conversationsLoading, textAlign: TextAlign.center),
        ],
      ),
    ),
  );
}

/// Câu báo giữa màn. Luôn kéo được để còn làm mới.
class _Message extends StatelessWidget {
  const _Message(this.text, {this.action, this.onAction});

  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: constraints.maxHeight),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.lg,
            children: [
              if (action == null)
                Icon(
                  Icons.inbox_outlined,
                  size: 56,
                  color: Theme.of(context).colorScheme.outline,
                ),
              Semantics(
                container: true,
                liveRegion: true,
                child: Text(
                  text,
                  style: Theme.of(context).textTheme.bodyLarge,
                  textAlign: TextAlign.center,
                ),
              ),
              if (action case final action?)
                Center(
                  child: FilledButton(onPressed: onAction, child: Text(action)),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}
