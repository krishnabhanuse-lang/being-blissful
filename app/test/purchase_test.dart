import 'package:being_blissful/app.dart';
import 'package:being_blissful/features/courses/domain/course_models.dart';
import 'package:being_blissful/features/enrollment/domain/purchase.dart';
import 'package:being_blissful/features/profile/domain/profile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fakes.dart';

const paid = CourseListItem(
  id: 'paid',
  title: 'Abundance Mastery',
  priceInr: 4999,
  isFree: false,
  totalLessons: 1,
  paymentInstructions: 'UPI: beingblissful@okaxis\nName: Being Blissful',
);

FakeCoursesRepository coursesRepo() => FakeCoursesRepository(courses: [
      paid
    ], curricula: {
      'paid': [
        const ModuleNode(id: 'm', title: 'M', topics: [
          TopicNode(id: 't', title: 'T', lessons: [LessonItem(id: 'l', topicId: 't', title: 'Lesson')]),
        ]),
      ],
    });

Future<void> openPurchase(WidgetTester tester, FakePurchaseRepository purchases,
    {FakeCoursesRepository? courses}) async {
  tester.view.physicalSize = const Size(390, 844) * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: fakeOverrides(
      FakeAuthRepository(signedInAs: 'user-1'),
      FakeProfileRepository(profile: const Profile(id: 'user-1', fullName: 'Asha', onboarded: true)),
      courses: courses ?? coursesRepo(),
      purchases: purchases,
    ),
    child: const BeingBlissfulApp(),
  ));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Courses').last);
  await tester.pumpAndSettle();
  await tester.tap(find.text('Abundance Mastery'));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('payManually')));
  await tester.pumpAndSettle();
}

void main() {
  test('payment reference validation', () {
    expect(PaymentReference.validate(''), isNotNull);
    expect(PaymentReference.validate('12ab'), isNotNull);
    expect(PaymentReference.validate('4321 5678 9012'), isNull);
    expect(PaymentReference.normalize('ab-12 34cd'), 'AB1234CD');
  });

  testWidgets('submit payment → under review → cancel → resubmit', (tester) async {
    final purchases = FakePurchaseRepository();
    await openPurchase(tester, purchases);

    expect(find.text('Pay ₹4,999'), findsOneWidget);
    expect(find.textContaining('beingblissful@okaxis'), findsOneWidget);

    // Validation: reference and screenshot are both required
    await tester.ensureVisible(find.byKey(const Key('submitPayment')));
    await tester.tap(find.byKey(const Key('submitPayment')));
    await tester.pumpAndSettle();
    expect(find.text('Enter the UTR / transaction reference'), findsOneWidget);
    expect(find.text('Please add the payment screenshot'), findsOneWidget);
    expect(purchases.requests, isEmpty);

    await tester.enterText(find.byKey(const Key('utrField')), '4321 5678 9012');
    await tester.ensureVisible(find.byKey(const Key('pickProof')));
    await tester.tap(find.byKey(const Key('pickProof')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('submitPayment')));
    await tester.tap(find.byKey(const Key('submitPayment')));
    await tester.pumpAndSettle();

    expect(purchases.requests.single.providerRef, '432156789012');
    expect(find.byKey(const Key('pendingCard')), findsOneWidget);
    expect(find.text('432156789012'), findsOneWidget);

    // Course page reflects the pending review
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Bank transfer under review'), findsOneWidget);

    await tester.tap(find.byKey(const Key('payManually')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('cancelRequest')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel request').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('submitPayment')), findsOneWidget);
  });

  testWidgets('rejected payment shows the reason and allows resubmitting', (tester) async {
    final purchases = FakePurchaseRepository([
      PurchaseRequest(
          id: 'old',
          courseId: 'paid',
          amountInr: 4999,
          status: PurchaseStatus.rejected,
          createdAt: DateTime(2026, 12, 1),
          adminNote: 'UTR not found in our bank statement'),
    ]);
    await openPurchase(tester, purchases);
    expect(find.byKey(const Key('rejectedBanner')), findsOneWidget);
    expect(find.text('UTR not found in our bank statement'), findsOneWidget);
    expect(find.byKey(const Key('submitPayment')), findsOneWidget);
  });

  testWidgets('approved student sees enrolled state', (tester) async {
    final courses = coursesRepo()..courses = [paid.copyWith(enrollment: EnrollmentState.active)];
    tester.view.physicalSize = const Size(390, 844) * 3;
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
    final router = tester.state<NavigatorState>(find.byType(Navigator).first);
    expect(router, isNotNull);
    await tester.tap(find.text('Courses').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Abundance Mastery'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('payManually')), findsNothing);
    expect(find.byKey(const Key('startCourse')), findsOneWidget);
  });
}
