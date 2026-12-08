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
  Future<void> sendOtp(String phoneE164) async {
    try {
      await _auth.signInWithOtp(phone: phoneE164, shouldCreateUser: true);
    } catch (e) {
      throw AppException.from(e);
    }
  }

  @override
  Future<void> verifyOtp({required String phoneE164, required String code}) async {
    try {
      final res = await _auth.verifyOTP(phone: phoneE164, token: code, type: OtpType.sms);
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
