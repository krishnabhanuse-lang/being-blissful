enum EnrollmentState { none, active, expired }

class CourseListItem {
  const CourseListItem({
    required this.id,
    required this.title,
    this.subtitle,
    this.description,
    this.thumbnailUrl,
    required this.priceInr,
    required this.isFree,
    this.paymentInstructions,
    this.accessDays,
    this.enrollment = EnrollmentState.none,
    this.expiresAt,
    this.totalLessons = 0,
    this.completedLessons = 0,
    this.lastLessonId,
    this.saved = false,
  });

  final String id;
  final String title;
  final String? subtitle;
  final String? description;
  final String? thumbnailUrl;
  final num priceInr;
  final bool isFree;
  final String? paymentInstructions;
  final int? accessDays;
  final EnrollmentState enrollment;
  final DateTime? expiresAt;
  final int totalLessons;
  final int completedLessons;
  final String? lastLessonId;
  final bool saved;

  bool get hasAccess => isFree || enrollment == EnrollmentState.active;
  bool get isCompleted =>
      enrollment == EnrollmentState.active && totalLessons > 0 && completedLessons >= totalLessons;
  bool get isInProgress => enrollment == EnrollmentState.active && !isCompleted;
  double get progress => totalLessons == 0 ? 0 : (completedLessons / totalLessons).clamp(0, 1).toDouble();

  CourseListItem copyWith({bool? saved, EnrollmentState? enrollment}) => CourseListItem(
        id: id,
        title: title,
        subtitle: subtitle,
        description: description,
        thumbnailUrl: thumbnailUrl,
        priceInr: priceInr,
        isFree: isFree,
        paymentInstructions: paymentInstructions,
        accessDays: accessDays,
        enrollment: enrollment ?? this.enrollment,
        expiresAt: expiresAt,
        totalLessons: totalLessons,
        completedLessons: completedLessons,
        lastLessonId: lastLessonId,
        saved: saved ?? this.saved,
      );
}

class LessonItem {
  const LessonItem({
    required this.id,
    required this.topicId,
    required this.title,
    this.description,
    this.durationSeconds,
    this.isPreview = false,
    this.completed = false,
  });
  final String id;
  final String topicId;
  final String title;
  final String? description;
  final int? durationSeconds;
  final bool isPreview;
  final bool completed;

  String? get durationLabel {
    final d = durationSeconds;
    if (d == null || d <= 0) return null;
    final m = d ~/ 60, s = d % 60;
    return m >= 60 ? '${m ~/ 60}h ${m % 60}m' : '${m}m ${s.toString().padLeft(2, '0')}s';
  }
}

class TopicNode {
  const TopicNode({required this.id, required this.title, required this.lessons});
  final String id;
  final String title;
  final List<LessonItem> lessons;
}

class ModuleNode {
  const ModuleNode({required this.id, required this.title, this.description, required this.topics});
  final String id;
  final String title;
  final String? description;
  final List<TopicNode> topics;

  int get lessonCount => topics.fold(0, (n, t) => n + t.lessons.length);
}

class CourseDetail {
  const CourseDetail({required this.course, required this.modules});
  final CourseListItem course;
  final List<ModuleNode> modules;

  /// All lessons in teaching order (for next / previous).
  List<LessonItem> get orderedLessons => [
        for (final m in modules)
          for (final t in m.topics) ...t.lessons,
      ];

  bool canOpen(LessonItem l) => course.hasAccess || l.isPreview;

  LessonItem? lesson(String id) => orderedLessons.where((l) => l.id == id).firstOrNull;

  /// Where "Start" / "Resume" should go.
  LessonItem? get resumeLesson {
    final all = orderedLessons;
    if (all.isEmpty) return null;
    if (course.lastLessonId != null) {
      final last = lesson(course.lastLessonId!);
      if (last != null) return last;
    }
    return all.firstWhere((l) => !l.completed, orElse: () => all.first);
  }
}

class LessonPlayback {
  const LessonPlayback(
      {required this.vimeoVideoId, this.vimeoHash, this.positionSeconds = 0, this.completed = false});
  final String vimeoVideoId;
  final String? vimeoHash;
  final int positionSeconds;
  final bool completed;
}

class LessonResource {
  const LessonResource({required this.id, required this.title, required this.storagePath, this.sizeBytes});
  final String id;
  final String title;
  final String storagePath;
  final int? sizeBytes;

  String? get sizeLabel {
    final b = sizeBytes;
    if (b == null) return null;
    if (b < 1024 * 1024) return '${(b / 1024).ceil()} KB';
    return '${(b / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

abstract interface class CoursesRepository {
  Future<List<CourseListItem>> catalogue();
  Future<CourseDetail> courseDetail(String courseId);
  Future<LessonPlayback> playback(String lessonId);
  Future<void> saveProgress(String lessonId, {required int positionSeconds, bool? completed});
  Future<List<LessonResource>> resources(String lessonId);
  Future<Uri> resourceUrl(String storagePath);
  Future<void> enrollFree(String courseId);
  Future<void> setSaved(String courseId, bool saved);
}
