import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/theme.dart';

/// Hàng thẻ chữ, thẻ đang chọn có vạch dưới. Cuộn ngang khi không đủ chỗ.
class TabStrip extends StatelessWidget {
  const TabStrip({super.key, required this.label, required this.children});

  /// Tên cả hàng, cho trình đọc màn hình.
  final String label;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surface,
      border: Border(
        bottom: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
      ),
    ),
    child: Semantics(
      container: true,
      explicitChildNodes: true,
      label: label,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
        child: Row(children: children),
      ),
    ),
  );
}

class TextTab extends StatelessWidget {
  const TextTab(
    this.text, {
    super.key,
    required this.selected,
    required this.onTap,
    this.color,
    this.icon,
  });

  final String text;
  final bool selected;
  final VoidCallback onTap;

  /// Màu chữ khi không được chọn.
  final Color? color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = TextButton.styleFrom(
      foregroundColor: selected
          ? scheme.onSurface
          : color ?? scheme.onSurfaceVariant,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      minimumSize: const Size.square(AppSizes.minTouch),
      shape: LinearBorder.bottom(
        side: selected
            ? BorderSide(color: scheme.primary, width: 3)
            : BorderSide.none,
      ),
      textStyle: TextStyle(
        fontSize: 15,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
      ),
    );
    return Semantics(
      selected: selected,
      child: icon == null
          ? TextButton(style: style, onPressed: onTap, child: Text(text))
          : TextButton.icon(
              style: style,
              onPressed: onTap,
              icon: Icon(icon, size: 18),
              label: Text(text),
            ),
    );
  }
}

/// Nút lọc: hiện lựa chọn hiện tại, chạm thì mở bảng chọn.
class FilterButton<T> extends StatelessWidget {
  const FilterButton({
    super.key,
    required this.label,
    required this.choices,
    required this.value,
    required this.onSelected,
  });

  /// Đang lọc theo điều gì.
  final String label;

  /// Mục đầu nghĩa là không lọc.
  final List<(T, String)> choices;
  final T value;
  final ValueChanged<T> onSelected;

  Future<void> _pick(BuildContext context) async {
    FocusScope.of(context).unfocus();
    // Bọc lại để phân biệt chọn mục null với đóng mà không chọn.
    final picked = await showModalBottomSheet<(T,)>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        top: false,
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.only(bottom: AppSpacing.lg),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                0,
                AppSpacing.lg,
                AppSpacing.sm,
              ),
              child: Semantics(
                header: true,
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ),
            for (final (choice, text) in choices)
              ListTile(
                selected: choice == value,
                trailing: choice == value ? const Icon(Icons.check) : null,
                title: Text(text),
                onTap: () {
                  // Chạm nhanh hai lần không được đóng luôn màn bên dưới.
                  if (ModalRoute.of(context)?.isCurrent ?? false) {
                    Navigator.of(context).pop((choice,));
                  }
                },
              ),
          ],
        ),
      ),
    );
    if (picked != null && context.mounted) onSelected(picked.$1);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final colors = AppColors.of(context);
    final active = value != choices.first.$1;
    final text = choices.firstWhere((choice) => choice.$1 == value).$2;
    return TextButton(
      style: TextButton.styleFrom(
        foregroundColor: active ? scheme.onPrimaryContainer : scheme.onSurface,
        backgroundColor: active ? colors.selectedFill : colors.neutralFill,
        padding: const EdgeInsets.only(left: AppSpacing.md, right: 6),
        minimumSize: const Size(0, 34),
        // Nhìn gọn nhưng vùng chạm vẫn đủ 48.
        tapTargetSize: MaterialTapTargetSize.padded,
        shape: const StadiumBorder(),
        textStyle: Theme.of(context).textTheme.bodyMedium
            ?.copyWith(fontWeight: active ? FontWeight.w600 : FontWeight.w500),
      ),
      onPressed: () => unawaited(_pick(context)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 2,
        children: [
          Text(text, semanticsLabel: '$label: $text'),
          const Icon(Icons.arrow_drop_down, size: 20),
        ],
      ),
    );
  }
}
