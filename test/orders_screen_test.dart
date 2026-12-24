import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

import 'package:taptamaq/features/orders/data/orders.dart';
import 'package:taptamaq/features/orders/presentation/orders_screen.dart';

void main() {
  testWidgets('orders: payment box, tabs and cancel in Kazakh', (t) async {
    final now = DateTime.now().toUtc().subtract(const Duration(seconds: 20));
    final orders = [
      Order.fromJson({
        'id': 'o1',
        'orderNumber': 'TT-1',
        'status': 'AWAITING_PAYMENT',
        'paymentStatus': 'PENDING',
        'totalAmount': 4500,
        'createdAt': now.toIso8601String(),
        'items': [
          {
            'id': 'x',
            'quantity': 3,
            'price': 1500,
            'dish': {'name': 'Манты'},
          },
        ],
        'cook': {'id': 'c1', 'businessName': 'Айгүлдің асханасы'},
      }),
      Order.fromJson({
        'id': 'o2',
        'status': 'COMPLETED',
        'totalAmount': 1000,
        'items': [],
      }),
    ];
    await pump(t, const OrdersScreen(), [
      myOrdersProvider.overrideWith((ref) async => orders),
    ]);
    await t.pump();
    expect(find.text('Белсенді'), findsOneWidget);
    expect(find.text('Тапсырысты төлеңіз'), findsOneWidget);
    // The countdown only: the order's own time also reads 04:xx at 4 a.m.
    expect(find.textContaining(RegExp(r'^04:\d\d$')), findsOneWidget);
    expect(find.text('Айгүлдің асханасы'), findsOneWidget);
    await t.tap(find.text('Тарих'));
    await t.pumpAndSettle();
    expect(find.text('Тапсырысты төлеңіз'), findsNothing);
  });
}
