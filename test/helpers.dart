import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taptamaq/core/i18n/i18n.dart';
import 'package:taptamaq/core/theme/app_theme.dart';
import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;

Future<void> pump(WidgetTester t, Widget child, List overrides) async {
  SharedPreferences.setMockInitialValues({'app.locale': 'kk'});
  // Load asset files with real IO once so later loads come from the cache.
  await t.runAsync(() => Translations.load(const Locale('kk')));
  final prefs = await SharedPreferences.getInstance();
  await t.pumpWidget(
    ProviderScope(
      overrides: [sharedPrefsProvider.overrideWithValue(prefs), ...overrides],
      child: MaterialApp(
        theme: buildAppTheme(),
        locale: const Locale('kk'),
        supportedLocales: supportedLocales,
        localizationsDelegates: const [
          TranslationsDelegate(),
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: child,
      ),
    ),
  );
  for (var i = 0; i < 5; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}
