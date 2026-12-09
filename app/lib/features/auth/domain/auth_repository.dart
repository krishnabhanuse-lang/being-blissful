/// Authentication contract. The Supabase implementation lives in data/.
abstract interface class AuthRepository {
  /// Emits the signed-in user id, or null when signed out.
  Stream<String?> userIdChanges();
  String? get currentUserId;

  /// Emails a one-time code. Creates the account on first use (sign-up).
  Future<void> sendEmailOtp(String email);

  /// Verifies the emailed code and creates a session.
  Future<void> verifyEmailOtp({required String email, required String code});

  Future<void> signOut();
}
