import 'package:being_blissful/app.dart';
import 'package:being_blissful/features/home/domain/home_models.dart';
import 'package:being_blissful/features/notifications/domain/app_notification.dart';
import 'package:being_blissful/features/profile/domain/profile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fakes.dart';

final _now = DateTime.now();

final fullDashboard = HomeDashboard(
  courses: const [
    EnrolledCourse(
        courseId: 'c1',
        title: 'Abundance Mastery',
        totalLessons: 10,
        completedLessons: 4,
        lastLessonId: 'l1'),
    EnrolledCourse(courseId: 'c2', title: 'One Foundation', totalLessons: 5, completedLessons: 0),
  ],
  continueLearning: const ContinueLearning(
      courseId: 'c1',
      courseTitle: 'Abundance Mastery',
      lessonId: 'l1',
      lessonTitle: 'The Abundance Mindset',
      progress: 0.4),
  workshops: [
    WorkshopSummary(
        id: 'w1',
        title: 'Live Q&A',
        hostName: 'Coach',
        startsAt: _now.add(const Duration(days: 1)),
        endsAt: _now.add(const Duration(days: 1, hours: 1))),
  ],
  posts: [
    PostSummary(
        id: 'p1',
        authorName: 'Asha Patil',
        body: 'Grateful for today’s session!',
        likeCount: 3,
        commentCount: 1,
        createdAt: _now.subtract(const Duration(hours: 2))),
  ],
  announcements: [
    Announcement(
        id: 'a1', title: 'New batch starts Monday', body: 'Join us for the new batch.', publishedAt: _now),
  ],
);

Future<void> pumpHome(WidgetTester tester,
    {HomeDashboard dashboard = const HomeDashboard(),
    FakeNotificationsRepository? notifications,
    Size size = const Size(390, 844)}) async {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: fakeOverrides(
      FakeAuthRepository(signedInAs: 'user-1'),
      FakeProfileRepository(profile: const Profile(id: 'user-1', fullName: 'Asha Patil', onboarded: true)),
      home: FakeHomeRepository(dashboard),
      notifications: notifications,
    ),
    child: const BeingBlissfulApp(),
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('home shows every section with data', (tester) async {
    await pumpHome(tester, dashboard: fullDashboard);
    expect(find.text('Asha'), findsOneWidget); // welcome uses first name
    expect(find.byKey(const Key('continueLearningCard')), findsOneWidget);
    expect(find.byKey(const Key('miniPlayer')), findsOneWidget);
    expect(find.text('Abundance Mastery'), findsWidgets);
    expect(find.text('4/10 lessons'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Live Q&A'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('Live Q&A'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Grateful for today’s session!'), 200,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('New batch starts Monday'), findsOneWidget);
  });

  testWidgets('new student sees helpful empty states and no mini player', (tester) async {
    await pumpHome(tester);
    expect(find.byKey(const Key('noCourses')), findsOneWidget);
    expect(find.byKey(const Key('miniPlayer')), findsNothing);
    await tester.scrollUntilVisible(find.text('No upcoming workshops right now.'), 200,
        scrollable: find.byType(Scrollable).first);
    await tester.scrollUntilVisible(find.text('Explore courses'), -200,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('Explore courses'));
    await tester.pumpAndSettle();
    expect(find.text("No courses are published yet."), findsOneWidget);
  });

  testWidgets('notifications: unread badge, list, mark as read', (tester) async {
    final repo = FakeNotificationsRepository([
      AppNotification(
          id: 'n1',
          type: 'enrollment',
          title: "You're enrolled!",
          body: 'Abundance Mastery',
          createdAt: _now),
      AppNotification(id: 'n2', type: 'workshop', title: 'Workshop tomorrow', createdAt: _now),
    ]);
    await pumpHome(tester, notifications: repo);
    expect(find.byKey(const Key('unreadBadge')), findsOneWidget);
    expect(find.text('2'), findsOneWidget);

    await tester.tap(find.byKey(const Key('notificationBell')));
    await tester.pumpAndSettle();
    expect(find.text("You're enrolled!"), findsOneWidget);
    await tester.tap(find.byKey(const Key('markAllRead')));
    await tester.pumpAndSettle();
    expect(await repo.unreadCount(), 0);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('unreadBadge')), findsNothing);
  });

  for (final size in const [Size(320, 568), Size(360, 640), Size(412, 915), Size(800, 1280)]) {
    testWidgets('home fits ${size.width.toInt()}x${size.height.toInt()}', (tester) async {
      await pumpHome(tester, dashboard: fullDashboard, size: size);
      expect(tester.takeException(), isNull);
    });
  }
}
