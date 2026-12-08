import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../utils/formatters.dart';

/// Month/day calendar badge used in workshop rows.
class DateBadge extends StatelessWidget {
  const DateBadge({super.key, required this.date});
  final DateTime date;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 50,
      height: 52,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.royalGold.withValues(alpha: 0.5)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: [
        Container(
          width: double.infinity,
          color: AppColors.royalGold,
          padding: const EdgeInsets.symmetric(vertical: 2),
          alignment: Alignment.center,
          child: Text(Fmt.monthShort(date),
              style: const TextStyle(
                  color: AppColors.midnightNavy,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1)),
        ),
        Expanded(
          child: Center(
            child: FittedBox(
              child: Text(Fmt.day(date),
                  style: const TextStyle(color: AppColors.ivory, fontSize: 20, fontWeight: FontWeight.w700)),
            ),
          ),
        ),
      ]),
    );
  }
}
