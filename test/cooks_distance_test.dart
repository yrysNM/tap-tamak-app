import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Size;
import 'package:latlong2/latlong.dart';
import 'package:taptamaq/features/basket/data/basket.dart';
import 'package:taptamaq/features/cooks/data/cook_models.dart';
import 'package:taptamaq/features/cooks/data/cooks_repository.dart';
import 'package:taptamaq/features/cooks/presentation/cook_menu_screen.dart';
import 'package:taptamaq/features/cooks/presentation/nearby.dart';
import 'package:taptamaq/features/geo/data/delivery_zone.dart';
import 'package:taptamaq/features/geo/data/geo.dart';

import 'helpers.dart';

const _me = LatLng(43.225, 76.89);

// About 1.1 km and 3.3 km north of [_me].
const _near = CookSummary(
  id: 'near',
  businessName: 'Жақын',
  latitude: 43.235,
  longitude: 76.89,
);
const _far = CookSummary(
  id: 'far',
  businessName: 'Алыс',
  latitude: 43.255,
  longitude: 76.89,
);

Future<void> _pumpMenu(WidgetTester t, CookSummary cook) async {
  // Tall enough that the dish below the header is built.
  t.view.physicalSize = const Size(1080, 3000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await pump(t, CookMenuScreen(cookId: cook.id), [
    cookMenuProvider(cook.id).overrideWith(
      (ref) async => CookMenu(
        cook: cook,
        dishes: const [Dish(id: 'd1', name: 'Манты', price: 1500)],
      ),
    ),
    userLocationProvider.overrideWith((ref) async => _me),
    basketProvider.overrideWith((ref) async => Basket.empty),
  ]);
}

void main() {
  test('cookTooFar: only a known distance over 2 km counts', () {
    expect(cookTooFar(_near, _me), isFalse);
    expect(cookTooFar(_far, _me), isTrue);
    expect(cookTooFar(_far, null), isFalse);
    expect(
      cookTooFar(const CookSummary(id: 'x', businessName: 'X'), _me),
      isFalse,
    );
  });

  testWidgets('far cook: warning on the menu, dishes cannot be added', (
    t,
  ) async {
    await _pumpMenu(t, _far);
    expect(find.textContaining('3,3 км жерде'), findsOneWidget);
    expect(find.text('Манты'), findsOneWidget);
    expect(find.text('Алыс'), findsWidgets);
    expect(find.text('Себетке'), findsNothing);
  });

  testWidgets('near cook: no warning, dishes can be added', (t) async {
    await _pumpMenu(t, _near);
    expect(find.textContaining('км жерде'), findsNothing);
    expect(find.text('Себетке'), findsOneWidget);
  });

  test('isDistanceExempt: only listed test accounts', () {
    expect(isDistanceExempt(distanceExemptUserIds.first), isTrue);
    expect(isDistanceExempt('someone-else'), isFalse);
    expect(isDistanceExempt(null), isFalse);
  });
}
