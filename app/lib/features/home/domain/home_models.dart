DateTime _dt(Object? v) => DateTime.parse(v as String);

class EnrolledCourse {
  const EnrolledCourse({
    required this.courseId,
    required this.title,
    this.thumbnailUrl,
    required this.totalLessons,
    required this.completedLessons,
    this.lastLessonId,
    this.lastWatchedAt,
  });
  final String courseId;
  final String title;
  final String? thumbnailUrl;
  final int totalLessons;
  final int completedLessons;
  final String? lastLessonId;
  final DateTime? lastWatchedAt;

  double get progress => totalLessons == 0 ? 0 : (completedLessons / totalLessons).clamp(0, 1).toDouble();
}

class ContinueLearning {
  const ContinueLearning({
    required this.courseId,
    required this.courseTitle,
    required this.lessonId,
    required this.lessonTitle,
    this.thumbnailUrl,
    required this.progress,
  });
  final String courseId;
  final String courseTitle;
  final String lessonId;
  final String lessonTitle;
  final String? thumbnailUrl;
  final double progress;
}

class WorkshopSummary {
  const WorkshopSummary(
      {required this.id, required this.title, this.hostName, required this.startsAt, required this.endsAt});
  final String id;
  final String title;
  final String? hostName;
  final DateTime startsAt;
  final DateTime endsAt;

  bool isLive(DateTime now) => now.isAfter(startsAt) && now.isBefore(endsAt);

  factory WorkshopSummary.fromMap(Map<String, dynamic> m) => WorkshopSummary(
        id: m['id'] as String,
        title: m['title'] as String,
        hostName: m['host_name'] as String?,
        startsAt: _dt(m['starts_at']),
        endsAt: _dt(m['ends_at']),
      );
}

class PostSummary {
  const PostSummary({
    required this.id,
    required this.authorName,
    this.authorAvatarUrl,
    required this.body,
    required this.likeCount,
    required this.commentCount,
    required this.createdAt,
    this.isAnnouncement = false,
    this.imageCount = 0,
  });
  final String id;
  final String authorName;
  final String? authorAvatarUrl;
  final String body;
  final int likeCount;
  final int commentCount;
  final DateTime createdAt;
  final bool isAnnouncement;
  final int imageCount;

  factory PostSummary.fromMap(Map<String, dynamic> m) {
    final author = (m['author'] as Map?)?.cast<String, dynamic>() ?? const {};
    return PostSummary(
      id: m['id'] as String,
      authorName: (author['full_name'] as String?)?.trim().isNotEmpty == true
          ? author['full_name'] as String
          : 'Member',
      authorAvatarUrl: author['avatar_url'] as String?,
      body: (m['body'] as String?) ?? '',
      likeCount: (m['like_count'] as num?)?.toInt() ?? 0,
      commentCount: (m['comment_count'] as num?)?.toInt() ?? 0,
      createdAt: _dt(m['created_at']),
      isAnnouncement: (m['is_announcement'] as bool?) ?? false,
      imageCount: (m['image_paths'] as List?)?.length ?? 0,
    );
  }
}

class Announcement {
  const Announcement({required this.id, required this.title, required this.body, required this.publishedAt});
  final String id;
  final String title;
  final String body;
  final DateTime publishedAt;

  factory Announcement.fromMap(Map<String, dynamic> m) => Announcement(
        id: m['id'] as String,
        title: m['title'] as String,
        body: (m['body'] as String?) ?? '',
        publishedAt: _dt(m['published_at']),
      );
}

class HomeDashboard {
  const HomeDashboard({
    this.courses = const [],
    this.continueLearning,
    this.workshops = const [],
    this.posts = const [],
    this.announcements = const [],
  });
  final List<EnrolledCourse> courses;
  final ContinueLearning? continueLearning;
  final List<WorkshopSummary> workshops;
  final List<PostSummary> posts;
  final List<Announcement> announcements;
}

abstract interface class HomeRepository {
  Future<HomeDashboard> load();
}
