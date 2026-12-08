import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/course_thumbnail.dart';
import '../../../home/presentation/widgets/home_sections.dart';
import '../../domain/course_models.dart';

/// Large catalogue card: thumbnail, label, title, and price or progress.
class CourseCard extends StatelessWidget {
  const CourseCard({super.key, required this.course, required this.onTap, required this.onToggleSaved});
  final CourseListItem course;
  final VoidCallback onTap;
  final VoidCallback onToggleSaved;

  @override
  Widget build(BuildContext context) {
    final c = course;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Stack(children: [
            CourseThumbnail(url: c.thumbnailUrl, radius: 0),
            Positioned(
              top: 8,
              right: 8,
              child: Material(
                color: Colors.black45,
                shape: const CircleBorder(),
                child: IconButton(
                  key: Key('save-${c.id}'),
                  tooltip: c.saved ? 'Remove from saved' : 'Save course',
                  onPressed: onToggleSaved,
                  icon: Icon(c.saved ? Icons.bookmark : Icons.bookmark_border, color: AppColors.champagne),
                ),
              ),
            ),
            if (!c.hasAccess)
              const Positioned(
                left: 10,
                top: 10,
                child: CircleAvatar(
                  radius: 14,
                  backgroundColor: Colors.black54,
                  child: Icon(Icons.lock, size: 16, color: AppColors.champagne),
                ),
              ),
          ]),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (c.subtitle != null)
                Text(c.subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppColors.mistGrey, fontSize: 12)),
              const SizedBox(height: 2),
              Text(c.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
              const SizedBox(height: 10),
              _status(c),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _status(CourseListItem c) {
    if (c.enrollment == EnrollmentState.active) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        GoldProgressBar(value: c.progress),
        const SizedBox(height: 4),
        Text(c.isCompleted ? 'Completed' : '${c.completedLessons}/${c.totalLessons} lessons',
            style: const TextStyle(color: AppColors.mistGrey, fontSize: 12)),
      ]);
    }
    if (c.enrollment == EnrollmentState.expired) {
      return const _Pill(text: 'Access expired', color: AppColors.error);
    }
    return Row(children: [
      _Pill(text: c.isFree ? 'FREE' : Fmt.inr(c.priceInr), color: AppColors.royalGold),
      const SizedBox(width: 8),
      Text('${c.totalLessons} lessons', style: const TextStyle(color: AppColors.mistGrey, fontSize: 12)),
    ]);
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.text, required this.color});
  final String text;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withValues(alpha: 0.6)),
        ),
        child: Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12)),
      );
}
