import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/async_value_view.dart';
import '../../../core/widgets/section_header.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../notifications/presentation/notification_bell.dart';
import '../../notifications/presentation/notifications_providers.dart';
import '../../shell/presentation/profile_action.dart';
import '../domain/home_models.dart';
import '../../vision_board/presentation/vision_boards_screen.dart';
import 'home_providers.dart';
import 'widgets/home_sections.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key, this.clock});

  /// Injectable clock for tests.
  final DateTime Function()? clock;

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(unreadNotificationsProvider);
    await ref.refresh(homeDashboardProvider.future).then((_) {});
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(myProfileProvider).valueOrNull;
    final dashboard = ref.watch(homeDashboardProvider);
    final now = (clock ?? DateTime.now)();

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 20,
        title: const Text('BEING BLISSFUL™',
            style: TextStyle(color: AppColors.champagne, fontWeight: FontWeight.w700, letterSpacing: 1)),
        actions: const [NotificationBell(), ProfileAction()],
      ),
      body: AsyncValueView<HomeDashboard>(
        value: dashboard,
        onRetry: () => ref.invalidate(homeDashboardProvider),
        data: (d) => RefreshIndicator(
          onRefresh: () => _refresh(ref),
          child: ListView(
            key: const Key('homeList'),
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              // Welcome
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${Fmt.greeting(now)},', style: const TextStyle(color: AppColors.mistGrey)),
                  Text(profile?.firstName.isNotEmpty == true ? profile!.firstName : 'Welcome',
                      key: const Key('welcomeName'), style: Theme.of(context).textTheme.headlineMedium),
                  const SizedBox(height: 4),
                  const Text('Transform Your Life. Unlock Your Potential.',
                      style: TextStyle(color: AppColors.mistGrey, fontSize: 13)),
                ]),
              ),

              VisionBoardHomeCard(now: now),

              if (d.continueLearning != null) ...[
                const SectionHeader(title: 'Continue learning'),
                ContinueLearningCard(
                  item: d.continueLearning!,
                  onTap: () =>
                      context.push(Routes.lesson(d.continueLearning!.courseId, d.continueLearning!.lessonId)),
                ),
              ],

              SectionHeader(
                title: 'My courses',
                actionLabel: d.courses.isEmpty ? 'Browse' : 'See all',
                onAction: () => context.go(Routes.courses),
              ),
              if (d.courses.isEmpty)
                _EmptyCard(
                  key: const Key('noCourses'),
                  icon: Icons.school_outlined,
                  text: 'You have not joined a course yet. Explore the catalogue to begin.',
                  actionLabel: 'Explore courses',
                  onAction: () => context.go(Routes.courses),
                )
              else
                EnrolledCoursesStrip(courses: d.courses, onTap: (c) => context.go(Routes.course(c.courseId))),

              SectionHeader(title: 'Upcoming workshops', onAction: () => context.go(Routes.workshops)),
              if (d.workshops.isEmpty)
                const _EmptyCard(icon: Icons.event_outlined, text: 'No upcoming workshops right now.')
              else
                for (final w in d.workshops)
                  WorkshopRow(workshop: w, now: now, onTap: () => context.go(Routes.workshops)),

              if (d.announcements.isNotEmpty) ...[
                const SectionHeader(title: 'Announcements'),
                SizedBox(
                  height: 150,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    itemCount: d.announcements.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 12),
                    itemBuilder: (_, i) => AnnouncementCard(announcement: d.announcements[i]),
                  ),
                ),
              ],

              SectionHeader(title: 'From the community', onAction: () => context.go(Routes.community)),
              if (d.posts.isEmpty)
                _EmptyCard(
                  icon: Icons.groups_outlined,
                  text: 'Be the first to share something with the community.',
                  actionLabel: 'Open community',
                  onAction: () => context.go(Routes.community),
                )
              else
                for (final p in d.posts) PostPreviewCard(post: p, onTap: () => context.go(Routes.community)),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard({super.key, required this.icon, required this.text, this.actionLabel, this.onAction});
  final IconData icon;
  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(icon, color: AppColors.royalGold),
              const SizedBox(width: 12),
              Expanded(child: Text(text, style: const TextStyle(color: AppColors.mistGrey))),
            ]),
            if (actionLabel != null)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(onPressed: onAction, child: Text(actionLabel!)),
              ),
          ]),
        ),
      ),
    );
  }
}
