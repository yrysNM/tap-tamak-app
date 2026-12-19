import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taptamaq/app.dart';
import 'package:taptamaq/core/i18n/i18n.dart';
import 'package:taptamaq/features/auth/application/auth_controller.dart';

class SignedOut extends AuthController {
  @override
  AuthState build() => const AuthState(status: AuthStatus.signedOut);
}

void main() {
  testWidgets('signed-out user lands on login and sees validation', (t) async {
    // A phone-sized screen, as on a real device.
    t.view.physicalSize = const Size(1170, 2532);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({'app.locale': 'kk'});
    final prefs = await SharedPreferences.getInstance();
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPrefsProvider.overrideWithValue(prefs),
          authControllerProvider.overrideWith(SignedOut.new),
        ],
        child: const TapTamaqApp(),
      ),
    );
    await t.pumpAndSettle();

    expect(find.text('TapTamaq-қа қош келдіңіз'), findsOneWidget);
    await t.tap(find.byType(FilledButton));
    await t.pumpAndSettle();
    expect(find.text('Міндетті өріс'), findsNWidgets(2));

    // Role screen is one tap away and goes straight to the form.
    await t.ensureVisible(find.text('Аккаунт жасау').last);
    await t.tap(find.text('Аккаунт жасау').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Аспаз'));
    await t.pumpAndSettle();
    expect(find.text('Аспаз ретінде тіркелу'), findsOneWidget);
  });
}
