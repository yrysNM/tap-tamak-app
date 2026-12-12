import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/widgets/common.dart';
import '../../geo/data/delivery_zone.dart';
import '../../geo/data/geo.dart';
import '../data/cook_models.dart';

/// Cooks with coordinates within [maxCookDistanceKm] of [me].
List<CookSummary> nearbyCooks(List<CookSummary> cooks, LatLng me) => [
  for (final c in cooks)
    if (c.hasCoords && withinCookReach(me, c.point)) c,
];

String get maxCookDistanceLabel => maxCookDistanceKm.toStringAsFixed(0);

/// Asks for the location again. When the system will not show the prompt
/// any more (GPS off, or access denied for good), opens the right settings.
Future<void> retryLocation(WidgetRef ref) async {
  try {
    if (!await Geolocator.isLocationServiceEnabled()) {
      await Geolocator.openLocationSettings();
    } else if (await Geolocator.checkPermission() ==
        LocationPermission.deniedForever) {
      await Geolocator.openAppSettings();
    }
  } catch (_) {
    // Settings could not be opened; the retry below still runs.
  }
  ref.invalidate(userLocationProvider);
}

/// Shown instead of the cooks when the phone's location is unknown.
class LocationNeeded extends ConsumerWidget {
  const LocationNeeded({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => EmptyState(
    icon: Icons.location_off_outlined,
    title: context.t('l_Location_needed_title'),
    subtitle: context.t('l_Location_needed_text', {'km': maxCookDistanceLabel}),
    actionLabel: context.t('l_Enable_location'),
    onAction: () => retryLocation(ref),
  );
}

/// Shown when nobody cooks within [maxCookDistanceKm] of the client.
class NoCooksNearby extends StatelessWidget {
  const NoCooksNearby({super.key});

  @override
  Widget build(BuildContext context) => EmptyState(
    icon: Icons.near_me_disabled_outlined,
    title: context.t('l_No_cooks_nearby'),
    subtitle: context.t('l_No_cooks_nearby_hint', {'km': maxCookDistanceLabel}),
  );
}
