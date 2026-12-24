import 'package:flutter/material.dart';

import '../../app/theme.dart';
import 'section_views.dart';

/// Một khối thông tin trên nền trang.
class SectionCard extends StatelessWidget {
  const SectionCard({super.key, this.title, required this.children});

  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.fromLTRB(
      AppSpacing.md,
      AppSpacing.md,
      AppSpacing.md,
      0,
    ),
    clipBehavior: Clip.antiAlias,
    child: Padding(
      padding: EdgeInsets.only(
        top: title == null ? AppSpacing.sm : 0,
        bottom: AppSpacing.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title case final title?) SectionHeading(title),
          ...children,
        ],
      ),
    ),
  );
}

/// Nhãn nhỏ và giá trị, xếp dọc để chữ lớn không tràn.
class FactRow extends StatelessWidget {
  const FactRow(
    this.label,
    this.value, {
    super.key,
    this.trailing,
    this.onLongPress,
  });

  final String label;
  final String value;
  final Widget? trailing;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      minTileHeight: 0,
      minVerticalPadding: 6,
      titleTextStyle: theme.textTheme.bodySmall?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
      subtitleTextStyle: theme.textTheme.bodyLarge?.copyWith(
        color: theme.colorScheme.onSurface,
      ),
      title: Text(label),
      subtitle: Text(value),
      trailing: trailing,
      onLongPress: onLongPress,
    );
  }
}

/// Đoạn chữ trong [SectionCard].
class SectionText extends StatelessWidget {
  const SectionText(this.text, {super.key, this.muted = false});

  final String text;

  /// Lời nói thêm, không phải nội dung chính.
  final bool muted;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: AppSpacing.lg,
      vertical: AppSpacing.xs,
    ),
    child: Text(
      text,
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
        color: muted ? Theme.of(context).colorScheme.onSurfaceVariant : null,
      ),
    ),
  );
}
