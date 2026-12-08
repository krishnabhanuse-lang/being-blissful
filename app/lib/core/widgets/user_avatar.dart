import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

class UserAvatar extends StatelessWidget {
  const UserAvatar({super.key, this.url, required this.initials, this.radius = 18});
  final String? url;
  final String initials;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final hasUrl = url != null && url!.isNotEmpty;
    return CircleAvatar(
      radius: radius,
      backgroundColor: AppColors.royalGold.withValues(alpha: 0.2),
      backgroundImage: hasUrl ? CachedNetworkImageProvider(url!) : null,
      child: hasUrl
          ? null
          : Text(initials,
              style:
                  TextStyle(color: AppColors.champagne, fontWeight: FontWeight.w600, fontSize: radius * 0.8)),
    );
  }
}
