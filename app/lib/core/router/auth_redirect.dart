import '../../features/auth/presentation/auth_providers.dart';
import 'routes.dart';

/// Pure redirect rule (unit-tested): where may a user with [status] be?
/// Returns the location to go to, or null to stay.
String? authRedirect(AuthStatus status, String location) {
  final onLogin = location == Routes.login || location.startsWith('${Routes.login}/');
  final onGuest = location == Routes.guest || location.startsWith('${Routes.guest}/');
  switch (status) {
    case AuthStatus.loading:
      return location == Routes.splash ? null : Routes.splash;
    case AuthStatus.signedOut:
      return onLogin ? null : Routes.login;
    case AuthStatus.guest:
      // Guests may only browse the public course list (and go to sign in).
      return (onLogin || onGuest) ? null : Routes.guest;
    case AuthStatus.recoveringPassword:
      return location == Routes.newPassword ? null : Routes.newPassword;
    case AuthStatus.needsRegistration:
      return location == Routes.register ? null : Routes.register;
    case AuthStatus.blocked:
    case AuthStatus.error:
      return location == Routes.accountProblem ? null : Routes.accountProblem;
    case AuthStatus.ready:
      const gate = {Routes.splash, Routes.register, Routes.accountProblem, Routes.newPassword};
      if (onGuest) return Routes.courses;
      return (onLogin || gate.contains(location)) ? Routes.home : null;
  }
}
