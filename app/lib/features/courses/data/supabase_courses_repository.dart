import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/errors/app_exception.dart';
import '../domain/course_models.dart';

int _int(Object? v) => (v as num?)?.toInt() ?? 0;
int _byOrder(Map a, Map b) => _int(a['sort_order']).compareTo(_int(b['sort_order']));

class SupabaseCoursesRepository implements CoursesRepository {
  SupabaseCoursesRepository(this._db);
  final SupabaseClient _db;

  String get _uid => _db.auth.currentUser!.id;

  /// Guests (signed out, browsing after "Skip") only see the public catalogue.
  bool get _isGuest => _db.auth.currentUser == null;
  Future<List<dynamic>> _mine(Future<dynamic> Function() query) async =>
      _isGuest ? const [] : (await query()) as List<dynamic>;

  Future<T> _guard<T>(Future<T> Function() f) async {
    try {
      return await f();
    } catch (e) {
      throw AppException.from(e);
    }
  }

  @override
  Future<List<CourseListItem>> catalogue() => _guard(() async {
        final r = await Future.wait<dynamic>([
          _db
              .from('courses')
              .select('id, title, subtitle, description, thumbnail_url, price_inr, is_free, '
                  'payment_instructions, access_days')
              .eq('is_published', true)
              .order('sort_order'),
          _mine(() => _db.from('enrollments').select('course_id, status, expires_at').eq('user_id', _uid)),
          _mine(() => _db.rpc('get_my_course_progress')),
          _mine(() => _db.from('saved_courses').select('course_id').eq('user_id', _uid)),
          // Lesson counts for courses the student is not enrolled in
          _db.from('lessons').select('course_id').eq('is_published', true),
        ]);
        final enrollments = {for (final e in r[1] as List) e['course_id'] as String: e as Map};
        final progress = {for (final p in r[2] as List) p['course_id'] as String: p as Map};
        final saved = {for (final s in r[3] as List) s['course_id'] as String};
        final lessonCounts = <String, int>{};
        for (final l in r[4] as List) {
          lessonCounts.update(l['course_id'] as String, (n) => n + 1, ifAbsent: () => 1);
        }
        final now = DateTime.now();
        return [
          for (final c in (r[0] as List).cast<Map<String, dynamic>>())
            () {
              final id = c['id'] as String;
              final e = enrollments[id];
              final p = progress[id];
              final expires = e?['expires_at'] == null ? null : DateTime.parse(e!['expires_at'] as String);
              final state = e == null
                  ? EnrollmentState.none
                  : (e['status'] == 'active' && (expires == null || expires.isAfter(now)))
                      ? EnrollmentState.active
                      : EnrollmentState.expired;
              return CourseListItem(
                id: id,
                title: c['title'] as String,
                subtitle: c['subtitle'] as String?,
                description: c['description'] as String?,
                thumbnailUrl: c['thumbnail_url'] as String?,
                priceInr: (c['price_inr'] as num?) ?? 0,
                isFree: (c['is_free'] as bool?) ?? false,
                paymentInstructions: c['payment_instructions'] as String?,
                accessDays: c['access_days'] as int?,
                enrollment: state,
                expiresAt: expires,
                totalLessons: p != null ? _int(p['total_lessons']) : (lessonCounts[id] ?? 0),
                completedLessons: p != null ? _int(p['completed_lessons']) : 0,
                lastLessonId: p?['last_lesson_id'] as String?,
                saved: saved.contains(id),
              );
            }(),
        ];
      });

  @override
  Future<CourseDetail> courseDetail(String courseId) => _guard(() async {
        final all = await catalogue();
        final course = all.firstWhere((c) => c.id == courseId,
            orElse: () => throw const AppException('This course is not available.'));
        final r = await Future.wait<dynamic>([
          _db
              .from('modules')
              .select('id, title, description, sort_order, '
                  'topics(id, title, sort_order, is_published, '
                  'lessons(id, title, description, duration_seconds, is_preview, sort_order, is_published))')
              .eq('course_id', courseId)
              .eq('is_published', true),
          _mine(() => _db
              .from('lesson_progress')
              .select('lesson_id, completed')
              .eq('course_id', courseId)
              .eq('user_id', _uid)),
        ]);
        final done = {
          for (final p in r[1] as List)
            if (p['completed'] == true) p['lesson_id'] as String
        };
        final modules = (r[0] as List).cast<Map<String, dynamic>>()..sort(_byOrder);
        return CourseDetail(course: course, modules: [
          for (final m in modules)
            ModuleNode(
              id: m['id'] as String,
              title: m['title'] as String,
              description: m['description'] as String?,
              topics: [
                for (final t in ((m['topics'] as List).cast<Map<String, dynamic>>()..sort(_byOrder))
                    .where((t) => t['is_published'] != false))
                  TopicNode(
                    id: t['id'] as String,
                    title: t['title'] as String,
                    lessons: [
                      for (final l in ((t['lessons'] as List).cast<Map<String, dynamic>>()..sort(_byOrder))
                          .where((l) => l['is_published'] != false))
                        LessonItem(
                          id: l['id'] as String,
                          topicId: t['id'] as String,
                          title: l['title'] as String,
                          description: l['description'] as String?,
                          durationSeconds: l['duration_seconds'] as int?,
                          isPreview: (l['is_preview'] as bool?) ?? false,
                          completed: done.contains(l['id']),
                        ),
                    ],
                  ),
              ],
            ),
        ]);
      });

  @override
  Future<LessonPlayback> playback(String lessonId) => _guard(() async {
        final rows = await _db.rpc('get_lesson_playback', params: {'p_lesson_id': lessonId}) as List;
        if (rows.isEmpty) throw const AppException('Lesson not available.');
        final m = rows.first as Map;
        final id = m['vimeo_video_id'] as String?;
        if (id == null || id.isEmpty) throw const AppException('This lesson video is not ready yet.');
        return LessonPlayback(
          vimeoVideoId: id,
          vimeoHash: m['vimeo_hash'] as String?,
          positionSeconds: _int(m['position_seconds']),
          completed: (m['completed'] as bool?) ?? false,
        );
      });

  @override
  Future<void> saveProgress(String lessonId, {required int positionSeconds, bool? completed}) =>
      _guard(() => _db.rpc('save_lesson_progress', params: {
            'p_lesson_id': lessonId,
            'p_position_seconds': positionSeconds,
            'p_completed': completed,
          }));

  @override
  Future<List<LessonResource>> resources(String lessonId) => _guard(() async {
        final rows = await _db
            .from('lesson_resources')
            .select('id, title, storage_path, size_bytes')
            .eq('lesson_id', lessonId)
            .order('sort_order');
        return [
          for (final r in rows)
            LessonResource(
              id: r['id'] as String,
              title: r['title'] as String,
              storagePath: r['storage_path'] as String,
              sizeBytes: r['size_bytes'] as int?,
            ),
        ];
      });

  @override
  Future<Uri> resourceUrl(String storagePath) => _guard(() async {
        // Short-lived link; storage policy re-checks enrollment before signing.
        final url = await _db.storage.from('course-resources').createSignedUrl(storagePath, 300);
        return Uri.parse(url);
      });

  @override
  Future<void> enrollFree(String courseId) =>
      _guard(() => _db.rpc('enroll_free_course', params: {'p_course_id': courseId}));

  @override
  Future<void> setSaved(String courseId, bool saved) => _guard(() async {
        if (saved) {
          await _db.from('saved_courses').upsert({'course_id': courseId}, ignoreDuplicates: true);
        } else {
          await _db.from('saved_courses').delete().eq('course_id', courseId).eq('user_id', _uid);
        }
      });
}
