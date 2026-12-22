/// Build-time configuration.
///
/// Pass values with `--dart-define`, e.g.
/// `flutter run --dart-define=API_BASE_URL=https://api.example.kz/api/v1`.
/// Moving the backend to another host only requires changing API_BASE_URL.
class Env {
  Env._();

  /// Same as the version name in pubspec.yaml (a test keeps them equal).
  /// The server compares it with the oldest version it still allows.
  static const appVersion = '1.1.7';

  static const apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://api.taptamak.duckdns.org/api/v1',
  );

  static const supportPhone = String.fromEnvironment(
    'SUPPORT_PHONE',
    defaultValue: '+77064080244',
  );

  static const kaspiPaymentNumber = String.fromEnvironment(
    'KASPI_PAYMENT_NUMBER',
    defaultValue: '+7 (706) 408-02-44',
  );

  /// Versions of the legal documents the user accepts on registration.
  static const legalTermsVersion = String.fromEnvironment(
    'LEGAL_TERMS_VERSION',
    defaultValue: '2026-06-28',
  );
  static const legalPrivacyVersion = String.fromEnvironment(
    'LEGAL_PRIVACY_VERSION',
    defaultValue: '2026-06-28',
  );

  /// Delivery zone: circle around Almaty center (same as the web app).
  static const _deliveryRadiusM = int.fromEnvironment(
    'DELIVERY_RADIUS_M',
    defaultValue: 2000,
  );
  static double get deliveryRadiusKm => _deliveryRadiusM / 1000;

  /// Origin of the API (without `/api/v1`), used to resolve relative upload URLs.
  static String get apiOrigin {
    final uri = Uri.parse(apiBaseUrl);
    return uri.replace(path: '').toString().replaceAll(RegExp(r'/$'), '');
  }

  /// Turns a relative upload path from the API into an absolute URL.
  static String? resolveMediaUrl(String? url) {
    if (url == null || url.isEmpty) return null;
    if (url.startsWith('http://') || url.startsWith('https://')) return url;
    return url.startsWith('/') ? '$apiOrigin$url' : '$apiOrigin/$url';
  }
}
