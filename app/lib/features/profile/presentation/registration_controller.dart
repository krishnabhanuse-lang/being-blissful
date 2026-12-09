import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/presentation/auth_providers.dart';

class RegistrationController extends AutoDisposeAsyncNotifier<void> {
  @override
  Future<void> build() async {}

  Future<bool> submit({
    required String fullName,
    String? phoneE164,
    Uint8List? avatarBytes,
    String avatarExtension = 'jpg',
  }) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(profileRepositoryProvider);
      String? avatarUrl;
      if (avatarBytes != null) {
        avatarUrl = await repo.uploadAvatar(bytes: avatarBytes, fileExtension: avatarExtension);
      }
      await repo.saveRegistration(fullName: fullName, phoneE164: phoneE164, avatarUrl: avatarUrl);
    });
    if (state.hasError) return false;
    ref.invalidate(myProfileProvider); // router moves on to Home
    return true;
  }
}

final registrationControllerProvider =
    AutoDisposeAsyncNotifierProvider<RegistrationController, void>(RegistrationController.new);
