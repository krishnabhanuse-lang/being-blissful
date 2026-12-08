/// Validation and formatting for Indian mobile numbers (+91).
abstract final class IndianPhone {
  static final _mobile = RegExp(r'^[6-9]\d{9}$');

  /// Strips spaces, dashes, a leading 0, +91 or 91 and returns the 10 digits.
  static String digitsOnly(String input) {
    var d = input.replaceAll(RegExp(r'\D'), '');
    if (d.length == 12 && d.startsWith('91')) d = d.substring(2);
    if (d.length == 11 && d.startsWith('0')) d = d.substring(1);
    return d;
  }

  static bool isValid(String input) => _mobile.hasMatch(digitsOnly(input));

  /// E.164 form used by Supabase Auth, e.g. +919876543210.
  static String toE164(String input) {
    final d = digitsOnly(input);
    if (!_mobile.hasMatch(d)) throw const FormatException('Invalid Indian mobile number');
    return '+91$d';
  }

  /// Form validator for text fields.
  static String? validate(String? input) {
    if (input == null || input.trim().isEmpty) return 'Enter your mobile number';
    if (!isValid(input)) return 'Enter a valid 10-digit Indian mobile number';
    return null;
  }

  /// "+91 98765 43210"
  static String pretty(String e164) {
    final d = digitsOnly(e164);
    if (d.length != 10) return e164;
    return '+91 ${d.substring(0, 5)} ${d.substring(5)}';
  }
}
