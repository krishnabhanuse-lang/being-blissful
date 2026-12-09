/// Email validation / normalisation for login and registration.
abstract final class EmailAddress {
  static final _re = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]{2,}$');

  static String normalize(String input) => input.trim().toLowerCase();

  static bool isValid(String input) => _re.hasMatch(normalize(input));

  /// Form validator: null when valid.
  static String? validate(String? input) {
    final v = normalize(input ?? '');
    if (v.isEmpty) return 'Enter your email address';
    return isValid(v) ? null : 'Enter a valid email address';
  }

  /// Email OTP codes are 6–10 digits depending on the Supabase setting (default 6).
  static bool isValidCode(String code) => RegExp(r'^\d{6,10}$').hasMatch(code);
}
