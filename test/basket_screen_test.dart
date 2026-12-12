import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

import 'package:taptamaq/features/basket/data/basket.dart';
import 'package:taptamaq/features/basket/presentation/basket_screen.dart';

void main() {
  testWidgets('basket blocks checkout when a dish is unavailable', (t) async {
    final basket = Basket.fromJson({
      'groups': [
        {
          'cook': {'id': 'c1', 'businessName': 'Aigul'},
          'items': [
            {
              'id': 'i1',
              'quantity': 1,
              'dish': {
                'id': 'd1',
                'name': 'Plov',
                'price': 2000,
                'isAvailable': false,
              },
            },
          ],
        },
      ],
    });
    await pump(t, const BasketScreen(), [
      basketProvider.overrideWith((ref) async => basket),
    ]);
    await t.pump();
    expect(find.text('Plov'), findsOneWidget);
    expect(find.textContaining('Кейбір тағамдар'), findsOneWidget);
    final btn = t.widget<FilledButton>(find.byType(FilledButton));
    expect(btn.onPressed, isNull);
  });
}
