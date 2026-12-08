import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/course_thumbnail.dart';
import '../../home/presentation/home_providers.dart';

/// Docked "resume lesson" bar shown above the bottom navigation.
class MiniPlayer extends ConsumerWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final item = ref.watch(homeDashboardProvider).valueOrNull?.continueLearning;
    if (item == null) return const SizedBox.shrink();
    return Material(
      key: const Key('miniPlayer'),
      color: AppColors.deepInk,
      child: InkWell(
        onTap: () => context.push(Routes.lesson(item.courseId, item.lessonId)),
        child: Container(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: AppColors.royalGold.withValues(alpha: 0.25))),
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            LinearProgressIndicator(
              value: item.progress,
              minHeight: 2,
              backgroundColor: Colors.transparent,
              valueColor: const AlwaysStoppedAnimation(AppColors.royalGold),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
              child: Row(children: [
                SizedBox(width: 64, child: CourseThumbnail(url: item.thumbnailUrl, radius: 6)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(item.lessonTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                    Text(item.courseTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: AppColors.mistGrey, fontSize: 12)),
                  ]),
                ),
                IconButton(
                  tooltip: 'Resume',
                  onPressed: () => context.push(Routes.lesson(item.courseId, item.lessonId)),
                  icon: const Icon(Icons.play_arrow_rounded, color: AppColors.royalGold, size: 30),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
