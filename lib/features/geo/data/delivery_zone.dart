import 'package:latlong2/latlong.dart';

import 'delivery_districts_data.dart';
import 'geo.dart';

/// A client sees, and can order from, only cooks this close to them.
const maxCookDistanceKm = 2.0;

/// Test accounts (user ids) that may order from a cook at any distance; the
/// district rule still applies. The server lists the same ids in
/// DISTANCE_EXEMPT_USER_IDS.
const distanceExemptUserIds = {'42dc7cb0-93cf-4f09-9989-917c7999f726'};

bool isDistanceExempt(String? userId) => distanceExemptUserIds.contains(userId);

/// A city district we deliver to.
class DeliveryDistrict {
  const DeliveryDistrict({
    required this.id,
    required this.nameKey,
    required this.boundary,
  });

  final String id;

  /// i18n key of the district name.
  final String nameKey;

  /// Administrative boundary, a closed ring of points.
  final List<LatLng> boundary;

  bool contains(LatLng p) => _inside(p, boundary);
}

/// Districts we deliver to. To serve one more district, add its boundary to
/// delivery_districts_data.dart and list it here.
const deliveryDistricts = [
  DeliveryDistrict(
    id: 'auezov',
    nameKey: 'l_District_auezov',
    boundary: auezovBoundary,
  ),
  DeliveryDistrict(
    id: 'bostandyk',
    nameKey: 'l_District_bostandyk',
    boundary: bostandykBoundary,
  ),
];

/// The delivery district that contains [p], or null outside all of them.
///
/// Decided by the point itself, not by the geocoder's `district` text, which
/// is often empty or names a neighbourhood ("Микрорайоны") instead.
DeliveryDistrict? deliveryDistrictAt(LatLng p) {
  for (final d in deliveryDistricts) {
    if (d.contains(p)) return d;
  }
  return null;
}

bool inDeliveryZone(LatLng p) => deliveryDistrictAt(p) != null;

/// Whether a cook at [cook] is close enough to [client] to order from.
bool withinCookReach(LatLng client, LatLng cook) =>
    distanceKm(client, cook) <= maxCookDistanceKm;

/// Ray casting; the districts are small enough to treat lat/lng as planar.
bool _inside(LatLng p, List<LatLng> ring) {
  var inside = false;
  for (var i = 0, j = ring.length - 1; i < ring.length; j = i++) {
    final a = ring[i], b = ring[j];
    if ((a.latitude > p.latitude) != (b.latitude > p.latitude) &&
        p.longitude <
            (b.longitude - a.longitude) *
                    (p.latitude - a.latitude) /
                    (b.latitude - a.latitude) +
                a.longitude) {
      inside = !inside;
    }
  }
  return inside;
}
