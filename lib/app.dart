import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/i18n/i18n.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/application/auth_controller.dart';
import 'features/basket/data/basket.dart';
import 'features/update/update_gate.dart';
import 'router.dart';

class TapTamaqApp extends ConsumerWidget {
  const TapTamaqApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Per-user caches must not survive a change of account.
    ref.listen(authControllerProvider.select((s) => s.user?.id), (prev, next) {
      if (prev != next) ref.invalidate(basketProvider);
    });
    return MaterialApp.router(
      title: 'TapTamaq',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      routerConfig: ref.watch(routerProvider),
      builder: (_, child) => UpdateGate(child: child!),
      locale: ref.watch(localeProvider),
      supportedLocales: supportedLocales,
      localizationsDelegates: const [
        TranslationsDelegate(),
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
    );
  }
}
