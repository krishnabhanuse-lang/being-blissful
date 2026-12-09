import 'dart:typed_data';

import 'profile.dart';
import 'student_settings.dart';

abstract interface class ProfileRepository {
  /// Own profile, or null if the profile row is not created yet.
  Future<Profile?> fetchMyProfile();

  /// First-time registration after email verification. [phoneE164] is optional.
  Future<void> saveRegistration({required String fullName, String? phoneE164, String? avatarUrl});

  /// Edits from Settings. Pass [clearPhone] to remove the mobile number.
  Future<void> updateProfile({String? fullName, String? phoneE164, bool clearPhone = false, String? avatarUrl});

  Future<void> saveSettings(StudentSettings settings);

  /// Uploads to avatars/{userId}/... and returns the public URL.
  Future<String> uploadAvatar({required Uint8List bytes, required String fileExtension});
}
