/// Authentication contract. The Supabase implementation lives in data/.
/// Students sign in with email + password, or with Google. There is no phone / OTP login.
abstract interface class AuthRepository {
  /// Emits the signed-in user id, or null when signed out.
  Stream<String?> userIdChanges();
  String? get currentUserId;

  /// Fires when the student opens a password-reset link (they are then signed in
  /// with a short-lived session and must choose a new password).
  Stream<void> passwordRecoveryEvents();

  Future<void> signInWithPassword({required String email, required String password});

  /// Creates the account. Returns true when the student must confirm their email
  /// (Supabase "Confirm email" on) before they can sign in; false when they are signed in now.
  Future<bool> signUp({required String email, required String password});

  /// Emails a link that opens the app on the "choose a new password" screen.
  Future<void> sendPasswordReset(String email);

  /// Sets a new password for the signed-in student (used after a reset link).
  Future<void> updatePassword(String password);

  /// Opens Google sign-in in the browser; the session arrives through the app's deep link.
  Future<void> signInWithGoogle();

  Future<void> signOut();
}
