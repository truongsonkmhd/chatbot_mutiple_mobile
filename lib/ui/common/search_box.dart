import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/strings.dart';
import '../../app/theme.dart';

/// Ô tìm nằm ngay trên thanh trên, thay cho tên màn.
class SearchBox extends StatelessWidget {
  const SearchBox({
    super.key,
    required this.controller,
    required this.label,
    required this.hint,
    required this.maxLength,
    required this.onChanged,
    required this.onClear,
  });

  final TextEditingController controller;

  /// Tên ô, cho trình đọc màn hình.
  final String label;
  final String hint;
  final int maxLength;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final ink = AppColors.of(context).onHeader;
    final style = Theme.of(context).textTheme.bodyLarge?.copyWith(color: ink);
    return Semantics(
      label: label,
      child: ListenableBuilder(
        listenable: controller,
        builder: (context, _) => TextField(
          controller: controller,
          style: style,
          cursorColor: ink,
          textAlignVertical: TextAlignVertical.center,
          textInputAction: TextInputAction.search,
          autocorrect: false,
          inputFormatters: [LengthLimitingTextInputFormatter(maxLength)],
          onChanged: onChanged,
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: style,
            hintMaxLines: 1,
            isDense: true,
            filled: false,
            contentPadding: EdgeInsets.zero,
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            prefixIcon: Icon(Icons.search, color: ink),
            suffixIcon: controller.text.isEmpty
                ? null
                : IconButton(
                    tooltip: AppStrings.clearSearch,
                    onPressed: onClear,
                    icon: Icon(Icons.close, color: ink),
                  ),
          ),
        ),
      ),
    );
  }
}
