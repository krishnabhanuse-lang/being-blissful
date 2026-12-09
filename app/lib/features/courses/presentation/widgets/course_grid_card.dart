import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/course_thumbnail.dart';
import '../../../home/presentation/widgets/home_sections.dart';
import '../../domain/course_models.dart';

/// Compact catalogue tile for the course grid, with an add-to-cart action.
class CourseGridCard extends StatelessWidget {
  const CourseGridCard({
    super.key,
    required this.course,
    required this.inCart,
    required this.onTap,
    required this.onToggleSaved,
    required this.onAddToCart,
    required this.onOpenCart,
  });
  final CourseListItem course;
  final bool inCart;
  final VoidCallback onTap;
  final VoidCallback onToggleSaved;
  final VoidCallback onAddToCart;
  final VoidCallback onOpenCart;

  @override
  Widget build(BuildContext context) {
    final c = course;
    return Card(
      clipBehavior: Clip.antiAlias,
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: onTap,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Stack(children: [
            CourseThumbnail(url: c.thumbnailUrl, radius: 0),
            Positioned(
              top: 4,
              right: 4,
              child: Material(
                color: Colors.black45,
                shape: const CircleBorder(),
                child: InkWell(
                  key: Key('save-${c.id}'),
                  customBorder: const CircleBorder(),
                  onTap: onToggleSaved,
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: Icon(c.saved ? Icons.bookmark : Icons.bookmark_border, size: 18, color: AppColors.champagne),
                  ),
                ),
              ),
            ),
            if (!c.hasAccess)
              const Positioned(
                left: 6,
                top: 6,
                child: CircleAvatar(
                    radius: 12, backgroundColor: Colors.black54, child: Icon(Icons.lock, size: 13, color: AppColors.champagne)),
              ),
          ]),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(c.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, height: 1.25)),
                const SizedBox(height: 4),
                Text('${c.totalLessons} lessons', style: const TextStyle(color: AppColors.mistGrey, fontSize: 11)),
                const Spacer(),
                _footer(),
              ]),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _footer() {
    final c = course;
    if (c.enrollment == EnrollmentState.active) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        GoldProgressBar(value: c.progress),
        const SizedBox(height: 4),
        Text(c.isCompleted ? 'Completed' : '${(c.progress * 100).round()}% done',
            style: const TextStyle(color: AppColors.mistGrey, fontSize: 11)),
      ]);
    }
    if (c.isFree) {
      return const Text('FREE', style: TextStyle(color: AppColors.royalGold, fontWeight: FontWeight.w800));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(c.enrollment == EnrollmentState.expired ? 'Renew · ${Fmt.inr(c.priceInr)}' : Fmt.inr(c.priceInr),
          style: const TextStyle(color: AppColors.champagne, fontWeight: FontWeight.w800, fontSize: 15)),
      const SizedBox(height: 6),
      SizedBox(
        height: 32,
        child: inCart
            ? OutlinedButton.icon(
                key: Key('inCart-${c.id}'),
                onPressed: onOpenCart,
                style: OutlinedButton.styleFrom(
                    padding: EdgeInsets.zero,
                    foregroundColor: AppColors.champagne,
                    side: const BorderSide(color: AppColors.royalGold)),
                icon: const Icon(Icons.check, size: 16),
                label: const Text('In cart', style: TextStyle(fontSize: 12)),
              )
            : FilledButton.icon(
                key: Key('addToCart-${c.id}'),
                onPressed: onAddToCart,
                style: FilledButton.styleFrom(
                    padding: EdgeInsets.zero,
                    backgroundColor: AppColors.royalGold,
                    foregroundColor: AppColors.midnightNavy),
                icon: const Icon(Icons.add_shopping_cart, size: 16),
                label: const Text('Add to cart', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
              ),
      ),
    ]);
  }
}
