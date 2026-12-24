import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/people_strings.dart';
import '../../app/strings.dart';
import '../../app/theme.dart';
import '../../core/clock.dart';
import '../../models/person.dart';
import '../../repositories/auth_repository.dart';
import '../../repositories/people_repository.dart';
import '../common/section_views.dart';
import '../common/stale_strip.dart';
import 'people_view_model.dart';
import 'person_screen.dart';
import 'person_tile.dart';

class PeopleScreen extends StatefulWidget {
  const PeopleScreen({
    super.key,
    required this.auth,
    required this.people,
    required this.clock,
    required this.onOpenConversation,
  });

  final AuthRepository auth;
  final PeopleRepository people;
  final Clock clock;

  /// Hoàn tất khi người dùng đóng hội thoại.
  final Future<void> Function(String sessionId) onOpenConversation;

  @override
  State<PeopleScreen> createState() => _PeopleScreenState();
}

class _PeopleScreenState extends State<PeopleScreen> {
  /// Còn cách đáy chừng này thì tải tiếp.
  static const _loadMoreDistance = 400.0;

  late final _viewModel = PeopleViewModel(
    people: widget.people,
    clock: widget.clock,
  );
  final _scroll = ScrollController();
  final _search = TextEditingController();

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

  void _open(PersonSummary person) {
    FocusScope.of(context).unfocus();
    unawaited(
      Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => PersonScreen(
            personId: person.id,
            auth: widget.auth,
            people: widget.people,
            clock: widget.clock,
            onChanged: (changed) => _viewModel.apply(person.id, changed),
            onOpenConversation: widget.onOpenConversation,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text(PeopleStrings.title)),
    body: SafeArea(
      child: ContentWidth(
        child: ListenableBuilder(
          listenable: Listenable.merge([_viewModel, _search]),
          builder: (context, _) => _viewModel.problem == PeopleProblem.denied
              ? MessageView(
                  PeopleStrings.denied,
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
    ),
  );

  /// Dải báo khi còn dữ liệu cũ mà lượt tải gần nhất lỗi.
  String? get _staleText {
    final loadedAt = _viewModel.loadedAt;
    final problem = _viewModel.problem;
    if (_viewModel.rows == null || loadedAt == null || problem == null) {
      return null;
    }
    return problem == PeopleProblem.offline
        ? AppStrings.offlineSince(loadedAt)
        : PeopleStrings.loadFailed;
  }

  Widget _searchField() => Padding(
    padding: const EdgeInsets.all(AppSpacing.sm),
    child: Semantics(
      label: PeopleStrings.searchLabel,
      child: TextField(
        controller: _search,
        textInputAction: TextInputAction.search,
        autocorrect: false,
        inputFormatters: [
          LengthLimitingTextInputFormatter(PeopleViewModel.maxSearchLength),
        ],
        onChanged: _viewModel.searchChanged,
        decoration: InputDecoration(
          hintText: PeopleStrings.searchHint,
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Chips(
          label: PeopleStrings.filterGroup,
          children: [
            for (final group in PeopleGroup.values)
              _chip(
                stats == null
                    ? PeopleStrings.groupLabel(group)
                    : AppStrings.withCount(
                        PeopleStrings.groupLabel(group),
                        stats.of(group),
                      ),
                selected: group == query.group,
                onTap: () => _viewModel.selectGroup(group),
              ),
          ],
        ),
        _Chips(
          label: PeopleStrings.filterStage,
          children: [
            for (final stage in const [
              null,
              PersonStage.visitor,
              PersonStage.lead,
              PersonStage.customer,
            ])
              _chip(
                stage == null
                    ? PeopleStrings.allStages
                    : PeopleStrings.stageLabel(stage),
                selected: stage == query.stage,
                onTap: () => _viewModel.selectStage(stage),
              ),
          ],
        ),
        if (stats != null)
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.sm,
            ),
            child: Text(
              PeopleStrings.stats(stats),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        const Divider(),
      ],
    );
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
                    Text(PeopleStrings.loading, textAlign: TextAlign.center),
                  ],
                ),
              )
            : MessageBody(
                problem == PeopleProblem.offline
                    ? AppStrings.errorNetwork
                    : PeopleStrings.loadFailed,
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
        return PersonTile(
          key: ValueKey(row.id),
          person: row,
          now: now,
          onTap: () => _open(row),
        );
      },
    );
  }

  String get _emptyText {
    final query = _viewModel.query;
    if (query.search.isNotEmpty) return PeopleStrings.searchEmpty(query.search);
    return query.stage == null
        ? PeopleStrings.groupEmpty(query.group)
        : PeopleStrings.filterEmpty;
  }

  Widget _footer() => Padding(
    padding: const EdgeInsets.all(AppSpacing.lg),
    child: _viewModel.loadMoreFailed
        ? Column(
            children: [
              const Text(PeopleStrings.loadFailed, textAlign: TextAlign.center),
              TextButton(
                onPressed: () => unawaited(_viewModel.loadMore()),
                child: const Text(AppStrings.retry),
              ),
            ],
          )
        : const Text(AppStrings.loadingMore, textAlign: TextAlign.center),
  );
}

/// Một hàng lựa chọn, cuộn ngang khi không đủ chỗ.
class _Chips extends StatelessWidget {
  const _Chips({required this.label, required this.children});

  final String label;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    explicitChildNodes: true,
    label: label,
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      child: Row(spacing: AppSpacing.sm, children: children),
    ),
  );
}
