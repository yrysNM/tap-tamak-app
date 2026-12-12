import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/providers.dart';
import '../../../core/utils/json.dart';
import '../../cooks/data/cook_models.dart';

class BasketLine {
  const BasketLine({
    required this.id,
    required this.dish,
    required this.quantity,
    required this.subtotal,
  });

  /// Cart item id (used for PATCH/DELETE).
  final String id;
  final Dish dish;
  final int quantity;
  final double subtotal;

  factory BasketLine.fromJson(Map<String, dynamic> j) {
    final dish = Dish.fromJson(asMap(j['dish']));
    final qty = asInt(j['quantity']);
    return BasketLine(
      id: asString(j['id']),
      dish: dish,
      quantity: qty,
      subtotal: j['lineSubtotal'] != null
          ? asDouble(j['lineSubtotal'])
          : dish.price * qty,
    );
  }
}

class BasketGroup {
  const BasketGroup({required this.cook, required this.lines});
  final CookSummary cook;
  final List<BasketLine> lines;

  double get total => lines.fold(0, (s, l) => s + l.subtotal);
  bool get hasUnavailable => lines.any((l) => !l.dish.isAvailable);
}

class Basket {
  const Basket({required this.groups});
  final List<BasketGroup> groups;

  static const empty = Basket(groups: []);

  List<BasketLine> get lines => [for (final g in groups) ...g.lines];
  int get count => lines.fold(0, (s, l) => s + l.quantity);
  double get total => groups.fold(0, (s, g) => s + g.total);
  bool get isEmpty => lines.isEmpty;
  bool get hasUnavailable => groups.any((g) => g.hasUnavailable);

  int quantityOf(String dishId) =>
      lines.where((l) => l.dish.id == dishId).fold(0, (s, l) => s + l.quantity);

  factory Basket.fromJson(Object? raw) {
    final o = asMap(raw);
    var groups = asMapList(o['groups'])
        .map((g) {
          return BasketGroup(
            cook: CookSummary.fromJson(asMap(g['cook'])),
            lines: asMapList(g['items'])
                .map(BasketLine.fromJson)
                .where((l) => l.quantity > 0)
                .toList(),
          );
        })
        .where((g) => g.lines.isNotEmpty)
        .toList();
    if (groups.isEmpty && o['cook'] is Map) {
      final lines = asMapList(o['items'])
          .map(BasketLine.fromJson)
          .where((l) => l.quantity > 0)
          .toList();
      if (lines.isNotEmpty) {
        groups = [
          BasketGroup(
            cook: CookSummary.fromJson(asMap(o['cook'])),
            lines: lines,
          ),
        ];
      }
    }
    return Basket(groups: groups);
  }
}

class BasketRepository {
  BasketRepository(this._api);
  final ApiClient _api;

  Future<Basket> fetch() async =>
      Basket.fromJson(await _api.get<Object?>('/basket'));

  Future<void> add(Map<String, int> dishQuantities) => _api.post<Object?>(
    '/basket/items',
    body: {
      'items': [
        for (final e in dishQuantities.entries)
          if (e.value > 0) {'dishId': e.key, 'quantity': e.value},
      ],
    },
  );

  Future<void> setQuantity(String cartItemId, int quantity) => quantity < 1
      ? _api.delete<Object?>('/basket/items/${Uri.encodeComponent(cartItemId)}')
      : _api.patch<Object?>(
          '/basket/items/${Uri.encodeComponent(cartItemId)}',
          body: {'quantity': quantity},
        );

  Future<void> clear() => _api.delete<Object?>('/basket');
}

final basketRepositoryProvider = Provider(
  (ref) => BasketRepository(ref.watch(apiClientProvider)),
);

/// Server-side basket. Invalidate after any change.
final basketProvider = FutureProvider<Basket>(
  (ref) => ref.watch(basketRepositoryProvider).fetch(),
);

/// Item count for the badge; 0 while loading or on error.
final basketCountProvider = Provider<int>(
  (ref) => ref.watch(basketProvider).value?.count ?? 0,
);
