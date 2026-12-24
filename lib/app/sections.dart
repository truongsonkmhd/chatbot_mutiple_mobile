import 'package:flutter/material.dart';

import '../models/user.dart';
import '../ui/analytics/analytics_screen.dart';
import '../ui/people/people_screen.dart';
import '../ui/profile/profile_screen.dart';
import '../ui/profile/user_avatar.dart';
import '../ui/tickets/tickets_screen.dart';
import 'analytics_strings.dart';
import 'dependencies.dart';
import 'people_strings.dart';
import 'profile_strings.dart';
import 'ticket_strings.dart';

/// Một phần của app ngoài hộp thư.
final class AppSection {
  const AppSection({
    required this.icon,
    required this.title,
    required this.visible,
    required this.builder,
    this.leading,
    this.tab,
    this.selectedIcon,
  });

  final IconData icon;

  /// Biểu tượng trên thanh dưới khi đang chọn.
  final IconData? selectedIcon;

  /// Tên ngắn trên thanh dưới; null thì phần này nằm trong bảng tài khoản.
  final String? tab;

  /// Thay cho [icon] trong bảng tài khoản.
  final Widget Function(AppUser user)? leading;
  final String title;

  /// Người dùng này có được vào không.
  final bool Function(AppUser user) visible;

  /// [onOpenConversation] hoàn tất khi người dùng đóng hội thoại.
  final Widget Function(
    BuildContext context,
    Future<void> Function(String sessionId) onOpenConversation,
  )
  builder;
}

/// Theo thứ tự hiện ra. Phần nào thiếu repository thì không có mặt.
List<AppSection> appSections(AppDependencies dependencies) => [
  if (dependencies.profile case final profile?)
    AppSection(
      icon: Icons.person_outline,
      leading: (user) =>
          UserAvatar(user: user, picture: profile.pictureOf(user), radius: 15),
      title: ProfileStrings.title,
      visible: (_) => true,
      builder: (_, _) => ProfileScreen(
        auth: dependencies.auth,
        profile: profile,
        images: dependencies.images,
      ),
    ),
  if (dependencies.people case final people?)
    AppSection(
      icon: Icons.people_outline,
      selectedIcon: Icons.people,
      tab: PeopleStrings.title,
      title: PeopleStrings.title,
      visible: (user) => user.canViewPeople,
      builder: (_, onOpenConversation) => PeopleScreen(
        auth: dependencies.auth,
        people: people,
        clock: dependencies.clock,
        onOpenConversation: onOpenConversation,
      ),
    ),
  if (dependencies.tickets case final tickets?)
    AppSection(
      icon: Icons.confirmation_number_outlined,
      selectedIcon: Icons.confirmation_number,
      tab: TicketStrings.tab,
      title: TicketStrings.title,
      visible: (user) => user.canViewTickets,
      builder: (_, onOpenConversation) => TicketsScreen(
        auth: dependencies.auth,
        tickets: tickets,
        loadTeammates: dependencies.conversations.teammates,
        clock: dependencies.clock,
        onOpenConversation: onOpenConversation,
      ),
    ),
  if (dependencies.analytics case final analytics?)
    AppSection(
      icon: Icons.insights_outlined,
      selectedIcon: Icons.insights,
      tab: AnalyticsStrings.title,
      title: AnalyticsStrings.title,
      visible: (user) => user.canViewAnalytics,
      builder: (_, _) =>
          AnalyticsScreen(analytics: analytics, clock: dependencies.clock),
    ),
];
