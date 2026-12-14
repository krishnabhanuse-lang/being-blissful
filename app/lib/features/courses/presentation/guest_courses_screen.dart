import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/async_value_view.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/gold_button.dart';
import '../domain/course_models.dart';
import 'courses_providers.dart';
import 'widgets/course_grid_card.dart';

/// Asks a guest to sign in (or create an account) before a members-only action.
Future<void> showSignInPrompt(BuildContext context, WidgetRef ref, {required String reason}) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: AppColors.deepInk,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (sheet) => SafeArea(
      child: Padding(
        key: const Key('signInPrompt'),
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Icon(Icons.lock_outline, color: AppColors.royalGold, size: 36),
          const SizedBox(height: 12),
          Text('Sign in to continue',
              textAlign: TextAlign.center, style: Theme.of(sheet).textTheme.titleLarge),
          const SizedBox(height: 6),
          Text(reason, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.mistGrey)),
          const SizedBox(height: 20),
          GoldButton(
            key: const Key('promptSignIn'),
            label: 'Sign In',
            onPressed: () {
              Navigator.of(sheet).pop();
              context.push(Routes.login);
            },
          ),
          TextButton(
            key: const Key('promptSignUp'),
            onPressed: () {
              Navigator.of(sheet).pop();
              context.push(Routes.signUp);
            },
            child: const Text("Don't have an account? Sign Up"),
          ),
        ]),
      ),
    ),
  );
}

/// Read-only course list for visitors who tapped "Skip" on the sign-in screen.
class GuestCoursesScreen extends ConsumerWidget {
  const GuestCoursesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalogue = ref.watch(catalogueProvider);
    void prompt(String reason) => showSignInPrompt(context, ref, reason: reason);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Explore courses'),
        automaticallyImplyLeading: false,
        actions: [
          TextButton(
            key: const Key('guestSignIn'),
            onPressed: () => context.push(Routes.login),
            child: const Text('Sign In'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: AsyncValueView<List<CourseListItem>>(
        value: catalogue,
        onRetry: () => ref.invalidate(catalogueProvider),
        data: (items) => RefreshIndicator(
          onRefresh: () => ref.refresh(catalogueProvider.future).then((_) {}),
          child: items.isEmpty
              ? ListView(children: const [
                  SizedBox(height: 60),
                  EmptyState(icon: Icons.school_outlined, title: 'Courses', message: 'No courses are published yet.'),
                ])
              : LayoutBuilder(builder: (context, box) {
                  final columns = box.maxWidth >= 900 ? 4 : (box.maxWidth >= 600 ? 3 : 2);
                  final tileWidth = (box.maxWidth - 32 - 12 * (columns - 1)) / columns;
                  return GridView.builder(
                    key: const Key('guestCourseList'),
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      mainAxisExtent: tileWidth * 9 / 16 + 162,
                    ),
                    itemCount: items.length,
                    itemBuilder: (_, i) => CourseGridCard(
                      key: Key('course-${items[i].id}'),
                      course: items[i],
                      inCart: false,
                      onTap: () => context.push(Routes.guestCourse(items[i].id)),
                      onToggleSaved: () => prompt('Sign in to save courses for later.'),
                      onAddToCart: () => prompt('Sign in to buy this course.'),
                      onOpenCart: () => prompt('Sign in to see your cart.'),
                    ),
                  );
                }),
        ),
      ),
    );
  }
}

/// Price + "Sign in to buy" in place of the purchase panel, for guests.
class GuestAccessPanel extends ConsumerWidget {
  const GuestAccessPanel({super.key, required this.course});
  final CourseListItem course;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.deepInk,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.royalGold.withValues(alpha: 0.4)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Icon(Icons.lock_outline, color: AppColors.royalGold),
          const SizedBox(width: 8),
          const Expanded(child: Text('Get full access', style: TextStyle(fontWeight: FontWeight.w600))),
          Text(course.isFree ? 'Free' : Fmt.inr(course.priceInr),
              style: const TextStyle(color: AppColors.champagne, fontSize: 20, fontWeight: FontWeight.w700)),
        ]),
        const SizedBox(height: 12),
        GoldButton(
          key: const Key('guestBuy'),
          label: course.isFree ? 'Sign in to start' : 'Sign in to buy',
          onPressed: () => showSignInPrompt(context, ref,
              reason: course.isFree ? 'Sign in to start this course.' : 'Sign in to buy this course.'),
        ),
      ]),
    );
  }
}
