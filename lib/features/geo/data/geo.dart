import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/api/api_client.dart';
import '../../../core/i18n/i18n.dart';
import '../../../core/providers.dart';
import '../../../core/utils/json.dart';

/// Almaty center, same default as the backend geo module.
const almatyCenter = LatLng(43.238949, 76.889709);

class GeoAddress {
  const GeoAddress({
    required this.lat,
    required this.lng,
    required this.displayName,
    this.street,
    this.houseNumber,
    this.district,
    this.city,
    this.precise = true,
  });

  final double lat;
  final double lng;
  final String displayName;
  final String? street;
  final String? houseNumber;
  final String? district;
  final String? city;

  /// False when only the street was found: the user must confirm the point
  /// on the map.
  final bool precise;

  LatLng get point => LatLng(lat, lng);

  /// "улица Абая 150" without district/city noise.
  String get shortLine {
    if (street != null) {
      return houseNumber != null ? '$street $houseNumber' : street!;
    }
    return displayName.split(',').first.trim();
  }

  factory GeoAddress.fromJson(Map<String, dynamic> j) => GeoAddress(
    lat: asDouble(j['lat']),
    lng: asDouble(j['lng']),
    displayName: asString(j['displayName']),
    street: asStringOrNull(j['street']),
    houseNumber: asStringOrNull(j['houseNumber']),
    district: asStringOrNull(j['district']),
    city: asStringOrNull(j['city']),
    precise: asBool(j['precise'], true),
  );

  GeoAddress copyWith({double? lat, double? lng}) => GeoAddress(
    lat: lat ?? this.lat,
    lng: lng ?? this.lng,
    displayName: displayName,
    street: street,
    houseNumber: houseNumber,
    district: district,
    city: city,
    precise: true,
  );
}

/// Backend address search (Geoapify + Photon behind `/geo`, see
/// tap-tamak/docs/geo-api.md). The app never calls a geocoder directly.
class GeoRepository {
  GeoRepository(this._api, this._lang);
  final ApiClient _api;
  final String Function() _lang;

  Future<List<GeoAddress>> search(
    String q, {
    LatLng? near,
    int limit = 8,
  }) async {
    final data = await _api.get<Object?>(
      '/geo/search',
      query: {
        'q': q.trim(),
        'lang': _lang(),
        'limit': limit,
        if (near != null) 'lat': near.latitude,
        if (near != null) 'lng': near.longitude,
      },
    );
    return asMapList(data).map(GeoAddress.fromJson).toList();
  }

  Future<GeoAddress?> reverse(LatLng p) async {
    final data = await _api.get<Object?>(
      '/geo/reverse',
      query: {'lat': p.latitude, 'lng': p.longitude, 'lang': _lang()},
    );
    return data is Map ? GeoAddress.fromJson(asMap(data)) : null;
  }
}

final geoRepositoryProvider = Provider(
  (ref) => GeoRepository(
    ref.watch(apiClientProvider),
    () => ref.read(localeProvider).languageCode,
  ),
);

/// Current device position, or null when permission is denied / GPS is off.
Future<LatLng?> currentPosition() async {
  try {
    if (!await Geolocator.isLocationServiceEnabled()) return null;
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.denied ||
        perm == LocationPermission.deniedForever) {
      return null;
    }
    final pos = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.medium,
        timeLimit: Duration(seconds: 10),
      ),
    );
    return LatLng(pos.latitude, pos.longitude);
  } catch (_) {
    return null;
  }
}

/// Cached user location for distance labels; null until resolved.
final userLocationProvider = FutureProvider<LatLng?>(
  (ref) => currentPosition(),
);

double distanceKm(LatLng a, LatLng b) {
  const r = 6371.0;
  double rad(double d) => d * math.pi / 180;
  final dLat = rad(b.latitude - a.latitude);
  final dLng = rad(b.longitude - a.longitude);
  final h =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(rad(a.latitude)) *
          math.cos(rad(b.latitude)) *
          math.pow(math.sin(dLng / 2), 2);
  return 2 * r * math.asin(math.sqrt(h));
}
