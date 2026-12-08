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

enum AuthStatus { loading, signedOut, needsRegistration, blocked, ready, error }

/// Single source of truth for where the user is allowed to be.
final authStatusProvider = Provider<AuthStatus>((ref) {
  final uid = ref.watch(authUserIdProvider);
  if (uid.isLoading && !uid.hasValue) return AuthStatus.loading;
  if (uid.valueOrNull == null) return AuthStatus.signedOut;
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
