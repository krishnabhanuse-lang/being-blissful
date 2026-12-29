import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/presentation/auth_providers.dart';
import '../../features/auth/presentation/screens/login_screen.dart';
import '../../features/auth/presentation/screens/password_screens.dart';
import '../../features/auth/presentation/screens/sign_up_screen.dart';
import '../../features/auth/presentation/screens/status_screens.dart';
import '../../features/courses/presentation/course_detail_screen.dart';
import '../../features/courses/presentation/courses_screen.dart';
import '../../features/courses/presentation/guest_courses_screen.dart';
import '../../features/courses/presentation/lesson_screen.dart';
import '../../features/enrollment/presentation/purchase_screen.dart';
import '../../features/home/presentation/home_screen.dart';
import '../../features/notifications/presentation/notifications_screen.dart';
import '../../features/checkout/presentation/cart_screen.dart';
import '../../features/checkout/presentation/orders_screen.dart';
import '../../features/profile/presentation/settings_screen.dart';
import '../../features/profile/presentation/register_screen.dart';
import '../../features/shell/presentation/main_shell.dart';
import '../../features/shell/presentation/tab_placeholder.dart';
import '../../features/vision_board/presentation/board_maker_screen.dart';
import '../../features/vision_board/presentation/board_view_screen.dart';
import '../../features/vision_board/presentation/vision_boards_screen.dart';
import 'auth_redirect.dart';
import 'routes.dart';

export 'routes.dart';

/// Bridges Riverpod auth state to GoRouter's refreshListenable.
class _AuthRefresh extends ChangeNotifier {
  _AuthRefresh(Ref ref) {
    ref.listen<AuthStatus>(authStatusProvider, (_, __) => notifyListeners());
  }
}

final rootNavigatorKey = GlobalKey<NavigatorState>();

final appRouterProvider = Provider<GoRouter>((ref) {
  final refresh = _AuthRefresh(ref);
  ref.onDispose(refresh.dispose);

  StatefulShellBranch tab(String path, String title, IconData icon) => StatefulShellBranch(routes: [
        GoRoute(path: path, builder: (_, __) => TabPlaceholder(title: title, icon: icon)),
      ]);

  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: Routes.splash,
    refreshListenable: refresh,
    redirect: (context, state) => authRedirect(ref.read(authStatusProvider), state.matchedLocation),
    routes: [
      GoRoute(path: Routes.splash, builder: (_, __) => const SplashScreen()),
      GoRoute(
        path: Routes.login,
        builder: (_, __) => const LoginScreen(),
        routes: [
          GoRoute(path: 'sign-up', builder: (_, __) => const SignUpScreen()),
          GoRoute(
            path: 'forgot-password',
            builder: (_, s) => ForgotPasswordScreen(initialEmail: s.extra as String? ?? ''),
          ),
        ],
      ),
      GoRoute(
        path: Routes.guest,
        builder: (_, __) => const GuestCoursesScreen(),
        routes: [
          GoRoute(
            path: ':courseId',
            builder: (_, s) => CourseDetailScreen(courseId: s.pathParameters['courseId']!, guest: true),
          ),
        ],
      ),
      GoRoute(path: Routes.newPassword, builder: (_, __) => const NewPasswordScreen()),
      GoRoute(path: Routes.register, builder: (_, __) => const RegisterScreen()),
      GoRoute(
        path: Routes.accountProblem,
        builder: (_, __) => AccountProblemScreen(blocked: ref.read(authStatusProvider) == AuthStatus.blocked),
      ),
      GoRoute(path: Routes.profile, redirect: (_, __) => Routes.settings),
      GoRoute(path: Routes.cart, builder: (_, __) => const CartScreen()),
      GoRoute(path: Routes.orders, builder: (_, __) => const OrdersScreen()),
      GoRoute(path: Routes.notifications, builder: (_, __) => const NotificationsScreen()),
      GoRoute(
        path: Routes.visionBoards,
        builder: (_, __) => const VisionBoardsScreen(),
        routes: [
          GoRoute(path: 'new', builder: (_, __) => const BoardMakerScreen()),
          GoRoute(
            path: ':boardId',
            builder: (_, s) => BoardViewScreen(boardId: s.pathParameters['boardId']!),
            routes: [
              GoRoute(path: 'edit', builder: (_, s) => BoardMakerScreen(boardId: s.pathParameters['boardId']!)),
            ],
          ),
        ],
      ),
      StatefulShellRoute.indexedStack(
        builder: (_, __, shell) => MainShell(navigationShell: shell),
        branches: [
          StatefulShellBranch(routes: [GoRoute(path: Routes.home, builder: (_, __) => const HomeScreen())]),
          tab(Routes.community, 'Community', Icons.groups),
          StatefulShellBranch(routes: [
            GoRoute(
              path: Routes.courses,
              builder: (_, __) => const CoursesScreen(),
              routes: [
                GoRoute(
                  path: ':courseId',
                  builder: (_, s) => CourseDetailScreen(courseId: s.pathParameters['courseId']!),
                  routes: [
                    // Full-screen routes above the bottom navigation
                    GoRoute(
                      path: 'lessons/:lessonId',
                      parentNavigatorKey: rootNavigatorKey,
                      builder: (_, s) => LessonScreen(
                        key: ValueKey(s.pathParameters['lessonId']),
                        courseId: s.pathParameters['courseId']!,
                        lessonId: s.pathParameters['lessonId']!,
                      ),
                    ),
                    GoRoute(
                      path: 'purchase',
                      parentNavigatorKey: rootNavigatorKey,
                      builder: (_, s) => PurchaseScreen(courseId: s.pathParameters['courseId']!),
                    ),
                  ],
                ),
              ],
            ),
          ]),
          tab(Routes.messages, 'Messages', Icons.chat_bubble),
          tab(Routes.workshops, 'Workshops', Icons.event),
          StatefulShellBranch(routes: [GoRoute(path: Routes.settings, builder: (_, __) => const SettingsScreen())]),
        ],
      ),
    ],
  );
});
