import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../models/user.dart';

/// Ảnh đại diện của nhân viên; chưa có hoặc link hết hạn thì hiện chữ cái đầu.
/// Link ký tự mang quyền xem nên không gửi kèm header nào.
class UserAvatar extends StatelessWidget {
  const UserAvatar({
    super.key,
    required this.user,
    required this.picture,
    required this.radius,
  });

  final AppUser user;
  final Uri? picture;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final name = user.fullName.trim().isEmpty ? user.email : user.fullName;
    final size = radius * 2;
    final initial = Center(
      child: Text(
        name.trim().isEmpty ? '?' : name.trim().characters.first.toUpperCase(),
        style: TextStyle(
          color: Colors.white,
          fontSize: radius,
          fontWeight: FontWeight.w600,
        ),
        textScaler: TextScaler.noScaling,
      ),
    );
    return ExcludeSemantics(
      child: ClipOval(
        child: SizedBox.square(
          dimension: size,
          child: ColoredBox(
            color: AppColors.avatarFor(user.id),
            child: switch (picture) {
              null => initial,
              final url => Image.network(
                '$url',
                key: ValueKey(url),
                fit: BoxFit.cover,
                cacheWidth: (size * MediaQuery.devicePixelRatioOf(context))
                    .round(),
                frameBuilder: (_, child, frame, _) =>
                    frame == null ? initial : child,
                errorBuilder: (_, _, _) => initial,
              ),
            },
          ),
        ),
      ),
    );
  }
}
