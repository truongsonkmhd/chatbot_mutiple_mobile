import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/strings.dart';
import '../../app/theme.dart';
import '../../core/failure.dart';
import '../../models/user.dart';

/// Bảng chọn đồng nghiệp để giao hội thoại; null khi đóng mà không chọn.
Future<Teammate?> showTeammateSheet(
  BuildContext context, {
  required Future<List<Teammate>> Function() load,
}) => showModalBottomSheet<Teammate>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => _TeammateSheet(load: load),
);

class _TeammateSheet extends StatefulWidget {
  const _TeammateSheet({required this.load});

  final Future<List<Teammate>> Function() load;

  @override
  State<_TeammateSheet> createState() => _TeammateSheetState();
}

class _TeammateSheetState extends State<_TeammateSheet> {
  /// Đông hơn mức này thì có ô tìm.
  static const _searchFrom = 8;

  final _search = TextEditingController();
  List<Teammate>? _teammates;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final teammates = await widget.load();
      if (mounted) setState(() => _teammates = teammates);
    } on SessionChangedFailure {
      // Cả màn sắp bị gỡ.
    } catch (error) {
      if (!mounted) return;
      setState(
        () => _error = switch (error) {
          NetworkFailure() || TimeoutFailure() => AppStrings.errorNetwork,
          _ => AppStrings.teammatesLoadFailed,
        },
      );
    }
  }

  void _retry() {
    setState(() => _error = null);
    unawaited(_load());
  }

  void _pick(Teammate teammate) {
    // Chạm nhanh hai lần không được đóng luôn màn bên dưới.
    if (ModalRoute.of(context)?.isCurrent ?? false) {
      Navigator.of(context).pop(teammate);
    }
  }

  @override
  Widget build(BuildContext context) {
    final teammates = _teammates;
    final searchable = teammates != null && teammates.length > _searchFrom;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: ListenableBuilder(
          listenable: _search,
          builder: (context, _) => ListView(
            // Có ô tìm thì giữ nguyên chiều cao, để ô không nhảy khi gõ.
            shrinkWrap: !searchable,
            padding: const EdgeInsets.only(bottom: AppSpacing.lg),
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                child: Semantics(
                  header: true,
                  child: Text(
                    AppStrings.assignSheetTitle,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ),
              if (searchable) _searchField(),
              if (teammates != null)
                ..._results(teammates)
              else if (_error case final error?)
                _message(error, onRetry: _retry)
              else
                _message(AppStrings.teammatesLoading, loading: true),
            ],
          ),
        ),
      ),
    );
  }

  Widget _searchField() => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.lg,
      AppSpacing.sm,
      AppSpacing.lg,
      AppSpacing.sm,
    ),
    child: Semantics(
      label: AppStrings.teammateSearch,
      child: TextField(
        controller: _search,
        autocorrect: false,
        textInputAction: TextInputAction.search,
        decoration: const InputDecoration(
          hintText: AppStrings.teammateSearch,
          prefixIcon: Icon(Icons.search),
        ),
      ),
    ),
  );

  List<Widget> _results(List<Teammate> teammates) {
    if (teammates.isEmpty) return [_message(AppStrings.teammatesEmpty)];
    final query = _search.text.trim();
    final wanted = query.toLowerCase();
    final found = [
      for (final teammate in teammates)
        if (teammate.label.toLowerCase().contains(wanted) ||
            teammate.email.toLowerCase().contains(wanted))
          teammate,
    ];
    if (found.isEmpty) return [_message(AppStrings.teammatesNoMatch(query))];
    return [for (final teammate in found) _tile(teammate)];
  }

  Widget _tile(Teammate teammate) {
    final details = [
      if (teammate.isOnline) AppStrings.teammateOnline,
      if (teammate.fullName != null) teammate.email,
    ];
    return ListTile(
      key: ValueKey(teammate.id),
      leading: Badge(
        isLabelVisible: teammate.isOnline,
        smallSize: 10,
        backgroundColor: AppColors.of(context).positive,
        child: const Icon(Icons.account_circle_outlined),
      ),
      title: Text(teammate.label),
      subtitle: details.isEmpty ? null : Text(details.join(' · ')),
      onTap: () => _pick(teammate),
    );
  }

  Widget _message(String text, {bool loading = false, VoidCallback? onRetry}) =>
      Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          spacing: AppSpacing.lg,
          children: [
            if (loading) const CircularProgressIndicator(),
            Semantics(
              container: true,
              liveRegion: true,
              child: Text(text, textAlign: TextAlign.center),
            ),
            if (onRetry != null)
              FilledButton(
                onPressed: onRetry,
                child: const Text(AppStrings.retry),
              ),
          ],
        ),
      );
}
