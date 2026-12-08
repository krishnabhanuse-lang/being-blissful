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
  testWidgets('new student: OTP login → registration → home → logout', (tester) async {
    final auth = FakeAuthRepository();
    final profiles = FakeProfileRepository();
    await pumpApp(tester, auth, profiles);

    expect(find.text('Login to BEING BLISSFUL™'), findsOneWidget);

    // Invalid number is rejected client-side
    await tester.enterText(find.byKey(const Key('phoneField')), '12345');
    await tester.tap(find.byKey(const Key('requestOtp')));
    await tester.pumpAndSettle();
    expect(find.text('Enter a valid 10-digit Indian mobile number'), findsOneWidget);
    expect(auth.otpRequests, 0);

    await tester.enterText(find.byKey(const Key('phoneField')), '9876543210');
    await tester.tap(find.byKey(const Key('requestOtp')));
    await tester.pumpAndSettle();
    expect(auth.lastOtpPhone, '+919876543210');
    expect(find.text('Verify your number'), findsOneWidget);
    expect(find.textContaining('+91 98765 43210', findRichText: true), findsOneWidget);

    // Wrong code shows an error
    await tester.enterText(find.byKey(const Key('otpField')), '000000');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('otpError')), findsOneWidget);

    // Right code → registration
    await tester.enterText(find.byKey(const Key('otpField')), '123456');
    await tester.pumpAndSettle();
    expect(find.text('Create your profile'), findsOneWidget);

    await tester.tap(find.byKey(const Key('saveProfile')));
    await tester.pumpAndSettle();
    expect(find.text('Please enter your name'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('nameField')), 'Asha Patil');
    await tester.enterText(find.byKey(const Key('emailField')), 'not-an-email');
    await tester.tap(find.byKey(const Key('saveProfile')));
    await tester.pumpAndSettle();
    expect(find.text('Enter a valid email'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('emailField')), 'asha@example.com');
    await tester.tap(find.byKey(const Key('saveProfile')));
    await tester.pumpAndSettle();

    // Home with five tabs
    for (final label in ['Home', 'Community', 'Courses', 'Messages', 'Workshops']) {
      expect(find.text(label), findsWidgets);
    }
    expect(profiles.profile?.fullName, 'Asha Patil');

    // Profile → logout
    await tester.tap(find.byKey(const Key('profileAction')).first);
    await tester.pumpAndSettle();
    expect(find.text('Asha Patil'), findsOneWidget);
    await tester.tap(find.byKey(const Key('logoutButton')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Log out').last);
    await tester.pumpAndSettle();
    expect(find.text('Login to BEING BLISSFUL™'), findsOneWidget);
  });

  testWidgets('returning student goes straight to home', (tester) async {
    final auth = FakeAuthRepository(signedInAs: 'user-1');
    final profiles = FakeProfileRepository(
        profile: const Profile(id: 'user-1', fullName: 'Asha', phone: '+919876543210', onboarded: true));
    await pumpApp(tester, auth, profiles);
    expect(find.byKey(const Key('welcomeName')), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
  });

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
