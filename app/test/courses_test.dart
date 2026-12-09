import 'package:being_blissful/app.dart';
import 'package:being_blissful/features/courses/domain/course_models.dart';
import 'package:being_blissful/features/courses/presentation/player/vimeo_html.dart';
import 'package:being_blissful/features/profile/domain/profile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fakes.dart';

const paid = CourseListItem(
    id: 'paid',
    title: 'Abundance Mastery',
    subtitle: 'Signature programme',
    priceInr: 4999,
    isFree: false,
    totalLessons: 3,
    accessDays: 365);
const enrolled = CourseListItem(
    id: 'mine',
    title: 'Inner Peace',
    priceInr: 2999,
    isFree: false,
    enrollment: EnrollmentState.active,
    totalLessons: 3,
    completedLessons: 1);
const expired = CourseListItem(
    id: 'old', title: 'Old Course', priceInr: 999, isFree: false, enrollment: EnrollmentState.expired);
const free = CourseListItem(id: 'free', title: 'One Foundation', priceInr: 0, isFree: true, totalLessons: 1);

List<ModuleNode> curriculum(String p) => [
      ModuleNode(id: '$p-m1', title: 'Foundations', topics: [
        TopicNode(id: '$p-t1', title: 'Mindset', lessons: [
          LessonItem(id: '$p-l1', topicId: '$p-t1', title: '$p lesson one', isPreview: true),
          LessonItem(id: '$p-l2', topicId: '$p-t1', title: '$p lesson two'),
          LessonItem(id: '$p-l3', topicId: '$p-t1', title: '$p lesson three'),
        ]),
      ]),
    ];

FakeCoursesRepository repo() => FakeCoursesRepository(
      courses: [paid, enrolled, expired, free],
      curricula: {
        'paid': curriculum('paid'),
        'mine': curriculum('mine'),
        'old': curriculum('old'),
        'free': curriculum('free')
      },
    );

Future<void> pumpCourses(WidgetTester tester, FakeCoursesRepository courses,
    {Size size = const Size(390, 844)}) async {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: fakeOverrides(
      FakeAuthRepository(signedInAs: 'user-1'),
      FakeProfileRepository(profile: const Profile(id: 'user-1', fullName: 'Asha', onboarded: true)),
      courses: courses,
    ),
    child: const BeingBlissfulApp(),
  ));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Courses').last);
  await tester.pumpAndSettle();
}

void main() {
  group('Vimeo player page', () {
    test('embeds the official SDK with privacy hash and resume point', () {
      final html = buildVimeoPlayerHtml(videoId: '123456', hash: 'abc', startAtSeconds: 90);
      expect(html, contains('https://player.vimeo.com/api/player.js'));
      expect(html, contains('player.vimeo.com/video/123456?h=abc'));
      expect(html, contains('setCurrentTime(90)'));
      expect(html, isNot(contains('download')));
    });
    test('rejects non-numeric ids (no script injection)', () {
      expect(() => buildVimeoPlayerHtml(videoId: '1);alert(1'), throwsArgumentError);
    });
    test('blocks navigation away from the player', () {
      expect(isAllowedPlayerNavigation('https://player.vimeo.com/video/1', 'app.x.com'), isTrue);
      expect(isAllowedPlayerNavigation('https://vimeo.com/123456', 'app.x.com'), isFalse);
      expect(isAllowedPlayerNavigation('http://player.vimeo.com/video/1', 'app.x.com'), isFalse);
    });
  });

  testWidgets('catalogue filters: All, In Progress, Expired, Saved', (tester) async {
    final courses = repo();
    await pumpCourses(tester, courses);
    expect(find.text('Abundance Mastery'), findsOneWidget);
    expect(find.text('₹4,999'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('filter-inProgress')));
    await tester.tap(find.byKey(const Key('filter-inProgress')));
    await tester.pumpAndSettle();
    expect(find.text('Inner Peace'), findsOneWidget);
    expect(find.text('Abundance Mastery'), findsNothing);

    await tester.ensureVisible(find.byKey(const Key('filter-expired')));
    await tester.tap(find.byKey(const Key('filter-expired')));
    await tester.pumpAndSettle();
    expect(find.text('Old Course'), findsOneWidget);
    expect(find.textContaining('Renew'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('filter-saved')));
    await tester.tap(find.byKey(const Key('filter-saved')));
    await tester.pumpAndSettle();
    expect(find.text('Tap the bookmark on a course to save it for later.'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('filter-all')));
    await tester.tap(find.byKey(const Key('filter-all')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('save-paid')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('filter-saved')));
    await tester.tap(find.byKey(const Key('filter-saved')));
    await tester.pumpAndSettle();
    expect(find.text('Abundance Mastery'), findsOneWidget);
  });

  testWidgets('locked course: price, preview opens, paid lesson locked', (tester) async {
    await pumpCourses(tester, repo());
    await tester.tap(find.text('Abundance Mastery'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('coursePrice')), findsOneWidget);
    expect(find.byKey(const Key('payManually')), findsOneWidget);
    expect(find.text('PREVIEW', skipOffstage: false), findsOneWidget);

    await tester.scrollUntilVisible(find.text('paid lesson two'), 200,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('paid lesson two'));
    await tester.pumpAndSettle();
    expect(find.text('This lesson is locked. Buy the course to continue.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('paid lesson one'), -200,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('paid lesson one'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('fakePlayer')), findsOneWidget);
    expect(find.byKey(const Key('markComplete')), findsNothing); // previews don't track completion
    final next = tester.widget<FilledButton>(find.byKey(const Key('nextLesson')));
    expect(next.onPressed, isNull); // next lesson is locked
  });

  testWidgets('enrolled lesson: resume, progress, complete, next/previous, PDFs', (tester) async {
    final courses = repo();
    await pumpCourses(tester, courses);
    await tester.tap(find.text('Inner Peace'));
    await tester.pumpAndSettle();
    expect(find.text('Resume learning'), findsOneWidget);
    await tester.ensureVisible(find.text('mine lesson one'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('mine lesson one'));
    await tester.pumpAndSettle();

    expect(find.text('Playing 76979871 from 42s'), findsOneWidget);
    expect(find.text('Lesson 1 of 3'), findsOneWidget);
    expect(find.text('Workbook'), findsOneWidget);

    await tester.tap(find.byKey(const Key('simulateTime')));
    await tester.pump();
    expect(courses.progressCalls.last, ('mine-l1', 60, null));

    await tester.tap(find.byKey(const Key('markComplete')));
    await tester.pumpAndSettle();
    expect(courses.completed, contains('mine-l1'));
    expect(find.text('Completed'), findsOneWidget);

    await tester.tap(find.byKey(const Key('nextLesson')));
    await tester.pumpAndSettle();
    expect(find.text('Lesson 2 of 3'), findsOneWidget);

    await tester.tap(find.byKey(const Key('simulateEnd')));
    await tester.pumpAndSettle();
    expect(courses.completed, contains('mine-l2'));
    await tester.tap(find.text('Next lesson')); // snackbar action
    await tester.pumpAndSettle();
    expect(find.text('Lesson 3 of 3'), findsOneWidget);
    final next = tester.widget<FilledButton>(find.byKey(const Key('nextLesson')));
    expect(next.onPressed, isNull); // last lesson

    await tester.tap(find.byKey(const Key('prevLesson')));
    await tester.pumpAndSettle();
    expect(find.text('Lesson 2 of 3'), findsOneWidget);
  });

  testWidgets('free course enrolls on start', (tester) async {
    final courses = repo();
    await pumpCourses(tester, courses);
    await tester.scrollUntilVisible(find.text('One Foundation'), 300,
        scrollable:
            find.descendant(of: find.byKey(const Key('courseList')), matching: find.byType(Scrollable)));
    await tester.ensureVisible(find.byKey(const Key('course-free')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('One Foundation'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('startCourse')));
    await tester.tap(find.byKey(const Key('startCourse')));
    await tester.pumpAndSettle();
    expect(courses.enrolledFree, ['free']);
    expect(find.byKey(const Key('fakePlayer')), findsOneWidget);
  });

  for (final size in const [Size(320, 568), Size(412, 915), Size(800, 1280)]) {
    testWidgets('courses screens fit ${size.width.toInt()}x${size.height.toInt()}', (tester) async {
      await pumpCourses(tester, repo(), size: size);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Abundance Mastery'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
