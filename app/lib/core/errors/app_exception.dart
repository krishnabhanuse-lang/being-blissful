import 'package:supabase_flutter/supabase_flutter.dart';

/// User-facing error with a friendly message.
class AppException implements Exception {
  const AppException(this.message);
  final String message;

  factory AppException.from(Object error) {
    if (error is AppException) return error;
    if (error is AuthException) {
      final m = error.message.toLowerCase();
      if (m.contains('invalid login credentials')) {
        return const AppException('Incorrect email or password.');
      }
      if (m.contains('email not confirmed')) {
        return const AppException('Please confirm your email first. Open the link we emailed you, then sign in.');
      }
      if (m.contains('already registered') || m.contains('already been registered')) {
        return const AppException('An account with this email already exists. Sign in instead.');
      }
      if (m.contains('same') && m.contains('password')) {
        return const AppException('Choose a password different from your old one.');
      }
      if (m.contains('expired') || m.contains('invalid')) {
        return const AppException('That link is invalid or has expired. Please try again.');
      }
      if (m.contains('rate') || error.statusCode == '429') {
        return const AppException('Too many attempts. Please wait a minute and try again.');
      }
      return AppException(error.message);
    }
    if (error is PostgrestException) return AppException(error.message);
    if (error is StorageException) return AppException('Upload failed: ${error.message}');
    return const AppException('Something went wrong. Please check your connection and try again.');
  }

  @override
  String toString() => message;
}
