import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../activity/activity_repository.dart';
import '../domain/email_address.dart';
import 'auth_providers.dart';

/// Email + password and Google sign-in. Each screen keeps its own busy/error state;
/// these methods throw [AppException] with a friendly message on failure.
class AuthController extends Notifier<void> {
  @override
  void build() {}

  Future<void> signIn(String rawEmail, String password) async {
    await ref
        .read(authRepositoryProvider)
        .signInWithPassword(email: EmailAddress.normalize(rawEmail), password: password);
    _afterSignIn();
  }

  /// Returns true when the student must confirm their email first.
  Future<bool> signUp(String rawEmail, String password) async {
    final needsConfirm = await ref
        .read(authRepositoryProvider)
        .signUp(email: EmailAddress.normalize(rawEmail), password: password);
    if (!needsConfirm) _afterSignIn();
    return needsConfirm;
  }

  Future<void> sendPasswordReset(String rawEmail) =>
      ref.read(authRepositoryProvider).sendPasswordReset(EmailAddress.normalize(rawEmail));

  Future<void> setNewPassword(String password) async {
    await ref.read(authRepositoryProvider).updatePassword(password);
    ref.read(passwordRecoveryProvider.notifier).done();
    _afterSignIn();
  }

  Future<void> signInWithGoogle() => ref.read(authRepositoryProvider).signInWithGoogle();

  void _afterSignIn() {
    ref.read(guestModeProvider.notifier).exit();
    ref.read(activityRepositoryProvider).log('login');
    ref.invalidate(myProfileProvider);
  }

  Future<void> signOut() async {
    await ref.read(activityRepositoryProvider).log('logout');
    ref.read(passwordRecoveryProvider.notifier).done();
    await ref.read(authRepositoryProvider).signOut();
  }
}

final authControllerProvider = NotifierProvider<AuthController, void>(AuthController.new);
