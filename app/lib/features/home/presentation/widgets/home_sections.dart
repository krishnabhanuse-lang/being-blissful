import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/course_thumbnail.dart';
import '../../../../core/widgets/date_badge.dart';
import '../../../../core/widgets/user_avatar.dart';
import '../../domain/home_models.dart';

class GoldProgressBar extends StatelessWidget {
  const GoldProgressBar({super.key, required this.value});
  final double value;
  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: LinearProgressIndicator(
          value: value,
          minHeight: 5,
          backgroundColor: AppColors.midnightNavy,
          valueColor: const AlwaysStoppedAnimation(AppColors.royalGold),
        ),
      );
}

class ContinueLearningCard extends StatelessWidget {
  const ContinueLearningCard({super.key, required this.item, required this.onTap});
  final ContinueLearning item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Card(
        key: const Key('continueLearningCard'),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              SizedBox(width: 110, child: CourseThumbnail(url: item.thumbnailUrl, radius: 10)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(item.courseTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: AppColors.mistGrey, fontSize: 12)),
                  const SizedBox(height: 2),
                  Text(item.lessonTitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  GoldProgressBar(value: item.progress),
                  const SizedBox(height: 4),
                  Text('${(item.progress * 100).round()}% complete',
                      style: const TextStyle(color: AppColors.mistGrey, fontSize: 11)),
                ]),
              ),
              const SizedBox(width: 8),
              const CircleAvatar(
                backgroundColor: AppColors.royalGold,
                child: Icon(Icons.play_arrow, color: AppColors.midnightNavy),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class EnrolledCoursesStrip extends StatelessWidget {
  const EnrolledCoursesStrip({super.key, required this.courses, required this.onTap});
  final List<EnrolledCourse> courses;
  final ValueChanged<EnrolledCourse> onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 214,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        itemCount: courses.length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (_, i) {
          final c = courses[i];
          return SizedBox(
            width: 220,
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => onTap(c),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                CourseThumbnail(url: c.thumbnailUrl),
                const SizedBox(height: 8),
                Text(c.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                GoldProgressBar(value: c.progress),
                const SizedBox(height: 4),
                Text('${c.completedLessons}/${c.totalLessons} lessons',
                    style: const TextStyle(color: AppColors.mistGrey, fontSize: 11)),
              ]),
            ),
          );
        },
      ),
    );
  }
}

class WorkshopRow extends StatelessWidget {
  const WorkshopRow({super.key, required this.workshop, this.onTap, this.now});
  final WorkshopSummary workshop;
  final VoidCallback? onTap;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final live = workshop.isLive(now ?? DateTime.now());
    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
      leading: DateBadge(date: workshop.startsAt),
      title: Text(workshop.title,
          maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(
        '${Fmt.time(workshop.startsAt)} – ${Fmt.time(workshop.endsAt)}'
        '${workshop.hostName != null ? '\nBy ${workshop.hostName}' : ''}',
        style: const TextStyle(color: AppColors.mistGrey, fontSize: 12),
      ),
      trailing: live
          ? Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(color: AppColors.error, borderRadius: BorderRadius.circular(6)),
              child: const Text('LIVE', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
            )
          : null,
    );
  }
}

class PostPreviewCard extends StatelessWidget {
  const PostPreviewCard({super.key, required this.post, this.onTap});
  final PostSummary post;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final initials = post.authorName.trim().isEmpty ? '?' : post.authorName.trim()[0].toUpperCase();
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
      child: Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                UserAvatar(url: post.authorAvatarUrl, initials: initials, radius: 16),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(post.authorName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                ),
                Text(Fmt.ago(post.createdAt),
                    style: const TextStyle(color: AppColors.mistGrey, fontSize: 12)),
              ]),
              if (post.body.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(post.body, maxLines: 3, overflow: TextOverflow.ellipsis),
              ],
              const SizedBox(height: 10),
              Row(children: [
                const Icon(Icons.favorite_border, size: 16, color: AppColors.mistGrey),
                const SizedBox(width: 4),
                Text('${post.likeCount}', style: const TextStyle(color: AppColors.mistGrey, fontSize: 12)),
                const SizedBox(width: 16),
                const Icon(Icons.mode_comment_outlined, size: 16, color: AppColors.mistGrey),
                const SizedBox(width: 4),
                Text('${post.commentCount}', style: const TextStyle(color: AppColors.mistGrey, fontSize: 12)),
                if (post.imageCount > 0) ...[
                  const SizedBox(width: 16),
                  const Icon(Icons.image_outlined, size: 16, color: AppColors.mistGrey),
                  const SizedBox(width: 4),
                  Text('${post.imageCount}', style: const TextStyle(color: AppColors.mistGrey, fontSize: 12)),
                ],
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}

class AnnouncementCard extends StatelessWidget {
  const AnnouncementCard({super.key, required this.announcement});
  final Announcement announcement;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 280,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: LinearGradient(
          colors: [AppColors.royalGold.withValues(alpha: 0.22), AppColors.deepInk],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: AppColors.royalGold.withValues(alpha: 0.35)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.campaign_outlined, color: AppColors.champagne, size: 18),
          const SizedBox(width: 6),
          Text(Fmt.dayMonth(announcement.publishedAt),
              style: const TextStyle(color: AppColors.champagne, fontSize: 12)),
        ]),
        const SizedBox(height: 8),
        Text(announcement.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
        const SizedBox(height: 4),
        Expanded(
          child: Text(announcement.body,
              overflow: TextOverflow.fade, style: const TextStyle(color: AppColors.mistGrey, fontSize: 13)),
        ),
      ]),
    );
  }
}
