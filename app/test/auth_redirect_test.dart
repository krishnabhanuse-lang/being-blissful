import 'package:being_blissful/core/router/auth_redirect.dart';
import 'package:being_blissful/core/router/routes.dart';
import 'package:being_blissful/features/auth/presentation/auth_providers.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('signed-out users can only see login', () {
    expect(authRedirect(AuthStatus.signedOut, Routes.courses), Routes.login);
    expect(authRedirect(AuthStatus.signedOut, Routes.login), isNull);
    expect(authRedirect(AuthStatus.signedOut, Routes.signUp), isNull);
    expect(authRedirect(AuthStatus.signedOut, Routes.forgotPassword), isNull);
    expect(authRedirect(AuthStatus.signedOut, Routes.newPassword), Routes.login);
  });
  test('a reset link holds the student on the new-password screen', () {
    expect(authRedirect(AuthStatus.recoveringPassword, Routes.home), Routes.newPassword);
    expect(authRedirect(AuthStatus.recoveringPassword, Routes.newPassword), isNull);
    expect(authRedirect(AuthStatus.ready, Routes.newPassword), Routes.home);
  });
  test('guests can only browse the course list and sign in', () {
    expect(authRedirect(AuthStatus.guest, Routes.guest), isNull);
    expect(authRedirect(AuthStatus.guest, Routes.guestCourse('c1')), isNull);
    expect(authRedirect(AuthStatus.guest, Routes.login), isNull);
    expect(authRedirect(AuthStatus.guest, Routes.home), Routes.guest);
    expect(authRedirect(AuthStatus.guest, Routes.cart), Routes.guest);
    expect(authRedirect(AuthStatus.guest, Routes.lesson('c1', 'l1')), Routes.guest);
    expect(authRedirect(AuthStatus.ready, Routes.guest), Routes.courses);
  });
  test('new users must register first', () {
    expect(authRedirect(AuthStatus.needsRegistration, Routes.home), Routes.register);
    expect(authRedirect(AuthStatus.needsRegistration, Routes.register), isNull);
  });
  test('blocked users are held on the account screen', () {
    expect(authRedirect(AuthStatus.blocked, Routes.home), Routes.accountProblem);
  });
  test('ready users skip auth screens', () {
    expect(authRedirect(AuthStatus.ready, Routes.login), Routes.home);
    expect(authRedirect(AuthStatus.ready, Routes.register), Routes.home);
    expect(authRedirect(AuthStatus.ready, Routes.workshops), isNull);
  });
  test('loading shows splash', () {
    expect(authRedirect(AuthStatus.loading, Routes.home), Routes.splash);
  });
}
