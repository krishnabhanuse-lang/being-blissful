import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../../profile/data/supabase_profile_repository.dart';
import '../../profile/domain/profile.dart';
import '../../profile/domain/profile_repository.dart';
import '../data/supabase_auth_repository.dart';
import '../domain/auth_repository.dart';

final authRepositoryProvider =
    Provider<AuthRepository>((ref) => SupabaseAuthRepository(ref.watch(supabaseClientProvider)));

final profileRepositoryProvider =
    Provider<ProfileRepository>((ref) => SupabaseProfileRepository(ref.watch(supabaseClientProvider)));

/// Signed-in user id (null when signed out). Starts with the restored session.
final authUserIdProvider = StreamProvider<String?>((ref) async* {
  final repo = ref.watch(authRepositoryProvider);
  yield repo.currentUserId;
  yield* repo.userIdChanges();
});

/// The signed-in student's profile; refreshes when the user changes.
final myProfileProvider = FutureProvider<Profile?>((ref) async {
  final uid = ref.watch(authUserIdProvider).valueOrNull;
  if (uid == null) return null;
  return ref.watch(profileRepositoryProvider).fetchMyProfile();
});

/// True after the student opened a password-reset link, until they save a new password.
class PasswordRecovery extends Notifier<bool> {
  @override
  bool build() {
    final sub = ref.watch(authRepositoryProvider).passwordRecoveryEvents().listen((_) => state = true);
    ref.onDispose(sub.cancel);
    return false;
  }

  void done() => state = false;
}

/// True after a signed-out visitor taps "Skip" to browse courses as a guest.
class GuestMode extends Notifier<bool> {
  @override
  bool build() => false;
  void enter() => state = true;
  void exit() => state = false;
}

final guestModeProvider = NotifierProvider<GuestMode, bool>(GuestMode.new);

final passwordRecoveryProvider = NotifierProvider<PasswordRecovery, bool>(PasswordRecovery.new);

enum AuthStatus { loading, signedOut, guest, recoveringPassword, needsRegistration, blocked, ready, error }

/// Single source of truth for where the user is allowed to be.
final authStatusProvider = Provider<AuthStatus>((ref) {
  // Watched first so the reset-link event is never missed while signed out.
  final recovering = ref.watch(passwordRecoveryProvider);
  final uid = ref.watch(authUserIdProvider);
  if (uid.isLoading && !uid.hasValue) return AuthStatus.loading;
  if (uid.valueOrNull == null) return ref.watch(guestModeProvider) ? AuthStatus.guest : AuthStatus.signedOut;
  if (recovering) return AuthStatus.recoveringPassword;
  final profile = ref.watch(myProfileProvider);
  return profile.when(
    loading: () => AuthStatus.loading,
    error: (_, __) => AuthStatus.error,
    data: (p) {
      if (p == null) return AuthStatus.needsRegistration;
      if (p.isBlocked) return AuthStatus.blocked;
      if (!p.onboarded || p.fullName.trim().isEmpty) return AuthStatus.needsRegistration;
      return AuthStatus.ready;
    },
  );
});
