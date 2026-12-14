import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/async_value_view.dart';
import '../../../core/widgets/course_thumbnail.dart';
import '../../../core/widgets/gold_button.dart';
import '../../home/presentation/widgets/home_sections.dart';
import '../../enrollment/domain/purchase.dart';
import '../../enrollment/presentation/purchase_providers.dart';
import '../../checkout/presentation/cart_button.dart';
import '../../checkout/presentation/checkout_providers.dart';
import '../domain/course_models.dart';
import 'courses_providers.dart';
import 'guest_courses_screen.dart';

class CourseDetailScreen extends ConsumerStatefulWidget {
  const CourseDetailScreen({super.key, required this.courseId, this.guest = false});
  final String courseId;

  /// Browsing without an account: no cart, no lessons; actions ask to sign in.
  final bool guest;

  @override
  ConsumerState<CourseDetailScreen> createState() => _CourseDetailScreenState();
}

class _CourseDetailScreenState extends ConsumerState<CourseDetailScreen> {
  bool _busy = false;

  void _openLesson(CourseDetail d, LessonItem l) {
    if (widget.guest) {
      showSignInPrompt(context, ref, reason: 'Sign in to watch lessons.');
      return;
    }
    if (!d.canOpen(l)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: const Text('This lesson is locked. Buy the course to continue.'),
        action: SnackBarAction(label: 'Buy now', onPressed: () => _buyNow(d.course.id)),
      ));
      return;
    }
    context.push(Routes.lesson(d.course.id, l.id));
  }

  Future<void> _buyNow(String courseId) async {
    try {
      await ref.read(cartControllerProvider).add(courseId);
      if (mounted) context.push(Routes.cart);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppException.from(e).message)));
      }
    }
  }

  Future<void> _start(CourseDetail d) async {
    final target = d.resumeLesson;
    if (target == null) return;
    // Free course: record an enrollment so progress shows in My Courses.
    if (d.course.isFree && d.course.enrollment != EnrollmentState.active) {
      setState(() => _busy = true);
      try {
        await ref.read(coursesRepositoryProvider).enrollFree(d.course.id);
        invalidateLearningState(ref.invalidate, d.course.id);
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppException.from(e).message)));
        }
        return;
      } finally {
        if (mounted) setState(() => _busy = false);
      }
    }
    if (mounted) context.push(Routes.lesson(d.course.id, target.id));
  }

  @override
  Widget build(BuildContext context) {
    final detail = ref.watch(courseDetailProvider(widget.courseId));
    return Scaffold(
      appBar: AppBar(title: const Text('Course'), actions: [if (!widget.guest) const CartButton()]),
      body: AsyncValueView<CourseDetail>(
        value: detail,
        onRetry: () => ref.invalidate(courseDetailProvider(widget.courseId)),
        data: (d) => RefreshIndicator(
          onRefresh: () => ref.refresh(courseDetailProvider(widget.courseId).future).then((_) {}),
          child: ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              CourseThumbnail(url: d.course.thumbnailUrl, radius: 0),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (d.course.subtitle != null)
                    Text(d.course.subtitle!, style: const TextStyle(color: AppColors.champagne)),
                  Text(d.course.title,
                      key: const Key('courseTitle'), style: Theme.of(context).textTheme.headlineSmall),
                  const SizedBox(height: 8),
                  Text('${d.modules.length} modules · ${d.orderedLessons.length} lessons',
                      style: const TextStyle(color: AppColors.mistGrey)),
                  const SizedBox(height: 16),
                  if (widget.guest)
                    GuestAccessPanel(course: d.course)
                  else
                    _AccessPanel(
                        detail: d, busy: _busy, onStart: () => _start(d), onBuyNow: () => _buyNow(d.course.id)),
                  if (d.course.description != null) ...[
                    const SizedBox(height: 20),
                    Text('About this course', style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 6),
                    Text(d.course.description!, style: const TextStyle(height: 1.5)),
                  ],
                  const SizedBox(height: 20),
                  Text('Curriculum', style: Theme.of(context).textTheme.titleMedium),
                ]),
              ),
              for (final (i, m) in d.modules.indexed)
                Theme(
                  data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                  child: ExpansionTile(
                    key: Key('module-${m.id}'),
                    initiallyExpanded: i == 0,
                    tilePadding: const EdgeInsets.symmetric(horizontal: 20),
                    iconColor: AppColors.royalGold,
                    collapsedIconColor: AppColors.mistGrey,
                    title: Text('Module ${i + 1}: ${m.title}',
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle:
                        Text('${m.lessonCount} lessons', style: const TextStyle(color: AppColors.mistGrey)),
                    children: [
                      for (final t in m.topics) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(t.title.toUpperCase(),
                                style: const TextStyle(
                                    color: AppColors.champagne, fontSize: 11, letterSpacing: 1.2)),
                          ),
                        ),
                        for (final l in t.lessons)
                          _LessonTile(detail: d, lesson: l, onTap: () => _openLesson(d, l)),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AccessPanel extends ConsumerWidget {
  const _AccessPanel({required this.detail, required this.busy, required this.onStart, required this.onBuyNow});
  final CourseDetail detail;
  final bool busy;
  final VoidCallback onStart;
  final VoidCallback onBuyNow;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = detail.course;
    if (c.hasAccess) {
      final started = c.completedLessons > 0 || c.lastLessonId != null;
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (c.enrollment == EnrollmentState.active) ...[
          GoldProgressBar(value: c.progress),
          const SizedBox(height: 6),
          Text(
              '${c.completedLessons} of ${c.totalLessons} lessons completed'
              '${c.expiresAt != null ? ' · access until ${Fmt.dayMonth(c.expiresAt!)}' : ''}',
              style: const TextStyle(color: AppColors.mistGrey, fontSize: 12)),
          const SizedBox(height: 12),
        ],
        GoldButton(
          key: const Key('startCourse'),
          label: c.isCompleted ? 'Watch again' : (started ? 'Resume learning' : 'Start learning'),
          loading: busy,
          onPressed: detail.orderedLessons.isEmpty ? null : onStart,
        ),
      ]);
    }
    final expired = c.enrollment == EnrollmentState.expired;
    final pending = ref
            .watch(myPurchaseRequestsProvider(c.id))
            .valueOrNull
            ?.any((r) => r.status == PurchaseStatus.pending) ??
        false;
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
          Expanded(
            child: Text(expired ? 'Your access has expired' : 'Get full access',
                style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
          Text(Fmt.inr(c.priceInr),
              key: const Key('coursePrice'),
              style: const TextStyle(color: AppColors.champagne, fontSize: 20, fontWeight: FontWeight.w700)),
        ]),
        if (c.accessDays != null) ...[
          const SizedBox(height: 4),
          Text('${c.accessDays} days of access',
              style: const TextStyle(color: AppColors.mistGrey, fontSize: 12)),
        ],
        const SizedBox(height: 12),
        GoldButton(
          key: const Key('buyNow'),
          label: expired ? 'Renew now' : 'Buy now',
          onPressed: onBuyNow,
        ),
        const SizedBox(height: 8),
        Builder(builder: (context) {
          final inCart = ref.watch(cartIdsProvider).valueOrNull?.contains(c.id) ?? false;
          return OutlinedButton.icon(
            key: const Key('addToCart'),
            onPressed: inCart
                ? () => context.push(Routes.cart)
                : () async {
                    try {
                      await ref.read(cartControllerProvider).add(c.id);
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context)
                            .showSnackBar(SnackBar(content: Text(AppException.from(e).message)));
                      }
                    }
                  },
            icon: Icon(inCart ? Icons.check : Icons.add_shopping_cart),
            label: Text(inCart ? 'In cart · view cart' : 'Add to cart'),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.champagne,
              side: const BorderSide(color: AppColors.royalGold),
              minimumSize: const Size.fromHeight(46),
            ),
          );
        }),
        TextButton(
          key: const Key('payManually'),
          onPressed: () => context.push(Routes.purchase(c.id)),
          child: Text(pending ? 'Bank transfer under review' : 'Pay by bank transfer instead',
              style: const TextStyle(color: AppColors.mistGrey, fontSize: 12)),
        ),
        if (detail.orderedLessons.any((l) => l.isPreview)) ...[
          const SizedBox(height: 8),
          const Text('Free preview lessons are marked below.',
              textAlign: TextAlign.center, style: TextStyle(color: AppColors.mistGrey, fontSize: 12)),
        ],
      ]),
    );
  }
}

class _LessonTile extends StatelessWidget {
  const _LessonTile({required this.detail, required this.lesson, required this.onTap});
  final CourseDetail detail;
  final LessonItem lesson;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final open = detail.canOpen(lesson);
    final icon = !open
        ? const Icon(Icons.lock, color: AppColors.mistGrey, size: 20)
        : lesson.completed
            ? const Icon(Icons.check_circle, color: AppColors.royalGold, size: 22)
            : const Icon(Icons.play_circle_outline, color: AppColors.champagne, size: 22);
    return ListTile(
      key: Key('lesson-${lesson.id}'),
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      leading: icon,
      title: Text(lesson.title, style: TextStyle(color: open ? AppColors.ivory : AppColors.mistGrey)),
      subtitle: lesson.durationLabel == null
          ? null
          : Text(lesson.durationLabel!, style: const TextStyle(color: AppColors.mistGrey, fontSize: 12)),
      trailing: lesson.isPreview && !detail.course.hasAccess
          ? const Text('PREVIEW',
              style: TextStyle(color: AppColors.royalGold, fontSize: 11, fontWeight: FontWeight.w700))
          : null,
    );
  }
}
