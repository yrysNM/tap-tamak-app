import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/config/env.dart';
import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_widgets.dart';
import 'auth_scaffold.dart';

/// The backend has no password-reset endpoint yet (the web form posted to a
/// route that does not exist), so this screen routes people to support
/// instead of pretending to send a link. Swap in a real form once
/// `POST /auth/forgot-password` exists.
class ForgotPasswordScreen extends StatelessWidget {
  const ForgotPasswordScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final digits = Env.supportPhone.replaceAll(RegExp(r'\D'), '');
    return AuthScaffold(
      showBack: true,
      title: context.t('l_Reset_password'),
      child: SurfaceCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(
              Icons.support_agent_rounded,
              size: 48,
              color: AppColors.primary,
            ),
            const SizedBox(height: 12),
            Text(
              context.t('l_Forgot_password_support_hint'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 15, height: 1.4),
            ),
            const SizedBox(height: 20),
            PrimaryButton(
              icon: Icons.phone_rounded,
              label: context.t('l_Call_support'),
              onPressed: () => launchUrl(Uri.parse('tel:+$digits')),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              icon: const Icon(Icons.chat_rounded),
              label: Text(context.t('l_Write_whatsapp')),
              onPressed: () => launchUrl(
                Uri.parse('https://wa.me/$digits'),
                mode: LaunchMode.externalApplication,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
