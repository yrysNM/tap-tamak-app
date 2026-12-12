import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vector_map_tiles/vector_map_tiles.dart';
import 'package:vector_tile_renderer/vector_tile_renderer.dart' as vtr;

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';

/// Base map shared by every map screen.
///
/// Vector tiles come from OpenFreeMap (https://openfreemap.org): free, no API
/// key and no account. The "liberty" style is recoloured to the same calm
/// city-map palette as the web app. If the style cannot be loaded the layer
/// falls back to plain OpenStreetMap raster tiles.
const _styleUrl = 'https://tiles.openfreemap.org/styles/liberty';
const _osmTileUrl = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
const _userAgent = 'com.taptamaq.app';

/// Closest zoom the base layer can draw. Every `FlutterMap` that uses
/// [AppTileLayer] must set `MapOptions.maxZoom` to this.
const mapMaxZoom = 18.0;

/// Land colour of the map, shown while tiles are still loading.
const mapLandColor = Color(0xFFF6F3EC);

/// Blue used for the "my location" dot and button.
const mapLocationBlue = Color(0xFF1A73E8);

class MapStyle {
  const MapStyle({required this.theme, required this.providers});
  final vtr.Theme theme;
  final TileProviders providers;
}

/// Loads and recolours the map style; labels use [lang] (`kk`, `ru`, `en`).
/// Resolves to `null` when the style is unavailable.
final mapStyleProvider = FutureProvider.family<MapStyle?, String>((
  ref,
  lang,
) async {
  final dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 15),
      headers: {'User-Agent': _userAgent},
    ),
  );
  try {
    final styleRes = await dio.get<Map<String, dynamic>>(_styleUrl);
    final style = styleRes.data;
    final sources = style?['sources'];
    if (style == null || sources is! Map) return null;

    final providers = <String, VectorTileProvider>{};
    for (final entry in sources.entries) {
      final source = entry.value;
      if (source is! Map || source['type'] != 'vector') continue;
      Map<dynamic, dynamic> tileJson = source;
      final url = source['url'];
      if (url is String) {
        final res = await dio.get<Map<String, dynamic>>(url);
        tileJson = res.data ?? const {};
      }
      final tiles = tileJson['tiles'];
      if (tiles is! List || tiles.isEmpty) continue;
      providers[entry.key as String] = NetworkVectorTileProvider(
        urlTemplate: tiles.first as String,
        maximumZoom: (tileJson['maxzoom'] as num?)?.toInt() ?? 14,
        minimumZoom: (tileJson['minzoom'] as num?)?.toInt() ?? 0,
        httpHeaders: const {'User-Agent': _userAgent},
      );
    }
    if (providers.isEmpty) return null;

    return MapStyle(
      theme: vtr.ThemeReader().read(tuneMapStyle(style, lang, providers.keys)),
      providers: TileProviders(providers),
    );
  } catch (_) {
    return null;
  } finally {
    dio.close();
  }
});

final _roadLayer = RegExp(r'^(road|bridge|tunnel)_');
final _majorRoad = RegExp(r'motorway|trunk_primary|secondary_tertiary|_link');

/// Recolours the base style: warm land, soft green parks, white streets, pale
/// yellow main roads; drops POI icons; flat outlined buildings with house
/// numbers; labels in [lang].
Map<String, dynamic> tuneMapStyle(
  Map<String, dynamic> style,
  String lang,
  Iterable<String> vectorSources,
) {
  final sources = vectorSources.toSet();
  final layers = <Map<String, dynamic>>[];
  for (final raw in (style['layers'] as List? ?? const [])) {
    if (raw is! Map) continue;
    final layer = Map<String, dynamic>.from(raw);
    final id = '${layer['id']}';
    final type = '${layer['type']}';
    final source = layer['source'];
    if (source != null && !sources.contains(source)) continue;
    if (type == 'fill-extrusion' || type == 'raster') continue;
    if (id.startsWith('poi_r')) continue;
    // Icons need the sprite sheet, which is not loaded.
    if (type == 'symbol' && id.contains('one_way_arrow')) continue;
    if (type == 'symbol' && id.contains('shield')) continue;

    final paint = Map<String, dynamic>.from(layer['paint'] as Map? ?? const {});
    // Patterns need the sprite sheet too.
    if (paint.keys.any((k) => k.endsWith('-pattern'))) continue;
    if (type == 'background') {
      paint['background-color'] = '#f6f3ec';
    } else if (id == 'water') {
      paint['fill-color'] = '#a9d3f5';
    } else if (id.startsWith('waterway') && type == 'line') {
      paint['line-color'] = '#a9d3f5';
    } else if (id == 'park' ||
        id == 'landcover_grass' ||
        id == 'landcover_wood') {
      paint['fill-color'] = '#cfe8bb';
    } else if (id == 'park_outline') {
      paint['line-color'] = '#bfdcaa';
    } else if (id == 'landuse_residential') {
      paint['fill-color'] = '#f1ede4';
    } else if (id == 'building') {
      // The base style hands buildings over to its 3D layer from zoom 14.
      // That layer is dropped here, so the flat one must stay visible.
      // At zoom 13 the houses are too small to read and only add noise, and
      // the renderer's own fill outline is a hairline drawn as grey
      // scribbles, so houses start at 14, fade in, and get a real outline
      // layer (added below) once they are big enough.
      layer.remove('maxzoom');
      layer['minzoom'] = 14;
      paint
        ..remove('fill-outline-color')
        ..['fill-color'] = '#e8dfcd'
        ..['fill-opacity'] = [
          'interpolate',
          ['linear'],
          ['zoom'],
          14,
          0.5,
          16,
          1,
        ];
    } else if (type == 'line' &&
        _roadLayer.hasMatch(id) &&
        !id.contains('rail')) {
      final major = _majorRoad.hasMatch(id);
      if (id.endsWith('_casing')) {
        paint['line-color'] = major ? '#e6d391' : '#dcd7cd';
      } else if (id.contains('motorway')) {
        paint['line-color'] = '#ffdd8f';
      } else {
        paint['line-color'] = major ? '#fff0b3' : '#ffffff';
      }
    }
    layer['paint'] = paint;

    if (type == 'symbol') {
      final layout = Map<String, dynamic>.from(
        layer['layout'] as Map? ?? const {},
      );
      layout.remove('icon-image');
      if (layout['text-field'] != null) {
        layout['text-field'] = [
          'coalesce',
          ['get', 'name:$lang'],
          ['get', 'name'],
        ];
      }
      layer['layout'] = layout;
    }
    layers.add(layer);
    if (id == 'building' && source is String) {
      layers.add({
        'id': 'building_outline',
        'type': 'line',
        'source': source,
        'source-layer': 'building',
        'minzoom': 16,
        'paint': {
          'line-color': '#d3c6ad',
          'line-width': [
            'interpolate',
            ['linear'],
            ['zoom'],
            16,
            0.5,
            18,
            1.2,
          ],
        },
      });
      layers.add({
        'id': 'housenumber',
        'type': 'symbol',
        'source': source,
        'source-layer': 'housenumber',
        'minzoom': 17,
        'layout': {
          'text-field': ['get', 'housenumber'],
          'text-font': ['Noto Sans Regular'],
          'text-size': 11,
        },
        'paint': {
          'text-color': '#8a7f6d',
          'text-halo-color': '#ebe4d6',
          'text-halo-width': 1,
        },
      });
    }
  }
  // Rendered tiles are cached on disk under the style's id and version for
  // weeks. The id is derived from the final layers (language included), so a
  // change to this recolouring, or to the upstream style, is not hidden
  // behind tiles drawn with the old one.
  return {
    ...style,
    'id': 'taptamaq-$lang-${_fnv1a(jsonEncode(layers))}',
    'layers': layers,
  };
}

/// 32-bit FNV-1a hash as hex; stable between app runs, unlike `hashCode`.
String _fnv1a(String text) {
  var hash = 0x811c9dc5;
  for (final unit in text.codeUnits) {
    hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
  }
  return hash.toRadixString(16);
}

/// The base tile layer; put it first in `FlutterMap.children`.
class AppTileLayer extends ConsumerWidget {
  const AppTileLayer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = Localizations.localeOf(context).languageCode;
    final style = ref.watch(
      mapStyleProvider(const {'kk', 'ru', 'en'}.contains(lang) ? lang : 'ru'),
    );
    if (style.isLoading) return const SizedBox.shrink();
    final value = style.value;
    if (value == null) {
      return TileLayer(
        urlTemplate: _osmTileUrl,
        userAgentPackageName: _userAgent,
      );
    }
    return VectorTileLayer(
      theme: value.theme,
      tileProviders: value.providers,
      maximumZoom: mapMaxZoom,
    );
  }
}

/// Required data attribution, drawn in a corner of the map.
class MapAttribution extends StatelessWidget {
  const MapAttribution({super.key, this.alignment = Alignment.bottomRight});
  final Alignment alignment;

  @override
  Widget build(BuildContext context) => Align(
    alignment: alignment,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Text(
        '© OpenMapTiles © OpenStreetMap',
        style: TextStyle(
          fontSize: 10,
          color: AppColors.body.withValues(alpha: 0.7),
        ),
      ),
    ),
  );
}

/// Zoom in / zoom out and "my location" buttons, stacked vertically.
class MapControls extends StatelessWidget {
  const MapControls({
    super.key,
    required this.controller,
    this.onLocate,
    this.locating = false,
    this.locateTooltip,
  });
  final MapController controller;
  final VoidCallback? onLocate;
  final bool locating;
  final String? locateTooltip;

  void _zoomBy(double delta) {
    final camera = controller.camera;
    controller.move(camera.center, (camera.zoom + delta).clamp(3, mapMaxZoom));
  }

  @override
  Widget build(BuildContext context) {
    const radius = BorderRadius.all(Radius.circular(16));
    const decoration = BoxDecoration(
      color: AppColors.white,
      borderRadius: radius,
      boxShadow: AppShadows.floating,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        DecoratedBox(
          decoration: decoration,
          child: Material(
            type: MaterialType.transparency,
            borderRadius: radius,
            clipBehavior: Clip.antiAlias,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _MapButton(
                  icon: Icons.add_rounded,
                  label: context.t('l_Zoom_in'),
                  onTap: () => _zoomBy(1),
                ),
                const SizedBox(
                  width: 32,
                  child: Divider(height: 1, color: AppColors.border),
                ),
                _MapButton(
                  icon: Icons.remove_rounded,
                  label: context.t('l_Zoom_out'),
                  onTap: () => _zoomBy(-1),
                ),
              ],
            ),
          ),
        ),
        if (onLocate != null) ...[
          const SizedBox(height: 12),
          DecoratedBox(
            decoration: decoration,
            child: Material(
              type: MaterialType.transparency,
              borderRadius: radius,
              clipBehavior: Clip.antiAlias,
              child: Tooltip(
                message: locateTooltip ?? '',
                child: _MapButton(
                  icon: Icons.near_me_rounded,
                  label: locateTooltip ?? context.t('l_My_location'),
                  color: mapLocationBlue,
                  busy: locating,
                  onTap: locating ? null : onLocate,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _MapButton extends StatelessWidget {
  const _MapButton({
    required this.icon,
    required this.onTap,
    required this.label,
    this.color = AppColors.heading,
    this.busy = false,
  });
  final IconData icon;
  final VoidCallback? onTap;
  final String label;
  final Color color;
  final bool busy;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    excludeSemantics: true,
    child: InkWell(
      onTap: onTap,
      child: SizedBox(
        width: 48,
        height: 48,
        child: Center(
          child: busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Icon(icon, color: color, size: 24),
        ),
      ),
    ),
  );
}

/// Blue dot with a white ring for the user's own position.
class UserLocationDot extends StatelessWidget {
  const UserLocationDot({super.key});

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: mapLocationBlue,
      shape: BoxShape.circle,
      border: Border.all(color: Colors.white, width: 3),
      boxShadow: const [BoxShadow(color: Color(0x551A73E8), blurRadius: 8)],
    ),
  );
}
