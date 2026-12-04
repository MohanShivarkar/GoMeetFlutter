# LoveCloud / GoMeet — Product Information

## What this project is

LoveCloud is a dating and social-connection app built with Flutter. Its core experience is helping people discover profiles, like or pass on potential matches, and continue conversations through chat and calls. The repository/package is also referred to as GoMeet (`dating` is the Flutter package name).

The codebase contains a mature, broad legacy app alongside a newer browser/PWA-focused experience. The legacy app has screens and integrations for discovery, profiles, communication, and monetization. The newer web auth screens and route shell are a separate layer and are not all connected to the main app entry point yet.

## Product capabilities in the codebase

The following areas are represented by application screens, providers/cubits, models, API endpoints, or supporting documentation. This is a repository-level inventory, not a claim that every feature has been verified against a live backend or works on every platform.

- **Account and onboarding:** splash, introductory onboarding, registration/profile setup, login, phone/OTP-related flows, and password recovery.
- **Discovery and matching:** profile browsing, swipe/like/pass flows, matches, likes, filters, and a map-based discovery screen.
- **Profiles and safety controls:** view/edit profile, profile details, favorites, block list, and report-related API/model code.
- **Communication:** Firestore-backed chat, call signaling, Agora video calling, audio calling, and notification-related code.
- **Premium and virtual economy:** premium plans, wallet, coin purchase/history, gifts, referrals, and payout-related screens/models.
- **Supporting experience:** localization, light/dark theme, offline banner, and Google Mobile Ads integration.
- **Web/PWA:** installable web manifest, browser-safe auth service code, responsive narrow-screen layout, and platform-specific camera, location, permission, and notification service implementations.
- **Administration/backend:** PHP admin panel, PHP API endpoints, payment-provider folders, and a SQL schema are included in the repository.

## Main user flow

At startup, `lib/main.dart` initializes Flutter, runs local-storage migrations, initializes Firebase, configures persistent Firebase Auth on web, and starts the app. The initial widget is `CorePwaHomeScreen`. That screen checks locally stored user details:

1. A stored session is sent to the legacy home route.
2. Without a stored session, the app checks the onboarding preference and sends the user to onboarding or the legacy auth screen.
3. Login and profile setup then lead into the legacy app experience.

The app also contains newer email/password and Google web auth screens under `lib/features/auth/`. A separate GoRouter configuration defines `/sign-in`, `/sign-up`, discovery, chat, profile, and settings routes. However, the current `MaterialApp` in `lib/main.dart` uses the legacy named-route generator (`lib/core/routes.dart`), not that GoRouter configuration. Several routes in the GoRouter file still render placeholder screens. Treat that route set as an in-progress shell, not as the complete live navigation flow.

## Technology and integrations

- **Client:** Flutter and Dart (`pubspec.yaml` requires Dart `>=3.2.0 <4.0.0`).
- **State management:** a mixture of `flutter_bloc`/Cubit and Provider, with some GetX usage.
- **Authentication and realtime data:** Firebase Core, Firebase Authentication, Cloud Firestore, and Firebase Messaging packages.
- **HTTP/API:** Dio-based client code connects to a configurable PHP API; the PHP admin/API code and SQL schema are in this repository.
- **Calls and location:** Agora RTC, Google Maps, geolocation, and geocoding packages.
- **Payments and engagement:** Razorpay, web-based payment flows, wallet/coin APIs, ads, and notification-related integrations.
- **Web packaging:** Flutter web with a PWA manifest and web-specific service implementations.

Runtime API configuration is defined in `lib/core/config.dart`; backend/Firebase configuration must be supplied for the target environment. Do not copy credentials or deployment secrets into this document.

## Repository map

| Path | Purpose |
| --- | --- |
| `lib/main.dart` | App bootstrap, Firebase initialization, providers, and root widget |
| `lib/core/routes.dart` | Active legacy named-route generator |
| `lib/core/router/` | Separate GoRouter route shell; not currently wired into `main.dart` |
| `lib/presentation/screens/` | Main legacy UI: onboarding, discovery, chat, profiles, premium, and calls |
| `lib/Logic/` | Cubits, providers, and payment-related logic |
| `lib/features/` | Newer auth and app-shell screens/services |
| `lib/platform/` | Platform-aware camera, location, permission, and notification services |
| `lib/data/` | Local persistence and data models |
| `lib/presentation/firebase/` | Firebase chat, auth, and call-related code |
| `lib/payment/`, `lib/paypal/` | Client payment screens and integrations |
| `admin_panel/` | PHP administration UI, API endpoints, and payment-provider code |
| `database/gomeet_schema.sql` | SQL schema used by the backend/admin side |
| `assets/`, `lang/` | App assets, fonts, animations, and localization resources |
| `web/` | Flutter web entry point, PWA manifest, and icons |
| `test/` | Flutter unit/widget tests, including browser/PWA and platform-service tests |
| `docs/`, `FEATURES.md`, `Project_Features.csv` | Project notes and feature inventory; some notes describe earlier migration states |

## Development commands

Run these from the repository root with Flutter installed:

```powershell
flutter pub get
flutter run -d chrome
flutter test
flutter analyze
```

The repository also has a Windows helper at `scripts/web_dev.ps1`:

```powershell
.\scripts\web_dev.ps1 run
.\scripts\web_dev.ps1 analyze
.\scripts\web_dev.ps1 build
```

Its `build` command builds the web release and copies Flutter assets into the web build output. For mobile development, use Flutter's normal device selection and ensure the corresponding Firebase/platform configuration is available.

## Current implementation notes

- The Flutter project has Android, iOS, web, Windows, Linux, and macOS platform directories. Their presence does not guarantee feature parity; some integrations and screens are platform-specific.
- The web shell constrains app content to a phone-like width and uses web-aware service implementations for selected capabilities.
- `FEATURES.md` and `Project_Features.csv` are helpful inventories, but they describe intended or legacy capabilities. Check the current implementation and backend configuration before treating an item as production-ready.
- Some documentation under `docs/` records earlier PWA migration snapshots. Where it conflicts with the current bootstrap or route code, the source files listed above describe the current wiring.
- The checked-in `firestore.rules` currently grants broad read/write access to the listed collections. Replace it with appropriately authenticated, least-privilege rules before production deployment.

## Key files to open first

- App startup and providers: `lib/main.dart`
- Startup/session routing: `lib/presentation/screens/pwa/core_pwa_home_screen.dart`
- Active route generator: `lib/core/routes.dart`
- New web auth screens: `lib/features/auth/screens/`
- Feature summary: `FEATURES.md`
- Flutter dependencies and SDK constraints: `pubspec.yaml`
- API configuration: `lib/core/config.dart`
- Web/PWA branding: `web/manifest.json`

