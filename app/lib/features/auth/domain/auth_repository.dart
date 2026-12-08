/// Authentication contract. The Supabase implementation lives in data/.
abstract interface class AuthRepository {
  /// Emits the signed-in user id, or null when signed out.
  Stream<String?> userIdChanges();
  String? get currentUserId;

  /// Sends a 6-digit OTP by SMS to an Indian number (E.164, +91...).
  Future<void> sendOtp(String phoneE164);

  /// Verifies the code and creates a session.
  Future<void> verifyOtp({required String phoneE164, required String code});

  Future<void> signOut();
}
