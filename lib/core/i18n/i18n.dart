import 'dart:convert';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Supported languages, in the order they appear in the language picker.
const supportedLocales = [Locale('ru'), Locale('kk'), Locale('en')];

const localeDisplayNames = {'ru': 'Русский', 'kk': 'Қазақша', 'en': 'English'};

/// Translations loaded from `assets/i18n/<lang>.json` (same files as the
/// former web app) plus `assets/i18n/extra_<lang>.json` for keys added in the
/// Flutter rewrite.
class Translations {
  Translations(this.locale, this._strings);

  final Locale locale;
  final Map<String, String> _strings;

  static Translations of(BuildContext context) =>
      Localizations.of<Translations>(context, Translations)!;

  /// Looks up [key] and substitutes `{name}` placeholders from [params].
  /// Unknown keys fall back to the key itself so missing strings are visible.
  String t(String key, [Map<String, Object?> params = const {}]) {
    var s = _strings[key] ?? key;
    if (params.isNotEmpty) {
      params.forEach((k, v) => s = s.replaceAll('{$k}', '${v ?? ''}'));
    }
    return s;
  }

  bool has(String key) => _strings.containsKey(key);

  static final _cache = <String, Translations>{};

  /// Loads once per language; later calls return synchronously, so a
  /// language switch repaints without a blank frame.
  static Future<Translations> load(Locale locale) {
    final cached = _cache[locale.languageCode];
    if (cached != null) return SynchronousFuture(cached);
    return _load(locale);
  }

  static Future<Translations> _load(Locale locale) async {
    final code = locale.languageCode;
    final base = await _readJson('assets/i18n/$code.json');
    final extra = await _readJson('assets/i18n/extra_$code.json');
    return _cache[code] = Translations(locale, {...base, ...extra});
  }

  static Future<Map<String, String>> _readJson(String path) async {
    try {
      final raw = await rootBundle.loadString(path);
      final map = json.decode(raw) as Map<String, dynamic>;
      // vue-i18n escapes literals like {'@'}; turn them back into plain text.
      final literal = RegExp(r"\{'([^']*)'\}");
      return map.map(
        (k, v) =>
            MapEntry(k, '$v'.replaceAllMapped(literal, (m) => m.group(1)!)),
      );
    } catch (_) {
      return {};
    }
  }
}

class TranslationsDelegate extends LocalizationsDelegate<Translations> {
  const TranslationsDelegate();

  @override
  bool isSupported(Locale locale) =>
      supportedLocales.any((l) => l.languageCode == locale.languageCode);

  @override
  Future<Translations> load(Locale locale) => Translations.load(locale);

  @override
  bool shouldReload(TranslationsDelegate old) => false;
}

extension TranslateContext on BuildContext {
  /// Shorthand: `context.t('l_Home')`.
  String t(String key, [Map<String, Object?> params = const {}]) =>
      Translations.of(this).t(key, params);
}

// ------------------------------------------------------------ locale state

final sharedPrefsProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('overridden in main()'),
);

class LocaleController extends Notifier<Locale> {
  static const _key = 'app.locale';

  @override
  Locale build() {
    final saved = ref.read(sharedPrefsProvider).getString(_key);
    if (saved != null) return Locale(saved);
    final device = PlatformDispatcher.instance.locale.languageCode;
    return supportedLocales.firstWhere(
      (l) => l.languageCode == device,
      orElse: () => const Locale('ru'),
    );
  }

  Future<void> set(Locale locale) async {
    state = locale;
    await ref.read(sharedPrefsProvider).setString(_key, locale.languageCode);
  }
}

final localeProvider = NotifierProvider<LocaleController, Locale>(
  LocaleController.new,
);
