import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../geo/data/delivery_zone.dart';
import '../../geo/data/geo.dart';
import '../data/cook_models.dart';

/// Whether [cook] is known to be farther than [maxCookDistanceKm] from
/// [me]. All cooks are listed, but orders go only to cooks within reach.
/// Without a location or cook coordinates nothing is known: the checkout and
/// the server still check the delivery address.
bool cookTooFar(CookSummary cook, LatLng? me) =>
    me != null && cook.hasCoords && !withinCookReach(me, cook.point);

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
