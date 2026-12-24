import 'package:flutter/material.dart';

import '../../app/theme.dart';

/// Nhãn nhỏ nói tình trạng. Không bấm được.
class StatusPill extends StatelessWidget {
  const StatusPill(
    this.label, {
    super.key,
    this.icon,
    this.dot,
    this.color,
    this.background,
    this.plain = false,
  });

  final String label;
  final IconData? icon;
  final Color? dot;

  /// Màu chữ và biểu tượng.
  final Color? color;
  final Color? background;

  /// Chỉ có chữ: dành cho tình trạng bình thường, không cần chú ý.
  final bool plain;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ink =
        color ??
        (plain
            ? theme.colorScheme.onSurfaceVariant
            : theme.colorScheme.onSurface);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: plain ? null : background ?? AppColors.of(context).neutralFill,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Padding(
        padding: plain
            ? EdgeInsets.zero
            : const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: AppSpacing.xs,
          children: [
            if (dot case final dot?)
              DecoratedBox(
                decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
                child: const SizedBox.square(dimension: 7),
              ),
            if (icon case final icon?) Icon(icon, size: 14, color: ink),
            Flexible(
              child: Text(
                label,
                maxLines: plain ? 1 : null,
                overflow: plain ? TextOverflow.ellipsis : null,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: ink,
                  fontWeight: plain ? FontWeight.w500 : FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
