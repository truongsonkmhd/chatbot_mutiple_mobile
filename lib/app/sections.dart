import 'package:flutter/material.dart';

import '../models/user.dart';
import 'dependencies.dart';

/// Một phần của app ngoài hộp thư, mở từ bảng tài khoản.
final class AppSection {
  const AppSection({
    required this.icon,
    required this.title,
    required this.visible,
    required this.builder,
  });

  final IconData icon;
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
List<AppSection> appSections(AppDependencies dependencies) => const [];
