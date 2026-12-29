import 'dart:async';
import 'dart:typed_data';

import 'package:being_blissful/core/errors/app_exception.dart';
import 'package:being_blissful/features/auth/domain/auth_repository.dart';
import 'package:being_blissful/features/auth/presentation/auth_providers.dart';
import 'package:being_blissful/features/courses/domain/course_models.dart';
import 'package:being_blissful/features/courses/presentation/courses_providers.dart';
import 'package:being_blissful/features/courses/presentation/player/lesson_video_player.dart';
import 'package:being_blissful/features/enrollment/domain/purchase.dart';
import 'package:being_blissful/features/enrollment/presentation/purchase_providers.dart';
import 'package:being_blissful/features/enrollment/presentation/purchase_screen.dart';
import 'package:being_blissful/features/home/domain/home_models.dart';
import 'package:being_blissful/features/home/presentation/home_providers.dart';
import 'package:being_blissful/features/notifications/domain/app_notification.dart';
import 'package:being_blissful/features/notifications/presentation/notifications_providers.dart';
import 'package:being_blissful/features/profile/domain/profile.dart';
import 'package:being_blissful/features/profile/domain/profile_repository.dart';
import 'package:being_blissful/features/profile/domain/student_settings.dart';
import 'package:being_blissful/features/activity/activity_repository.dart';
import 'package:being_blissful/features/checkout/data/simulated_checkout.dart';
import 'package:being_blissful/features/checkout/domain/checkout.dart';
import 'package:being_blissful/features/checkout/presentation/checkout_providers.dart';
import 'package:being_blissful/features/vision_board/data/in_memory_vision_board_repository.dart';
import 'package:being_blissful/features/vision_board/presentation/vision_board_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// In-memory auth backend. Accounts are email → password.
class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({String? signedInAs, Map<String, String>? accounts, this.requireEmailConfirm = false})
      : _uid = signedInAs,
        accounts = accounts ?? {};
  final _ctrl = StreamController<String?>.broadcast();
  final _recovery = StreamController<void>.broadcast();
  final Map<String, String> accounts;
  final bool requireEmailConfirm;
  String? _uid;
  String? lastSignInEmail;
  String? lastResetEmail;
  int signInAttempts = 0;
  int googleSignIns = 0;

  @override
  String? get currentUserId => _uid;
  @override
  Stream<String?> userIdChanges() => _ctrl.stream;
  @override
  Stream<void> passwordRecoveryEvents() => _recovery.stream;

  void _signIn() {
    _uid = 'user-1';
    _ctrl.add(_uid);
  }

  /// Simulates the student opening a reset link from their email.
  void openRecoveryLink() {
    _signIn();
    _recovery.add(null);
  }

  @override
  Future<void> signInWithPassword({required String email, required String password}) async {
    signInAttempts++;
    lastSignInEmail = email;
    if (accounts[email] != password) throw const AppException('Incorrect email or password.');
    _signIn();
  }

  @override
  Future<bool> signUp({required String email, required String password}) async {
    if (accounts.containsKey(email)) {
      throw const AppException('An account with this email already exists. Sign in instead.');
    }
    accounts[email] = password;
    if (requireEmailConfirm) return true;
    _signIn();
    return false;
  }

  @override
  Future<void> sendPasswordReset(String email) async => lastResetEmail = email;

  @override
  Future<void> updatePassword(String password) async {
    if (lastResetEmail != null) accounts[lastResetEmail!] = password;
  }

  @override
  Future<void> signInWithGoogle() async {
    googleSignIns++;
    _signIn();
  }

  @override
  Future<void> signOut() async {
    _uid = null;
    _ctrl.add(null);
  }
}

class FakeProfileRepository implements ProfileRepository {
  FakeProfileRepository({this.profile});
  Profile? profile;

  @override
  Future<Profile?> fetchMyProfile() async =>
      profile ?? const Profile(id: 'user-1', fullName: '', email: 'asha@example.com');

  Profile get _p => profile ?? const Profile(id: 'user-1', fullName: '', email: 'asha@example.com');

  Profile _copy({String? fullName, String? phone, bool clearPhone = false, String? avatarUrl, bool? onboarded, StudentSettings? settings}) =>
      Profile(
        id: _p.id,
        fullName: fullName ?? _p.fullName,
        email: _p.email,
        phone: clearPhone ? null : (phone ?? _p.phone),
        avatarUrl: avatarUrl ?? _p.avatarUrl,
        onboarded: onboarded ?? _p.onboarded,
        settings: settings ?? _p.settings,
      );

  @override
  Future<void> saveRegistration({required String fullName, String? phoneE164, String? avatarUrl}) async {
    profile = _copy(fullName: fullName, phone: phoneE164, avatarUrl: avatarUrl, onboarded: true);
  }

  @override
  Future<void> updateProfile({String? fullName, String? phoneE164, bool clearPhone = false, String? avatarUrl}) async {
    if (phoneE164 == '+919999999999') throw const AppException('This mobile number is already used by another account.');
    profile = _copy(fullName: fullName, phone: phoneE164, clearPhone: clearPhone, avatarUrl: avatarUrl);
  }

  @override
  Future<void> saveSettings(StudentSettings settings) async => profile = _copy(settings: settings);

  @override
  Future<String> uploadAvatar({required Uint8List bytes, required String fileExtension}) async =>
      'https://example.test/a.jpg';
}

class FakeHomeRepository implements HomeRepository {
  FakeHomeRepository([this.dashboard = const HomeDashboard()]);
  HomeDashboard dashboard;
  int loads = 0;
  @override
  Future<HomeDashboard> load() async {
    loads++;
    return dashboard;
  }
}

class FakeNotificationsRepository implements NotificationsRepository {
  FakeNotificationsRepository([List<AppNotification>? items]) : items = items ?? [];
  List<AppNotification> items;

  @override
  Future<List<AppNotification>> list({int limit = 50}) async => List.of(items);
  @override
  Future<int> unreadCount() async => items.where((n) => !n.isRead).length;
  @override
  Future<void> markRead(String id) async => items = [
        for (final n in items)
          n.id == id
              ? AppNotification(
                  id: n.id,
                  type: n.type,
                  title: n.title,
                  body: n.body,
                  readAt: DateTime.now(),
                  createdAt: n.createdAt)
              : n
      ];
  @override
  Future<void> markAllRead() async {
    for (final n in List.of(items)) {
      await markRead(n.id);
    }
  }
}

class FakeCoursesRepository implements CoursesRepository {
  FakeCoursesRepository({List<CourseListItem>? courses, Map<String, List<ModuleNode>>? curricula})
      : courses = courses ?? [],
        curricula = curricula ?? {};
  List<CourseListItem> courses;
  Map<String, List<ModuleNode>> curricula;
  final completed = <String>{};
  final progressCalls = <(String, int, bool?)>[];
  final enrolledFree = <String>[];

  @override
  Future<List<CourseListItem>> catalogue() async => List.of(courses);

  @override
  Future<CourseDetail> courseDetail(String courseId) async {
    final c = courses.firstWhere((c) => c.id == courseId);
    return CourseDetail(course: c, modules: [
      for (final m in curricula[courseId] ?? const <ModuleNode>[])
        ModuleNode(id: m.id, title: m.title, topics: [
          for (final t in m.topics)
            TopicNode(id: t.id, title: t.title, lessons: [
              for (final l in t.lessons)
                LessonItem(
                    id: l.id,
                    topicId: t.id,
                    title: l.title,
                    isPreview: l.isPreview,
                    completed: completed.contains(l.id)),
            ]),
        ]),
    ]);
  }

  @override
  Future<LessonPlayback> playback(String lessonId) async {
    final detail = await courseDetail(courses
        .firstWhere((c) =>
            curricula[c.id]!.expand((m) => m.topics).expand((t) => t.lessons).any((l) => l.id == lessonId))
        .id);
    final l = detail.lesson(lessonId)!;
    if (!detail.canOpen(l)) throw Exception('Course locked');
    return LessonPlayback(vimeoVideoId: '76979871', positionSeconds: 42, completed: l.completed);
  }

  @override
  Future<void> saveProgress(String lessonId, {required int positionSeconds, bool? completed}) async {
    progressCalls.add((lessonId, positionSeconds, completed));
    if (completed == true) this.completed.add(lessonId);
    if (completed == false) this.completed.remove(lessonId);
  }

  @override
  Future<List<LessonResource>> resources(String lessonId) async => [
        LessonResource(
            id: 'r-$lessonId', title: 'Workbook', storagePath: 'x/$lessonId.pdf', sizeBytes: 250000)
      ];

  @override
  Future<Uri> resourceUrl(String storagePath) async => Uri.parse('https://example.test/$storagePath');

  @override
  Future<void> enrollFree(String courseId) async {
    enrolledFree.add(courseId);
    courses = [
      for (final c in courses) c.id == courseId ? c.copyWith(enrollment: EnrollmentState.active) : c
    ];
  }

  @override
  Future<void> setSaved(String courseId, bool saved) async {
    courses = [for (final c in courses) c.id == courseId ? c.copyWith(saved: saved) : c];
  }
}

/// Test stand-in for the Vimeo WebView; exposes buttons to simulate player events.
Widget fakePlayer(LessonPlayback p, PlayerCallbacks cb) => Column(children: [
      Text('Playing ${p.vimeoVideoId} from ${p.positionSeconds}s', key: const Key('fakePlayer')),
      TextButton(
          key: const Key('simulateTime'), onPressed: () => cb.onProgress(60, 300), child: const Text('t')),
      TextButton(key: const Key('simulateEnd'), onPressed: () => cb.onEnded(300), child: const Text('e')),
    ]);

class FakePurchaseRepository implements PurchaseRepository {
  FakePurchaseRepository([List<PurchaseRequest>? requests]) : requests = requests ?? [];
  List<PurchaseRequest> requests;
  int _n = 0;

  @override
  Future<List<PurchaseRequest>> myRequests(String courseId) async =>
      requests.where((r) => r.courseId == courseId).toList().reversed.toList();

  @override
  Future<PurchaseRequest> submitManual(
      {required String courseId, required String reference, PaymentProof? proof, String? note}) async {
    if (requests.any((r) => r.courseId == courseId && r.status == PurchaseStatus.pending)) {
      throw Exception('duplicate');
    }
    final r = PurchaseRequest(
      id: 'pr${_n++}',
      courseId: courseId,
      amountInr: 4999,
      status: PurchaseStatus.pending,
      createdAt: DateTime(2026, 12, 8, 14, 30),
      providerRef: PaymentReference.normalize(reference),
      proofPath: proof == null ? null : 'user-1/proof.jpeg',
      studentNote: note,
    );
    requests.add(r);
    return r;
  }

  @override
  Future<void> cancel(String requestId) async {
    requests = [
      for (final r in requests)
        r.id == requestId
            ? PurchaseRequest(
                id: r.id,
                courseId: r.courseId,
                amountInr: r.amountInr,
                status: PurchaseStatus.cancelled,
                createdAt: r.createdAt)
            : r
    ];
  }
}

List<Override> fakeOverrides(FakeAuthRepository auth, FakeProfileRepository profiles,
        {FakeHomeRepository? home,
        FakeNotificationsRepository? notifications,
        FakeCoursesRepository? courses,
        FakePurchaseRepository? purchases,
        InMemoryCartRepository? cart,
        CheckoutRepository? checkout,
        PaymentGateway? gateway,
        InMemoryVisionBoardRepository? boards}) =>
    [
      visionBoardRepositoryProvider.overrideWithValue(boards ?? InMemoryVisionBoardRepository()),
      activityRepositoryProvider.overrideWithValue(const NoopActivityRepository()),
      cartRepositoryProvider.overrideWithValue(cart ?? InMemoryCartRepository()),
      if (checkout != null) checkoutRepositoryProvider.overrideWithValue(checkout),
      paymentGatewayProvider.overrideWithValue(gateway ?? SimulatedPaymentGateway(delay: Duration.zero)),
      purchaseRepositoryProvider.overrideWithValue(purchases ?? FakePurchaseRepository()),
      proofPickerProvider.overrideWithValue(
          () async => PaymentProof(bytes: Uint8List.fromList([1, 2, 3]), extension: 'jpg')),
      coursesRepositoryProvider.overrideWithValue(courses ?? FakeCoursesRepository()),
      videoPlayerBuilderProvider.overrideWithValue(fakePlayer),
      authRepositoryProvider.overrideWithValue(auth),
      profileRepositoryProvider.overrideWithValue(profiles),
      homeRepositoryProvider.overrideWithValue(home ?? FakeHomeRepository()),
      notificationsRepositoryProvider.overrideWithValue(notifications ?? FakeNotificationsRepository()),
    ];
