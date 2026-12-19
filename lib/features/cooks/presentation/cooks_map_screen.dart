import 'dart:math' as math;

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/common.dart';
import '../../basket/presentation/basket_button.dart';
import '../../geo/data/delivery_zone.dart';
import '../../geo/data/geo.dart';
import '../../geo/presentation/app_map.dart';
import '../data/cook_models.dart';
import '../data/cooks_repository.dart';
import 'cook_card.dart';
import 'nearby.dart';

/// Height of the swipeable cook cards along the bottom of the map.
const _cardsHeight = 112.0;

/// Zoom at which the whole maxCookDistanceKm circle around the client fits.
const _nearbyZoom = 13.0;

class CooksMapScreen extends ConsumerStatefulWidget {
  const CooksMapScreen({super.key});

  @override
  ConsumerState<CooksMapScreen> createState() => _CooksMapScreenState();
}

class _CooksMapScreenState extends ConsumerState<CooksMapScreen> {
  final _map = MapController();
  final _pages = PageController(viewportFraction: 0.9);
  String? _selectedId;
  bool _locating = false;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  Future<void> _locate() async {
    setState(() => _locating = true);
    final me = await ref.refresh(userLocationProvider.future);
    if (!mounted) return;
    setState(() => _locating = false);
    if (me != null) {
      _map.move(me, _nearbyZoom);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.t('l_Location_unavailable'))),
      );
    }
  }

  /// Every cook with a location: online first, then the nearest. Cooks too
  /// far to order from are shown too, with a warning on their card.
  List<CookSummary> _sorted(List<CookSummary> cooks, LatLng? me) {
    final list = cooks.where((c) => c.hasCoords).toList();
    list.sort((a, b) {
      if (a.isAvailable != b.isAvailable) return a.isAvailable ? -1 : 1;
      if (me == null) return 0;
      return distanceKm(me, a.point).compareTo(distanceKm(me, b.point));
    });
    return list;
  }

  /// Centres the map on [cook], a little above the middle so the pin is not
  /// hidden behind the cards.
  void _focus(CookSummary cook) {
    final zoom = math.max(_map.camera.zoom, 14.0);
    _map.move(cook.point, zoom, offset: const Offset(0, -_cardsHeight / 2));
  }

  void _selectFromPin(List<CookSummary> cooks, CookSummary cook) {
    setState(() => _selectedId = cook.id);
    final index = cooks.indexWhere((c) => c.id == cook.id);
    if (index >= 0 && _pages.hasClients) {
      _pages.animateToPage(
        index,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final cooks = ref.watch(cooksProvider);
    final location = ref.watch(userLocationProvider);
    final me = location.value;
    // The map opens before the location is known: go there once it is.
    ref.listen(userLocationProvider, (prev, next) {
      final at = next.value;
      if (at != null && prev?.value == null) {
        try {
          _map.move(at, _nearbyZoom);
        } catch (_) {
          // Map not laid out yet; it starts at the location anyway.
        }
      }
    });
    final onMap = _sorted(cooks.value ?? const [], me);
    final selectedId = onMap.any((c) => c.id == _selectedId)
        ? _selectedId
        : null;
    final online = onMap.where((c) => c.isAvailable).length;
    final bottomInset = onMap.isEmpty ? 0.0 : _cardsHeight + 24;

    return Scaffold(
      appBar: AppBar(
        title: Text(context.t('l_Cooks_map_title')),
        actions: const [BasketButton(), SizedBox(width: 4)],
      ),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _map,
            options: MapOptions(
              initialCenter: me ?? almatyCenter,
              initialZoom: _nearbyZoom,
              backgroundColor: mapLandColor,
              // The base layer draws up to mapMaxZoom; past it the map goes
              // blank, so pinch zoom stops there too.
              maxZoom: mapMaxZoom,
              onTap: (_, _) => setState(() => _selectedId = null),
            ),
            children: [
              const AppTileLayer(),
              // The area cooks can be ordered from.
              if (me != null)
                CircleLayer(
                  circles: [
                    CircleMarker(
                      point: me,
                      radius: maxCookDistanceKm * 1000,
                      useRadiusInMeter: true,
                      color: AppColors.primary.withValues(alpha: 0.05),
                      borderColor: AppColors.primary.withValues(alpha: 0.45),
                      borderStrokeWidth: 1.5,
                    ),
                  ],
                ),
              MarkerLayer(
                markers: [
                  if (me != null)
                    Marker(
                      point: me,
                      width: 22,
                      height: 22,
                      child: const UserLocationDot(),
                    ),
                  // The selected pin is drawn last so it stays on top.
                  for (final c in [
                    ...onMap.where((c) => c.id != selectedId),
                    ...onMap.where((c) => c.id == selectedId),
                  ])
                    Marker(
                      point: c.point,
                      width: 160,
                      height: 92,
                      // The tip of the pin sits on the cook's location.
                      alignment: Alignment.topCenter,
                      child: _CookPin(
                        cook: c,
                        selected: selectedId == c.id,
                        onTap: () => _selectFromPin(onMap, c),
                      ),
                    ),
                ],
              ),
              const MapAttribution(alignment: Alignment.topRight),
            ],
          ),
          if (cooks.isLoading && !cooks.hasValue)
            const Center(child: CircularProgressIndicator()),
          if (cooks.hasError && !cooks.hasValue)
            Center(
              child: Card(
                child: ErrorState(
                  error: cooks.error!,
                  onRetry: () => ref.invalidate(cooksProvider),
                ),
              ),
            ),
          if (me == null && location.isLoading)
            const Center(child: CircularProgressIndicator()),
          if (onMap.isNotEmpty)
            Positioned(
              left: 12,
              top: 12,
              child: _CountChip(total: onMap.length, online: online),
            ),
          Positioned(
            right: 12,
            top: 0,
            bottom: bottomInset,
            child: Center(
              child: MapControls(
                controller: _map,
                onLocate: _locate,
                locating: _locating,
                locateTooltip: context.t('l_My_location'),
              ),
            ),
          ),
          if (onMap.isNotEmpty)
            Positioned(
              left: 0,
              right: 0,
              bottom: 16,
              height: _cardsHeight,
              child: PageView.builder(
                controller: _pages,
                itemCount: onMap.length,
                onPageChanged: (i) {
                  final cook = onMap[i];
                  setState(() => _selectedId = cook.id);
                  _focus(cook);
                },
                itemBuilder: (_, i) => Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  child: _MapCookCard(
                    cook: onMap[i],
                    selected: onMap[i].id == selectedId,
                    onFocus: () {
                      setState(() => _selectedId = onMap[i].id);
                      _focus(onMap[i]);
                    },
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// "12 cooks · 5 online" pill in the top-left corner of the map.
class _CountChip extends StatelessWidget {
  const _CountChip({required this.total, required this.online});
  final int total;
  final int online;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    decoration: BoxDecoration(
      color: AppColors.white,
      borderRadius: BorderRadius.circular(20),
      boxShadow: AppShadows.floating,
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(
          Icons.soup_kitchen_rounded,
          size: 16,
          color: AppColors.primary,
        ),
        const SizedBox(width: 6),
        Text(
          context.t('l_Cooks_on_map', {'count': total}),
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: AppColors.heading,
          ),
        ),
        if (online > 0) ...[
          const SizedBox(width: 8),
          const Icon(Icons.circle, size: 7, color: AppColors.success),
          const SizedBox(width: 4),
          Text(
            '$online ${context.t('l_Online').toLowerCase()}',
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.success,
            ),
          ),
        ],
      ],
    ),
  );
}

/// One cook in the swipeable strip: photo, name, status, dishes and distance.
/// Tapping the photo shows the cook on the map; the rest opens the menu.
class _MapCookCard extends ConsumerWidget {
  const _MapCookCard({
    required this.cook,
    required this.selected,
    required this.onFocus,
  });
  final CookSummary cook;
  final bool selected;
  final VoidCallback onFocus;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(userLocationProvider).value;
    final distance = distanceLabel(context, cook, me);
    final tooFar = cookTooFar(cook, me);
    final statusColor = cook.isAvailable ? AppColors.success : AppColors.subtle;
    const meta = TextStyle(fontSize: 13, color: AppColors.subtle);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(
          color: selected ? AppColors.primary : AppColors.white,
          width: 1.5,
        ),
        boxShadow: AppShadows.floating,
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(AppRadius.card),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => context.push('/cooks/${cook.id}'),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                GestureDetector(
                  onTap: onFocus,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: SizedBox(
                      width: 84,
                      height: 84,
                      child: NetImage(cook.coverUrl, icon: Icons.restaurant),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        cook.businessName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: AppColors.heading,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Icon(Icons.circle, size: 8, color: statusColor),
                          const SizedBox(width: 5),
                          Text(
                            context.t(
                              cook.isAvailable ? 'l_Online' : 'l_Offline',
                            ),
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: statusColor,
                            ),
                          ),
                          if (cook.countDishes > 0) ...[
                            const Text('  ·  ', style: meta),
                            Flexible(
                              child: Text(
                                context.t('l_Cook_dishes_count', {
                                  'count': cook.countDishes,
                                }),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: meta,
                              ),
                            ),
                          ],
                        ],
                      ),
                      if (distance != null) ...[
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Icon(
                              tooFar
                                  ? Icons.warning_amber_rounded
                                  : Icons.near_me_rounded,
                              size: 13,
                              color: tooFar
                                  ? AppColors.warning
                                  : AppColors.caption,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                tooFar
                                    ? '$distance · ${context.t('l_Cook_far_badge', {'km': maxCookDistanceLabel})}'
                                    : distance,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: tooFar
                                    ? meta.copyWith(color: AppColors.heading)
                                    : meta,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                Container(
                  width: 36,
                  height: 36,
                  decoration: const BoxDecoration(
                    color: AppColors.primaryLight,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.primary,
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

/// Teardrop pin with the cook's photo: orange when the cook takes orders,
/// grey otherwise. The selected pin is larger and shows the cook's name.
class _CookPin extends StatelessWidget {
  const _CookPin({
    required this.cook,
    required this.selected,
    required this.onTap,
  });
  final CookSummary cook;
  final bool selected;
  final VoidCallback onTap;

  static const _size = 36.0;

  @override
  Widget build(BuildContext context) {
    final color = cook.isAvailable ? AppColors.primary : AppColors.subtle;
    final pin = SizedBox(
      width: _size * math.sqrt2,
      height: _size * math.sqrt2,
      child: Center(
        child: Transform.rotate(
          angle: math.pi / 4,
          child: Container(
            width: _size,
            height: _size,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: color,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(_size / 2),
                topRight: Radius.circular(_size / 2),
                bottomLeft: Radius.circular(_size / 2),
              ),
              boxShadow: const [
                BoxShadow(color: Color(0x40000000), blurRadius: 6),
              ],
            ),
            child: Transform.rotate(
              angle: -math.pi / 4,
              child: ClipOval(
                child: ColoredBox(
                  color: Colors.white,
                  child: NetImage(cook.profileImageUrl, icon: Icons.restaurant),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        if (selected)
          Container(
            margin: const EdgeInsets.only(bottom: 2),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
              boxShadow: const [
                BoxShadow(color: Color(0x26000000), blurRadius: 6),
              ],
            ),
            child: Text(
              cook.businessName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.heading,
              ),
            ),
          ),
        GestureDetector(
          onTap: onTap,
          child: AnimatedScale(
            scale: selected ? 1.2 : 1,
            alignment: Alignment.bottomCenter,
            duration: const Duration(milliseconds: 150),
            child: pin,
          ),
        ),
      ],
    );
  }
}
