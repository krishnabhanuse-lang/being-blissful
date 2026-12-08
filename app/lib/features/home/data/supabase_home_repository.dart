import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/errors/app_exception.dart';
import '../domain/home_models.dart';

/// Loads every home section in parallel. RLS on the server decides what is visible.
class SupabaseHomeRepository implements HomeRepository {
  SupabaseHomeRepository(this._db);
  final SupabaseClient _db;

  @override
  Future<HomeDashboard> load() async {
    try {
      final now = DateTime.now().toUtc().toIso8601String();
      final results = await Future.wait<dynamic>([
        _db.rpc('get_my_course_progress'),
        _db
            .from('workshops')
            .select('id, title, host_name, starts_at, ends_at')
            .eq('is_published', true)
            .gt('ends_at', now)
            .order('starts_at')
            .limit(3),
        _db
            .from('community_posts')
            .select('id, body, image_paths, like_count, comment_count, created_at, is_announcement, '
                'author:profiles!community_posts_author_id_fkey(full_name, avatar_url)')
            .eq('status', 'published')
            .order('created_at', ascending: false)
            .limit(3),
        _db
            .from('announcements')
            .select('id, title, body, published_at')
            .eq('is_published', true)
            .order('published_at', ascending: false)
            .limit(3),
      ]);

      final progress = (results[0] as List).cast<Map<String, dynamic>>();
      final courses = await _courses(progress);
      return HomeDashboard(
        courses: courses,
        continueLearning: await _continue(courses),
        workshops: (results[1] as List).cast<Map<String, dynamic>>().map(WorkshopSummary.fromMap).toList(),
        posts: (results[2] as List).cast<Map<String, dynamic>>().map(PostSummary.fromMap).toList(),
        announcements: (results[3] as List).cast<Map<String, dynamic>>().map(Announcement.fromMap).toList(),
      );
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<List<EnrolledCourse>> _courses(List<Map<String, dynamic>> progress) async {
    if (progress.isEmpty) return const [];
    final ids = progress.map((p) => p['course_id'] as String).toList();
    final rows = await _db.from('courses').select('id, title, thumbnail_url').inFilter('id', ids);
    final byId = {for (final r in rows) r['id'] as String: r};
    final list = <EnrolledCourse>[
      for (final p in progress)
        if (byId[p['course_id']] != null)
          EnrolledCourse(
            courseId: p['course_id'] as String,
            title: byId[p['course_id']]!['title'] as String,
            thumbnailUrl: byId[p['course_id']]!['thumbnail_url'] as String?,
            totalLessons: (p['total_lessons'] as num).toInt(),
            completedLessons: (p['completed_lessons'] as num).toInt(),
            lastLessonId: p['last_lesson_id'] as String?,
            lastWatchedAt:
                p['last_watched_at'] == null ? null : DateTime.parse(p['last_watched_at'] as String),
          ),
    ];
    // Most recently watched first, then never-started courses.
    list.sort((a, b) => (b.lastWatchedAt ?? DateTime(0)).compareTo(a.lastWatchedAt ?? DateTime(0)));
    return list;
  }

  Future<ContinueLearning?> _continue(List<EnrolledCourse> courses) async {
    final recent = courses.where((c) => c.lastLessonId != null).firstOrNull;
    if (recent == null) return null;
    final lesson = await _db.from('lessons').select('id, title').eq('id', recent.lastLessonId!).maybeSingle();
    if (lesson == null) return null;
    return ContinueLearning(
      courseId: recent.courseId,
      courseTitle: recent.title,
      lessonId: lesson['id'] as String,
      lessonTitle: lesson['title'] as String,
      thumbnailUrl: recent.thumbnailUrl,
      progress: recent.progress,
    );
  }
}
