import 'package:flutter/services.dart';

/// Normalizes any KZ phone input ("+7 (777) 123-45-67", "8777...", "777...")
/// to `+77771234567`, matching the web app's normalizePhone().
String normalizePhone(String raw) {
  final digits = raw.replaceAll(RegExp(r'\D'), '');
  final national = digits.length > 10
      ? digits.substring(digits.length - 10)
      : digits;
  return '+7$national';
}

bool isValidKzPhone(String raw) {
  final digits = raw.replaceAll(RegExp(r'\D'), '');
  return digits.length == 11 || digits.length == 10;
}

/// Formats input as `+7 (777) 123-45-67` while typing.
class KzPhoneInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    var digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    final hasPrefix = newValue.text.trimLeft().startsWith('+7');
    if (hasPrefix ||
        (digits.length == 11 &&
            (digits.startsWith('7') || digits.startsWith('8')))) {
      digits = digits.substring(1);
    }
    if (digits.length > 10) digits = digits.substring(0, 10);
    final b = StringBuffer();
    if (digits.isNotEmpty) b.write('+7 ');
    for (var i = 0; i < digits.length; i++) {
      if (i == 0) b.write('(');
      if (i == 3) b.write(') ');
      if (i == 6 || i == 8) b.write('-');
      b.write(digits[i]);
    }
    final text = b.toString();
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}
