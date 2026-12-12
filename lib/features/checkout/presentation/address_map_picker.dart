import 'dart:async';

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../geo/data/delivery_zone.dart';
import '../../geo/data/geo.dart';
import '../../geo/presentation/app_map.dart';

export '../../geo/data/delivery_zone.dart' show inDeliveryZone;

/// Full-screen map with a fixed center pin. The user drags the map under the
/// pin; the address under it is looked up via `/geo/reverse`.
/// Pops with the confirmed [GeoAddress].
class AddressMapPicker extends ConsumerStatefulWidget {
  const AddressMapPicker({
    super.key,
    this.initial,
    this.checkZone = true,
    this.title,
  });
  final LatLng? initial;

  /// Customers must be inside the delivery zone; cooks can be anywhere.
  final bool checkZone;
  final String? title;

  @override
  ConsumerState<AddressMapPicker> createState() => _AddressMapPickerState();
}

class _AddressMapPickerState extends ConsumerState<AddressMapPicker> {
  final _map = MapController();

  /// Customers start between the two delivery districts; cooks at the city
  /// center.
  late LatLng _center =
      widget.initial ??
      (widget.checkZone ? const LatLng(43.215, 76.88) : almatyCenter);
  GeoAddress? _address;
  bool _loading = false;
  bool _failed = false;
  Timer? _debounce;
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _lookup());
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _onMoved(MapCamera camera) {
    _center = camera.center;
    _debounce?.cancel();
    setState(() {
      _loading = true;
      _address = null;
    });
    _debounce = Timer(const Duration(milliseconds: 500), _lookup);
  }

  Future<void> _lookup() async {
    final id = ++_requestId;
    final point = _center;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final a = await ref.read(geoRepositoryProvider).reverse(point);
      if (!mounted || id != _requestId) return;
      setState(() {
        _address = a?.copyWith(lat: point.latitude, lng: point.longitude);
        _loading = false;
      });
    } catch (_) {
      if (!mounted || id != _requestId) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  Future<void> _locate() async {
    final me = await currentPosition();
    if (me == null) {
      if (mounted) showAppSnack(context, 'l_Location_unavailable', error: true);
      return;
    }
    _map.move(me, 17);
    _onMoved(_map.camera);
  }

  void _confirm() {
    final p = _center;
    // When the geocoder is down, still let people order with a coordinate label.
    final result =
        _address ??
        GeoAddress(
          lat: p.latitude,
          lng: p.longitude,
          displayName:
              '${p.latitude.toStringAsFixed(5)}, ${p.longitude.toStringAsFixed(5)}',
        );
    Navigator.pop(context, result);
  }

  @override
  Widget build(BuildContext context) {
    final inZone = !widget.checkZone || inDeliveryZone(_center);
    return Scaffold(
      appBar: AppBar(title: Text(widget.title ?? context.t('l_Pick_on_map'))),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _map,
            options: MapOptions(
              initialCenter: _center,
              initialZoom: widget.initial != null
                  ? 17
                  : (widget.checkZone ? 12.5 : 14),
              backgroundColor: mapLandColor,
              // The base layer draws up to mapMaxZoom; past it the map goes
              // blank, so pinch zoom stops there too.
              maxZoom: mapMaxZoom,
              onPositionChanged: (camera, hasGesture) {
                if (hasGesture) _onMoved(camera);
              },
            ),
            children: [
              const AppTileLayer(),
              // The districts we deliver to.
              if (widget.checkZone)
                PolygonLayer(
                  polygons: [
                    for (final d in deliveryDistricts)
                      Polygon(
                        points: d.boundary,
                        color: AppColors.primary.withValues(alpha: 0.08),
                        borderColor: AppColors.primary.withValues(alpha: 0.6),
                        borderStrokeWidth: 2,
                      ),
                  ],
                ),
              const MapAttribution(alignment: Alignment.topRight),
            ],
          ),
          // Fixed pin: its tip sits exactly on the map center.
          const IgnorePointer(
            child: Center(
              child: Padding(
                padding: EdgeInsets.only(bottom: 44),
                child: Icon(
                  Icons.location_on,
                  size: 48,
                  color: AppColors.primary,
                ),
              ),
            ),
          ),
          Positioned(
            right: 16,
            bottom: 200,
            child: FloatingActionButton.small(
              heroTag: 'picker-locate',
              backgroundColor: Colors.white,
              foregroundColor: AppColors.heading,
              tooltip: context.t('l_My_location'),
              onPressed: _locate,
              child: const Icon(Icons.my_location_rounded),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Material(
              elevation: 8,
              color: Colors.white,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(24),
              ),
              child: SafeArea(
                top: false,
                minimum: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      context.t('l_Move_map_hint'),
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.subtle,
                      ),
                    ),
                    const SizedBox(height: 6),
                    SizedBox(
                      height: 44,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: _loading
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(
                                _address?.displayName ??
                                    context.t(
                                      _failed
                                          ? 'l_Address_geocode_failed'
                                          : 'l_Address_geocode_not_found',
                                    ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                      ),
                    ),
                    if (!inZone) ...[
                      const SizedBox(height: 8),
                      ErrorBanner(context.t('l_Address_outside_delivery_zone')),
                    ],
                    const SizedBox(height: 12),
                    PrimaryButton(
                      label: context.t('l_Confirm_address'),
                      onPressed: (!inZone || _loading) ? null : _confirm,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
