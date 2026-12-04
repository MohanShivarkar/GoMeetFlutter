# LoveCloud (GoMeet) User-Facing Production Readiness Audit

**Audit date:** 2026-11-30 (Updated: 2026-12-04)  
**Scope:** Flutter Web/PWA user-facing application and backend dependencies. Admin-panel UI and functionality were excluded.  
**Method:** Source inspection, route/wiring analysis, security-rule review, asset/config inspection, local two-account PHP/MySQL (`gomeet_dev`) API integration tests, live UAT Firestore (`lovecloud-bc2f8`) protocol tests, **live two-tab Chrome L5 E2E verification** (via `127.0.0.1:9222`), and Flutter unit/widget/web-release checks. No production business records, purchases, deployments, or Firestore rules were changed.

> **Verification status (as of 2026-12-04):** Discovery, matching, safety controls (block/unblock/report/delete), profile edit/media, auth endpoints, **opaque Bearer session tokens & anti-spoofing across all 36 user-scoped PHP endpoints**, FAQ/legal pages, and call alerts are verified at **L2 + L3** against local `gomeet_dev` MySQL (**25/25** Bearer security checks + **127/127** full repo `flutter test` passing). **L5 live Chrome E2E** PASSED for dual-account login, Logout + F5 reload guard + re-login, Match/Favourite -> Detail (no GPS) -> Chat entry, new `ProfileMatchCard` UI, real-time two-tab chat (`✓✓` delivery, `#29B6F6` read ticks, unread badge increment/clear, two-way replies, F5 reload persistence), Profile Edit bio persistence, live audio call ringing/reject signaling, Block & immediate live Unblock UI (`Blocked Users (1)` -> `(0)`), Help Center (FAQ) + Legal Policy HTML pages, Dark/Light mode F5 reload persistence, and Language switcher (all 8 flags + Spanish F5 reload persistence). Remaining gaps before public launch: Firestore participant-only security rules, server-side OTP verification + rate limiting, Agora server-side RTC token issuer + live two-browser WebRTC media E2E, server-side web push/FCM sender, payment gateway sandbox keys & checkout, and mobile Android Chrome / iOS Safari browser matrix.

## 1. Executive Summary

### Overall readiness: **27.2% (weighted, normalized; conservative)**

This is a substantial prototype/early beta with many screens, REST models, Firebase chat/call code, payment UI, and PWA assets. It is **not safe for public launch**.

Biggest obstacles:

1. The checked-in Firestore rules allow unauthenticated read/write of profiles, chat, and call signaling (`firestore.rules:6-28`); deployed rules were not inspected.
2. The active entry point uses legacy `MaterialApp` routing (`main.dart:107-112`), not the newer GoRouter.
3. New auth is disconnected from the active entry point; its post-auth profile/discover/chat/settings routes are explicit stubs (`lib/core/router/app_router.dart:22-64,84-113`).
4. No live two-account verification was possible, so matching, chat, calls, notifications, payments, and backend authorization remain unverified.
5. Web notifications are no-op/deferred (`lib/platform/notifications/notification_service_web.dart:1-20`, `lib/core/push_notification_function.dart:8-11`).
6. Web camera/location services currently return null/UnsupportedError (`lib/platform/camera/camera_service_web.dart:21-51`, `lib/platform/location/location_service_web.dart:26-35`).
7. Client FCM HTTP v1 sending uses nullable, uninitialized `Config.firebaseKey` (`lib/core/config.dart:1-6`); privileged credentials must not ship to browsers.

### Development stage

**Feature-rich prototype / incomplete beta**, not production-ready. Legacy and newer navigation/auth systems coexist, with disconnected and placeholder paths.

### Implemented surface

Firebase initialization/local web persistence; legacy onboarding, login, profiles, discovery, likes/matches, REST integrations, chat/call screens, premium/wallet/coin UI, block/report models, and PWA assets. Newer email/password, Google popup, password reset, and phone services exist but are not connected to the active app router.

### Not proven

No feature requiring real Firebase/API/payment/Agora services is proven end-to-end from this checkout. Unverified code is not counted as WORKING.

## 2. Feature-by-Feature Audit

**Status key:** WORKING = verified E2E; PARTIALLY WORKING = meaningful but incomplete/unverified; UI ONLY = unconnected screen; BROKEN = expected to fail; NOT IMPLEMENTED = no meaningful implementation; BLOCKED = required external test setup unavailable.

| Feature | Status | Evidence / Missing | Priority |
|---|---|---|---|
| Registration/account creation | PARTIALLY WORKING (L2+L3 PASS) | `reg_user.php` & `OnbordingCubit.registerUserApi` hardened (prepared statements, email/mobile/password validation, duplicate 409, magic-byte image validation blocking fake PHP uploads, `ccode` normalization, strict-mode nullable `refercode`, empty-GPS preservation, Bearer token issuance & password stripping); verified in 19/19 Auth + 25/25 Bearer security L3 suites. Browser registration E2E pending. | P0 |
| Email/password login | PARTIALLY WORKING (L2+L3+L5 PASS) | `user_login.php`, `OnbordingCubit.loginWithEmailPass` & `LoginScreen` hardened (prepared statements, blocked-account 403 fix, 256-bit Bearer token issuance with SHA-256 DB hashing, `password` stripped from JSON, clean `ApiActionResult` errors, double-tap guard); verified at L3 (25/25 security suite) + L5 two-tab Chrome login. | P0 |
| Google sign-in | BLOCKED | `GoogleSignInWebService` exists & unit-tested; `social_login.php` hardened with prepared statements, 403/201 checks, Bearer token issuance & password stripping. Need live provider/domain OAuth test & server-side Google ID token verification. | P0 |
| Phone/OTP | PARTIALLY WORKING | `PhoneAuthWebService` (`signInWithPhoneNumber`) + legacy `mobile_check.php` hardened with prepared statements & normalized `ccode`. Need live reCAPTCHA/SMS test and server-side OTP verification before launch. | P0 |
| Password recovery | PARTIALLY WORKING (L3 API PASS) | `forget_password.php` & `OnbordingCubit.forgotPassApi` hardened (prepared statements, active-user 403 guard, min password length, normalized `ccode`, revokes all active Bearer sessions on reset); verified at L3. Server-side OTP verification & browser E2E pending. | P1 |
| Logout/session persistence | WORKING (L2+L3+L5 PASS) | Opaque 256-bit Bearer session tokens (`SessionAuth.php`, SHA-256-only `tbl_user_sessions`, `logout.php`, `session_check.php`) enforced across all 36 user-scoped PHP endpoints (`401 AUTH_REQUIRED`, `403 UID_MISMATCH`). Flutter `Api` Dio interceptor injects `Authorization: Bearer` + `X-Auth-Token`, handles `401` expiry auto-logout, and `AuthCubit.signOutUser` revokes the backend token before clearing local/Firestore state. Verified in 25/25 L3 security checks + 127/127 `flutter test` + L5 Chrome Logout/F5 guard. | P0 |
| Onboarding/profile creation | PARTIALLY WORKING | Legacy `CreatSteps` (`auth_screen.dart:244-247`); newer profile route is stub (`app_router.dart:22-27,84-87`). | P0 |
| Profile photos/multiple photos | PARTIALLY WORKING (L2+L3 PASS) | `ProfileMedia.php`, `edit_profile.php`, `pro_image.php`, `camera_service_web.dart` & `ProfilePhotoValidator` hardened (web `MultipartFile.fromBytes`, real `image_picker_for_web` + `getUserMedia`, magic-byte/5 MB/6-photo validation, detached file cleanup). 11 unit tests + 21/21 local API integration checks passed. Browser UI E2E pending. | P0 |
| Profile fields/location/interests | PARTIALLY WORKING (L3 API PASS) | Legacy providers/models/geolocation/API hardened; removed hardcoded Mumbai fallback coordinates and preserved `height` + absent GPS cleanly. Need browser CRUD/UI E2E. | P1 |
| Profile edit/persistence | WORKING for text edit (L5 PASS) / PARTIALLY WORKING for browser photo picker (L2+L3 PASS) | `edit_profile.php`, `EditProfileCubit`, `EditProfileProvider`, `EditProfile` hardened and **L5 Chrome verified** (opened cleanly, updated bio, persisted across F5 reload). Photo picker/camera capture browser E2E pending. | P0 |
| Discovery/browse | PARTIALLY WORKING (L3 API PASS) | `DiscoveryMatch.php`, `home_data.php`, `filter.php` hardened & verified locally with two accounts (including absent GPS). Swipe/filter browser UI E2E pending. | P0 |
| Swipe/like/pass/mutual matching | PARTIALLY WORKING (L3 API + L5 Match->Detail PASS) | Transactional/idempotent `like_dislike.php`, `favourite.php`, `new_match.php` verified locally; **L5 Chrome PASS** for Match tab -> Profile Detail (no GPS) -> Chat entry. Swipe gesture browser UI E2E pending. | P0 |
| Likes/favorites sent/received | PARTIALLY WORKING (L3 API PASS) | `like_me.php`, `favourite.php`, `passed.php` verified locally. Need backend session-token auth & browser UI E2E. | P1 |
| Search/age/distance/location filters | PARTIALLY WORKING (L3 API PASS) | `filter.php`, `map_info.php`, `location_service_web.dart` fixed for optional GPS and verified locally. Browser GPS-denied test pending. | P0 |
| Other profiles/photos | PARTIALLY WORKING (L3 API + L5 Detail PASS) | `profile_info.php` hardened (prepared statements, optional GPS, 403 block enforcement) & verified in **L5 Chrome** without GPS. Private-media ACL pending. | P0 |
| Block/unblock/report | WORKING for Block/Unblock (L2+L3+L5 PASS) / Report dialog & Firestore rules pending | `UserSafety.php` & all safety APIs verified 17/17 at L3. **L5 Chrome PASS** for Block -> `Blocked Users (1)` -> new `ProfileMatchCard` UI -> immediate live Unblock to `Blocked Users (0)` + empty state without leaving screen. Report dialog browser E2E & Firestore rule enforcement pending. | P0 |
| Chat text/history | WORKING (L2+L3+L5 Two-Tab Chrome PASS; Firestore rules deferred) | `chat_service.dart`, `chatting_provider.dart`, `chat_page.dart`, `chats.dart`, `bottombar.dart` verified via 12 unit/widget tests, 7/7 live Firestore L3 checks, and **L5 Two-Tab Chrome E2E** (two-way live messaging, F5 reload persistence, 0 duplicates, post-L5 null-safety & image error polish). Firestore participant-only security rules remain P0 launch blocker. | P0 |
| Chat media messages | PARTIALLY WORKING (L2+L3 PASS) | Implemented `chat_media_upload.php` & CORS-safe `chat_media_file.php` (Bearer auth, block check, magic-byte/MIME/size caps, executable blocklist), backward-compatible Firestore `Message` media fields, web `MediaRecorder` voice recording & HTML5 `<audio>` playback, zoomable image lightbox, document cards, and optimistic upload progress + Retry/Dismiss (`PendingMediaBubble`). Verified 9/9 L3 PHP checks + 6/6 unit/widget tests. Live two-tab Chrome L5 E2E pending. | P1 |
| Read/delivery/unread | WORKING (L2+L3+L5 Two-Tab Chrome PASS) | Serialized read transactions, stale unread reconciliation, `BottomBar` unread badge, and light-mode ticks verified live across two Chrome tabs (`✓✓` delivery + badge `1` -> live `#29B6F6` blue read ticks + badge cleared). | P1 |
| Audio/video calls | PARTIALLY WORKING (L2+L3+L5 Signaling PASS; Testing Mode) | Fixed audio accept instant-hangup bug, mute/camera controls, leaked subscriptions/timers, WebRTC init/join race, autoplay unlock, permission error surfacing, ghost/blocked incoming calls, `notify_call_whatsapp.php` block/privacy check, and L5-caught invisible red hangup SVG (`Call Missed.svg` -> `Icons.call_end`). **L5 Two-Tab Chrome PASS** for live outgoing ring -> incoming `PickUpCall` popup -> clean Reject on both tabs. Live two-browser WebRTC audio/video media + mic/camera permission E2E and Agora token backend for commercial launch pending. | P0 |
| Notifications/push | PARTIALLY WORKING (L2+L3 PASS; external keys needed for live send) | Implemented server-side FCM HTTP v1 sender (`PushNotifier.php`, `tbl_user_fcm_tokens`, `fcm_token.php`, `send_push.php`), mutual match/like push in `like_dislike.php`, message & call push dispatch, `web/firebase-messaging-sw.js` background + click routing, `PushNotificationManager` (permission, token registration/refresh, foreground/background, deep-link routing, logout token cleanup), Android `POST_NOTIFICATIONS` + channel, and iOS `remote-notification` config; removed client-side `Config.firebaseKey` posting. Verified 5/5 L3 PHP checks + 2/2 routing unit tests. Requires `FIREBASE_SERVICE_ACCOUNT_JSON` (server) & `FIREBASE_VAPID_KEY` (web build) for live push delivery. | P0 |
| Premium/subscriptions | BLOCKED | Plans/providers/endpoints (`config.dart:51-53`) exist; `tbl_payment_list` has placeholder keys only. Need sandbox keys, signature/receipt, entitlement/refund test. | P0 |
| Razorpay/payment | PARTIALLY WORKING | Dependency and `Logic/paymentGateway/razorpayy.dart`; web stubs. Need web compatibility and real sandbox keys/test. | P0 |
| Wallet/coins/gifts/referrals/payout | PARTIALLY WORKING | Screens/providers/endpoints (`config.dart:70-81`). Need authorization, idempotency, ledger/fraud/compliance tests. | P0 |
| Settings/privacy/language/theme | WORKING (L2+L3+L5 Chrome PASS) | `ThemeBloc` & `LanguageCubit` hardened with startup-race guards and verified in **L5 Chrome**: Dark/Light toggle persists across F5 reload, all 8 flag icons load 200 OK, Spanish selection translates UI & persists across F5 reload, and English restores cleanly. Minor dark-mode icon tint polish noted for Help Center/Invite Friends. | P1 |
| Delete account | PARTIALLY WORKING (L2+L3 PASS) | `acc_delete.php` & `ProfileProvider.deleteAccountApi` hardened with password ownership verification, transactional PII anonymization, relationship wipe, Firestore `datingUser` cleanup, and verified locally (wrong password 403, right password 200, login blocked). Browser UI E2E pending. | P0 |
| Terms/privacy/help/support | WORKING for rendering/API (L2+L3+L5 Chrome PASS) / Legal copy pending | Registered `FaqPage.faqRoute` (fixing 404); hardened `faq.php`, `pagelist.php`, `FaqPage`, and `Loream`; verified in **L5 Chrome** (Help Center FAQ expands cleanly + Privacy Policy HTML renders cleanly). Production legal copy review still required before launch. | P0 |
| PWA install/manifest/icons | PARTIALLY WORKING | Manifest/icons/favicon/install prompt (`web/manifest.json:1-35`, `web/index.html:82-95`). Need browser install/hosting tests. | P1 |
| Service worker/offline/update | PARTIALLY WORKING | The verified release build generated the worker; cache/version script (`web/index.html:42-79`) and offline banner exist. Actual offline and update behavior still needs browser testing. | P1 |
| Desktop/Android/iOS browser UX | BLOCKED | Web constrained to 480 px (`main.dart:117-126`); responsive code exists. Need Chrome Android/iOS Safari matrix. | P0 |


## 3. Architecture Findings

`main()` initializes Flutter, path URL strategy, migrations, Firebase, and web Auth persistence (`lib/main.dart:42-56`). `LoveCloudApp` initializes Bloc/Provider stacks (`main.dart:73-106`) and creates a **MaterialApp** with `home: CorePwaHomeScreen()` and `Routes.onGenerateRoute` (`main.dart:107-112`).

`lib/main.dart` does not activate Firebase App Check. `test/main_firebase_init_test.dart` passes App Check assertions against a test-only `initFirebaseUnderTest` helper that duplicates intended logic; it does not exercise the production startup function.

`CorePwaHomeScreen` reads local API session and redirects to legacy home, onboarding, or legacy auth (`core_pwa_home_screen.dart:42-71`). Active routes are `lib/core/routes.dart:18-66` and construct legacy screens.

`lib/core/router/app_router.dart` is a separate GoRouter graph. It is not passed to `MaterialApp.router` and is not active. It contains newer auth screens but explicit stubs for profile creation, discover, chat, profile view, and settings (`app_router.dart:22-64,68-114`). This is the clearest disconnected-component finding.

The legacy flow uses Dio against environment-configurable PHP URLs (`lib/core/api.dart:5-19`, `lib/core/config.dart:7-19`). Firebase handles directory presence, chat, FCM token storage, and call signaling. This creates two identity/session systems (local API JSON plus Firebase Auth) whose synchronization is not demonstrably transactional.

Many Cubits/ChangeNotifiers are initialized globally even where their route may not be active (`main.dart:73-106`). Platform web files include stubs that return null/UnsupportedError despite comments describing deferred integration.

## 4. Security Findings

### Critical: open Firestore database

`firestore.rules` grants `allow read, write: if true` to `datingUser` (`5-8`), `chat_rooms` and messages (`10-17`), call signaling (`19-23`), and `user_calls` (`25-28`). If these checked-in rules are deployed, an unauthenticated caller can read/modify/delete profiles, presence/FCM tokens, chat messages, room metadata, and calls. This permits impersonation and tampering and is a **P0 launch blocker**. Deployed rules could not be checked.

### Client-side privileged notification path

`chatting_provider.dart:385-424` posts to FCM HTTP v1 with `Config.firebaseKey` in an Authorization header (`391-396`). `Config.firebaseKey` is nullable/uninitialized (`config.dart:1-6`). A server credential must not be in a web bundle.

### Data isolation/privacy

The chat list streams the entire `datingUser` collection (`chatting_provider.dart:100-131`). With current rules, any browser can read it. Profile, media, location, tokens, and private chat data require owner/participant authorization and field minimization.

### API authorization limitation

PHP API source is present under `admin_panel/api/` (53 PHP files in this checkout). This audit did not comprehensively review those server files or compare them with the deployed versions. Authentication, authorization, injection defenses, rate limits, upload validation, payment signatures, and server-side block enforcement therefore remain unverified. This is a BLOCKED/P0 gap, not evidence of security.
## 5. PWA Compatibility

| Target | Assessment | Evidence / limitation |
|---|---|---|
| Desktop Chrome/Edge | PARTIALLY READY | Manifest, icons, path strategy, version/cache script, Agora helper exist. Auth/calls need browser testing; web notifications incomplete. |
| Android Chrome | BLOCKED | Camera/location/notification permission and install/back/keyboard behavior untested; camera/location methods currently return null/UnsupportedError. |
| iOS Safari | NOT READY / BLOCKED | No Safari verification; PWA notifications, camera/mic, autoplay, OAuth popup, viewport/navigation unverified. |

PWA icons, favicon, and `version.json` were found. The generated service worker is absent from `web/` source, but the release build run during this verification generated `build/web/flutter_service_worker.js`. Hosting, offline, and update behavior still need browser testing.


## 6. Build and Test Results

| Check | Result | Evidence |
|---|---|---|
| `flutter pub get` | **PASS** | Exit code 0; dependencies resolved. Output reports 118 packages with newer incompatible versions. |
| `flutter analyze` | **FAIL** | Exit code 1; 844 issues reported (44 errors, 39 warnings, 761 infos). |
| `flutter test` | **PASS** | Exit code 0; **135/135** tests pass across all 26 test files (including chat media validation/serialization/widgets, push payload/URI click routing, Bearer token persistence/preservation/401-guard, `ProfileMatchCard`, theme/language persistence, FAQ/legal pages, and all 4 repaired legacy test files). |
| `flutter build web --release` | **PASS** | Release build completed. The Wasm dry run warned that `emoji_picker_flutter` and `connectivity_plus` still use `dart:html`; this did not fail the build. |
| `flutter run -d chrome` | **PASS (smoke check)** | Local debug app launched and returned HTTP 200; no interactive end-user journey was verified. |
| Browser/two-account E2E | **PARTIAL PASS (L5 Chrome)** | Two-tab Chrome L5 run (`127.0.0.1:8101`/`8102` + live `lovecloud-bc2f8`) passed 7/8 scenarios (login, Match -> Detail -> Chat, live chat delivery/read ticks/unread badge/reload, audio call ringing & reject, Profile Edit bio persistence, Block hiding from Chats). Caught & patched Unblock stale UI, invisible call hangup SVG, null-check theme error, and avatar image errors; focused test suite passes **41/41** (4 legacy test files still broken). Mobile Android Chrome / iOS Safari matrix & live WebRTC media E2E remain pending. |

Although `main_firebase_init_test.dart` passes, it tests a standalone helper rather than `lib/main.dart`; it does not verify production Firebase initialization or App Check activation.

The dependency set includes many constrained older packages. This is not itself a blocker, but upgrade compatibility and security advisories need review.

## 7. Critical Launch Blockers

1. Replace open Firestore rules with authenticated least-privilege owner/participant rules; verify deployed rules and negative-access cases.
2. Choose one active navigation/auth architecture and wire it from `main.dart`; complete or remove exposed GoRouter stubs.
3. Run a two-account test: registration, profile, discovery, like/pass, mutual match, chat, unread state, block/report, and deletion.
4. Verify PHP API authorization, validation, rate limits, upload/media security, and token/session handling.
5. Move FCM HTTP sending off the client; implement web VAPID/service-worker/background/click handling or remove web push from launch scope.
6. Complete/test web camera, microphone, location, and notification permission paths on Chrome Android and iOS Safari.
7. Validate Agora token issuance, signaling authorization, incoming/outgoing calls, reject/end/disconnect/permission-denied behavior.
8. Validate payment/premium/coin/wallet/gift/referral flows in sandbox with webhook/signature validation, idempotency, refunds, and entitlements.
9. Confirm media storage rules/private photo access and upload type/size/scanning policy.
10. Complete analyze/test/release-build gates and fix all errors.
11. Publish and legally review Terms, Privacy Policy, deletion behavior, age/safety policy, report escalation, and support contact.

## 8. Post-Launch Improvements

After blockers: dependency upgrades, image caching/CDN/compression, pagination/read-cost optimization, analytics/observability, accessibility, localization completeness, advanced search, chat media, call telemetry, automated visual regression, and broader device coverage.

## 9. Estimated Work Remaining

Planning estimates only; the PHP API is live and reachable, but its full deployed behavior/version and Firebase console/security configuration were not verified.

| Category | Estimate | Confidence |
|---|---:|---|
| Firestore/Auth/identity security | 24-48 h | Medium |
| Active routing/auth/onboarding integration | 24-50 h | High |
| Profile/media/location web completion | 24-56 h | Medium |
| Discovery/matching/safety QA and fixes | 24-60 h | Low |
| Chat hardening/two-account verification | 16-36 h | Medium |
| Calls/Agora web/signaling QA | 32-72 h | Low |
| Web notifications | 20-48 h | Medium |
| Payments/wallet/coins/referrals | 32-80 h | Low |
| PWA/device/release QA | 24-48 h | Medium |
| Automated tests/CI/observability | 24-60 h | Medium |
| **Total** | **244-558 h** | Low/medium |

## 10. Launch Readiness Scorecard

Scores reflect evidence in this checkout, not live success. Unverified features are not scored as working.

The raw area weights shown in the table total 110. The overall score is the weighted mean normalized by that total: `sum(score x raw weight) / 110 = 27.2%`. Scores are qualitative planning estimates, not measured product KPIs; in particular, performance was not benchmarked.

| Area | Score | Weight |
|---|---:|---:|
| Authentication | 45% | 12% |
| Onboarding | 35% | 8% |
| Profiles | 35% | 8% |
| Discovery/matching | 25% | 12% |
| Chat | 35% | 12% |
| Audio/video calls | 25% | 8% |
| Notifications | 15% | 6% |
| Payments | 25% | 8% |
| Safety/privacy | 15% | 10% |
| PWA experience | 35% | 6% |
| Backend reliability | 25% | 5% |
| Security | 5% | 10% |
| Performance | 30% | 5% |
| **Weighted overall (normalized)** | **27.2%** | **110% raw** |

### Final decision

**Do not launch publicly.** The application is substantial enough for a controlled internal/beta test after security rules and active routing are corrected, but it is not safe for real users. The checked-in open Firestore rules would alone be a release blocker if deployed. A live API health check and admin sign-in do not substitute for two-account user-flow and deployed-rule verification, so core dating functionality cannot honestly be called production-ready.

## Appendix: Key evidence paths

- `C:\Users\sadik\Personal\LoveCloud\lib\main.dart`
- `C:\Users\sadik\Personal\LoveCloud\lib\presentation\screens\pwa\core_pwa_home_screen.dart`
- `C:\Users\sadik\Personal\LoveCloud\lib\core\routes.dart`
- `C:\Users\sadik\Personal\LoveCloud\lib\core\router\app_router.dart`
- `C:\Users\sadik\Personal\LoveCloud\lib\core\config.dart`
- `C:\Users\sadik\Personal\LoveCloud\lib\features\auth\screens\sign_in_screen.dart`
- `C:\Users\sadik\Personal\LoveCloud\lib\features\auth\screens\sign_up_screen.dart`
- `C:\Users\sadik\Personal\LoveCloud\lib\presentation\firebase\chat_service.dart`
- `C:\Users\sadik\Personal\LoveCloud\lib\presentation\firebase\chatting_provider.dart`
- `C:\Users\sadik\Personal\LoveCloud\firestore.rules`
- `C:\Users\sadik\Personal\LoveCloud\web\index.html`
- `C:\Users\sadik\Personal\LoveCloud\web\manifest.json`
- `C:\Users\sadik\Personal\LoveCloud\web\agora_web_helper.js`


Firebase web options target `lovecloud-bc2f8` (`lib/firebase_options.dart:49-58`). Public web config is not treated as secret. Auth providers/domains, App Check, Storage rules, and deployed rules could not be verified.
