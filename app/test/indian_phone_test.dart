import 'package:being_blissful/features/auth/domain/indian_phone.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('accepts common Indian formats', () {
    for (final s in ['9876543210', '+91 98765 43210', '919876543210', '09876543210', '98765-43210']) {
      expect(IndianPhone.toE164(s), '+919876543210', reason: s);
    }
  });
  test('rejects invalid numbers', () {
    for (final s in ['', '12345', '5876543210', '98765432101', '+1 202 555 0100']) {
      expect(IndianPhone.isValid(s), isFalse, reason: s);
    }
    expect(IndianPhone.validate(''), isNotNull);
    expect(IndianPhone.validate('9876543210'), isNull);
  });
  test('pretty format', () => expect(IndianPhone.pretty('+919876543210'), '+91 98765 43210'));
}
