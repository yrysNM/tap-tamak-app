# TapTamaq mobile (Flutter)

Flutter rewrite of `tap-tamak-app` (Nuxt + Capacitor). Same bundle ID
(`com.taptamaq.app`), so releases update the existing App Store / Google Play apps.

## Run

```bash
flutter pub get
flutter run                                   # production API (default)
flutter run --dart-define=API_BASE_URL=http://192.168.1.10:3000/api/v1   # local backend
```

Build-time settings (`lib/core/config/env.dart`), all passed with `--dart-define`:

| Key | Default |
|---|---|
| `API_BASE_URL` | `https://api.taptamak.duckdns.org/api/v1` |
| `SUPPORT_PHONE` | `+77064080244` |
| `KASPI_PAYMENT_NUMBER` | `+7 (706) 408-02-44` |
| `LEGAL_TERMS_VERSION` / `LEGAL_PRIVACY_VERSION` | `2026-06-28` |

When the backend moves to a new host, only `API_BASE_URL` changes. Planned production
host: `https://api.taptamak.duckdns.org/api/v1` (switch the default once it is deployed).

`DELIVERY_RADIUS_M` (default 2000) sets the delivery zone around Almaty center.

## Structure

```
lib/
  core/        config, API client (token refresh), secure storage, i18n, theme, shared widgets
  features/    auth, legal, profile, shell (bottom tabs), cook/verification, ...
  router.dart  role-based routing (port of auth.global.ts), unit-tested
assets/
  i18n/        ru/kk/en.json copied from the web app + extra_*.json for new keys
  legal/       legal documents converted from the .docx files
```

## Checks

```bash
flutter analyze
flutter test
```

## Status

- [x] Phase 1: project, theme, API layer, auth (login/register/role), i18n, legal, role routing
- [x] Phase 2: customer flow (cooks list + map, cook menu, basket, checkout with Kaspi, orders, profile, report/block)
- [x] Phase 3: cook flow (verification stepper, dashboard, working hours, menu/dishes, orders with next-step actions)
- [x] Phase 4: icons/splash, release signing, privacy manifest, Codemagic workflows, new-order alert (see RELEASE.md)

Address search uses the backend geo proxy (`GET /geo/search`, `GET /geo/reverse`,
see `tap-tamak/docs/geo-api.md`), not Photon directly.
