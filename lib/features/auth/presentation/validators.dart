import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/utils/phone.dart';

String? requiredValidator(BuildContext context, String? v) =>
    (v == null || v.trim().isEmpty) ? context.t('l_Required_field') : null;

String? phoneValidator(BuildContext context, String? v) {
  if (v == null || v.trim().isEmpty) return context.t('l_Required_field');
  return isValidKzPhone(v) ? null : context.t('l_Invalid_phone');
}

String? passwordValidator(BuildContext context, String? v) {
  if (v == null || v.isEmpty) return context.t('l_Required_field');
  return v.length < 6 ? context.t('l_Password_too_short') : null;
}
