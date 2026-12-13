import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/common.dart';
import '../../geo/data/geo.dart';
import '../data/cook_models.dart';
import 'nearby.dart';

import 'package:latlong2/latlong.dart';

String? distanceLabel(BuildContext context, CookSummary cook, LatLng? me) {
  if (me == null || !cook.hasCoords) return null;
  final km = distanceKm(me, LatLng(cook.latitude!, cook.longitude!));
  if (km < 1) {
    return context.t('l_Meters_from_you', {'meters': (km * 1000).round()});
  }
  return context.t('l_Km_from_you', {
    'km': km.toStringAsFixed(1).replaceAll('.', ','),
  });
}

/// Figma "Популярные повара" tile: photo on top with the online chip, the
/// name, dishes and distance, and an orange "Dishes" pill. Built for a
/// two-column grid. Rating is left out on purpose.
class CookCard extends ConsumerWidget {
  const CookCard({super.key, required this.cook, this.compact = false});
  final CookSummary cook;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(userLocationProvider).value;
    final distance = distanceLabel(context, cook, me);
    final tooFar = cookTooFar(cook, me);
    final meta = [
      if (cook.countDishes > 0)
        context.t('l_Cook_dishes_count', {'count': cook.countDishes}),
      ?distance,
    ].join(' • ');
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.card),
        boxShadow: AppShadows.card,
      ),
      child: Material(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(AppRadius.card),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => context.push('/cooks/${cook.id}'),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        NetImage(cook.coverUrl, icon: Icons.person_rounded),
                        Positioned(
                          left: 8,
                          top: 8,
                          child: _AvailabilityChip(available: cook.isAvailable),
                        ),
                        if (tooFar)
                          const Positioned(
                            left: 8,
                            bottom: 8,
                            child: TooFarChip(),
                          ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
                  child: Text(
                    cook.businessName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: AppColors.heading,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 3, 4, 0),
                  child: Text(
                    meta.isEmpty ? ' ' : meta,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      height: 1.3,
                      color: AppColors.subtle,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                  child: Text(
                    context.t('l_Dishes'),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AvailabilityChip extends StatelessWidget {
  const _AvailabilityChip({required this.available});
  final bool available;

  @override
  Widget build(BuildContext context) {
    final color = available ? AppColors.success : AppColors.subtle;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: AppShadows.card,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.circle, size: 8, color: color),
          const SizedBox(width: 6),
          Text(
            context.t(available ? 'l_Online' : 'l_Offline'),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

/// Amber "Farther than 2 km" chip on a cook that cannot take the client's
/// order: the menu can still be opened, but not ordered from.
class TooFarChip extends StatelessWidget {
  const TooFarChip({super.key});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      boxShadow: AppShadows.card,
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(
          Icons.warning_amber_rounded,
          size: 14,
          color: AppColors.warning,
        ),
        const SizedBox(width: 4),
        Text(
          context.t('l_Cook_far_badge', {'km': maxCookDistanceLabel}),
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: AppColors.heading,
          ),
        ),
      ],
    ),
  );
}
