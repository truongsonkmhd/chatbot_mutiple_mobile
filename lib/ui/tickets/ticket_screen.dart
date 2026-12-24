import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/strings.dart';
import '../../app/theme.dart';
import '../../app/ticket_strings.dart';
import '../../core/clock.dart';
import '../../models/ticket.dart';
import '../../models/user.dart';
import '../../repositories/auth_repository.dart';
import '../../repositories/ticket_repository.dart';
import '../common/section_card.dart';
import '../common/section_views.dart';
import '../common/stale_strip.dart';
import '../conversation/teammate_sheet.dart';
import 'ticket_activity_tile.dart';
import 'ticket_comment_screen.dart';
import 'ticket_resolve_screen.dart';
import 'ticket_view_model.dart';
import 'ticket_widgets.dart';
import 'tickets_view_model.dart';

enum _Assign { me, nobody, colleague }

class TicketScreen extends StatefulWidget {
  const TicketScreen({
    super.key,
    required this.ticketId,
    required this.auth,
    required this.tickets,
    required this.loadTeammates,
    required this.clock,
    this.onChanged,
    this.onOpenConversation,
  });

  final String ticketId;
  final AuthRepository auth;
  final TicketRepository tickets;
  final Future<List<Teammate>> Function() loadTeammates;
  final Clock clock;

  /// Có bản mới của phiếu.
  final ValueChanged<Ticket>? onChanged;

  /// Hoàn tất khi người dùng đóng hội thoại. null thì không có nút mở, như
  /// khi phiếu được mở từ chính hội thoại đó.
  final Future<void> Function(String sessionId)? onOpenConversation;

  @override
  State<TicketScreen> createState() => _TicketScreenState();
}

class _TicketScreenState extends State<TicketScreen> {
  late final _viewModel = TicketViewModel(
    tickets: widget.tickets,
    clock: widget.clock,
    ticketId: widget.ticketId,
    userId: _user?.id ?? '',
    onChanged: (ticket) => widget.onChanged?.call(ticket),
  );

  AppUser? get _user => switch (widget.auth.state) {
    SignedIn(:final user) => user,
    _ => null,
  };
  bool get _canManage => _user?.canManageTickets ?? false;

  @override
  void initState() {
    super.initState();
    unawaited(_viewModel.load());
  }

  @override
  void dispose() {
    _viewModel.dispose();
    super.dispose();
  }

  Future<void> _report(Future<String?> work, String done) async {
    final error = await work;
    if (!mounted || error == '') return;
    showSnack(context, error ?? done);
  }

  Future<void> _pickStatus(Ticket ticket) async {
    final status = await showChoiceSheet(
      context,
      title: TicketStrings.changeStatus,
      choices: [
        for (final status in ticket.status.choices)
          (
            value: status,
            label: TicketStrings.statusLabel(status),
            icon: ticketStatusIcon(status),
          ),
      ],
    );
    if (!mounted || status == null) return;
    await _report(_viewModel.setStatus(status), TicketStrings.saved);
  }

  Future<void> _pickPriority(Ticket ticket) async {
    final priority = await showChoiceSheet(
      context,
      title: TicketStrings.changePriority,
      choices: [
        for (final priority in TicketPriority.choices)
          if (priority != ticket.priority)
            (
              value: priority,
              label: TicketStrings.priorityLabel(priority),
              icon: ticketPriorityIcon(priority),
            ),
      ],
    );
    if (!mounted || priority == null) return;
    await _report(_viewModel.setPriority(priority), TicketStrings.saved);
  }

  Future<void> _pickAssignee(Ticket ticket) async {
    final choice = await showChoiceSheet(
      context,
      title: TicketStrings.changeAssignee,
      choices: [
        if (ticket.assigneeId != _viewModel.userId)
          (
            value: _Assign.me,
            label: TicketStrings.assignToMe,
            icon: Icons.person_outline,
          ),
        (
          value: _Assign.colleague,
          label: TicketStrings.assignColleague,
          icon: Icons.group_outlined,
        ),
        if (ticket.assigneeId != null)
          (
            value: _Assign.nobody,
            label: TicketStrings.unassign,
            icon: Icons.person_off_outlined,
          ),
      ],
    );
    if (!mounted || choice == null) return;
    String? assigneeId;
    switch (choice) {
      case _Assign.me:
        assigneeId = _viewModel.userId;
      case _Assign.nobody:
        break;
      case _Assign.colleague:
        final teammate = await showTeammateSheet(
          context,
          load: () async => [
            for (final teammate in await widget.loadTeammates())
              if (teammate.id != _viewModel.userId &&
                  teammate.id != ticket.assigneeId)
                teammate,
          ],
        );
        if (!mounted || teammate == null) return;
        assigneeId = teammate.id;
    }
    await _report(_viewModel.assign(assigneeId), TicketStrings.saved);
  }

  Future<void> _resolve() async {
    final done = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => TicketResolveScreen(_viewModel)),
    );
    if (mounted && (done ?? false)) showSnack(context, TicketStrings.resolved);
  }

  Future<void> _reopen() async {
    final confirmed = await confirmTicket(
      context,
      title: TicketStrings.reopenTitle,
      body: TicketStrings.reopenBody,
      confirm: TicketStrings.reopen,
    );
    if (!mounted || !confirmed) return;
    await _report(_viewModel.reopen(), TicketStrings.reopened);
  }

  Future<void> _comment({required bool internal}) async {
    final byEmail = _viewModel.detail?.sessionIds.isEmpty ?? false;
    final done = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => TicketCommentScreen(_viewModel, internal: internal),
      ),
    );
    if (!mounted) return;
    // Còn chữ chưa gửi thì lúc rời màn phải hỏi.
    setState(() {});
    if (done ?? false) {
      showSnack(
        context,
        internal
            ? TicketStrings.noteSaved
            : byEmail
            ? TicketStrings.customerSentByEmail
            : TicketStrings.customerSent,
      );
    }
  }

  Future<void> _openConversation(
    Future<void> Function(String sessionId) open,
    String sessionId,
  ) async {
    await open(sessionId);
    if (mounted) unawaited(_viewModel.load());
  }

  Future<void> _leave() async {
    if (await confirmDiscard(context) && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_viewModel.hasDraft,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) unawaited(_leave());
    },
    child: ListenableBuilder(
      listenable: Listenable.merge([_viewModel, widget.auth]),
      builder: (context, _) => Scaffold(
        appBar: AppBar(
          title: Text(_viewModel.detail?.ticket.code ?? TicketStrings.title),
        ),
        body: SafeArea(child: ContentWidth(child: _body())),
      ),
    ),
  );

  Widget _body() {
    final detail = _viewModel.detail;
    final problem = _viewModel.problem;
    if (detail == null) {
      if (_viewModel.gone) return const MessageView(TicketStrings.ticketGone);
      return problem == null
          ? const LoadingView(TicketStrings.ticketLoading)
          : MessageView(
              ticketProblemText(problem, TicketStrings.ticketLoadFailed),
              action: AppStrings.retry,
              onAction: _viewModel.retry,
            );
    }
    final ticket = detail.ticket;
    return StaleStrip(
      text: switch (problem) {
        null => null,
        TicketProblem.offline => AppStrings.offlineSince(_viewModel.loadedAt!),
        _ => TicketStrings.ticketLoadFailed,
      },
      child: RefreshIndicator(
        onRefresh: _viewModel.load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: AppSpacing.xl),
          children: [
            SectionCard(
              children: [_header(ticket), if (_canManage) _mainAction(ticket)],
            ),
            SectionCard(children: _facts(ticket)),
            ..._conversations(detail),
            SectionCard(
              title: TicketStrings.description,
              children: [
                SectionText(ticket.description ?? TicketStrings.noDescription),
              ],
            ),
            if (ticket.aiSummary case final summary?)
              SectionCard(
                title: TicketStrings.aiSummary,
                children: [SectionText(summary)],
              ),
            if (ticket.outcome case final outcome?)
              SectionCard(
                title: TicketStrings.outcome,
                children: [
                  SectionText(TicketStrings.outcomeLabel(outcome)),
                  if (ticket.customerMessage case final message?)
                    _fact(TicketStrings.customerMessage, message),
                ],
              ),
            ..._ai(detail),
            SectionCard(
              title: TicketStrings.activity,
              children: [
                _commentButtons(detail),
                SectionText(
                  detail.activities.isEmpty
                      ? TicketStrings.activityEmpty
                      : TicketStrings.activityOrder,
                  muted: true,
                ),
                for (final activity in detail.activities.reversed)
                  TicketActivityTile(
                    key: ValueKey(activity.id),
                    activity: activity,
                    ticket: ticket,
                    userId: _viewModel.userId,
                    now: widget.clock.now(),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _header(Ticket ticket) {
    final theme = Theme.of(context);
    final original = ticket.originalTitle;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.lg,
        AppSpacing.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          Semantics(
            header: true,
            child: Text(ticket.title, style: theme.textTheme.titleLarge),
          ),
          if (original != null && original != ticket.title)
            Text(
              TicketStrings.originally(original),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          TicketBadges(ticket),
        ],
      ),
    );
  }

  Widget _mainAction(Ticket ticket) {
    final work = _viewModel.work;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.xs,
        AppSpacing.lg,
        AppSpacing.sm,
      ),
      child: ticket.status.settled
          ? OutlinedButton(
              onPressed: work == null ? () => unawaited(_reopen()) : null,
              child: Text(
                work == TicketWork.reopening
                    ? TicketStrings.reopening
                    : TicketStrings.reopen,
              ),
            )
          : FilledButton(
              onPressed: work == null ? () => unawaited(_resolve()) : null,
              child: const Text(TicketStrings.resolve),
            ),
    );
  }

  List<Widget> _facts(Ticket ticket) {
    final now = widget.clock.now();
    final assignee = ticket.assigneeName ?? TicketStrings.assignee;
    return [
      _fact(
        TicketStrings.status,
        TicketStrings.statusLabel(ticket.status),
        change: TicketStrings.changeStatus,
        onChange: ticket.status.choices.isEmpty
            ? null
            : () => _pickStatus(ticket),
      ),
      _fact(
        TicketStrings.priority,
        TicketStrings.priorityLabel(ticket.priority),
        change: TicketStrings.changePriority,
        onChange: () => _pickPriority(ticket),
      ),
      _fact(
        TicketStrings.assignee,
        ticket.assigneeId == null
            ? TicketStrings.unassigned
            : ticket.assigneeId == _viewModel.userId
            ? TicketStrings.you(assignee)
            : assignee,
        change: TicketStrings.changeAssignee,
        onChange: () => _pickAssignee(ticket),
      ),
      if (_viewModel.work == TicketWork.saving)
        Semantics(
          container: true,
          liveRegion: true,
          child: const SectionText(TicketStrings.saving, muted: true),
        ),
      _fact(TicketStrings.customer, switch ((
        ticket.customerName,
        ticket.customerEmail,
      )) {
        (final name?, final email?) => '$name · $email',
        (final name, final email) => name ?? email ?? TicketStrings.noCustomer,
      }),
      if (ticket.dueAt case final at?)
        _fact(
          TicketStrings.deadline,
          '${TicketStrings.due(at, now)} (${TicketStrings.at(at, now)})',
        ),
      if (ticket.createdAt case final at?)
        _fact(TicketStrings.createdAt, TicketStrings.at(at, now)),
      if (ticket.tags.isNotEmpty)
        _fact(TicketStrings.tags, ticket.tags.join(', ')),
    ];
  }

  Widget _fact(
    String label,
    String value, {
    String? change,
    Future<void> Function()? onChange,
  }) => FactRow(
    label,
    value,
    trailing: _canManage && onChange != null
        ? IconButton(
            tooltip: change,
            onPressed: _viewModel.work == null
                ? () => unawaited(onChange())
                : null,
            icon: const Icon(Icons.edit_outlined, size: 20),
          )
        : null,
  );

  List<Widget> _conversations(TicketDetail detail) {
    final open = widget.onOpenConversation;
    final user = _user;
    if (open == null ||
        detail.sessionIds.isEmpty ||
        user == null ||
        !(user.canViewChats || user.canManageChats)) {
      return const [];
    }
    final newestFirst = detail.sessionIds.reversed.toList();
    return [
      SectionCard(
        title: TicketStrings.conversations,
        children: [
          for (final (index, sessionId) in newestFirst.indexed)
            ListTile(
              leading: const Icon(Icons.forum_outlined),
              title: Text(
                newestFirst.length == 1
                    ? TicketStrings.openConversation
                    : index == 0
                    ? TicketStrings.openLatestConversation
                    : TicketStrings.openOlderConversation(index),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => unawaited(_openConversation(open, sessionId)),
            ),
        ],
      ),
    ];
  }

  /// Chỉ trạng thái; xem và duyệt thì làm trên web.
  List<Widget> _ai(TicketDetail detail) {
    final run =
        detail.runs.where((run) => run.investigation).firstOrNull ??
        detail.runs.firstOrNull;
    final awaiting = detail.ticket.status == TicketStatus.awaitingApproval;
    if (run == null && !awaiting) return const [];
    final findings = _viewModel.findings;
    return [
      SectionCard(
        title: TicketStrings.ai,
        children: [
          if (run != null)
            _fact(
              TicketStrings.runLabel(run),
              TicketStrings.runStatus(run.status),
            ),
          if (findings?.proposal case final proposal?)
            _fact(
              TicketStrings.proposal,
              TicketStrings.proposalStatus(proposal),
            ),
          if (findings != null && findings.hasCause)
            _fact(
              TicketStrings.cause,
              findings.causeReviewed
                  ? TicketStrings.causeReviewed
                  : TicketStrings.causeUnreviewed,
            ),
          const SectionText(TicketStrings.aiOnWeb, muted: true),
        ],
      ),
    ];
  }

  Widget _commentButtons(TicketDetail detail) => Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: AppSpacing.lg,
      vertical: AppSpacing.sm,
    ),
    child: Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        OutlinedButton.icon(
          onPressed: _viewModel.work == null
              ? () => unawaited(_comment(internal: true))
              : null,
          icon: const Icon(Icons.lock_outline),
          label: const Text(TicketStrings.writeNote),
        ),
        if (_canManage && detail.canNotifyCustomer)
          OutlinedButton.icon(
            onPressed: _viewModel.work == null
                ? () => unawaited(_comment(internal: false))
                : null,
            icon: const Icon(Icons.send_outlined),
            label: const Text(TicketStrings.writeCustomer),
          ),
      ],
    ),
  );
}
