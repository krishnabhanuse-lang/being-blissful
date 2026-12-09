import 'package:being_blissful/app.dart';
import 'package:being_blissful/features/profile/domain/profile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fakes.dart';

Future<void> pumpApp(WidgetTester tester, FakeAuthRepository auth, FakeProfileRepository profiles,
    {Size size = const Size(390, 844)}) async {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester
      .pumpWidget(ProviderScope(overrides: fakeOverrides(auth, profiles), child: const BeingBlissfulApp()));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('new student: email OTP sign-up → registration → home → settings → logout', (tester) async {
    final auth = FakeAuthRepository();
    final profiles = FakeProfileRepository();
    await pumpApp(tester, auth, profiles);

    expect(find.text('Login to BEING BLISSFUL™'), findsOneWidget);
    await tester.tap(find.text('Sign up'));
    await tester.pumpAndSettle();
    expect(find.text('Join BEING BLISSFUL™'), findsOneWidget);

    // Invalid email is rejected client-side
    await tester.enterText(find.byKey(const Key('emailField')), 'asha@');
    await tester.tap(find.byKey(const Key('requestOtp')));
    await tester.pumpAndSettle();
    expect(find.text('Enter a valid email address'), findsOneWidget);
    expect(auth.otpRequests, 0);

    await tester.enterText(find.byKey(const Key('emailField')), '  Asha@Example.com ');
    await tester.tap(find.byKey(const Key('requestOtp')));
    await tester.pumpAndSettle();
    expect(auth.lastOtpEmail, 'asha@example.com');
    expect(find.text('Check your email'), findsOneWidget);
    expect(find.textContaining('asha@example.com', findRichText: true), findsOneWidget);

    // Wrong code shows an error
    await tester.enterText(find.byKey(const Key('otpField')), '000000');
    await tester.tap(find.byKey(const Key('verifyOtp')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('otpError')), findsOneWidget);

    // Right code → registration
    await tester.enterText(find.byKey(const Key('otpField')), '123456');
    await tester.tap(find.byKey(const Key('verifyOtp')));
    await tester.pumpAndSettle();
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
    expect(find.text('Login to BEING BLISSFUL™'), findsOneWidget);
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
      expect(find.byKey(const Key('requestOtp')), findsOneWidget);
    });
  }
}
