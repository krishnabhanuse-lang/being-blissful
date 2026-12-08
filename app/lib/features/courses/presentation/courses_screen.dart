import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/async_value_view.dart';
import '../../../core/widgets/empty_state.dart';
import '../../notifications/presentation/notification_bell.dart';
import '../../shell/presentation/profile_action.dart';
import '../domain/course_models.dart';
import 'courses_providers.dart';
import 'widgets/course_card.dart';

enum CourseFilter {
  all('All'),
  inProgress('In Progress'),
  completed('Completed'),
  expired('Expired'),
  saved('Saved');

  const CourseFilter(this.label);
  final String label;

  bool matches(CourseListItem c) => switch (this) {
        all => true,
        inProgress => c.isInProgress,
        completed => c.isCompleted,
        expired => c.enrollment == EnrollmentState.expired,
        saved => c.saved,
      };

  String get emptyText => switch (this) {
        all => 'No courses are published yet.',
        inProgress => 'Courses you are learning will appear here.',
        completed => 'Finish all lessons of a course to see it here.',
        expired => 'No expired courses.',
        saved => 'Tap the bookmark on a course to save it for later.',
      };
}

class CoursesScreen extends ConsumerStatefulWidget {
  const CoursesScreen({super.key});
  @override
  ConsumerState<CoursesScreen> createState() => _CoursesScreenState();
}

class _CoursesScreenState extends ConsumerState<CoursesScreen> {
  CourseFilter _filter = CourseFilter.all;

  Future<void> _toggleSaved(CourseListItem c) async {
    try {
      await ref.read(coursesRepositoryProvider).setSaved(c.id, !c.saved);
      ref.invalidate(catalogueProvider);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppException.from(e).message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final catalogue = ref.watch(catalogueProvider);
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 20,
        title: const Text('Courses'),
        actions: const [NotificationBell(), ProfileAction()],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(52),
          child: SizedBox(
            height: 52,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(children: [
                for (final f in CourseFilter.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      key: Key('filter-${f.name}'),
                      label: Text(f.label),
                      selected: _filter == f,
                      showCheckmark: false,
                      selectedColor: AppColors.royalGold,
                      backgroundColor: AppColors.deepInk,
                      labelStyle: TextStyle(
                        color: _filter == f ? AppColors.midnightNavy : AppColors.ivory,
                        fontWeight: FontWeight.w600,
                      ),
                      side: BorderSide(color: AppColors.royalGold.withValues(alpha: 0.4)),
                      onSelected: (_) => setState(() => _filter = f),
                    ),
                  ),
              ]),
            ),
          ),
        ),
      ),
      body: AsyncValueView<List<CourseListItem>>(
        value: catalogue,
        onRetry: () => ref.invalidate(catalogueProvider),
        data: (all) {
          final items = all.where(_filter.matches).toList();
          return RefreshIndicator(
            onRefresh: () => ref.refresh(catalogueProvider.future).then((_) {}),
            child: items.isEmpty
                ? ListView(children: [
                    const SizedBox(height: 60),
                    EmptyState(icon: Icons.school_outlined, title: _filter.label, message: _filter.emptyText),
                  ])
                : ListView.separated(
                    key: const Key('courseList'),
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                    itemCount: items.length + 1,
                    separatorBuilder: (_, __) => const SizedBox(height: 14),
                    itemBuilder: (_, i) => i == items.length
                        ? const Padding(
                            padding: EdgeInsets.symmetric(vertical: 12),
                            child: Center(
                                child:
                                    Text("That's all for now", style: TextStyle(color: AppColors.mistGrey))),
                          )
                        : CourseCard(
                            key: Key('course-${items[i].id}'),
                            course: items[i],
                            onTap: () => context.go(Routes.course(items[i].id)),
                            onToggleSaved: () => _toggleSaved(items[i]),
                          ),
                  ),
          );
        },
      ),
    );
  }
}
