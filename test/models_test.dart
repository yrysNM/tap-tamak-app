import 'package:flutter_test/flutter_test.dart';
import 'package:taptamaq/features/basket/data/basket.dart';
import 'package:taptamaq/features/cook/data/cook_api.dart';
import 'package:taptamaq/features/cooks/data/cook_models.dart';
import 'package:taptamaq/features/geo/data/geo.dart';
import 'package:taptamaq/features/orders/data/orders.dart';

void main() {
  test('Basket parses multi-cook groups', () {
    final b = Basket.fromJson({
      'groups': [
        {
          'cook': {
            'id': 'c1',
            'businessName': 'Aigul',
            'chefAvatarUrl': '/u/a.png',
          },
          'items': [
            {
              'id': 'i1',
              'dishId': 'd1',
              'quantity': 2,
              'lineSubtotal': 3000,
              'dish': {
                'id': 'd1',
                'name': 'Manty',
                'price': 1500,
                'isAvailable': true,
              },
            },
          ],
        },
        {
          'cook': {'id': 'c2', 'businessName': 'Dana'},
          'items': [
            {
              'id': 'i2',
              'dishId': 'd2',
              'quantity': 1,
              'dish': {
                'id': 'd2',
                'name': 'Plov',
                'price': '2000',
                'isAvailable': false,
              },
            },
          ],
        },
      ],
    });
    expect(b.groups.length, 2);
    expect(b.count, 3);
    expect(b.total, 5000);
    expect(b.quantityOf('d1'), 2);
    expect(b.hasUnavailable, isTrue);
    expect(b.groups.first.cook.profileImageUrl, '/u/a.png');
  });

  test('Basket falls back to single cook shape', () {
    final b = Basket.fromJson({
      'cook': {'id': 'c1', 'businessName': 'A'},
      'items': [
        {
          'id': 'i1',
          'quantity': 1,
          'dish': {'id': 'd1', 'name': 'X', 'price': 100},
        },
      ],
    });
    expect(b.groups.single.lines.single.subtotal, 100);
  });

  test('Order parses status, payment and deadlines', () {
    final o = Order.fromJson({
      'id': 'o1',
      'orderNumber': 'TT-1',
      'status': 'AWAITING_PAYMENT',
      'paymentStatus': 'PENDING',
      'totalAmount': '4500',
      'createdAt': '2026-12-05T10:00:00Z',
      'items': [
        {
          'id': 'x',
          'quantity': 3,
          'price': 1500,
          'dish': {'name': 'Manty'},
        },
      ],
      'cook': {'id': 'c1', 'businessName': 'Aigul'},
    });
    expect(o.awaitingPayment, isTrue);
    expect(o.cancellableByCustomer, isTrue);
    expect(o.totalAmount, 4500);
    expect(o.items.single.name, 'Manty');
    expect(o.paymentDeadline, DateTime.utc(2026, 12, 5, 10, 15));
    expect(o.status.step, 0);
  });

  test('status groups', () {
    expect(parseOrderStatus('PREPARING'), OrderStatus.cooking);
    expect(OrderStatus.delivered.isActive, isTrue);
    expect(OrderStatus.completed.isActive, isFalse);
    expect(OrderStatus.cancelled.step, -1);
    expect(OrderStatus.onTheWay.step, 3);
  });

  test('Dish parses LONG preparation and numeric strings', () {
    final d = Dish.fromJson({
      'id': 'd',
      'name': 'n',
      'price': '990.5',
      'preparationType': 'LONG',
      'cookingTime': '45',
    });
    expect(d.price, 990.5);
    expect(d.preparationType, PreparationType.long);
    expect(d.cookingTime, 45);
  });

  test('GeoAddress short line and distance', () {
    final a = GeoAddress.fromJson({
      'lat': 43.2389,
      'lng': 76.8897,
      'displayName': 'улица Абая 150, Алматы',
      'street': 'улица Абая',
      'houseNumber': '150',
      'precise': false,
    });
    expect(a.shortLine, 'улица Абая 150');
    expect(a.precise, isFalse);
    expect(distanceKm(almatyCenter, a.point), lessThan(0.1));
  });

  test('CookStats labels the commission with the rate from the API', () {
    const stats = CookStats({'commissionPercent': 10, 'commissionTotal': 500});
    expect(stats.commissionPercent, 10);
    expect(stats.withCommissionPercent('Total commission'), 'Total commission (10%)');

    const legacy = CookStats({'commissionTotal': 500});
    expect(legacy.commissionPercent, isNull);
    expect(legacy.withCommissionPercent('Total commission'), 'Total commission');
  });
}
