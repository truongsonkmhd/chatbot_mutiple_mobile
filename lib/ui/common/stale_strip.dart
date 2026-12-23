import 'package:flutter/material.dart';

import '../../app/theme.dart';

/// Dải báo dữ liệu đang cũ, đặt trên [child]. Dải chiếm tối đa nửa chiều cao
/// và tự cuộn, nên màn thấp hay chữ lớn cũng không tràn.
class StaleStrip extends StatelessWidget {
  const StaleStrip({super.key, required this.text, required this.child});

  /// null thì chỉ có [child].
  final String? text;
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => Column(
      children: [
        if (text case final text?)
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: constraints.maxHeight / 2),
            child: SingleChildScrollView(
              child: Semantics(
                container: true,
                liveRegion: true,
                child: Container(
                  width: double.infinity,
                  color: AppColors.of(context).waitingBackground,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.lg,
                    vertical: AppSpacing.sm,
                  ),
                  child: Text(
                    text,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
              ),
            ),
          ),
        Expanded(child: child),
      ],
    ),
  );
}
