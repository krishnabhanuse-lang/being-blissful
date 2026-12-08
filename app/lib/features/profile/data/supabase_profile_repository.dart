import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/errors/app_exception.dart';
import '../domain/profile.dart';
import '../domain/profile_repository.dart';

class SupabaseProfileRepository implements ProfileRepository {
  SupabaseProfileRepository(this._client);
  final SupabaseClient _client;

  String get _uid {
    final id = _client.auth.currentUser?.id;
    if (id == null) throw const AppException('Please sign in again.');
    return id;
  }

  @override
  Future<Profile?> fetchMyProfile() async {
    try {
      final rows = await _client.rpc('get_my_profile') as List<dynamic>;
      if (rows.isEmpty) return null;
      return Profile.fromMap(Map<String, dynamic>.from(rows.first as Map));
    } catch (e) {
      throw AppException.from(e);
    }
  }

  @override
  Future<void> saveRegistration({required String fullName, String? email, String? avatarUrl}) async {
    try {
      await _client.from('profiles').update({
        'full_name': fullName.trim(),
        'email': (email == null || email.trim().isEmpty) ? null : email.trim(),
        if (avatarUrl != null) 'avatar_url': avatarUrl,
        'onboarded': true,
      }).eq('id', _uid);
    } catch (e) {
      throw AppException.from(e);
    }
  }

  @override
  Future<String> uploadAvatar({required Uint8List bytes, required String fileExtension}) async {
    final ext = fileExtension.toLowerCase().replaceAll('.', '');
    final mime = switch (ext) { 'png' => 'image/png', 'webp' => 'image/webp', _ => 'image/jpeg' };
    final path = '$_uid/avatar_${DateTime.now().millisecondsSinceEpoch}.${ext == 'jpg' ? 'jpeg' : ext}';
    try {
      await _client.storage.from('avatars').uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(contentType: mime, upsert: false),
          );
      return _client.storage.from('avatars').getPublicUrl(path);
    } catch (e) {
      throw AppException.from(e);
    }
  }
}
