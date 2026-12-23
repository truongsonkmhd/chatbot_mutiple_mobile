import 'package:flutter/material.dart';

import '../../app/theme.dart';

/// Báo tạm nằm dưới [child] và đẩy [child] thấp lại, nên không che nút của tin
/// cuối. Thiếu chỗ thì tự cuộn.
class ThreadNotice extends StatelessWidget {
  const ThreadNotice({super.key, required this.text, required this.child});

  /// null thì chỉ có [child].
  final String? text;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onInverseSurface,
    );
    // Màn rất thấp vẫn phải đọc được một dòng.
    final oneLine =
        MediaQuery.textScalerOf(context).scale(14) * 1.6 + AppSpacing.sm * 2;
    return LayoutBuilder(
      builder: (context, constraints) => Column(
        children: [
          Expanded(child: child),
          if (text case final text?)
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: (constraints.maxHeight / 2)
                    .clamp(oneLine, double.infinity)
                    .clamp(0, constraints.maxHeight),
              ),
              child: SingleChildScrollView(
                child: Semantics(
                  container: true,
                  liveRegion: true,
                  child: Container(
                    width: double.infinity,
                    color: theme.colorScheme.inverseSurface,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg,
                      vertical: AppSpacing.sm,
                    ),
                    child: Text(text, style: style),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
