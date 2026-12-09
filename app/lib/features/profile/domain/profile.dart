import 'student_settings.dart';

/// The signed-in student's own profile (includes private fields).
class Profile {
  const Profile({
    required this.id,
    required this.fullName,
    this.phone,
    this.email,
    this.avatarUrl,
    this.bio,
    this.onboarded = false,
    this.isBlocked = false,
    this.isAdmin = false,
    this.settings = const StudentSettings(),
  });

  final String id;
  final String fullName;
  final String? phone;
  final String? email;
  final String? avatarUrl;
  final String? bio;
  final bool onboarded;
  final bool isBlocked;
  final bool isAdmin;
  final StudentSettings settings;

  /// Name to show; falls back to the part of the email before @.
  String get displayName => fullName.trim().isNotEmpty ? fullName : (email?.split('@').first ?? 'Student');

  String get firstName => fullName.trim().split(RegExp(r'\s+')).first;

  String get initials {
    final parts = fullName.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    return parts.take(2).map((p) => p[0].toUpperCase()).join();
  }

  factory Profile.fromMap(Map<String, dynamic> m) => Profile(
        id: m['id'] as String,
        fullName: (m['full_name'] as String?) ?? '',
        phone: m['phone'] as String?,
        email: m['email'] as String?,
        avatarUrl: m['avatar_url'] as String?,
        bio: m['bio'] as String?,
        onboarded: (m['onboarded'] as bool?) ?? false,
        isBlocked: (m['is_blocked'] as bool?) ?? false,
        isAdmin: (m['is_admin'] as bool?) ?? false,
        settings: StudentSettings.fromMap(m['settings'] is Map ? Map<String, dynamic>.from(m['settings'] as Map) : null),
      );
}
