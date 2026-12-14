import 'dart:async';
import 'dart:typed_data';

import '../core/errors/app_exception.dart';
import '../features/auth/domain/auth_repository.dart';
import '../features/courses/domain/course_models.dart';
import '../features/enrollment/domain/purchase.dart';
import '../features/home/domain/home_models.dart';
import '../features/notifications/domain/app_notification.dart';
import '../features/profile/domain/profile.dart';
import '../features/profile/domain/profile_repository.dart';
import '../features/profile/domain/student_settings.dart';

/// In-memory backend for the demo build: lets anyone tap through every
/// screen without a Supabase project. Nothing leaves the phone.
class DemoStore {
  DemoStore() {
    _seed();
  }

  static const sampleVimeoId = '76979871'; // Vimeo's public sample video

  String? uid;
  Profile? profile;
  final courses = <CourseListItem>[];
  final curricula = <String, List<ModuleNode>>{};
  final completed = <String>{};
  final positions = <String, int>{};
  final lastWatched = <String, (String, DateTime)>{}; // courseId -> (lessonId, at)
  final saved = <String>{};
  final purchases = <PurchaseRequest>[];
  final notifications = <AppNotification>[];
  final authChanges = StreamController<String?>.broadcast();
  int _seq = 0;

  String _id(String p) => '$p-${_seq++}';

  void _seed() {
    const instructions = 'UPI ID: beingblissful@upi\nName: Being Blissful\n\n'
        '(Demo: any reference works and the payment is auto-approved after 15 seconds.)';
    courses.addAll(const [
      CourseListItem(
        id: 'inner-peace',
        title: 'Inner Peace Journey',
        subtitle: 'Signature programme',
        description: 'A 21-day guided journey to calm the mind and build a joyful daily practice.',
        priceInr: 2999,
        isFree: false,
        enrollment: EnrollmentState.active,
        paymentInstructions: instructions,
      ),
      CourseListItem(
        id: 'abundance',
        title: 'Abundance Mastery',
        subtitle: 'Mindset · Wealth · Purpose',
        description: 'Transform your relationship with money and success through proven mindset tools.',
        priceInr: 4999,
        isFree: false,
        accessDays: 365,
        paymentInstructions: instructions,
      ),
      CourseListItem(
        id: 'foundation',
        title: 'One Foundation Workshop',
        subtitle: 'Free starter course',
        description: 'Begin your blissful journey with the foundations of mindfulness.',
        priceInr: 0,
        isFree: true,
      ),
    ]);
    List<ModuleNode> build(String c, List<(String, List<(String, List<String>)>)> mods,
        {Set<int> previews = const {}}) {
      var n = 0;
      return [
        for (final (mt, topics) in mods)
          ModuleNode(id: _id('$c-m'), title: mt, topics: [
            for (final (tt, lessons) in topics)
              () {
                final tid = _id('$c-t');
                return TopicNode(id: tid, title: tt, lessons: [
                  for (final l in lessons)
                    LessonItem(
                      id: '$c-l${n++}',
                      topicId: tid,
                      title: l,
                      description: 'In this lesson: $l. Watch the video, then try the practice exercise.',
                      durationSeconds: 300 + n * 47,
                      isPreview: previews.contains(n - 1),
                    ),
                ]);
              }(),
          ]),
      ];
    }

    curricula['inner-peace'] = build('inner-peace', [
      (
        'Week 1: Awareness',
        [
          ('Getting started', ['Welcome to the journey', 'Your daily practice']),
          ('Breath', ['The calming breath', 'Breath and emotions']),
        ]
      ),
      (
        'Week 2: Letting go',
        [
          ('Release', ['Forgiveness practice', 'Gratitude journaling']),
        ]
      ),
    ]);
    curricula['abundance'] = build('abundance', [
      (
        'Foundations',
        [
          ('Mindset', ['What abundance really means', 'Your money story', 'Limiting beliefs']),
        ]
      ),
      (
        'Action',
        [
          ('Habits', ['Daily abundance rituals', 'Goal setting that works']),
        ]
      ),
    ], previews: {
      0
    });
    curricula['foundation'] = build('foundation', [
      (
        'Start here',
        [
          ('Welcome', ['What is being blissful?', 'Your first meditation']),
        ]
      ),
    ]);
    completed.addAll(['inner-peace-l0', 'inner-peace-l1']);
    lastWatched['inner-peace'] = ('inner-peace-l2', DateTime.now().subtract(const Duration(hours: 3)));
    positions['inner-peace-l2'] = 95;
  }

  List<LessonItem> lessonsOf(String courseId) => [
        for (final m in curricula[courseId] ?? const <ModuleNode>[])
          for (final t in m.topics) ...t.lessons
      ];

  String courseOfLesson(String lessonId) =>
      curricula.entries.firstWhere((e) => lessonsOf(e.key).any((l) => l.id == lessonId)).key;

  CourseListItem withProgress(CourseListItem c) {
    final lessons = lessonsOf(c.id);
    return CourseListItem(
      id: c.id,
      title: c.title,
      subtitle: c.subtitle,
      description: c.description,
      thumbnailUrl: c.thumbnailUrl,
      priceInr: c.priceInr,
      isFree: c.isFree,
      paymentInstructions: c.paymentInstructions,
      accessDays: c.accessDays,
      enrollment: c.enrollment,
      expiresAt: c.expiresAt,
      totalLessons: lessons.length,
      completedLessons: lessons.where((l) => completed.contains(l.id)).length,
      lastLessonId: lastWatched[c.id]?.$1,
      saved: saved.contains(c.id),
    );
  }

  void enroll(String courseId) {
    final i = courses.indexWhere((c) => c.id == courseId);
    courses[i] = courses[i].copyWith(enrollment: EnrollmentState.active);
  }

  void notify(String type, String title, String body) => notifications.insert(
      0, AppNotification(id: _id('n'), type: type, title: title, body: body, createdAt: DateTime.now()));
}

class DemoAuthRepository implements AuthRepository {
  DemoAuthRepository(this.s);
  final DemoStore s;

  @override
  String? get currentUserId => s.uid;
  @override
  Stream<String?> userIdChanges() => s.authChanges.stream;

  @override
  Stream<void> passwordRecoveryEvents() => const Stream.empty();

  void _signInAs(String email) {
    s.profile ??= Profile(id: 'demo-user', fullName: '', email: email);
    s.uid = 'demo-user';
    if (s.notifications.isEmpty) {
      s.notify('announcement', 'Welcome to BEING BLISSFUL™', 'This is a demo with sample content.');
      s.notify('workshop', 'Live Q&A tomorrow', 'Join the community call at 7:00 PM.');
    }
    s.authChanges.add(s.uid);
  }

  /// Demo: any email with any password signs in.
  @override
  Future<void> signInWithPassword({required String email, required String password}) async {
    await Future<void>.delayed(const Duration(milliseconds: 500));
    _signInAs(email);
  }

  @override
  Future<bool> signUp({required String email, required String password}) async {
    await Future<void>.delayed(const Duration(milliseconds: 500));
    _signInAs(email);
    return false;
  }

  @override
  Future<void> sendPasswordReset(String email) => Future<void>.delayed(const Duration(milliseconds: 400));

  @override
  Future<void> updatePassword(String password) async {}

  @override
  Future<void> signInWithGoogle() async {
    await Future<void>.delayed(const Duration(milliseconds: 400));
    _signInAs('demo.student@gmail.com');
  }

  @override
  Future<void> signOut() async {
    s.uid = null;
    s.authChanges.add(null);
  }
}

class DemoProfileRepository implements ProfileRepository {
  DemoProfileRepository(this.s);
  final DemoStore s;

  @override
  Future<Profile?> fetchMyProfile() async => s.profile;

  Profile _copy({String? fullName, String? phone, bool clearPhone = false, String? avatarUrl, bool? onboarded, StudentSettings? settings}) {
    final p = s.profile!;
    return Profile(
      id: p.id,
      fullName: fullName ?? p.fullName,
      email: p.email,
      phone: clearPhone ? null : (phone ?? p.phone),
      avatarUrl: avatarUrl ?? p.avatarUrl,
      onboarded: onboarded ?? p.onboarded,
      settings: settings ?? p.settings,
    );
  }

  @override
  Future<void> saveRegistration({required String fullName, String? phoneE164, String? avatarUrl}) async {
    s.profile = _copy(fullName: fullName.trim(), phone: phoneE164, avatarUrl: avatarUrl, onboarded: true);
  }

  @override
  Future<void> updateProfile({String? fullName, String? phoneE164, bool clearPhone = false, String? avatarUrl}) async {
    s.profile = _copy(fullName: fullName?.trim(), phone: phoneE164, clearPhone: clearPhone, avatarUrl: avatarUrl);
  }

  @override
  Future<void> saveSettings(StudentSettings settings) async => s.profile = _copy(settings: settings);

  @override
  Future<String> uploadAvatar({required Uint8List bytes, required String fileExtension}) async => '';
}

class DemoCoursesRepository implements CoursesRepository {
  DemoCoursesRepository(this.s);
  final DemoStore s;

  @override
  Future<List<CourseListItem>> catalogue() async => [for (final c in s.courses) s.withProgress(c)];

  @override
  Future<CourseDetail> courseDetail(String courseId) async {
    final c = s.withProgress(s.courses.firstWhere((c) => c.id == courseId));
    return CourseDetail(course: c, modules: [
      for (final m in s.curricula[courseId]!)
        ModuleNode(id: m.id, title: m.title, topics: [
          for (final t in m.topics)
            TopicNode(id: t.id, title: t.title, lessons: [
              for (final l in t.lessons)
                LessonItem(
                  id: l.id,
                  topicId: t.id,
                  title: l.title,
                  description: l.description,
                  durationSeconds: l.durationSeconds,
                  isPreview: l.isPreview,
                  completed: s.completed.contains(l.id),
                ),
            ]),
        ]),
    ]);
  }

  @override
  Future<LessonPlayback> playback(String lessonId) async {
    final d = await courseDetail(s.courseOfLesson(lessonId));
    final l = d.lesson(lessonId)!;
    if (!d.canOpen(l)) throw const AppException('Course locked');
    return LessonPlayback(
      vimeoVideoId: DemoStore.sampleVimeoId,
      positionSeconds: s.positions[lessonId] ?? 0,
      completed: s.completed.contains(lessonId),
    );
  }

  @override
  Future<void> saveProgress(String lessonId, {required int positionSeconds, bool? completed}) async {
    s.positions[lessonId] = positionSeconds;
    s.lastWatched[s.courseOfLesson(lessonId)] = (lessonId, DateTime.now());
    if (completed == true) s.completed.add(lessonId);
    if (completed == false) s.completed.remove(lessonId);
  }

  @override
  Future<List<LessonResource>> resources(String lessonId) async => [
        LessonResource(
            id: 'r-$lessonId', title: 'Lesson workbook (PDF)', storagePath: 'demo.pdf', sizeBytes: 13264)
      ];

  @override
  Future<Uri> resourceUrl(String storagePath) async =>
      Uri.parse('https://www.w3.org/WAI/ER/tests/xhtml/testfiles/resources/pdf/dummy.pdf');

  @override
  Future<void> enrollFree(String courseId) async => s.enroll(courseId);

  @override
  Future<void> setSaved(String courseId, bool saved) async =>
      saved ? s.saved.add(courseId) : s.saved.remove(courseId);
}

class DemoPurchaseRepository implements PurchaseRepository {
  DemoPurchaseRepository(this.s, {this.onChanged});
  final DemoStore s;
  final void Function()? onChanged;

  @override
  Future<List<PurchaseRequest>> myRequests(String courseId) async =>
      s.purchases.where((p) => p.courseId == courseId).toList().reversed.toList();

  @override
  Future<PurchaseRequest> submitManual(
      {required String courseId, required String reference, PaymentProof? proof, String? note}) async {
    await Future<void>.delayed(const Duration(milliseconds: 700));
    final course = s.courses.firstWhere((c) => c.id == courseId);
    final r = PurchaseRequest(
      id: s._id('pr'),
      courseId: courseId,
      amountInr: course.priceInr,
      status: PurchaseStatus.pending,
      createdAt: DateTime.now(),
      providerRef: PaymentReference.normalize(reference),
      proofPath: proof == null ? null : 'demo/proof.jpg',
      studentNote: note,
    );
    s.purchases.add(r);
    // Simulate the admin approving the payment.
    Timer(const Duration(seconds: 15), () {
      final i = s.purchases.indexWhere((p) => p.id == r.id);
      if (i < 0 || s.purchases[i].status != PurchaseStatus.pending) return;
      s.purchases[i] = PurchaseRequest(
        id: r.id,
        courseId: r.courseId,
        amountInr: r.amountInr,
        status: PurchaseStatus.approved,
        createdAt: r.createdAt,
        providerRef: r.providerRef,
        reviewedAt: DateTime.now(),
      );
      s.enroll(courseId);
      s.notify('enrollment', "You're enrolled!", 'You now have access to ${course.title}');
      onChanged?.call();
    });
    return r;
  }

  @override
  Future<void> cancel(String requestId) async {
    final i = s.purchases.indexWhere((p) => p.id == requestId);
    final r = s.purchases[i];
    s.purchases[i] = PurchaseRequest(
        id: r.id,
        courseId: r.courseId,
        amountInr: r.amountInr,
        status: PurchaseStatus.cancelled,
        createdAt: r.createdAt);
  }
}

class DemoHomeRepository implements HomeRepository {
  DemoHomeRepository(this.s);
  final DemoStore s;

  @override
  Future<HomeDashboard> load() async {
    final now = DateTime.now();
    final enrolled = [
      for (final c in s.courses)
        if (c.enrollment == EnrollmentState.active) s.withProgress(c)
    ]..sort(
        (a, b) => (s.lastWatched[b.id]?.$2 ?? DateTime(0)).compareTo(s.lastWatched[a.id]?.$2 ?? DateTime(0)));
    ContinueLearning? cont;
    final recent = enrolled.where((c) => c.lastLessonId != null).firstOrNull;
    if (recent != null) {
      cont = ContinueLearning(
        courseId: recent.id,
        courseTitle: recent.title,
        lessonId: recent.lastLessonId!,
        lessonTitle: s.lessonsOf(recent.id).firstWhere((l) => l.id == recent.lastLessonId).title,
        progress: recent.progress,
      );
    }
    final day = DateTime(now.year, now.month, now.day);
    return HomeDashboard(
      courses: [
        for (final c in enrolled)
          EnrolledCourse(
            courseId: c.id,
            title: c.title,
            totalLessons: c.totalLessons,
            completedLessons: c.completedLessons,
            lastLessonId: c.lastLessonId,
          ),
      ],
      continueLearning: cont,
      workshops: [
        WorkshopSummary(
            id: 'w1',
            title: 'Community call: Live Q&A',
            hostName: 'BEING BLISSFUL™ Team',
            startsAt: day.add(const Duration(days: 1, hours: 19)),
            endsAt: day.add(const Duration(days: 1, hours: 20))),
        WorkshopSummary(
            id: 'w2',
            title: 'Abundance workshop',
            hostName: 'BEING BLISSFUL™ Team',
            startsAt: day.add(const Duration(days: 4, hours: 11)),
            endsAt: day.add(const Duration(days: 4, hours: 13))),
      ],
      posts: [
        PostSummary(
            id: 'p1',
            authorName: 'Deepa S.',
            body: 'Day 7 of the Inner Peace Journey. I feel so much calmer in the mornings. Thank you!',
            likeCount: 24,
            commentCount: 5,
            createdAt: now.subtract(const Duration(hours: 2))),
        PostSummary(
            id: 'p2',
            authorName: 'Rahul P.',
            body: 'Gratitude journaling has changed how I see my day. Highly recommend lesson 5.',
            likeCount: 11,
            commentCount: 2,
            createdAt: now.subtract(const Duration(days: 1))),
      ],
      announcements: [
        Announcement(
            id: 'a1',
            title: 'New batch starts Monday',
            body: 'Abundance Mastery opens for a new batch. Seats are limited.',
            publishedAt: now.subtract(const Duration(days: 1))),
        Announcement(
            id: 'a2',
            title: 'Welcome to the new app',
            body: 'Learn, connect and grow, all in one place.',
            publishedAt: now.subtract(const Duration(days: 3))),
      ],
    );
  }
}

class DemoNotificationsRepository implements NotificationsRepository {
  DemoNotificationsRepository(this.s);
  final DemoStore s;

  AppNotification _read(AppNotification n) => AppNotification(
      id: n.id,
      type: n.type,
      title: n.title,
      body: n.body,
      data: n.data,
      readAt: DateTime.now(),
      createdAt: n.createdAt);

  @override
  Future<List<AppNotification>> list({int limit = 50}) async => List.of(s.notifications);
  @override
  Future<int> unreadCount() async => s.notifications.where((n) => !n.isRead).length;
  @override
  Future<void> markRead(String id) async {
    final i = s.notifications.indexWhere((n) => n.id == id);
    if (i >= 0) s.notifications[i] = _read(s.notifications[i]);
  }

  @override
  Future<void> markAllRead() async {
    for (var i = 0; i < s.notifications.length; i++) {
      s.notifications[i] = _read(s.notifications[i]);
    }
  }
}
