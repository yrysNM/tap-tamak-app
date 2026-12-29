import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/app_colors.dart';
import '../auth/application/auth_controller.dart';

/// Lets a cook move between their kitchen and the customer side of the app.
/// The router reacts to the change and opens the right home screen.
/// Shows nothing for people who are not cooks.
class ModeSwitchTile extends ConsumerWidget {
  const ModeSwitchTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    if (!auth.isCook) return const SizedBox.shrink();
    final toClient = auth.actsAsCook;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Material(
        color: AppColors.primaryLight,
        borderRadius: BorderRadius.circular(AppRadius.card),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          leading: Icon(
            toClient ? Icons.shopping_bag_rounded : Icons.soup_kitchen_rounded,
            color: AppColors.primary,
          ),
          title: Text(
            context.t(toClient ? 'l_Switch_to_client' : 'l_Switch_to_cook'),
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: AppColors.heading,
            ),
          ),
          subtitle: Text(
            context.t(
              toClient ? 'l_Switch_to_client_hint' : 'l_Switch_to_cook_hint',
            ),
            style: const TextStyle(fontSize: 13, color: AppColors.body),
          ),
          trailing: const Icon(Icons.chevron_right, color: AppColors.primary),
          onTap: () => ref
              .read(authControllerProvider.notifier)
              .setClientMode(toClient),
        ),
      ),
    );
  }
}
