import 'package:flutter_test/flutter_test.dart';
import 'package:taptamaq/core/utils/phone.dart';

String fmt(String input) => KzPhoneInputFormatter()
    .formatEditUpdate(TextEditingValue.empty, TextEditingValue(text: input))
    .text;

void main() {
  test('normalizePhone matches the web app', () {
    expect(normalizePhone('+7 (777) 123-45-67'), '+77771234567');
    expect(normalizePhone('8 777 123 45 67'), '+77771234567');
    expect(normalizePhone('7771234567'), '+77771234567');
  });

  test('formatter masks input', () {
    expect(fmt('7'), '+7 (7');
    expect(fmt('7771234567'), '+7 (777) 123-45-67');
    expect(fmt('87771234567'), '+7 (777) 123-45-67');
    expect(fmt('+7 (777) 123-45-67'), '+7 (777) 123-45-67');
    expect(fmt(''), '');
  });

  test('isValidKzPhone', () {
    expect(isValidKzPhone('+7 (777) 123-45-67'), isTrue);
    expect(isValidKzPhone('+7 (777) 123'), isFalse);
  });
}
