import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taptamaq/core/api/api_client.dart';
import 'package:taptamaq/core/providers.dart';
import 'package:taptamaq/core/utils/format.dart';
import 'package:taptamaq/features/auth/application/auth_controller.dart';
import 'package:taptamaq/features/auth/data/auth_models.dart';
import 'package:taptamaq/features/basket/data/basket.dart';
import 'package:taptamaq/features/basket/data/cook_open_status.dart';
import 'package:taptamaq/features/checkout/presentation/checkout_screen.dart';
import 'package:taptamaq/features/cooks/data/cook_models.dart';
import 'package:taptamaq/features/cooks/data/cooks_repository.dart';
import 'package:taptamaq/features/cooks/presentation/cook_menu_screen.dart';
import 'package:taptamaq/features/geo/data/geo.dart';

import 'api_client_test.dart' show MemoryTokens;
import 'helpers.dart';

/// Whether this build carries the test-account exemption.
const _buildHasExemption = bool.fromEnvironment(
  'EXEMPT_BUILD',
  defaultValue: true,
);

const _listedAdmin = '42dc7cb0-93cf-4f09-9989-917c7999f726';
const _otherAdmin = 'another-admin';

const _home = LatLng(43.225, 76.89);
const _farPoint = LatLng(43.255, 76.89); // about 3.3 km north of _home

class _SignedInAdmin extends AuthController {
  _SignedInAdmin(this.id);
  final String id;

  @override
  AuthState build() => AuthState(
    status: AuthStatus.signedIn,
    user: AppUser(id: id, firstName: 'Admin', role: UserRole.admin),
  );
}

class _Server implements HttpClientAdapter {
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions o,
    Stream<List<int>>? body,
    Future<void>? cancel,
  ) async {
    requests.add(o);
    final data = switch (o.path) {
      '/geo/search' => [
        {
          'lat': _home.latitude,
          'lng': _home.longitude,
          'displayName': 'Абай даңғылы 150, Алматы',
          'street': 'Абай даңғылы',
          'houseNumber': '150',
          'city': 'Алматы',
          'precise': true,
        },
      ],
      '/orders/prepare' => {
        'itemsTotal': 1500,
        'deliveryFee': 1000,
        'discountAmount': 0,
        'totalAmount': 2500,
      },
      _ => null,
    };
    return ResponseBody.fromString(
      jsonEncode(
        data == null
            ? {'statusCode': 404, 'message': 'not found'}
            : {'data': data},
      ),
      data == null ? 404 : 200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  for (final (id, name, allowed) in [
    (_listedAdmin, 'listed admin', _buildHasExemption),
    (_otherAdmin, 'other admin', false),
  ]) {
    final outcome = allowed ? 'can' : 'cannot';

    testWidgets('$name $outcome add a dish of a cook 3.3 km away', (t) async {
      t.view.physicalSize = const Size(1080, 3000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await pump(t, const CookMenuScreen(cookId: 'far'), [
        authControllerProvider.overrideWith(() => _SignedInAdmin(id)),
        cookMenuProvider('far').overrideWith(
          (ref) async => CookMenu(
            cook: CookSummary(
              id: 'far',
              businessName: 'Алыс',
              latitude: _farPoint.latitude,
              longitude: _farPoint.longitude,
            ),
            dishes: const [Dish(id: 'd1', name: 'Манты', price: 1500)],
          ),
        ),
        userLocationProvider.overrideWith((ref) async => _home),
        basketProvider.overrideWith((ref) async => Basket.empty),
      ]);
      expect(find.text('Манты'), findsOneWidget);
      expect(find.text('Себетке'), allowed ? findsOneWidget : findsNothing);
    });

    testWidgets('$name $outcome send an order to a cook 3.3 km away', (
      t,
    ) async {
      t.view.physicalSize = const Size(1080, 4000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      // Known debug warning, see checkout_screen_test.dart.
      final onError = FlutterError.onError;
      FlutterError.onError = (d) {
        if (d.exceptionAsString().contains('ListTile background color')) return;
        onError?.call(d);
      };
      try {
        final server = _Server();
        final tokens = MemoryTokens();
        await pump(t, const CheckoutScreen(), [
          authControllerProvider.overrideWith(() => _SignedInAdmin(id)),
          tokenStorageProvider.overrideWithValue(tokens),
          apiClientProvider.overrideWithValue(
            ApiClient(
              tokens: tokens,
              dio: Dio(BaseOptions(baseUrl: 'http://test'))
                ..httpClientAdapter = server,
            ),
          ),
          basketProvider.overrideWith(
            (ref) async => Basket.fromJson({
              'groups': [
                {
                  'cook': {'id': 'far', 'businessName': 'Алыс'},
                  'items': [
                    {
                      'id': 'i1',
                      'quantity': 1,
                      'dish': {'id': 'd1', 'name': 'Манты', 'price': 1500},
                    },
                  ],
                },
              ],
            }),
          ),
          basketCookStatusProvider.overrideWith(
            (ref) async => const {
              'far': CookOpenStatus(
                cookId: 'far',
                name: 'Алыс',
                isOpen: true,
                location: _farPoint,
              ),
            },
          ),
          userLocationProvider.overrideWith((ref) async => null),
        ]);
        await t.enterText(find.byType(TextField).last, '7071234567');
        await t.pump();
        await t.enterText(find.byType(TextField).first, 'Абай 150');
        await t.pump(const Duration(milliseconds: 500));
        await t.pump();
        await t.tap(find.text('Абай даңғылы 150'));
        for (var i = 0; i < 5; i++) {
          await t.pump(const Duration(milliseconds: 50));
        }
        await t.tap(
          find.text('Тапсырыс беру · ${formatTenge(2500)}'),
          warnIfMissed: false,
        );
        for (var i = 0; i < 5; i++) {
          await t.pump(const Duration(milliseconds: 50));
        }
        final orders = server.requests.where(
          (r) =>
              r.method == 'POST' &&
              r.path.startsWith('/orders') &&
              r.path != '/orders/prepare',
        );
        expect(orders, allowed ? hasLength(1) : isEmpty);
        await t.pump(const Duration(seconds: 10)); // let the snack bar go
      } finally {
        FlutterError.onError = onError;
      }
    });
  }
}
