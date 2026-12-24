import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../common/initials.dart';

/// Chữ cái đầu của khách, kèm huy hiệu kênh. Chỉ để trang trí: tên và kênh
/// luôn có chữ bên cạnh.
class ChannelAvatar extends StatelessWidget {
  const ChannelAvatar({
    super.key,
    required this.name,
    required this.seed,
    this.channel,
    this.radius = 24,
  });

  final String name;
  final String seed;

  /// null thì không có huy hiệu.
  final String? channel;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final badge = radius * .8;
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: radius * 2 + (channel == null ? 0 : 2),
        child: Stack(
          children: [
            CircleAvatar(
              radius: radius,
              backgroundColor: AppColors.avatarFor(seed),
              child: Initials(name, radius: radius),
            ),
            if (channel case final channel?)
              Positioned(
                right: 0,
                bottom: 0,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppColors.channel(channel),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: theme.colorScheme.surface,
                      width: 2,
                    ),
                  ),
                  child: SizedBox.square(
                    dimension: badge,
                    child: Icon(
                      channelIcon(channel),
                      size: badge * .52,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

IconData channelIcon(String channel) => switch (channel) {
  'whatsapp' => Icons.chat,
  'messenger' => Icons.messenger,
  'instagram' => Icons.camera_alt,
  'telegram' => Icons.telegram,
  'slack' => Icons.tag,
  'email' => Icons.email,
  'sms' => Icons.sms,
  'line' => Icons.chat_bubble,
  'shopify' => Icons.shopify,
  'api' => Icons.api,
  'zalo_personal' => Icons.forum,
  _ => Icons.language,
};
