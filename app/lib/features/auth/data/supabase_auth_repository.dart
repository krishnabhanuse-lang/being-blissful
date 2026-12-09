import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/errors/app_exception.dart';
import '../domain/auth_repository.dart';

class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this._client);
  final SupabaseClient _client;

  GoTrueClient get _auth => _client.auth;

  @override
  Stream<String?> userIdChanges() => _auth.onAuthStateChange.map((s) => s.session?.user.id).distinct();

  @override
  String? get currentUserId => _auth.currentUser?.id;

  @override
  Future<void> sendEmailOtp(String email) async {
    try {
      // No redirect URL: the email template shows the code ({{ .Token }}), the app verifies it.
      await _auth.signInWithOtp(email: email, shouldCreateUser: true);
    } catch (e) {
      throw AppException.from(e);
    }
  }

  @override
  Future<void> verifyEmailOtp({required String email, required String code}) async {
    try {
      final res = await _auth.verifyOTP(email: email, token: code, type: OtpType.email);
      if (res.session == null) throw const AppException('Verification failed. Please try again.');
    } catch (e) {
      throw AppException.from(e);
    }
  }

  @override
  Future<void> signOut() async {
    try {
      await _auth.signOut();
    } catch (e) {
      throw AppException.from(e);
    }
  }
}
