import 'dart:async';

import 'package:flutter/material.dart';

import '../models/user.dart';
import '../repositories/auth_repository.dart';
import 'sections.dart';
import 'strings.dart';
import 'theme.dart';
import 'two_pane.dart';

/// Hộp thư và các phần chính của app, đổi qua lại bằng thanh ở dưới.
class HomeTabs extends StatefulWidget {
  const HomeTabs({
    super.key,
    required this.auth,
    required this.sections,
    required this.onOpenConversation,
    required this.inbox,
  });

  final AuthRepository auth;

  /// Phần nào không có [AppSection.tab] thì không nằm trên thanh.
  final List<AppSection> sections;
  final Future<void> Function(String sessionId) onOpenConversation;
  final Widget inbox;

  @override
  State<HomeTabs> createState() => _HomeTabsState();
}

class _HomeTabsState extends State<HomeTabs> {
  /// Tên phần đang mở; null là hộp thư.
  String? _open;

  void _select(AppSection? section) {
    FocusScope.of(context).unfocus();
    // Màn rộng: cột danh sách quá hẹp cho một phần khác, nên mở cả màn.
    if (section != null && isTwoPane(View.of(context))) {
      unawaited(
        Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (context) =>
                section.builder(context, widget.onOpenConversation),
          ),
        ),
      );
      return;
    }
    setState(() => _open = section?.title);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.auth,
    builder: (context, _) {
      final user = switch (widget.auth.state) {
        SignedIn(:final user) => user,
        _ => null,
      };
      final tabs = _tabs(user);
      final index = tabs.indexWhere((section) => section.title == _open) + 1;
      final section = index == 0 ? null : tabs[index - 1];
      return PopScope(
        // Back ở phần khác thì về hộp thư trước, sau đó mới thoát.
        canPop: section == null,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && section != null) _select(null);
        },
        child: Scaffold(
          // Hộp thư giữ nguyên chỗ đang đọc; phần khác bỏ khi rời đi.
          body: IndexedStack(
            index: section == null ? 0 : 1,
            sizing: StackFit.expand,
            children: [
              widget.inbox,
              if (section != null)
                KeyedSubtree(
                  key: ValueKey(section.title),
                  child: section.builder(context, widget.onOpenConversation),
                ),
            ],
          ),
          bottomNavigationBar: tabs.isEmpty ? null : _bar(tabs, index),
        ),
      );
    },
  );

  List<AppSection> _tabs(AppUser? user) => [
    if (user != null)
      for (final section in widget.sections)
        if (section.tab != null && section.visible(user)) section,
  ];

  Widget _bar(List<AppSection> tabs, int index) {
    final short = MediaQuery.sizeOf(context).height < AppSizes.shortScreen;
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
        ),
      ),
      child: NavigationBar(
        selectedIndex: index,
        height: short ? AppSizes.minTouch : null,
        labelBehavior: short
            ? NavigationDestinationLabelBehavior.alwaysHide
            : null,
        onDestinationSelected: (picked) =>
            _select(picked == 0 ? null : tabs[picked - 1]),
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.forum_outlined),
            selectedIcon: Icon(Icons.forum),
            label: AppStrings.inbox,
          ),
          for (final section in tabs)
            NavigationDestination(
              icon: Icon(section.icon),
              selectedIcon: Icon(section.selectedIcon ?? section.icon),
              label: section.tab!,
              tooltip: section.title,
            ),
        ],
      ),
    );
  }
}
