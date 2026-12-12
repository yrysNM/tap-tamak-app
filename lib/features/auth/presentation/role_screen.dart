import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import 'auth_scaffold.dart';

/// Role choice. One tap goes straight to the form (the web version needed a
/// selection tap plus a separate "Continue" tap).
class RoleScreen extends StatelessWidget {
  const RoleScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      eyebrow: 'TapTamaq',
      title: context.t('l_Choose_role_title'),
      subtitle: context.t('l_Role_intro'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _RoleCard(
            color: AppColors.section,
            icon: Icons.restaurant_menu_rounded,
            badge: context.t('l_Order_food'),
            title: context.t('l_Client'),
            description: context.t('l_Client_desc'),
            onTap: () => context.push('/register?role=user'),
          ),
          const SizedBox(height: 14),
          _RoleCard(
            color: AppColors.primary,
            icon: Icons.soup_kitchen_rounded,
            badge: context.t('l_Cook_food'),
            title: context.t('l_Cook'),
            description: context.t('l_Cook_desc'),
            onTap: () => context.push('/register?role=cook'),
          ),
          const SizedBox(height: 20),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                context.t('l_Already_have_account'),
                style: const TextStyle(fontSize: 15),
              ),
              TextButton(
                onPressed: () => context.go('/login'),
                child: Text(context.t('l_Sign_in')),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RoleCard extends StatelessWidget {
  const _RoleCard({
    required this.color,
    required this.icon,
    required this.badge,
    required this.title,
    required this.description,
    required this.onTap,
  });

  final Color color;
  final IconData icon;
  final String badge;
  final String title;
  final String description;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '$title. $description',
      child: Material(
        color: color,
        borderRadius: BorderRadius.circular(AppRadius.card),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Icon(icon, color: Colors.white, size: 30),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        badge.toUpperCase(),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.4,
                          color: Colors.white.withValues(alpha: 0.85),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        description,
                        style: const TextStyle(
                          fontSize: 14,
                          height: 1.3,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: Colors.white,
                  size: 28,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
