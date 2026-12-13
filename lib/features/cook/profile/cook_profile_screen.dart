import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/i18n/i18n.dart';
import '../../../core/utils/pickers.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../profile/profile_screen.dart';
import '../dashboard/schedule_sheet.dart';
import '../data/cook_api.dart';

class CookProfileScreen extends ConsumerWidget {
  const CookProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final info = ref.watch(cookInfoProvider).value;
    final schedule = ref.watch(cookScheduleProvider).value;
    return ProfileScreen(
      avatarImage: info?.image,
      onAvatarTap: () => _changePhoto(context, ref),
      extra: [
        const SizedBox(height: 16),
        SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Info(context.t('l_Total_dishes'), '${info?.countDishes ?? '—'}'),
              _Info(
                context.t('l_Avg_cook_time'),
                info == null
                    ? '—'
                    : '${info.avgCookingTime.round()} ${context.t('l_Minutes_short')}',
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.schedule_rounded),
                title: Text(context.t('l_Working_hours')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => showScheduleSheet(context, schedule),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _changePhoto(BuildContext context, WidgetRef ref) async {
    final camera = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: Text(context.t('l_Take_photo')),
              onTap: () => Navigator.pop(ctx, true),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(context.t('l_Gallery')),
              onTap: () => Navigator.pop(ctx, false),
            ),
          ],
        ),
      ),
    );
    if (camera == null) return;
    final p = await pickImage(camera: camera);
    if (p == null) return;
    try {
      await ref.read(cookApiProvider).uploadProfileImage(p);
      ref.invalidate(cookInfoProvider);
      if (context.mounted) showAppSnack(context, 'l_Photo_updated');
    } on ApiException catch (e) {
      if (context.mounted) showAppSnack(context, e.message, error: true);
    }
  }
}

class _Info extends StatelessWidget {
  const _Info(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Expanded(child: Text(label, style: const TextStyle(fontSize: 15))),
        Text(
          value,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
      ],
    ),
  );
}
