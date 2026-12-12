# TapTamaq — App Store / Google Play шығару

Bundle ID / applicationId: `com.taptamaq.app` (бұрынғы листингтер жаңарады).
Нұсқа: `pubspec.yaml` → `version: 1.1.0+N`. Build нөмірін Codemagic өзі көтереді.

## 1. API адресі
Әдепкі адрес `lib/core/config/env.dart` ішінде. Build кезінде ауыстыру:
`--dart-define=API_BASE_URL=https://api.taptamak.duckdns.org/api/v1`.
`codemagic.yaml` осы адресті қолданады — сервер іске қосылғанша тег қоймаңыз.

## 2. Android қолтаңбасы
- Google Play бұрынғы **upload key**-ді күтеді. Ескі `.jks` файлы болса:
  `android/key.properties.example` → `android/key.properties` көшіріп толтырыңыз
  (Codemagic-те: Code signing identities → Android keystores → `taptamaq_upload_keystore`).
- Кілт жоғалса: Play Console → Setup → App signing → *Request upload key reset*,
  жаңа кілт жасау: `keytool -genkey -v -keystore upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload`.
- Codemagic env group `tap_tamaq_android`: `GCLOUD_SERVICE_ACCOUNT_CREDENTIALS` (Play service account JSON).

## 3. iOS
- Codemagic integration `TapTamaq App Store Connect2`, group `tap_tamaq_ios` (бұрынғыдай).
- `ios/Runner/PrivacyInfo.xcprivacy` қосылған. App Store Connect → App Privacy бөлімін
  осы тізіммен сәйкестендіріңіз: аты, телефон, мекенжай, нақты орын, фото, user ID,
  сатып алу тарихы, пайдаланушы контенті (барлығы app functionality, tracking жоқ).
- Аккаунтты өшіру қолданбаның ішінде бар (Профиль → Аккаунтты өшіру) — Apple 5.1.1(v).
- Review үшін тест аккаунттарын (клиент + аспаз) App Review Information-ға жазыңыз.

## 4. Шығару
```
git tag v1.1.0 && git push --tags   # екі workflow да іске қосылады
```
iOS → TestFlight (Internal Testers), Android → Play internal track (draft).

## 5. Иконка / splash
Көзі: `assets/branding/`. Қайта жасау:
`dart run flutter_launcher_icons && dart run flutter_native_splash:create`.
