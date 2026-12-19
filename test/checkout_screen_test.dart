import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taptamaq/core/api/api_client.dart';
import 'package:taptamaq/core/providers.dart';
import 'package:taptamaq/core/utils/format.dart';
import 'package:taptamaq/features/basket/data/basket.dart';
import 'package:taptamaq/features/basket/data/cook_open_status.dart';
import 'package:taptamaq/features/checkout/presentation/checkout_screen.dart';
import 'package:taptamaq/features/geo/data/delivery_zone.dart';
import 'package:taptamaq/features/geo/data/geo.dart';

import 'api_client_test.dart' show MemoryTokens;
import 'helpers.dart';

// A point inside a delivery district (checked in the test).
const _home = LatLng(43.225, 76.89);

/// Fake backend: address search and the prepare-from-cart quote.
class _FakeServer implements HttpClientAdapter {
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions o,
    Stream<List<int>>? body,
    Future<void>? cancel,
  ) async {
    requests.add(o);
    Object data;
    if (o.path == '/geo/search') {
      data = [
        {
          'lat': _home.latitude,
          'lng': _home.longitude,
          'displayName': 'Абай даңғылы 150, Алматы',
          'street': 'Абай даңғылы',
          'houseNumber': '150',
          'city': 'Алматы',
          'precise': true,
        },
      ];
    } else if (o.path == '/orders/prepare') {
      data = {
        'itemsTotal': 3800,
        'deliveryFee': 1000,
        'platformFee': 456,
        'platformFeePercent': 12,
        'discountAmount': 0,
        'totalAmount': 4800,
      };
    } else {
      return ResponseBody.fromString(
        jsonEncode({'statusCode': 404, 'message': 'not found'}),
        404,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
    return ResponseBody.fromString(
      jsonEncode({'data': data}),
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  testWidgets('checkout total: dishes + delivery, no service fee row', (
    t,
  ) async {
    expect(inDeliveryZone(_home), isTrue, reason: 'test address in zone');
    // Tall enough that the whole form and the summary are built.
    t.view.physicalSize = const Size(1080, 4000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    // Known, unrelated debug warning: the screen's ListTiles sit in a
    // SurfaceCard (coloured box) without their own Material. Ignore only it.
    final onError = FlutterError.onError;
    FlutterError.onError = (d) {
      if (d.exceptionAsString().contains('ListTile background color')) return;
      onError?.call(d);
    };
    try {
      final server = _FakeServer();
      final tokens = MemoryTokens();
      final api = ApiClient(
        tokens: tokens,
        dio: Dio(BaseOptions(baseUrl: 'http://test'))
          ..httpClientAdapter = server,
      );
      // One cook: 2 x 1500 + 1 x 800 = 3800.
      final basket = Basket.fromJson({
        'groups': [
          {
            'cook': {'id': 'c1', 'businessName': 'Aigul'},
            'items': [
              {
                'id': 'i1',
                'quantity': 2,
                'dish': {'id': 'd1', 'name': 'Манты', 'price': 1500},
              },
              {
                'id': 'i2',
                'quantity': 1,
                'dish': {'id': 'd2', 'name': 'Самса', 'price': 800},
              },
            ],
          },
        ],
      });
      expect(basket.total, 3800);

      await pump(t, const CheckoutScreen(), [
        tokenStorageProvider.overrideWithValue(tokens),
        apiClientProvider.overrideWithValue(api),
        basketProvider.overrideWith((ref) async => basket),
        basketCookStatusProvider.overrideWith(
          (ref) async => const <String, CookOpenStatus>{},
        ),
        userLocationProvider.overrideWith((ref) async => null),
      ]);
      await t.pump();

      // Before an address: basket total, delivery not known yet.
      expect(find.text(formatTenge(3800)), findsNWidgets(2)); // dishes + total
      expect(find.text('Тапсырыс беру · ${formatTenge(3800)}'), findsOneWidget);

      // Contact phone first, so choosing the address asks for a quote.
      await t.enterText(find.byType(TextField).last, '7071234567');
      await t.pump();

      // Search an address and pick the suggestion.
      await t.enterText(find.byType(TextField).first, 'Абай 150');
      await t.pump(const Duration(milliseconds: 500));
      await t.pump();
      await t.tap(find.text('Абай даңғылы 150'));
      for (var i = 0; i < 5; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }

      final prepare = server.requests.where((r) => r.path == '/orders/prepare');
      expect(prepare, hasLength(1));
      final sent = prepare.single.data as Map<String, dynamic>;
      expect(sent['deliveryLatitude'], _home.latitude);
      expect(sent['deliveryLongitude'], _home.longitude);

      // No service fee row in any language (platformFee is the cook's
      // commission, not part of what the customer pays).
      for (final label in ['Service fee', 'Сервис ақысы', 'Сервисный сбор']) {
        expect(find.textContaining(label), findsNothing);
      }
      expect(find.text(formatTenge(456)), findsNothing);

      Finder row(String label, String value) => find.ancestor(
        of: find.text(value),
        matching: find.ancestor(
          of: find.text(label),
          matching: find.byType(Row),
        ),
      );
      expect(row('Тағамдар', formatTenge(3800)), findsWidgets);
      expect(row('Жеткізу', formatTenge(1000)), findsWidgets);
      expect(row('Барлығы', formatTenge(4800)), findsWidgets);
      expect(find.text('Тапсырыс беру · ${formatTenge(4800)}'), findsOneWidget);
    } finally {
      FlutterError.onError = onError;
    }
  });
}
