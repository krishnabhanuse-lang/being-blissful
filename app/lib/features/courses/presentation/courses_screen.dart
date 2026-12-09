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
import '../../activity/activity_repository.dart';
import '../../checkout/presentation/cart_button.dart';
import '../../checkout/presentation/checkout_providers.dart';
import 'widgets/course_grid_card.dart';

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

  Future<void> _addToCart(CourseListItem c) async {
    try {
      await ref.read(cartControllerProvider).add(c.id);
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(
            content: Text('${c.title} added to cart'),
            action: SnackBarAction(label: 'View cart', onPressed: () => context.push(Routes.cart)),
          ));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppException.from(e).message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final catalogue = ref.watch(catalogueProvider);
    final cartIds = ref.watch(cartIdsProvider).valueOrNull ?? const <String>[];
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 20,
        title: const Text('Courses'),
        actions: const [CartButton(), NotificationBell(), ProfileAction()],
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
                : LayoutBuilder(builder: (context, box) {
                    final columns = box.maxWidth >= 900 ? 4 : (box.maxWidth >= 600 ? 3 : 2);
                    final tileWidth = (box.maxWidth - 32 - 12 * (columns - 1)) / columns;
                    // thumbnail (16:9) + text area
                    final tileHeight = tileWidth * 9 / 16 + 162;
                    return GridView.builder(
                      key: const Key('courseList'),
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        mainAxisSpacing: 12,
                        crossAxisSpacing: 12,
                        mainAxisExtent: tileHeight,
                      ),
                      itemCount: items.length,
                      itemBuilder: (_, i) => CourseGridCard(
                        key: Key('course-${items[i].id}'),
                        course: items[i],
                        inCart: cartIds.contains(items[i].id),
                        onTap: () {
                          ref.read(activityRepositoryProvider).log('view_course', entityType: 'course', entityId: items[i].id);
                          context.go(Routes.course(items[i].id));
                        },
                        onToggleSaved: () => _toggleSaved(items[i]),
                        onAddToCart: () => _addToCart(items[i]),
                        onOpenCart: () => context.push(Routes.cart),
                      ),
                    );
                  }),
          );
        },
      ),
    );
  }
}
