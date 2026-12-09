import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_exception.dart';
import '../../activity/activity_repository.dart';
import '../domain/email_address.dart';
import 'auth_providers.dart';

/// Email OTP login / sign-up. State holds the last error (if any) while idle.
class AuthController extends AutoDisposeAsyncNotifier<void> {
  @override
  Future<void> build() async {}

  /// Returns the normalised email on success so the UI can move to the code screen.
  Future<String?> sendOtp(String rawEmail) async {
    final email = EmailAddress.normalize(rawEmail);
    if (!EmailAddress.isValid(email)) {
      state = AsyncError(const AppException('Enter a valid email address'), StackTrace.current);
      return null;
    }
    state = const AsyncLoading();
    state = await AsyncValue.guard(() => ref.read(authRepositoryProvider).sendEmailOtp(email));
    return state.hasError ? null : email;
  }

  Future<bool> verifyOtp(String email, String code) async {
    if (!EmailAddress.isValidCode(code)) {
      state = AsyncError(const AppException('Enter the code from the email'), StackTrace.current);
      return false;
    }
    state = const AsyncLoading();
    state = await AsyncValue.guard(() => ref.read(authRepositoryProvider).verifyEmailOtp(email: email, code: code));
    if (!state.hasError) {
      ref.read(activityRepositoryProvider).log('login');
      ref.invalidate(myProfileProvider);
    }
    return !state.hasError;
  }

  Future<void> signOut() async {
    await ref.read(activityRepositoryProvider).log('logout');
    state = const AsyncLoading();
    state = await AsyncValue.guard(() => ref.read(authRepositoryProvider).signOut());
  }
}

final authControllerProvider = AutoDisposeAsyncNotifierProvider<AuthController, void>(AuthController.new);
