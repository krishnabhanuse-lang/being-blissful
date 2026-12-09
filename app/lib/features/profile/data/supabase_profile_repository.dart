import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/errors/app_exception.dart';
import '../domain/profile.dart';
import '../domain/profile_repository.dart';
import '../domain/student_settings.dart';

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
  Future<void> saveRegistration({required String fullName, String? phoneE164, String? avatarUrl}) async {
    try {
      await _client.from('profiles').update({
        'full_name': fullName.trim(),
        if (phoneE164 != null) 'phone': phoneE164,
        if (avatarUrl != null) 'avatar_url': avatarUrl,
        'onboarded': true,
      }).eq('id', _uid);
    } catch (e) {
      throw _friendly(e);
    }
  }

  @override
  Future<void> updateProfile({String? fullName, String? phoneE164, bool clearPhone = false, String? avatarUrl}) async {
    final values = <String, dynamic>{
      if (fullName != null) 'full_name': fullName.trim(),
      if (phoneE164 != null) 'phone': phoneE164,
      if (clearPhone) 'phone': null,
      if (avatarUrl != null) 'avatar_url': avatarUrl,
    };
    if (values.isEmpty) return;
    try {
      await _client.from('profiles').update(values).eq('id', _uid);
    } catch (e) {
      throw _friendly(e);
    }
  }

  @override
  Future<void> saveSettings(StudentSettings settings) async {
    try {
      await _client.from('profiles').update({'settings': settings.toMap()}).eq('id', _uid);
    } catch (e) {
      throw AppException.from(e);
    }
  }

  AppException _friendly(Object e) {
    final text = e.toString();
    if (text.contains('profiles_phone_key') || text.contains('duplicate key')) {
      return const AppException('This mobile number is already used by another account.');
    }
    return AppException.from(e);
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
