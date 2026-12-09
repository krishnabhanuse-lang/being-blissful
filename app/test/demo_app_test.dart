import 'package:being_blissful/main_demo.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('demo build: email login, register, add to cart, pay, enrolled', (tester) async {
    tester.view.physicalSize = const Size(390, 844) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(buildDemoApp());
    await tester.pumpAndSettle();
    expect(find.byType(Banner), findsOneWidget);

    await tester.enterText(find.byKey(const Key('emailField')), 'demo@example.com');
    await tester.tap(find.byKey(const Key('requestOtp')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('otpField')), '123456');
    await tester.tap(find.byKey(const Key('verifyOtp')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('nameField')), 'Demo Student');
    await tester.tap(find.byKey(const Key('saveProfile')));
    await tester.pumpAndSettle();

    expect(find.text('Demo'), findsOneWidget); // welcome first name
    expect(find.byKey(const Key('continueLearningCard')), findsOneWidget);
    expect(find.byKey(const Key('unreadBadge')), findsOneWidget);

    await tester.tap(find.text('Courses').last);
    await tester.pumpAndSettle();
    // Grid: add Abundance Mastery to the cart
    await tester.tap(find.byKey(const Key('addToCart-abundance')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('inCart-abundance')), findsOneWidget);
    await tester.tap(find.byKey(const Key('cartButton')));
    await tester.pumpAndSettle();
    expect(find.text('My cart'), findsOneWidget);
    expect(find.text('₹4,999'), findsWidgets);
    await tester.tap(find.byKey(const Key('payNow')));
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('Payment successful'), findsOneWidget);
    await tester.tap(find.text('Start learning'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('startCourse')), findsOneWidget); // unlocked
    expect(tester.takeException(), isNull);
  });
}
