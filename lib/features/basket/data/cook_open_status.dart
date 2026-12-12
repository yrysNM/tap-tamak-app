import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/api/api_exception.dart';
import '../../cooks/data/cook_models.dart';
import '../../cooks/data/cooks_repository.dart';
import '../../geo/data/delivery_zone.dart';
import 'basket.dart';

/// Whether a cook in the basket takes orders right now.
///
/// [isOpen] comes from the server (`isAvailable` of menus-information), which
/// compares the cook's UTC working window with the server clock, so a wrong
/// phone clock or time zone cannot change the answer. The server applies the
/// same rule when an order is created. [start] and [end] are the cook's last
/// saved window in the phone's local time; they only word the notice.
class CookOpenStatus {
  const CookOpenStatus({
    required this.cookId,
    required this.name,
    required this.isOpen,
    this.start,
    this.end,
    this.location,
  });

  final String cookId;
  final String name;
  final bool isOpen;
  final DateTime? start;
  final DateTime? end;

  /// Where the cook cooks, from the same menu response; null if not set.
  final LatLng? location;
}

Future<CookOpenStatus?> _load(
  CooksRepository repo,
  String cookId,
  String name,
) async {
  // Hours are a nice-to-have: a failure here must not hide the status.
  final listed = repo
      .fetchCooks(query: name, limit: 20)
      .then<CookSummary?>(
        (cooks) => cooks.where((c) => c.id == cookId).firstOrNull,
        onError: (Object _) => null,
      );
  try {
    final menu = await repo.fetchMenu(cookId);
    final hours = await listed;
    return CookOpenStatus(
      cookId: cookId,
      name: name,
      isOpen: menu.cook.isAvailable,
      start: hours?.workStartAt,
      end: hours?.workEndAt,
      location: menu.cook.hasCoords ? menu.cook.point : null,
    );
  } on ApiException catch (e) {
    await listed;
    // The cook is gone or no longer approved: nothing can be ordered.
    if (e.statusCode == 404) {
      return CookOpenStatus(cookId: cookId, name: name, isOpen: false);
    }
    // Unknown (offline, server error): do not block, the server decides.
    return null;
  }
}

/// Fresh open/closed status of every cook in the basket, by cook id.
/// Cooks whose status could not be loaded are left out.
final basketCookStatusProvider =
    FutureProvider.autoDispose<Map<String, CookOpenStatus>>((ref) async {
      final basket = await ref.watch(basketProvider.future);
      final repo = ref.watch(cooksRepositoryProvider);
      final cooks = {
        for (final g in basket.groups) g.cook.id: g.cook.businessName,
      };
      final loaded = await Future.wait([
        for (final e in cooks.entries) _load(repo, e.key, e.value),
      ]);
      return {for (final s in loaded.nonNulls) s.cookId: s};
    });

/// Cooks in the basket that are known to be closed right now.
List<CookOpenStatus> closedCooks(Map<String, CookOpenStatus>? statuses) => [
  for (final s in statuses?.values ?? const <CookOpenStatus>[])
    if (!s.isOpen) s,
];

/// Cooks in the basket farther than [maxCookDistanceKm] from [delivery].
/// A cook without coordinates cannot be measured and is not listed.
List<CookOpenStatus> farCooks(
  Map<String, CookOpenStatus>? statuses,
  LatLng? delivery,
) => [
  if (delivery != null)
    for (final s in statuses?.values ?? const <CookOpenStatus>[])
      if (s.location case final at? when !withinCookReach(delivery, at)) s,
];

/// The cook's name if [e] is the server refusing an order because the cook
/// is outside working hours (`Cook "<name>" is not active at this time`).
String? closedCookFromError(ApiException e) {
  if (!e.message.contains('is not active at this time')) return null;
  return RegExp(r'"(.+)"').firstMatch(e.message)?.group(1) ?? '';
}
