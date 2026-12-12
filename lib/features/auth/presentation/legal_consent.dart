import 'package:flutter/gestures.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../legal/legal_screen.dart';

/// Checkbox row whose text contains tappable links to legal documents.
/// The whole row is a 48dp+ tap target (the web version used an 11px label).
class ConsentCheckbox extends StatelessWidget {
  const ConsentCheckbox({
    super.key,
    required this.value,
    required this.onChanged,
    required this.spans,
  });

  final bool value;
  final ValueChanged<bool> onChanged;
  final List<InlineSpan> spans;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 32,
              height: 32,
              child: Checkbox(
                value: value,
                onChanged: (v) => onChanged(v ?? false),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text.rich(
                  TextSpan(children: spans),
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.body,
                    height: 1.35,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

TextSpan legalLink(BuildContext context, String label, LegalDoc doc) {
  return TextSpan(
    text: label,
    style: const TextStyle(
      color: AppColors.primaryText,
      fontWeight: FontWeight.w700,
      decoration: TextDecoration.underline,
    ),
    recognizer: TapGestureRecognizer()
      ..onTap = () => context.push('/legal/${doc.name}'),
  );
}

/// "I accept the privacy policy and terms of use."
List<InlineSpan> privacyAndTermsSpans(BuildContext context) => [
  TextSpan(text: context.t('l_Login_legal_prefix')),
  legalLink(context, context.t('l_Login_legal_privacy_link'), LegalDoc.privacy),
  TextSpan(text: context.t('l_Login_legal_and')),
  legalLink(context, context.t('l_Login_legal_terms_link'), LegalDoc.terms),
  TextSpan(text: context.t('l_Login_legal_suffix')),
];
