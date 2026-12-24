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
import '../common/section_card.dart';
import '../common/section_views.dart';
import '../common/stale_strip.dart';
import 'people_view_model.dart';
import 'person_edit_screen.dart';
import 'person_tile.dart';
import 'person_view_model.dart';

class PersonScreen extends StatefulWidget {
  const PersonScreen({
    super.key,
    required this.personId,
    required this.auth,
    required this.people,
    required this.clock,
    required this.onChanged,
    required this.onOpenConversation,
  });

  final String personId;
  final AuthRepository auth;
  final PeopleRepository people;
  final Clock clock;

  /// Vừa sửa xong.
  final ValueChanged<PersonDetail> onChanged;

  /// Hoàn tất khi người dùng đóng hội thoại.
  final Future<void> Function(String sessionId) onOpenConversation;

  @override
  State<PersonScreen> createState() => _PersonScreenState();
}

class _PersonScreenState extends State<PersonScreen> {
  late final _viewModel = PersonViewModel(
    people: widget.people,
    clock: widget.clock,
    personId: widget.personId,
    onChanged: widget.onChanged,
  );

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

  bool get _canEdit => switch (widget.auth.state) {
    SignedIn(:final user) => user.canEditPeople,
    _ => false,
  };

  Future<void> _copy(String text, String done) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) showSnack(context, done);
  }

  Future<void> _edit() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => PersonEditScreen(_viewModel)),
    );
    if (mounted && (saved ?? false)) showSnack(context, PeopleStrings.saved);
  }

  Future<void> _mark() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text(PeopleStrings.markTitle),
        content: const Text(PeopleStrings.markBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text(AppStrings.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text(PeopleStrings.mark),
          ),
        ],
      ),
    );
    if (!mounted || !(confirmed ?? false)) return;
    final error = await _viewModel.markCustomer();
    if (!mounted || error == '') return;
    showSnack(context, error ?? PeopleStrings.marked);
  }

  Future<void> _openConversation(String sessionId) async {
    await widget.onOpenConversation(sessionId);
    if (mounted) unawaited(_viewModel.load());
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_viewModel, widget.auth]),
    builder: (context, _) => Scaffold(
      appBar: AppBar(
        title: const Text(PeopleStrings.personTitle),
        actions: [
          if (_viewModel.person != null && _canEdit)
            IconButton(
              tooltip: PeopleStrings.edit,
              onPressed: () => unawaited(_edit()),
              icon: const Icon(Icons.edit_outlined),
            ),
        ],
      ),
      body: SafeArea(child: ContentWidth(child: _body())),
    ),
  );

  Widget _body() {
    final person = _viewModel.person;
    final problem = _viewModel.problem;
    if (person == null) {
      if (_viewModel.gone) return const MessageView(PeopleStrings.personGone);
      return switch (problem) {
        null => const LoadingView(PeopleStrings.personLoading),
        PeopleProblem.denied => const MessageView(PeopleStrings.denied),
        _ => MessageView(
          problem == PeopleProblem.offline
              ? AppStrings.errorNetwork
              : PeopleStrings.personLoadFailed,
          action: AppStrings.retry,
          onAction: _viewModel.retry,
        ),
      };
    }
    return StaleStrip(
      text: switch (problem) {
        null => null,
        PeopleProblem.offline => AppStrings.offlineSince(_viewModel.loadedAt!),
        _ => PeopleStrings.personLoadFailed,
      },
      child: RefreshIndicator(
        onRefresh: _viewModel.load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: AppSpacing.xl),
          children: [
            SectionCard(
              children: [
                _header(person),
                if (_canEdit && person.stage != PersonStage.customer)
                  _markButton(person),
              ],
            ),
            SectionCard(
              title: PeopleStrings.contact,
              children: [
                _contact(
                  PeopleStrings.phone,
                  person.phone,
                  copy: PeopleStrings.copyPhone,
                  copied: PeopleStrings.phoneCopied,
                ),
                _contact(
                  PeopleStrings.email,
                  person.email,
                  copy: PeopleStrings.copyEmail,
                  copied: PeopleStrings.emailCopied,
                ),
                if (PeopleStrings.sourceLabel(person.source) case final source?)
                  FactRow(PeopleStrings.source, source),
              ],
            ),
            if (person.summary case final summary?)
              SectionCard(
                title: PeopleStrings.summary,
                children: [SectionText(summary)],
              ),
            SectionCard(
              title: PeopleStrings.attributes,
              children: [
                if (person.attributes.isEmpty)
                  const SectionText(PeopleStrings.attributesEmpty, muted: true),
                for (final MapEntry(:key, :value) in person.attributes.entries)
                  FactRow(
                    PeopleStrings.attributeLabel(key),
                    PeopleStrings.attributeValue(value),
                  ),
              ],
            ),
            SectionCard(
              title: PeopleStrings.timeline,
              children: [
                if (person.timeline.isEmpty)
                  const SectionText(PeopleStrings.timelineEmpty, muted: true),
                for (final milestone in person.timeline)
                  FactRow(
                    PeopleStrings.at(milestone.at, widget.clock.now()),
                    PeopleStrings.stageLabel(milestone.stage),
                  ),
              ],
            ),
            SectionCard(
              title: PeopleStrings.conversations,
              children: [
                if (person.conversations.isEmpty)
                  const SectionText(
                    PeopleStrings.conversationsEmpty,
                    muted: true,
                  ),
                for (final conversation in person.conversations)
                  _conversation(conversation),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _header(PersonDetail person) {
    final theme = Theme.of(context);
    final name = PeopleStrings.nameOf(
      name: person.name,
      email: person.email,
      phone: person.phone,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.sm,
      ),
      child: Row(
        spacing: AppSpacing.md,
        children: [
          PersonAvatar(name: name, seed: person.id, radius: 28),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpacing.xs,
              children: [
                Text(name, style: theme.textTheme.titleLarge),
                Text(
                  [
                    PeopleStrings.stageLabel(person.stage),
                    if (person.qualified) PeopleStrings.qualified,
                  ].join(' · '),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _markButton(PersonDetail person) => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.lg,
      AppSpacing.xs,
      AppSpacing.lg,
      AppSpacing.sm,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.sm,
      children: [
        OutlinedButton(
          onPressed: person.identified && !_viewModel.marking
              ? () => unawaited(_mark())
              : null,
          child: Text(
            _viewModel.marking ? PeopleStrings.marking : PeopleStrings.mark,
          ),
        ),
        if (!person.identified) const Text(PeopleStrings.identifyFirst),
      ],
    ),
  );

  Widget _contact(
    String label,
    String? value, {
    required String copy,
    required String copied,
  }) {
    if (value == null) return FactRow(label, PeopleStrings.missing);
    void onCopy() => unawaited(_copy(value, copied));
    return FactRow(
      label,
      value,
      onLongPress: onCopy,
      trailing: IconButton(
        tooltip: copy,
        onPressed: onCopy,
        icon: const Icon(Icons.copy_outlined, size: 20),
      ),
    );
  }

  Widget _conversation(PersonConversation conversation) => ListTile(
    title: Text(
      conversation.lastMessage?.replaceAll(RegExp(r'\s+'), ' ') ??
          PeopleStrings.noMessage,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    ),
    subtitle: Text(
      [
        PeopleStrings.status(conversation.status),
        ?conversation.agentName,
        if (conversation.createdAt case final at?)
          PeopleStrings.at(at, widget.clock.now()),
      ].join(' · '),
    ),
    trailing: const Icon(Icons.chevron_right),
    onTap: () => unawaited(_openConversation(conversation.sessionId)),
  );
}
