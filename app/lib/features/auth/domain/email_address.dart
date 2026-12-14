/// Email / password validation and normalisation for sign-in and sign-up.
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
}

abstract final class Password {
  static const minLength = 8;

  /// Sign-in: any non-empty password (the server decides).
  static String? validateExisting(String? input) =>
      (input ?? '').isEmpty ? 'Enter your password' : null;

  /// Sign-up / new password.
  static String? validateNew(String? input) {
    final v = input ?? '';
    if (v.isEmpty) return 'Choose a password';
    if (v.length < minLength) return 'Use at least $minLength characters';
    if (!RegExp(r'[A-Za-z]').hasMatch(v) || !RegExp(r'\d').hasMatch(v)) {
      return 'Use both letters and numbers';
    }
    return null;
  }
}
