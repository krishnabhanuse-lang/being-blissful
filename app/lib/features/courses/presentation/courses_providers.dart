import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../home/presentation/home_providers.dart';
import '../data/supabase_courses_repository.dart';
import '../domain/course_models.dart';

final coursesRepositoryProvider =
    Provider<CoursesRepository>((ref) => SupabaseCoursesRepository(ref.watch(supabaseClientProvider)));

final catalogueProvider = FutureProvider<List<CourseListItem>>((ref) {
  ref.watch(authUserIdProvider);
  return ref.watch(coursesRepositoryProvider).catalogue();
});

final courseDetailProvider = FutureProvider.family<CourseDetail, String>(
    (ref, courseId) => ref.watch(coursesRepositoryProvider).courseDetail(courseId));

final lessonPlaybackProvider = FutureProvider.autoDispose.family<LessonPlayback, String>(
    (ref, lessonId) => ref.watch(coursesRepositoryProvider).playback(lessonId));

final lessonResourcesProvider = FutureProvider.autoDispose.family<List<LessonResource>, String>(
    (ref, lessonId) => ref.watch(coursesRepositoryProvider).resources(lessonId));

/// Refresh everything that shows progress after the student learns something.
/// Pass `ref.invalidate` from a Ref or WidgetRef.
void invalidateLearningState(void Function(ProviderOrFamily) invalidate, String courseId) {
  invalidate(courseDetailProvider(courseId));
  invalidate(catalogueProvider);
  invalidate(homeDashboardProvider);
}
