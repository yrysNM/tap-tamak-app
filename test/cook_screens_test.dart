import 'package:flutter_test/flutter_test.dart';
import 'package:taptamaq/features/auth/data/auth_models.dart';
import 'package:taptamaq/features/cook/data/cook_api.dart';
import 'package:taptamaq/features/cook/orders/cook_orders_screen.dart';
import 'package:taptamaq/features/cook/verification/verification_screen.dart';
import 'package:taptamaq/features/orders/data/orders.dart';

import 'helpers.dart';

void main() {
  test('CONFIRMED (customer received it) is history, not in progress', () {
    expect(OrderStatus.confirmed.isFinal, isTrue);
    expect(OrderStatus.confirmed.isActive, isFalse);
    expect(OrderStatus.confirmed.step, 4);
    expect(OrderStatus.cooking.isActive, isTrue);
  });

  testWidgets('rejected verification shows reason once and a fix button', (
    t,
  ) async {
    await pump(t, const VerificationScreen(), [
      verificationProvider.overrideWith(
        (ref) async => const VerificationInfo(
          status: VerificationStatus.rejected,
          kitchenPhotoUrls: ['a.jpg'],
          rejectionReason: 'Фото бұлыңғыр',
        ),
      ),
    ]);
    expect(find.text('Фото бұлыңғыр'), findsOneWidget);
    expect(find.text('Түзетіп, қайта жіберу'), findsOneWidget);
    await t.tap(find.text('Түзетіп, қайта жіберу'));
    await t.pump();
    await t.pump();
    // Step 1 of the form, with the reason repeated as context on top.
    expect(find.textContaining('кемінде 3'), findsOneWidget);
    expect(find.textContaining('Фото бұлыңғыр'), findsOneWidget);
  });

  testWidgets('new cook goes straight to the form', (t) async {
    await pump(t, const VerificationScreen(), [
      verificationProvider.overrideWith(
        (ref) async =>
            const VerificationInfo(status: VerificationStatus.pending),
      ),
    ]);
    expect(find.text('Галерея'), findsOneWidget);
    expect(find.textContaining('0'), findsWidgets);
  });

  testWidgets('cook order card: accept/reject while waiting, no status buttons after', (
    t,
  ) async {
    final now = DateTime.now()
        .toUtc()
        .subtract(const Duration(seconds: 30))
        .toIso8601String();
    final orders = [
      Order.fromJson({
        'id': 'a',
        'orderNumber': 'A-1',
        'status': 'AWAITING_COOK_ACCEPTANCE',
        'createdAt': now,
        'updatedAt': now,
        'totalAmount': 3000,
        'cookPayout': 2640,
        'items': [
          {
            'id': 'i',
            'quantity': 2,
            'price': 1500,
            'dish': {'name': 'Манты'},
          },
        ],
        'deliveryAddress': 'Абай 150',
      }),
      Order.fromJson({
        'id': 'b',
        'orderNumber': 'B-2',
        'status': 'COOKING',
        'createdAt': now,
        'totalAmount': 1000,
        'items': [],
      }),
    ];
    await pump(t, const CookOrdersScreen(), [
      cookOrdersProvider.overrideWith((ref) async => orders),
    ]);
    expect(find.text('№ A-1'), findsOneWidget);
    expect(find.text('Қабылдау'), findsOneWidget);
    expect(find.textContaining('⏱ 09:'), findsOneWidget);
    expect(find.textContaining(RegExp(r'2\s640')), findsOneWidget);
    await t.tap(find.text('Жұмыста'));
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('№ B-2'), findsOneWidget);
    expect(find.text('Дайын'), findsNothing);
  });
}
