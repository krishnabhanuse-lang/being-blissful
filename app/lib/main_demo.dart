import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'demo/demo_store.dart';
import 'features/auth/presentation/auth_providers.dart';
import 'features/courses/presentation/courses_providers.dart';
import 'features/enrollment/presentation/purchase_providers.dart';
import 'features/home/presentation/home_providers.dart';
import 'features/notifications/presentation/notifications_providers.dart';

/// Demo build: `flutter build apk -t lib/main_demo.dart`.
/// Uses sample data in memory instead of Supabase.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(buildDemoApp());
}

Widget buildDemoApp() {
  final store = DemoStore();
  late final ProviderContainer container;
  container = ProviderContainer(overrides: [
    authRepositoryProvider.overrideWithValue(DemoAuthRepository(store)),
    profileRepositoryProvider.overrideWithValue(DemoProfileRepository(store)),
    coursesRepositoryProvider.overrideWithValue(DemoCoursesRepository(store)),
    homeRepositoryProvider.overrideWithValue(DemoHomeRepository(store)),
    notificationsRepositoryProvider.overrideWithValue(DemoNotificationsRepository(store)),
    purchaseRepositoryProvider.overrideWithValue(DemoPurchaseRepository(store, onChanged: () {
      container.invalidate(catalogueProvider);
      container.invalidate(homeDashboardProvider);
      container.invalidate(unreadNotificationsProvider);
      container.invalidate(myPurchaseRequestsProvider);
      container.invalidate(courseDetailProvider);
    })),
  ]);
  return UncontrolledProviderScope(
    container: container,
    child: const Directionality(
      textDirection: TextDirection.ltr,
      child: Banner(
        message: 'DEMO',
        location: BannerLocation.topEnd,
        color: Color(0xFFD4AF37),
        textStyle: TextStyle(color: Color(0xFF0B1426), fontWeight: FontWeight.w800, fontSize: 11),
        child: BeingBlissfulApp(),
      ),
    ),
  );
}
