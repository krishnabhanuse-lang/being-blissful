import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/errors/app_exception.dart';
import '../domain/auth_repository.dart';

class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this._client);
  final SupabaseClient _client;

  /// Deep link that brings the student back into the app from email links and Google.
  /// Add it in Supabase → Authentication → URL Configuration → Redirect URLs.
  static const appRedirect = 'beingblissful://login-callback';

  GoTrueClient get _auth => _client.auth;

  /// On the web build there is no custom scheme; Supabase returns to the page itself.
  String? get _redirect => kIsWeb ? null : appRedirect;

  @override
  Stream<String?> userIdChanges() => _auth.onAuthStateChange.map((s) => s.session?.user.id).distinct();

  @override
  String? get currentUserId => _auth.currentUser?.id;

  @override
  Stream<void> passwordRecoveryEvents() =>
      _auth.onAuthStateChange.where((s) => s.event == AuthChangeEvent.passwordRecovery);

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } catch (e) {
      throw AppException.from(e);
    }
  }

  @override
  Future<void> signInWithPassword({required String email, required String password}) =>
      _guard(() => _auth.signInWithPassword(email: email, password: password));

  @override
  Future<bool> signUp({required String email, required String password}) => _guard(() async {
        final res = await _auth.signUp(email: email, password: password, emailRedirectTo: _redirect);
        // With "Confirm email" on, Supabase returns no session until the link is opened.
        return res.session == null;
      });

  @override
  Future<void> sendPasswordReset(String email) =>
      _guard(() => _auth.resetPasswordForEmail(email, redirectTo: _redirect));

  @override
  Future<void> updatePassword(String password) =>
      _guard(() => _auth.updateUser(UserAttributes(password: password)));

  @override
  Future<void> signInWithGoogle() => _guard(() async {
        final opened = await _auth.signInWithOAuth(
          OAuthProvider.google,
          redirectTo: _redirect,
          authScreenLaunchMode: kIsWeb ? LaunchMode.platformDefault : LaunchMode.externalApplication,
        );
        if (!opened) throw const AppException('Could not open Google sign-in. Please try again.');
      });

  @override
  Future<void> signOut() => _guard(() => _auth.signOut());
}
