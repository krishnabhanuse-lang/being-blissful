import 'dart:typed_data';

import 'profile.dart';

abstract interface class ProfileRepository {
  /// Own profile, or null if the profile row is not created yet.
  Future<Profile?> fetchMyProfile();

  Future<void> saveRegistration({
    required String fullName,
    String? email,
    String? avatarUrl,
  });

  /// Uploads to avatars/{userId}/... and returns the public URL.
  Future<String> uploadAvatar({required Uint8List bytes, required String fileExtension});
}
