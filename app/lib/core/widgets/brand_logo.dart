import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Placeholder monogram until the real BEING BLISSFUL™ logo is supplied
/// (drop it in assets/images/logo.png and swap this widget's body).
class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, this.size = 96});
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.midnightNavy,
        border: Border.all(color: AppColors.royalGold, width: 2),
        boxShadow: [BoxShadow(color: AppColors.royalGold.withValues(alpha: 0.35), blurRadius: 24)],
      ),
      alignment: Alignment.center,
      child: ShaderMask(
        shaderCallback: (r) => AppColors.goldGradient.createShader(r),
        child: Text('BB',
            style: TextStyle(
                fontSize: size * 0.36, fontWeight: FontWeight.w700, color: Colors.white, letterSpacing: 2)),
      ),
    );
  }
}
