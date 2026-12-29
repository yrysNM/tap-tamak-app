import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taptamaq/app.dart';
import 'package:taptamaq/core/api/api_client.dart';
import 'package:taptamaq/core/i18n/i18n.dart';
import 'package:taptamaq/core/providers.dart';
import 'package:taptamaq/features/auth/application/auth_controller.dart';
import 'package:taptamaq/features/auth/data/auth_models.dart';
import 'package:taptamaq/features/cooks/data/cook_models.dart';
import 'package:taptamaq/features/cooks/data/cooks_repository.dart';
import 'package:taptamaq/features/cooks/presentation/cook_menu_screen.dart';
import 'package:taptamaq/features/basket/data/basket.dart';
import 'package:taptamaq/features/geo/data/geo.dart';
import 'package:taptamaq/router.dart';

import 'api_client_test.dart' show MemoryTokens;
import 'helpers.dart';

/// Fake backend for one approved cook.
class _Server implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  final kitchen = <Map<String, Object?>>[];

  Iterable<RequestOptions> to(String path) =>
      requests.where((r) => r.path == path);

  @override
  Future<ResponseBody> fetch(
    RequestOptions o,
    Stream<List<int>>? body,
    Future<void>? cancel,
  ) async {
    requests.add(o);
    final Object data = switch (o.path) {
      '/cooks/me/verification' => {'verificationStatus': 'APPROVED'},
      '/orders' when o.queryParameters['as'] == 'customer' => {
        'items': [
          {
            'id': 'bought',
            'orderNumber': 'TT-77',
            'status': 'COOKING',
            'totalAmount': 4500,
            'items': <Object>[],
            'cook': {'id': 'other', 'businessName': 'Айгүл'},
          },
        ],
      },
      '/orders' => {'items': kitchen},
      '/cooks' => {'items': <Object>[]},
      '/cooks/me/stats' => {'pendingOrders': 0},
      _ => <String, Object?>{},
    };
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

Map<String, Object?> _newOrder(String id) => {
  'id': id,
  'orderNumber': 'K-$id',
  'status': 'AWAITING_COOK_ACCEPTANCE',
  'totalAmount': 3000,
  'createdAt': DateTime.now().toUtc().toIso8601String(),
  'items': <Object>[],
};

void main() {
  late _Server server;
  late MemoryTokens tokens;

  Future<ProviderContainer> start(WidgetTester t) async {
    SharedPreferences.setMockInitialValues({'app.locale': 'kk'});
    await t.runAsync(() => Translations.load(const Locale('kk')));
    final prefs = await SharedPreferences.getInstance();
    final dio = Dio(BaseOptions(baseUrl: 'http://test'))
      ..httpClientAdapter = server;
    final container = ProviderContainer(
      overrides: [
        sharedPrefsProvider.overrideWithValue(prefs),
        tokenStorageProvider.overrideWithValue(tokens),
        apiClientProvider.overrideWithValue(
          ApiClient(tokens: tokens, dio: dio),
        ),
        userLocationProvider.overrideWith((ref) async => null),
      ],
    );
    addTearDown(container.dispose);
    await container.read(authControllerProvider.notifier).restore();
    await t.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const TapTamaqApp(),
      ),
    );
    return container;
  }

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 12; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  /// Known, unrelated debug warning: the profile's ListTiles sit in a
  /// SurfaceCard without their own Material. Ignore only it.
  Future<void> ignoringTileWarning(Future<void> Function() body) async {
    final onError = FlutterError.onError;
    FlutterError.onError = (d) {
      if (d.exceptionAsString().contains('ListTile background color')) return;
      onError?.call(d);
    };
    try {
      await body();
    } finally {
      FlutterError.onError = onError;
    }
  }

  String at(ProviderContainer c) =>
      c.read(routerProvider).routerDelegate.currentConfiguration.uri.path;

  setUp(() {
    server = _Server();
    tokens = MemoryTokens();
    tokens.map.addAll({
      'a': 'access',
      'r': 'refresh',
      'u': jsonEncode({
        'id': 'u1',
        'firstName': 'Дана',
        'role': 'COOK',
        'verificationStatus': 'APPROVED',
      }),
    });
  });

  testWidgets('cook switches to client mode, sees own purchases, comes back', (
    t,
  ) async {
    await ignoringTileWarning(() async {
      final c = await start(t);
      await settle(t);
      expect(at(c), '/cook/dashboard');

      await t.tap(find.text('Профиль'));
      await settle(t);
      await t.tap(find.text('Клиент режиміне өту'));
      await settle(t);
      expect(at(c), '/home');

      await t.tap(find.text('Тапсырыстар'));
      await settle(t);
      expect(at(c), '/orders');
      expect(find.textContaining('TT-77'), findsWidgets);
      expect(
        server
            .to('/orders')
            .where((r) => r.queryParameters['as'] == 'customer'),
        isNotEmpty,
      );

      // Android may kill the app while they pay in Kaspi: the mode is kept.
      expect(jsonDecode(tokens.map['u']!)['clientMode'], isTrue);

      await t.tap(find.text('Профиль'));
      await settle(t);
      await t.tap(find.text('Аспаз режиміне өту'));
      await settle(t);
      expect(at(c), '/cook/dashboard');
      expect(jsonDecode(tokens.map['u']!)['clientMode'], isFalse);
      await t.pumpWidget(const SizedBox());
    });
  });

  testWidgets('a kitchen order arriving in client mode is shown and opens', (
    t,
  ) async {
    await ignoringTileWarning(() async {
      final user = jsonDecode(tokens.map['u']!) as Map<String, dynamic>;
      tokens.map['u'] = jsonEncode({...user, 'clientMode': true});
      final c = await start(t);
      await settle(t);
      expect(at(c), '/home');
      expect(find.textContaining('Жаңа тапсырыс: '), findsNothing);

      server.kitchen.add(_newOrder('1'));
      await t.pump(const Duration(seconds: 15));
      await settle(t);
      final banner = find.textContaining('Жаңа тапсырыс: 1');
      expect(banner, findsOneWidget);

      await t.tap(banner);
      await settle(t);
      expect(at(c), '/cook/orders');
      expect(find.text('№ K-1'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });
  });

  testWidgets('a kitchen order is announced over the basket screen too', (
    t,
  ) async {
    await ignoringTileWarning(() async {
      final user = jsonDecode(tokens.map['u']!) as Map<String, dynamic>;
      tokens.map['u'] = jsonEncode({...user, 'clientMode': true});
      final c = await start(t);
      await settle(t);
      c.read(routerProvider).push('/basket');
      await settle(t);
      server.kitchen.add(_newOrder('1'));
      await t.pump(const Duration(seconds: 15));
      await settle(t);
      expect(find.textContaining('Жаңа тапсырыс!'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });
  });

  testWidgets('customers get no switch and no kitchen requests', (t) async {
    await ignoringTileWarning(() async {
      tokens.map['u'] = jsonEncode({
        'id': 'u2',
        'firstName': 'Клиент',
        'role': 'USER',
      });
      final c = await start(t);
      await settle(t);
      expect(at(c), '/home');
      await t.pump(const Duration(seconds: 16));
      expect(server.to('/orders'), isEmpty);
      await t.tap(find.text('Тапсырыстар'));
      await settle(t);
      // The server version before this feature refuses unknown parameters.
      expect(
        server.to('/orders').every((r) => !r.queryParameters.containsKey('as')),
        isTrue,
      );
      await t.tap(find.text('Профиль'));
      await settle(t);
      expect(find.text('Аспаз режиміне өту'), findsNothing);
      expect(find.text('Клиент режиміне өту'), findsNothing);
      await t.pumpWidget(const SizedBox());
    });
  });

  testWidgets('own kitchen can be looked at but not ordered from', (t) async {
    CookMenu menu({required bool own}) => CookMenu.fromJson({
      'cook': {
        'id': 'c1',
        'businessName': 'Дана',
        'isAvailable': true,
        'isOwn': own,
      },
      'dishes': [
        {'id': 'd1', 'name': 'Манты', 'price': 1500},
      ],
    });
    for (final own in [true, false]) {
      await pump(t, CookMenuScreen(key: ValueKey(own), cookId: 'c$own'), [
        cookMenuProvider('c$own').overrideWith((ref) async => menu(own: own)),
        userLocationProvider.overrideWith((ref) async => null as LatLng?),
        basketProvider.overrideWith((ref) async => Basket.empty),
      ]);
      await t.scrollUntilVisible(find.text('Манты'), 200);
      await t.pump();
      expect(find.text('Өз тағамыңыз'), own ? findsOneWidget : findsNothing);
      expect(find.text('Себетке'), own ? findsNothing : findsOneWidget);
      await t.pumpWidget(const SizedBox());
    }
  });

  group('routing', () {
    AuthState cook(VerificationStatus vs) => AuthState(
      status: AuthStatus.signedIn,
      user: const AppUser(id: '1', firstName: 'A', role: UserRole.cook),
      verificationStatus: vs,
      clientMode: true,
    );

    test('client mode opens customer pages, also before approval', () {
      for (final vs in VerificationStatus.values) {
        expect(resolveRedirect(cook(vs), '/splash'), '/home');
        expect(resolveRedirect(cook(vs), '/checkout'), isNull);
        expect(resolveRedirect(cook(vs), '/cook/orders'), '/home');
      }
    });
  });
}
