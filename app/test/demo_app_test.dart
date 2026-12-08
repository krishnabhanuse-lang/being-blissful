import 'package:being_blissful/main_demo.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('demo build: login, register, browse courses, submit payment', (tester) async {
    tester.view.physicalSize = const Size(390, 844) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(buildDemoApp());
    await tester.pumpAndSettle();
    expect(find.byType(Banner), findsOneWidget);

    await tester.enterText(find.byKey(const Key('phoneField')), '9876543210');
    await tester.tap(find.byKey(const Key('requestOtp')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('otpField')), '123456');
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('nameField')), 'Demo Student');
    await tester.tap(find.byKey(const Key('saveProfile')));
    await tester.pumpAndSettle();

    expect(find.text('Demo'), findsOneWidget); // welcome first name
    expect(find.byKey(const Key('continueLearningCard')), findsOneWidget);
    expect(find.byKey(const Key('unreadBadge')), findsOneWidget);

    await tester.tap(find.text('Courses').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Abundance Mastery'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('unlockCourse')));
    await tester.pumpAndSettle();
    expect(find.textContaining('beingblissful@upi'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
