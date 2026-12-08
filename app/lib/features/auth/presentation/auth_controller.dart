import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_exception.dart';
import '../domain/indian_phone.dart';
import 'auth_providers.dart';

/// Handles the OTP login flow. State holds the last error (if any) while idle.
class AuthController extends AutoDisposeAsyncNotifier<void> {
  @override
  Future<void> build() async {}

  /// Returns the E.164 phone on success so the UI can move to the OTP screen.
  Future<String?> sendOtp(String rawPhone) async {
    final phone = IndianPhone.toE164(rawPhone);
    state = const AsyncLoading();
    state = await AsyncValue.guard(() => ref.read(authRepositoryProvider).sendOtp(phone));
    return state.hasError ? null : phone;
  }

  Future<bool> verifyOtp(String phone, String code) async {
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      state = AsyncError(const AppException('Enter the 6-digit code'), StackTrace.current);
      return false;
    }
    state = const AsyncLoading();
    state = await AsyncValue.guard(
        () => ref.read(authRepositoryProvider).verifyOtp(phoneE164: phone, code: code));
    if (!state.hasError) ref.invalidate(myProfileProvider);
    return !state.hasError;
  }

  Future<void> signOut() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() => ref.read(authRepositoryProvider).signOut());
  }
}

final authControllerProvider = AutoDisposeAsyncNotifierProvider<AuthController, void>(AuthController.new);
