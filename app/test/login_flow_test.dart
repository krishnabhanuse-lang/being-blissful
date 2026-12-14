import 'package:being_blissful/app.dart';
import 'package:being_blissful/features/courses/domain/course_models.dart';
import 'package:being_blissful/features/profile/domain/profile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fakes.dart';

Future<void> pumpApp(WidgetTester tester, FakeAuthRepository auth, FakeProfileRepository profiles,
    {Size size = const Size(390, 844), FakeCoursesRepository? courses}) async {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester
      .pumpWidget(ProviderScope(overrides: fakeOverrides(auth, profiles, courses: courses), child: const BeingBlissfulApp()));
  await tester.pumpAndSettle();
}

void main() {
  Future<void> fill(WidgetTester tester, String key, String text) =>
      tester.enterText(find.byKey(Key('$key-input')), text);

  testWidgets('new student: email sign-up → registration → home → settings → logout', (tester) async {
    final auth = FakeAuthRepository();
    final profiles = FakeProfileRepository();
    await pumpApp(tester, auth, profiles);

    expect(find.text('Sign In'), findsWidgets);
    expect(find.text('Sign in with your registered Email.'), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);
    expect(find.byKey(const Key('skipButton')), findsOneWidget);
    await tester.tap(find.byKey(const Key('switch-Sign Up')));
    await tester.pumpAndSettle();
    expect(find.text('Create your account with your Email.'), findsOneWidget);

    // Client-side validation
    await fill(tester, 'signUpEmail', 'asha@');
    await fill(tester, 'signUpPassword', 'short');
    await fill(tester, 'signUpConfirm', 'other');
    await tester.tap(find.byKey(const Key('signUpButton')));
    await tester.pumpAndSettle();
    expect(find.text('Enter a valid email address'), findsOneWidget);
    expect(find.text('Use at least 8 characters'), findsOneWidget);
    expect(find.text('Passwords do not match'), findsOneWidget);
    expect(auth.accounts, isEmpty);

    await fill(tester, 'signUpEmail', '  Asha@Example.com ');
    await fill(tester, 'signUpPassword', 'bliss1234');
    await fill(tester, 'signUpConfirm', 'bliss1234');
    await tester.tap(find.byKey(const Key('signUpButton')));
    await tester.pumpAndSettle();
    expect(auth.accounts, {'asha@example.com': 'bliss1234'});
    expect(find.text('Create your profile'), findsOneWidget);
    expect(find.text('asha@example.com'), findsOneWidget); // verified email shown

    await tester.tap(find.byKey(const Key('saveProfile')));
    await tester.pumpAndSettle();
    expect(find.text('Please enter your name'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('nameField')), 'Asha Patil');
    await tester.enterText(find.byKey(const Key('phoneField')), '12345');
    await tester.tap(find.byKey(const Key('saveProfile')));
    await tester.pumpAndSettle();
    expect(find.text('Enter a valid 10-digit Indian mobile number'), findsOneWidget);

    // Mobile is optional
    await tester.enterText(find.byKey(const Key('phoneField')), '');
    await tester.tap(find.byKey(const Key('saveProfile')));
    await tester.pumpAndSettle();

    for (final label in ['Home', 'Community', 'Courses', 'Messages', 'Workshops', 'Settings']) {
      expect(find.text(label), findsWidgets);
    }
    expect(profiles.profile?.fullName, 'Asha Patil');
    expect(profiles.profile?.phone, isNull);

    // Settings tab: add a mobile number, change a preference, log out
    await tester.tap(find.text('Settings').last);
    await tester.pumpAndSettle();
    expect(find.text('Add mobile number (optional)'), findsOneWidget);
    await tester.tap(find.byKey(const Key('editPhone')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('promptField')), '9876543210');
    await tester.tap(find.byKey(const Key('promptSave')));
    await tester.pumpAndSettle();
    expect(profiles.profile?.phone, '+919876543210');
    expect(find.text('+91 98765 43210'), findsOneWidget);

    await tester.tap(find.byKey(const Key('autoplayNext')));
    await tester.pumpAndSettle();
    expect(profiles.profile?.settings.autoplayNext, isFalse);

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(const Key('logoutButton')), 200,
        scrollable: find.descendant(of: find.byKey(const Key('settingsList')), matching: find.byType(Scrollable)));
    await tester.tap(find.byKey(const Key('logoutButton')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirmLogout')));
    await tester.pumpAndSettle();
    expect(find.text('Sign in with your registered Email.'), findsOneWidget);
  });

  testWidgets('settings shows a clear error when the mobile number is taken', (tester) async {
    final auth = FakeAuthRepository(signedInAs: 'user-1');
    final profiles = FakeProfileRepository(
        profile: const Profile(id: 'user-1', fullName: 'Asha', email: 'a@x.com', onboarded: true));
    await pumpApp(tester, auth, profiles);
    await tester.tap(find.text('Settings').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('editPhone')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('promptField')), '9999999999');
    await tester.tap(find.byKey(const Key('promptSave')));
    await tester.pumpAndSettle();
    expect(find.text('This mobile number is already used by another account.'), findsOneWidget);
  });

  testWidgets('returning student goes straight to home', (tester) async {
    final auth = FakeAuthRepository(signedInAs: 'user-1');
    final profiles = FakeProfileRepository(
        profile: const Profile(id: 'user-1', fullName: 'Asha', phone: '+919876543210', onboarded: true));
    await pumpApp(tester, auth, profiles);
    expect(find.byKey(const Key('welcomeName')), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  for (final size in const [Size(320, 568), Size(360, 640)]) {
    testWidgets('six-tab bottom bar fits ${size.width.toInt()}px', (tester) async {
      final profiles = FakeProfileRepository(
          profile: const Profile(id: 'user-1', fullName: 'Asha', email: 'a@x.com', onboarded: true));
      await pumpApp(tester, FakeAuthRepository(signedInAs: 'user-1'), profiles, size: size);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Settings').last);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('suspended account is held on the account screen', (tester) async {
    final auth = FakeAuthRepository(signedInAs: 'user-1');
    final profiles = FakeProfileRepository(
        profile: const Profile(id: 'user-1', fullName: 'X', onboarded: true, isBlocked: true));
    await pumpApp(tester, auth, profiles);
    expect(find.text('Account suspended'), findsOneWidget);
  });

  for (final size in const [Size(320, 568), Size(360, 640), Size(412, 915), Size(800, 1280)]) {
    testWidgets('login screen fits ${size.width.toInt()}x${size.height.toInt()}', (tester) async {
      await pumpApp(tester, FakeAuthRepository(), FakeProfileRepository(), size: size);
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('signInButton')), findsOneWidget);
      expect(find.byKey(const Key('googleButton')), findsOneWidget);
    });
  }

  testWidgets('returning student signs in with email and password', (tester) async {
    final auth = FakeAuthRepository(accounts: {'asha@example.com': 'bliss1234'});
    final profiles = FakeProfileRepository(
        profile: const Profile(id: 'user-1', fullName: 'Asha', email: 'asha@example.com', onboarded: true));
    await pumpApp(tester, auth, profiles);

    // Empty form is rejected client-side
    await tester.tap(find.byKey(const Key('signInButton')));
    await tester.pumpAndSettle();
    expect(find.text('Enter your email address'), findsOneWidget);
    expect(find.text('Enter your password'), findsOneWidget);
    expect(auth.signInAttempts, 0);

    // Password is hidden until the eye is tapped
    await fill(tester, 'email', 'Asha@Example.com');
    await fill(tester, 'password', 'wrong-pass');
    EditableText field() => tester.widget<EditableText>(
        find.descendant(of: find.byKey(const Key('password-input')), matching: find.byType(EditableText)));
    expect(field().obscureText, isTrue);
    await tester.tap(find.byKey(const Key('password-toggle')));
    await tester.pump();
    expect(field().obscureText, isFalse);

    await tester.tap(find.byKey(const Key('signInButton')));
    await tester.pumpAndSettle();
    expect(find.text('Incorrect email or password.'), findsOneWidget);
    expect(auth.lastSignInEmail, 'asha@example.com');

    await fill(tester, 'password', 'bliss1234');
    await tester.tap(find.byKey(const Key('signInButton')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('welcomeName')), findsOneWidget);
  });

  testWidgets('sign-up with email confirmation shows the check-your-email page', (tester) async {
    final auth = FakeAuthRepository(requireEmailConfirm: true);
    await pumpApp(tester, auth, FakeProfileRepository());
    await tester.tap(find.byKey(const Key('switch-Sign Up')));
    await tester.pumpAndSettle();
    await fill(tester, 'signUpEmail', 'new@example.com');
    await fill(tester, 'signUpPassword', 'bliss1234');
    await fill(tester, 'signUpConfirm', 'bliss1234');
    await tester.tap(find.byKey(const Key('signUpButton')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('confirmEmailSent')), findsOneWidget);
    expect(auth.currentUserId, isNull);
    await tester.tap(find.text('Back to Sign In'));
    await tester.pumpAndSettle();
    expect(find.text('Sign in with your registered Email.'), findsOneWidget);
  });

  testWidgets('forgot password → reset link → new password → home', (tester) async {
    final auth = FakeAuthRepository(accounts: {'asha@example.com': 'old-pass1'});
    final profiles = FakeProfileRepository(
        profile: const Profile(id: 'user-1', fullName: 'Asha', email: 'asha@example.com', onboarded: true));
    await pumpApp(tester, auth, profiles);

    await fill(tester, 'email', 'asha@example.com');
    await tester.tap(find.byKey(const Key('forgotPassword')));
    await tester.pumpAndSettle();
    expect(find.text('Forgot Password'), findsOneWidget);
    await tester.tap(find.byKey(const Key('sendResetButton')));
    await tester.pumpAndSettle();
    expect(auth.lastResetEmail, 'asha@example.com');
    expect(find.byKey(const Key('resetSent')), findsOneWidget);

    auth.openRecoveryLink();
    await tester.pumpAndSettle();
    expect(find.text('Set New Password'), findsOneWidget);
    await fill(tester, 'newPassword', 'new-pass12');
    await fill(tester, 'newPasswordConfirm', 'new-pass12');
    await tester.tap(find.byKey(const Key('savePasswordButton')));
    await tester.pumpAndSettle();
    expect(auth.accounts['asha@example.com'], 'new-pass12');
    expect(find.byKey(const Key('welcomeName')), findsOneWidget);
  });

  testWidgets('Continue with Google signs the student in', (tester) async {
    final auth = FakeAuthRepository();
    await pumpApp(tester, auth, FakeProfileRepository());
    await tester.tap(find.byKey(const Key('googleButton')));
    await tester.pumpAndSettle();
    expect(auth.googleSignIns, 1);
    expect(find.text('Create your profile'), findsOneWidget);
  });

  testWidgets('Skip lets a guest browse courses; buying asks them to sign in', (tester) async {
    final auth = FakeAuthRepository(accounts: {'asha@example.com': 'bliss1234'});
    final profiles = FakeProfileRepository(
        profile: const Profile(id: 'user-1', fullName: 'Asha', email: 'asha@example.com', onboarded: true));
    await pumpApp(tester, auth, profiles,
        courses: FakeCoursesRepository(courses: [
          const CourseListItem(id: 'paid', title: 'Abundance Mastery', priceInr: 4999, isFree: false, totalLessons: 3),
        ]));

    await tester.tap(find.byKey(const Key('skipButton')));
    await tester.pumpAndSettle();
    expect(find.text('Explore courses'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);

    await tester.tap(find.byKey(const Key('course-paid')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('courseTitle')), findsOneWidget);
    expect(find.byKey(const Key('buyNow')), findsNothing);
    await tester.tap(find.byKey(const Key('guestBuy')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('signInPrompt')), findsOneWidget);
    await tester.tap(find.byKey(const Key('promptSignIn')));
    await tester.pumpAndSettle();

    await fill(tester, 'email', 'asha@example.com');
    await fill(tester, 'password', 'bliss1234');
    await tester.tap(find.byKey(const Key('signInButton')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('welcomeName')), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
  });
}
