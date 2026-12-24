import 'package:flutter/material.dart';

import '../../app/theme.dart';

/// Dấu hiệu của app, đặt trên nền thanh trên.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 72});

  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(size * .28),
      ),
      child: SizedBox.square(
        dimension: size,
        child: Icon(
          Icons.forum,
          size: size * .56,
          color: AppColors.light.accentSolid,
        ),
      ),
    ),
  );
}
