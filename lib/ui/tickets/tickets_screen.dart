import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/strings.dart';
import '../../app/theme.dart';
import '../../app/ticket_strings.dart';
import '../../core/clock.dart';
import '../../models/ticket.dart';
import '../../models/user.dart';
import '../../repositories/auth_repository.dart';
import '../../repositories/ticket_repository.dart';
import '../common/section_views.dart';
import '../common/stale_strip.dart';
import 'ticket_create_screen.dart';
import 'ticket_screen.dart';
import 'ticket_tile.dart';
import 'ticket_widgets.dart';
import 'tickets_view_model.dart';

class TicketsScreen extends StatefulWidget {
  const TicketsScreen({
    super.key,
    required this.auth,
    required this.tickets,
    required this.loadTeammates,
    required this.clock,
    required this.onOpenConversation,
  });

  final AuthRepository auth;
  final TicketRepository tickets;
  final Future<List<Teammate>> Function() loadTeammates;
  final Clock clock;

  /// Hoàn tất khi người dùng đóng hội thoại.
  final Future<void> Function(String sessionId) onOpenConversation;

  @override
  State<TicketsScreen> createState() => _TicketsScreenState();
}

class _TicketsScreenState extends State<TicketsScreen> {
  /// Còn cách đáy chừng này thì tải tiếp.
  static const _loadMoreDistance = 400.0;

  late final _viewModel = TicketsViewModel(
    tickets: widget.tickets,
    clock: widget.clock,
    userId: _user?.id ?? '',
  );
  final _scroll = ScrollController();
  final _search = TextEditingController();

  AppUser? get _user => switch (widget.auth.state) {
    SignedIn(:final user) => user,
    _ => null,
  };

  @override
  void initState() {
    super.initState();
    unawaited(_viewModel.load());
  }

  @override
  void dispose() {
    _viewModel.dispose();
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  void _clearSearch() {
    _search.clear();
    _viewModel.clearSearch();
  }

  bool _onMetrics(ScrollMetrics metrics) {
    if (metrics.axis == Axis.vertical &&
        metrics.extentAfter < _loadMoreDistance &&
        !_viewModel.loadMoreFailed) {
      unawaited(_viewModel.loadMore());
    }
    return false;
  }

  void _open(String ticketId) {
    FocusScope.of(context).unfocus();
    unawaited(
      Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => TicketScreen(
            ticketId: ticketId,
            auth: widget.auth,
            tickets: widget.tickets,
            loadTeammates: widget.loadTeammates,
            clock: widget.clock,
            onChanged: _viewModel.apply,
            onOpenConversation: widget.onOpenConversation,
          ),
        ),
      ),
    );
  }

  Future<void> _create() async {
    FocusScope.of(context).unfocus();
    final id = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) =>
            TicketCreateScreen(auth: widget.auth, tickets: widget.tickets),
      ),
    );
    if (!mounted || id == null) return;
    unawaited(_viewModel.load());
    _open(id);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_viewModel, _search, widget.auth]),
    builder: (context, _) {
      final problem = _viewModel.problem;
      final refused = problem?.refused ?? false;
      return Scaffold(
        appBar: AppBar(
          title: const Text(TicketStrings.title),
          actions: [
            if (!refused && (_user?.canManageTickets ?? false))
              IconButton(
                tooltip: TicketStrings.create,
                onPressed: () => unawaited(_create()),
                icon: const Icon(Icons.add),
              ),
          ],
        ),
        body: SafeArea(
          child: ContentWidth(
            child: refused
                ? MessageView(
                    ticketProblemText(problem!, TicketStrings.loadFailed),
                    action: AppStrings.retry,
                    onAction: _viewModel.retry,
                  )
                : Column(
                    children: [
                      _searchField(),
                      Expanded(
                        child: StaleStrip(text: _staleText, child: _list()),
                      ),
                    ],
                  ),
          ),
        ),
      );
    },
  );

  /// Dải báo khi còn dữ liệu cũ mà lượt tải gần nhất lỗi.
  String? get _staleText {
    final loadedAt = _viewModel.loadedAt;
    final problem = _viewModel.problem;
    if (_viewModel.rows == null || loadedAt == null || problem == null) {
      return null;
    }
    return problem == TicketProblem.offline
        ? AppStrings.offlineSince(loadedAt)
        : TicketStrings.loadFailed;
  }

  Widget _searchField() => Padding(
    padding: const EdgeInsets.all(AppSpacing.sm),
    child: Semantics(
      label: TicketStrings.searchLabel,
      child: TextField(
        controller: _search,
        textInputAction: TextInputAction.search,
        autocorrect: false,
        inputFormatters: [
          LengthLimitingTextInputFormatter(TicketsViewModel.maxSearchLength),
        ],
        onChanged: _viewModel.searchChanged,
        decoration: InputDecoration(
          hintText: TicketStrings.searchHint,
          isDense: true,
          prefixIcon: const Icon(Icons.search),
          suffixIcon: _search.text.isEmpty
              ? null
              : IconButton(
                  tooltip: AppStrings.clearSearch,
                  onPressed: _clearSearch,
                  icon: const Icon(Icons.close),
                ),
        ),
      ),
    ),
  );

  Widget _list() => RefreshIndicator(
    onRefresh: _viewModel.load,
    // Màn cao: một trang chưa đủ để cuộn thì vẫn tải tiếp.
    child: NotificationListener<ScrollMetricsNotification>(
      onNotification: (notification) => _onMetrics(notification.metrics),
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) => _onMetrics(notification.metrics),
        child: CustomScrollView(
          controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            SliverToBoxAdapter(child: _filters()),
            _body(),
          ],
        ),
      ),
    ),
  );

  Widget _filters() {
    final query = _viewModel.query;
    final stats = _viewModel.stats;
    final facts = [
      if (_viewModel.rows != null) TicketStrings.total(_viewModel.total),
      if (stats != null && stats.dueSoon > 0)
        TicketStrings.dueSoon(stats.dueSoon),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ChipRow(
          label: TicketStrings.filterGroup,
          children: [
            for (final group in TicketGroup.values)
              _chip(
                _groupLabel(group, stats),
                selected: group == query.group,
                onTap: () => _viewModel.selectGroup(group),
              ),
          ],
        ),
        ChipRow(
          label: TicketStrings.filterOwner,
          children: [
            for (final owner in TicketOwner.values)
              _chip(
                TicketStrings.ownerLabel(owner),
                selected: owner == query.owner,
                onTap: () => _viewModel.selectOwner(owner),
              ),
          ],
        ),
        ChipRow(
          label: TicketStrings.filterPriority,
          children: [
            for (final priority in const [null, ...TicketPriority.choices])
              _chip(
                priority == null
                    ? TicketStrings.anyPriority
                    : TicketStrings.priorityLabel(priority),
                selected: priority == query.priority,
                onTap: () => _viewModel.selectPriority(priority),
              ),
          ],
        ),
        if (facts.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.sm,
            ),
            child: Text(
              facts.join(' '),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        const Divider(),
      ],
    );
  }

  static String _groupLabel(TicketGroup group, TicketStats? stats) {
    final label = TicketStrings.groupLabel(group);
    final count = switch (group) {
      TicketGroup.open => stats?.open,
      TicketGroup.awaiting => stats?.awaitingApproval,
      TicketGroup.done || TicketGroup.all => null,
    };
    return count == null ? label : AppStrings.withCount(label, count);
  }

  Widget _chip(
    String label, {
    required bool selected,
    required VoidCallback onTap,
  }) => ChoiceChip(
    label: Text(label),
    selected: selected,
    onSelected: (_) => onTap(),
  );

  Widget _body() {
    final rows = _viewModel.rows;
    if (rows == null) {
      final problem = _viewModel.problem;
      return SliverFillRemaining(
        hasScrollBody: false,
        child: problem == null
            ? const Padding(
                padding: EdgeInsets.all(AppSpacing.xl),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  spacing: AppSpacing.lg,
                  children: [
                    CircularProgressIndicator(),
                    Text(TicketStrings.loading, textAlign: TextAlign.center),
                  ],
                ),
              )
            : MessageBody(
                ticketProblemText(problem, TicketStrings.loadFailed),
                action: AppStrings.retry,
                onAction: _viewModel.retry,
              ),
      );
    }
    if (rows.isEmpty) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: MessageBody(_emptyText),
      );
    }
    final now = widget.clock.now();
    final hasFooter = _viewModel.hasMore || _viewModel.loadingMore;
    return SliverList.separated(
      itemCount: rows.length + (hasFooter ? 1 : 0),
      separatorBuilder: (_, _) => const Divider(),
      itemBuilder: (context, index) {
        if (index == rows.length) return _footer();
        final row = rows[index];
        return TicketTile(
          key: ValueKey(row.id),
          ticket: row,
          now: now,
          onTap: () => _open(row.id),
        );
      },
    );
  }

  String get _emptyText {
    final query = _viewModel.query;
    if (query.search.isNotEmpty) return TicketStrings.searchEmpty(query.search);
    return query.group == TicketGroup.all &&
            query.priority == null &&
            query.owner == TicketOwner.anyone
        ? TicketStrings.empty
        : TicketStrings.filterEmpty;
  }

  Widget _footer() => Padding(
    padding: const EdgeInsets.all(AppSpacing.lg),
    child: _viewModel.loadMoreFailed
        ? Column(
            children: [
              const Text(TicketStrings.loadFailed, textAlign: TextAlign.center),
              TextButton(
                onPressed: () => unawaited(_viewModel.loadMore()),
                child: const Text(AppStrings.retry),
              ),
            ],
          )
        : const Text(AppStrings.loadingMore, textAlign: TextAlign.center),
  );
}
