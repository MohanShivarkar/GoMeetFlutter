# LoveCloud (GoMeet) — Complete Test Coverage Matrix

**Audit Date:** 2027-01-01  
**Branch:** `sadik` @ `e55e9d6`  
**Automated Test Suites Executed During Audit:**
- Flutter / Dart (`flutter test -r expanded`): **35 files, 177 tests passed, 0 failed** (1m44s)
- Dart Static Analysis (`dart analyze --no-fatal-warnings`): **0 errors, 40 warnings, 717 infos** (1m43s)
- PHP Security Hardening (`php test/security/php_security_hardening_test.php`): **37 passed, 0 failed**
- PHP Admin Security (`php test/security/admin_panel_security_test.php`): **19 passed, 0 failed**
- PHP Syntax Lint (all `admin_panel/api/*.php` + `admin_panel/inc/*.php`): **0 syntax errors**
- Local DB EXPLAIN & Migration Rollback (`php test/security/db_explain_audit.php`): **Ran against local MySQL 8.0.46 (`gomeet_dev`)** *(note: script prints results without exit-code assertions)*
- Firestore Rules Script (`node test/firestore/firestore_rules.test.mjs`): **8/8 static regex checks passed against `firestore.rules.strict`; live Emulator suite SKIPPED** (`firebase` CLI & Java not installed locally)

---

## 1. Testing Layer Definitions

Every feature below is graded independently across 10 verification layers:
1. **Static** — Direct source-code inspection & `dart analyze` / `php -l`
2. **Unit** — Isolated Dart/PHP logic tests (no real network/DB)
3. **Widget** — Flutter `testWidgets` with mocked providers/prefs
4. **Integ** — Flutter integration test (`integration_test/`) — **0 exist in repo**
5. **PHP API** — Real HTTP tests against `admin_panel/api/*.php` — **0 exist in repo** (`test/backend/` is empty)
6. **DB** — Real MySQL query/transaction/migration tests
7. **FB Emul** — Live Firebase Firestore Rules Emulator tests — **Not executed**
8. **Auto Browser** — Playwright/Cypress/Chrome DevTools automated browser verification
9. **Manual Browser** — Human testing on Desktop Chrome, Android Chrome, iOS Safari, macOS Safari
10. **External Live** — Real third-party provider verification (Firebase Blaze SMS, Agora WebRTC, FCM Push, Razorpay Live)

Legend: `PASS` = Verified with evidence | `PARTIAL` = Subset verified, key gaps remain | `STUB/DEAD` = Test exists but tests mock/unused code | `FAIL` = Reproducible defect found | `NONE` = Not tested | `BLOCKED` = Blocked by missing creds/tooling.

---

## 2. Feature-by-Feature Test Coverage Matrix (All 86 Features)

| ID | Feature | Status | Static | Unit | Widget | Integ | PHP API | DB | FB Emul | Auto Browser | Manual Browser | External Live | What Remains Unverified / Failing |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| F-01 | Email/Mobile + Password Login | **B** | PASS | PASS | NONE | NONE | NONE | PASS | N/A | PASS (Chrome v1.0.14) | PARTIAL (macOS v1.0.16 pending) | N/A | HTTP API tests; macOS Safari/Chrome v1.0.16 re-test; brute-force rate limit |
| F-02 | Registration & Live Selfie Gate | **E** | FAIL | PASS | PASS | NONE | NONE | NONE | N/A | PARTIAL | NONE | PARTIAL | `reg_user.php` stores plaintext pass & leaves `is_verify=0`; real mobile camera selfie capture unverified |
| F-03 | Phone / SMS OTP | **B** | PASS | PASS | PASS | NONE | NONE | PARTIAL | N/A | PASS (Chrome Blaze) | PARTIAL | PASS (Firebase Blaze) | MSG91/Twilio live delivery; spoofed IP rate limit; iOS Safari reCAPTCHA |
| F-04 | Password Reset (Phone OTP) | **B** | PASS | NONE | NONE | NONE | NONE | PARTIAL | N/A | PASS (Chrome) | NONE | PASS | Fails open if `otp_auth!='Yes'`; obscured input fix |
| F-05 | Email Password Recovery | **D** | FAIL | NONE | NONE | NONE | NONE | NONE | N/A | NONE | NONE | NONE | Unreachable UI placeholder with dead button |
| F-06 | Google Sign-In | **E** | FAIL | STUB | NONE | NONE | NONE | NONE | N/A | NONE | NONE | NONE | UI commented out; live `social_login.php` ATO exploit |
| F-07 | Facebook & Apple Sign-In | **F** | FAIL | NONE | NONE | NONE | NONE | NONE | N/A | NONE | NONE | NONE | Not implemented |
| F-08 | Session Management & Bearer Auth | **A** | PASS | PASS | PASS | NONE | NONE | PASS | N/A | PASS (Chrome) | PARTIAL | N/A | Safari Private Mode `localStorage` edge cases; HTTP API suite |
| F-09 | Logout & Token Cleanup | **A** | PASS | PASS | NONE | NONE | NONE | PASS | N/A | PASS (Chrome) | NONE | PASS | Real mobile PWA logout + push silence check |
| F-10 | Account Deletion | **B** | PASS | NONE | NONE | NONE | NONE | PARTIAL | BLOCKED | PASS (Chrome) | NONE | N/A | Incompatible with `firestore.rules.strict` (`allow delete: false`) |
| F-11 | Two-Factor Auth (TOTP) | **E** | FAIL | PASS (PHP) | NONE | NONE | NONE | NONE | N/A | NONE | NONE | N/A | **Broken E2E** (`action:'start'` vs `'begin'`, `code` vs `recovery_code`); 0 live enrollments |
| F-12 | Onboarding Carousel | **A** | PASS | NONE | NONE | NONE | N/A | N/A | N/A | PASS (Chrome) | NONE | N/A | Mobile Safari swipe performance with 3.7 MB JPEGs |
| F-13 | Profile Overview & Menu | **C** | FAIL | NONE | NONE | NONE | NONE | NONE | N/A | PARTIAL | NONE | N/A | Wrong avatar progress ring; wrong `is_verify` check; error spinner |
| F-14 | Edit Profile & Photo Management | **C** | FAIL | PASS | NONE | NONE | NONE | NONE | N/A | PASS (Chrome) | NONE | N/A | Slider `<10` crash; GPS wipe bug; mobile file picker |
| F-15 | Profile Avatar Upload | **A** | PASS | PASS | NONE | NONE | NONE | PASS | N/A | PASS (Chrome) | NONE | N/A | iOS Safari HEIC upload edge case |
| F-16 | Identity / Selfie Verification | **E** | FAIL | NONE | NONE | NONE | NONE | NONE | N/A | NONE | NONE | N/A | No UI caller for `identity_doc.php`; badge inverted on 3 screens |
| F-17 | Dark & Light Mode | **B** | PASS | PASS | NONE | NONE | N/A | N/A | N/A | PASS (Chrome) | NONE | N/A | 7 dark-mode contrast bugs in sub-screens |
| F-18 | Language Selection | **C** | FAIL | PASS | NONE | NONE | N/A | N/A | N/A | PARTIAL | NONE | N/A | Bengali `'be'` vs `'bn'`; Arabic RTL layout; hardcoded English screens |
| F-19 | FAQ / Help Center | **A** | PASS | NONE | PASS | NONE | NONE | PASS | N/A | PASS (Chrome) | NONE | N/A | None (core path verified) |
| F-20 | Privacy Policy & Legal Pages | **A** | PASS | NONE | PASS | NONE | NONE | PASS | N/A | PASS (Chrome) | NONE | N/A | Admin HTML XSS sanitization check |
| F-21 | Maintenance Mode Gate | **E** | FAIL | NONE | NONE | NONE | N/A | N/A | N/A | NONE | NONE | N/A | Unreachable screen (`extra_app_screen.dart`) |
| F-22 | Push Notification Preferences UI | **D** | FAIL | NONE | NONE | NONE | NONE | NONE | N/A | NONE | NONE | N/A | Unreachable UI stub |
| F-23 | Home Swipe Deck | **B** | PASS | PASS | PASS | NONE | NONE | PASS | N/A | PASS (Chrome) | NONE | N/A | Null-bang on `plandata!.amount!`; touch swipe on iOS Safari |
| F-24 | Global User Search | **B** | PASS | NONE | NONE | NONE | NONE | PASS | N/A | PASS (Chrome) | NONE | N/A | Wrong verify badge; `LIKE` wildcards |
| F-25 | Discovery Filters | **C** | FAIL | NONE | NONE | NONE | NONE | PASS | N/A | PARTIAL | NONE | N/A | Age `0` slider; Unverify filter ignored; server-side plan check |
| F-26 | Nearby Map Discovery | **C** | FAIL | PASS (stub) | NONE | NONE | NONE | PASS | N/A | PARTIAL | NONE | NONE | Decorative heart; no error retry; exact GPS privacy leak; Google Maps JS not loaded |
| F-27 | Match / Explore Tabs | **B** | PASS | PASS | PASS | NONE | NONE | PASS | N/A | PASS (Chrome) | NONE | N/A | Missing server `Like_menu` check; unbounded SQL |
| F-28 | Mutual Match Screen | **E** | FAIL | NONE | NONE | NONE | NONE | NONE | N/A | NONE | NONE | N/A | Crash on "Send a message" (`like_match.dart:208`) |
| F-29 | User Profile Detail | **C** | FAIL | NONE | NONE | NONE | NONE | PASS | N/A | PARTIAL | NONE | N/A | Inverted verify badge; overflow; empty images crash; no error state |
| F-30 | Block & Unblock Management | **A** | PASS | PASS | NONE | NONE | NONE | PASS | N/A | PASS (Chrome 2-user) | NONE | N/A | Firestore server-side block rule |
| F-31 | User Reporting | **B** | PASS | NONE | NONE | NONE | NONE | PASS | N/A | PASS (Chrome) | NONE | N/A | 24h cooldown DATE truncation |
| F-32 | Legacy Likes Screen | **D** | FAIL | NONE | NONE | NONE | N/A | N/A | N/A | NONE | NONE | N/A | Dead stub screen |
| F-33 | Chat List & Search | **B** | PASS | PASS | NONE | NONE | N/A | N/A | BLOCKED | PASS (Chrome 2-user) | NONE | PASS | Strict Firestore rules compatibility |
| F-34 | 1:1 Real-Time Messaging | **B** | PASS | PASS | PASS | NONE | N/A | N/A | BLOCKED | PASS (Chrome 2-user) | NONE | PASS | Strict Firestore rules; mobile Chrome/Safari QA |
| F-35 | Delivery/Read Receipts & Unread | **A** | PASS | PASS | PASS | NONE | N/A | N/A | BLOCKED | PASS (Chrome 2-user) | NONE | PASS | Strict Firestore rules verification |
| F-36 | Chat Actions (Reply/Edit/Del/Fwd/Multiline) | **B** | PASS | PASS | PASS | NONE | N/A | N/A | BLOCKED | PARTIAL (v1.0.5–v1.0.15) | NONE | PASS | v1.0.16 multiline UI in live browser; mobile keyboard behavior |
| F-37 | Chat Image Attachments | **C** | FAIL | PASS | PASS | NONE | NONE | PASS | BLOCKED | PASS (Chrome) | NONE | PASS | Unauthenticated `chat_media_file.php`; signed URL migration |
| F-38 | Voice Notes Recording & Playback | **C** | FAIL | PASS | PASS | NONE | NONE | PASS | N/A | PASS (Chrome) | NONE | PASS | **iOS Safari fails WebM playback**; mobile mic QA |
| F-39 | Document Attachments & Downloads | **C** | FAIL | PASS | PASS | NONE | NONE | PASS | N/A | PASS (Chrome) | NONE | PASS | Unauthenticated download; unversioned `chat_media_helper.js` |
| F-40 | Media Cleanup on Delete | **F** | FAIL | NONE | NONE | NONE | NONE | NONE | N/A | NONE | NONE | N/A | Not implemented |
| F-41 | Block/Unblock inside Chat | **B** | PASS | PASS | NONE | NONE | NONE | PASS | BLOCKED | PASS (Chrome 2-user) | NONE | N/A | Firestore block enforcement |
| F-42 | Online / Last-Active Presence | **C** | FAIL | NONE | NONE | NONE | N/A | N/A | BLOCKED | PARTIAL | NONE | PARTIAL | `beforeunload` offline handler is dead code |
| F-43 | Call Initiation | **B** | PASS | PASS | NONE | NONE | NONE | PASS | BLOCKED | PASS (Chrome 2-tab) | NONE | PASS | Server-side `audio_video` plan gate; 2-phone test |
| F-44 | Incoming Call & Ringing | **C** | FAIL | PASS | NONE | NONE | N/A | N/A | BLOCKED | PARTIAL | NONE | PARTIAL | Duplicate notifications; autoplay-blocked ringtone; real phone test |
| F-45 | Accept / Reject / End Lifecycle | **C** | FAIL | PASS | NONE | NONE | N/A | N/A | BLOCKED | PARTIAL | NONE | PARTIAL | `_isIncomingCallActive` premature reset hijack bug |
| F-46 | Mic / Cam Permissions | **B** | PASS | STUB | NONE | NONE | N/A | N/A | N/A | PASS (Chrome) | NONE | PARTIAL | Real Android Chrome & iOS/macOS Safari permission UX |
| F-47 | Agora WebRTC Audio & Video | **B** | PASS | NONE | NONE | NONE | N/A | N/A | N/A | PASS (Chrome 2-tab) | NONE | PARTIAL | Real 2-phone cellular/NAT call quality; `CriOS` H.264 codec |
| F-48 | Agora Server RTC Token | **B** | PASS | PASS | NONE | NONE | NONE | PASS | N/A | PASS (Chrome) | NONE | PASS | Server `audio_video` entitlement check; HTTP API test |
| F-49 | In-Chat Call Logs | **B** | PASS | PASS | PASS | NONE | N/A | N/A | BLOCKED | PASS (Chrome) | NONE | PASS | Caller-crash resilience |
| F-50 | Call Deep Links (`/call`) | **C** | FAIL | PASS | PASS | NONE | N/A | N/A | BLOCKED | NONE | NONE | NONE | Signed-out intent drop; duplicate `PickUpCall` race |
| F-51 | WhatsApp Call Notification | **E** | FAIL | NONE | NONE | NONE | NONE | NONE | N/A | PARTIAL | NONE | NONE | Phone PII/IDOR leak in `notify_call_whatsapp.php` |
| F-52 | In-App Notification History | **C** | FAIL | NONE | NONE | NONE | NONE | PASS | N/A | PASS (Chrome) | NONE | N/A | Ephemeral dismiss; error infinite spinner |
| F-53 | Push Permission & Safari Compat | **C** | FAIL | STUB | NONE | NONE | N/A | N/A | N/A | PARTIAL (Chrome) | NONE | PARTIAL | Fails on Safari/iOS PWA (no user gesture) |
| F-54 | FCM Token Lifecycle & Cleanup | **A** | PASS | PASS | NONE | NONE | NONE | PASS | N/A | PASS (Chrome) | NONE | PASS | Multi-browser token rotation |
| F-55 | Foreground Web Notifications | **E** | FAIL | NONE | NONE | NONE | N/A | N/A | N/A | PARTIAL (Desktop only) | NONE | PARTIAL | Crashes on Android Chrome (`Illegal constructor`); duplicates on Desktop |
| F-56 | Background Web Push & Click Deep-Link | **E** | FAIL | PASS (parser) | NONE | NONE | NONE | NONE | N/A | NONE | NONE | NONE | Static `fcm_options.link` strips deep-link params; root SW path mismatch; closed-app real-phone push unverified |
| F-57 | Cross-User Push Dispatch | **C** | FAIL | NONE | NONE | NONE | NONE | PASS | N/A | PASS (Chrome) | NONE | PASS | Missing match check, rate limit, and server-side sender name |
| F-58 | Legacy OneSignal Removal | **C** | FAIL | NONE | NONE | NONE | NONE | NONE | N/A | N/A | N/A | N/A | Still active in `like_dislike.php:90` & `main.dart:78` |
| F-59 | Premium Plans & Plan Details | **B** | PASS | PASS | PASS | NONE | NONE | PASS | N/A | PASS (Chrome Test) | NONE | PARTIAL (Test) | `planId <= id` bug; decimal price `int.parse`; duplicate `BottomBar` stack |
| F-60 | Razorpay Checkout & Verify | **G** | PARTIAL | NONE | NONE | NONE | NONE | PASS | N/A | PASS (Chrome Test) | NONE | BLOCKED (Test only) | Live keys switch; DB transaction + `wallet_used` double-spend fix |
| F-61 | Razorpay Webhooks | **G** | PASS | PASS (PHP) | N/A | N/A | NONE | PASS (local) | N/A | N/A | N/A | BLOCKED (`503` live) | Live `razorpay_webhook_secret` empty; 0 live webhook deliveries |
| F-62 | Payment Refunds & Disputes | **F** | FAIL | NONE | N/A | N/A | NONE | NONE | N/A | N/A | N/A | NONE | Not implemented |
| F-63 | Server Entitlements & Expiry | **F** | FAIL | NONE | N/A | N/A | NONE | NONE | N/A | NONE | NONE | N/A | Not implemented |
| F-64 | Wallet Balance, Top-Up & History | **B** | PASS | PASS (PHP) | NONE | NONE | NONE | PASS | N/A | PASS (Chrome Test) | NONE | PARTIAL (Test) | Wrong Lottie on refer banner; `FLOAT` precision; Live Razorpay |
| F-65 | Coin Packages & History | **E** | FAIL | NONE | NONE | NONE | NONE | PASS | N/A | PARTIAL (Test) | NONE | PARTIAL (Test) | `isLoad` lockout bug; empty `double.parse` crash; wrong success copy; `capitalize("")` crash |
| F-66 | Coin Withdrawals / Payouts | **E** | FAIL | NONE | NONE | NONE | NONE | PASS | N/A | NONE | NONE | N/A | Sheet popped before API completes; `isLoad` lockout |
| F-67 | Virtual Gifting | **E** | FAIL | NONE | NONE | NONE | NONE | PASS | N/A | PARTIAL | NONE | N/A | Free paid-gift exploit (`giftbuy.php:51`); null crash on error; hardcoded qty `"1"` |
| F-68 | Refer & Earn | **E** | FAIL | NONE | NONE | NONE | NONE | NONE | N/A | NONE | NONE | N/A | Shares `signupcredit` not `code`; `rcredit` never credited |
| F-69 | Non-Razorpay Gateways & List API | **E** | FAIL | NONE | NONE | NONE | NONE | NONE | N/A | NONE | NONE | N/A | Public `attributes` secret leak; Web crashes; Stripe PCI-DSS violation |
| F-70 | PWA Manifest & Install Dialog | **B** | PASS | PASS | PASS | NONE | N/A | N/A | N/A | PARTIAL (Desktop) | NONE | N/A | Real Android Chrome & iOS Safari A2HS install QA |
| F-71 | Offline App Shell / SW Precaching | **F** | FAIL | NONE | NONE | NONE | N/A | N/A | N/A | NONE | NONE | N/A | Not implemented (dummy SW) |
| F-72 | Offline Connectivity Banner | **B** | PASS | NONE | PASS | NONE | N/A | N/A | N/A | NONE | NONE | N/A | Real browser airplane-mode & server-down test |
| F-73 | Cache Busting & Version Sync | **C** | FAIL | NONE | NONE | NONE | N/A | N/A | N/A | PARTIAL | NONE | N/A | `chat_media_helper.js` unversioned; version metadata mismatch |
| F-74 | CDN, Compression & Headers | **G** | FAIL | NONE | N/A | N/A | N/A | N/A | N/A | N/A | N/A | BLOCKED | No CDN; Apache serving gzip not Brotli; no HSTS/CSP |
| F-75 | Bundle Size, Splitting & Assets | **C** | FAIL | PASS (`LookupCache`) | NONE | NONE | N/A | N/A | N/A | NONE | NONE | N/A | No Lighthouse audit; 6.02 MB `main.dart.js`; 3 MB unused assets |
| F-76 | DB Indexing & Schema | **C** | FAIL | N/A | N/A | N/A | N/A | PARTIAL | N/A | N/A | N/A | N/A | Duplicate index; broken `005`; 0 FKs; missing `.down.sql` |
| F-77 | Health Check, Flags & Connections | **B** | PASS | PASS | NONE | NONE | PASS (live curl) | PASS | N/A | N/A | N/A | PASS | Load test under concurrency; wire 7 unused feature flags |
| F-78 | Error Tracking & Observability | **C** | FAIL | PASS | NONE | NONE | NONE | N/A | N/A | NONE | NONE | NONE | `onReport` never wired; no external sink (Sentry) |
| F-79 | PHP API Auth & IDOR Protection | **C** | FAIL | PASS (PHP) | N/A | N/A | NONE | PARTIAL | N/A | N/A | N/A | N/A | 5 vulnerable endpoints (`social_login`, `chat_media_file`, `notify_call_whatsapp`, `paymentgateway`, `forget_password`) |
| F-80 | Firestore Security Rules | **E** | FAIL | PASS (static) | N/A | N/A | N/A | N/A | BLOCKED | N/A | N/A | FAIL (open live) | Live rules open; `.strict` breaks Flutter startup/OTP/delete; Emulator never run |
| F-81 | SQL Injection Protection | **B** | PASS | PASS (PHP) | N/A | N/A | NONE | PASS (admin) | N/A | N/A | N/A | N/A | Remove legacy `Gomeet` raw SQL helpers |
| F-82 | Password Hashing & Upgrade | **E** | FAIL | PASS (PHP) | N/A | N/A | NONE | NONE | N/A | N/A | N/A | N/A | `reg_user.php` stores plaintext passwords |
| F-83 | Upload Validation & Private Media | **C** | FAIL | PASS | N/A | N/A | NONE | N/A | N/A | PARTIAL | NONE | N/A | Private chat/KYC files in public webroot; PHP execution not disabled in `images/.htaccess` |
| F-84 | Brute-Force & Abuse Rate Limiting | **C** | FAIL | NONE | N/A | N/A | NONE | NONE | N/A | N/A | N/A | N/A | Missing on login, mobile check, forgot password, push; spoofable OTP IP |
| F-85 | Secrets & Credential Hygiene | **E** | FAIL | NONE | N/A | N/A | N/A | N/A | N/A | N/A | N/A | N/A | Hardcoded DB fallback; tracked `db_test.php` & `firebase_accesstoken.dart`; SA JSON in `inc/` |
| F-86 | Dependency & HTTP Security | **C** | FAIL | NONE | N/A | N/A | N/A | N/A | N/A | N/A | N/A | N/A | 74 upgradable + 2 discontinued packages; `_cors.php` invalid headers; no HSTS/CSP |

---

## 3. Complete Inventory of All 39 Automated Test Files (Re-Executed 2027-01-01)

### 3.1 Dart / Flutter Tests (`flutter test -r expanded` — 35 Files, 177 Passed, 0 Failed)
| # | Test File | Passed | Type | What It Proves | Critical Blind Spots / Limitations |
|---|---|---:|---|---|---|
| 1 | `test/chrome_runtime_guard_test.dart` | 10 | Unit | Static constants in `firebase_options.dart` & unused `web_constants.dart` | **Does not run Chrome**; `web_constants.dart` is dead code (0 imports in `lib/`). |
| 2 | `test/firebase_options_web_test.dart` | 4 | Unit | Firebase web option fields are non-empty | Does not verify live Firebase connectivity or authorized domains. |
| 3 | `test/main_firebase_init_test.dart` | 4 | **Tautological Unit** | Tests its own local `initFirebaseUnderTest()` fake inside the test file | **Never imports `main.dart`**; asserts App Check activates on web (false!). |
| 4 | `test/widget_test.dart` | 4 | Widget | `CorePwaHomeScreen` redirect logic with mocked `SharedPreferences` | Does not mount real `HomeScreen`/`AuthScreen` or verify live `/session_check.php`. |
| 5 | `test/core/agora_token_service_test.dart` | 2 | Unit | Empty channel guard & `AgoraTokenResult` defaults | Never tests HTTP call or server token parsing. |
| 6 | `test/core/otp_service_test.dart` | 11 | Unit + Widget | Phone normalization, length guards, error copy, OTP sheet countdown UI | Never tests `/otp_send.php`, `/otp_verify.php`, or SMS delivery. |
| 7 | `test/core/performance_optimistic_test.dart` | 2 | Unit | `LookupCache` cache hit/refresh & `MatchCubit` in-memory rollback | Does not test TTL expiry, races, or `HomeScreen` swipe rollback. |
| 8 | `test/core/push_notification_manager_test.dart` | 2 | Unit | `PushNotificationPayload.fromMap` / `fromUri` parsing | Never tests SW registration, FCM token sync, or notification delivery. |
| 9 | `test/features/api_action_result_test.dart` | 6 | Unit | `ApiActionResult` parsing on synthetic maps/DioExceptions | Never tests live `Api` Dio interceptors or real PHP endpoints. |
| 10 | `test/features/block_list_model_test.dart` | 2 | Unit | `GetblockListApi.fromJson` merging lists | Never tests block/unblock API or UI. |
| 11 | `test/features/like_action_result_test.dart` | 3 | Unit | `LikeActionResult.fromJson` parsing | Never tests `HomePageCubit` or `like_dislike.php`. |
| 12 | `test/features/plan_details_route_test.dart` | 7 | Unit + Widget | `/planDetils` routing & `PlanDetils` rendering with fake cubit | Never tests `PremiumScreen`, Razorpay, or server entitlements. |
| 13 | `test/features/profile_edit_media_test.dart` | 4 | Unit | `ProfilePhotoValidator` magic bytes & `EditProfileCubit.normalizeCountryCode` | Never tests `EditProfile` UI or multipart uploads. |
| 14 | `test/features/settings_theme_language_test.dart` | 6 | Unit + Widget | Theme/Language persistence, `lang/*.json` files, `FaqPage` & `Loream` widgets | Never tests live `/faq.php`, `/pagelist.php`, or RTL rendering. |
| 15 | `test/features/auth/google_sign_in_web_service_test.dart` | 2 | Mock Unit | `GoogleSignInWebService` calls `signInWithPopup` on fake auth | Dead service (0 callers in `lib/`); doesn't test `social_login.php`. |
| 16 | `test/features/auth/phone_auth_web_service_test.dart` | 4 | Unit | Constructor defaults & `buildCredential` | Never calls `sendOtp()` or `verifyOtp()`. |
| 17 | `test/features/auth/session_preferences_test.dart` | 7 | Unit | `Preferences` normalization, password stripping, token preservation, `isAuthRequiredError` | Never tests `StorageMigrationService` or Safari `localStorage`. |
| 18 | `test/features/shell/not_found_screen_test.dart` | 6 | Widget | `NotFoundScreen` copy & 500px constraint | Never tests Apache rewrite or button navigation. |
| 19 | `test/features/shell/offline_banner_test.dart` | 6 | Widget | `OfflineBanner` visibility via injected `StreamController` | Never tests `WebConnectivityBridge` or real browser offline event. |
| 20 | `test/firebase/chat_actions_and_call_log_test.dart` | 9 | Unit + Widget | `Message` serialization (<=25 keys) & `MessageBubble` call/reply/deleted UI | Never tests Firestore writes/reads or `ChattingPage` menus. |
| 21 | `test/platform/camera_service_web_test.dart` | 7 | **Dead-Code Unit** | Tests injected overrides on unused `CameraServiceWeb` | **Dead code** (0 imports in `lib/`); never tests `getUserMedia`. |
| 22 | `test/platform/location_service_web_test.dart` | 4 | Unit | `AppPosition` value equality & constructor | Never calls `getCurrentPosition()`. |
| 23 | `test/platform/notification_service_web_test.dart` | 4 | **Dead-Code Unit** | Calls 4 no-op async methods on unused `NotificationService` | **Dead code** (0 imports in `lib/`). |
| 24 | `test/platform/permission_service_web_test.dart` | 5 | **Dead-Code Unit** | Checks 5 stub methods return hardcoded `granted` | **Dead code** (0 imports in `lib/`). |
| 25 | `test/presentation/call_deeplink_test.dart` | 13 | Unit + Widget | `/call` URI parsing, `has_password`, `CallDeepLinkScreen` ended/unauth states | Never tests active ringing call deep-link race with `BottomBar`. |
| 26 | `test/presentation/call_signal_helper_test.dart` | 7 | Unit | Channel ID, Agora ID fallback, incoming call guard, duration format | Never tests Agora WebRTC JS or Firestore signaling. |
| 27 | `test/presentation/chat_media_test.dart` | 17 | Unit + Widget | Magic-byte checks, URL formatting, `MessageBubble` & `PendingMediaBubble` UI | Never tests `chat_media_helper.js`, Safari WebM, or PHP upload/download. |
| 28 | `test/presentation/chat_service_test.dart` | 1 | Unit + Widget | Room IDs, unread counts, `MessageBubble` delivery/read ticks | Never tests live Firestore transactions or `ChatServices` methods. |
| 29 | `test/pwa/icons_test.dart` | 10 | Disk Unit | PNG dimensions of `web/icons/Icon-{192,512}*.png` | Doesn't check file size or Lighthouse maskable safe zone. |
| 30 | `test/pwa/index_html_test.dart` | 4 | Static Unit | Substring checks on `web/index.html` | Doesn't verify SW caching, CSP, or `version.json` script. |
| 31 | `test/pwa/pwa_install_dialog_test.dart` | 5 | Unit + Widget | `manifest.json` keys, `AppDownloadHelper` dialog overrides, `OfflineBanner` 2s timer | Doesn't test real `beforeinstallprompt` JS interop or mobile A2HS. |
| 32 | `test/security/hardening_services_test.dart` | 5 | Unit + Widget | `ErrorTracker` redaction, `FeatureFlagService` defaults, `AppToast.withUndo` | Doesn't test external reporting (none exists) or server fetch. |
| 33 | `test/widgets/dialog_constraint_test.dart` | 4 | **Dead-Code Widget** | Tests unused `constrainedDialogContent()` helper | **0 production screens use `constrainedDialogContent()`**. |
| 34 | `test/widgets/live_selfie_gate_test.dart` | 5 | Widget | `LiveSelfieCameraView` button gate & preview in dark mode | Doesn't test `live_selfie_camera_web.dart` `getUserMedia` or `CreatSteps`. |
| 35 | `test/widgets/profile_match_card_test.dart` | 1 | Unit + Widget | `ProfileMatchCard` layout at 390px with empty images | Doesn't test network image rendering or `HomeScreen`/`BrowesPage`. |

### 3.2 PHP & Firestore Test Files (4 Files)
| # | Test File | Command Executed | Result | What It Proves | What It Does NOT Prove |
|---|---|---|---|---|---|
| 36 | `test/security/php_security_hardening_test.php` | `php test/security/php_security_hardening_test.php` | **37 passed, 0 failed** | TOTP RFC 6238 + AES-GCM, ErrorTracker scrubbing, FeatureFlags fallback, Razorpay webhook signature/replay/idempotency/amount/currency, 5 static `strpos` checks | **0 happy-path fulfillment tests**, 0 concurrency tests, 0 HTTP API tests, silently skips DB tests if local MySQL down. |
| 37 | `test/security/admin_panel_security_test.php` | `php test/security/admin_panel_security_test.php` | **19 passed, 0 failed** | `lc_h`, CSRF tokens, magic-byte upload block, `Gomeet::datinglogin` SQLi block, bcrypt verify, Migration 007 UP/DOWN/UP | 0 real HTTP admin session/RBAC tests. |
| 38 | `test/security/db_explain_audit.php` | `php test/security/db_explain_audit.php` | **Exit 0 (printed)** | Runs `EXPLAIN` on 10 local queries + applies/rolls back Migration 006 | **Has ZERO assertions** — exits 0 even if full table scans or SQL errors occur. |
| 39 | `test/firestore/firestore_rules.test.mjs` | `node test/firestore/firestore_rules.test.mjs` | **8/8 static PASS; Emulator SKIPPED** | Static regex checks on **`firestore.rules.strict`** only | Does NOT test active `firestore.rules`; live Firebase Emulator suite was **NOT executed** (no `firebase` CLI / Java). |

### 3.3 Critical Untested Areas (Zero Automated Coverage)
- **All 72 PHP REST API endpoints (`test/backend/` is completely empty)** — zero automated HTTP integration tests.
- **All 4 browser JS interop files** (`web/agora_web_helper.js`, `web/chat_media_helper.js`, `web/razorpay_web_helper.js`, `web/firebase-messaging-sw.js`) — zero JS tests.
- **All Flutter UI screens for Auth, Registration, Home, Filters, Map, Search, Detail, Chat, Calls, Premium, Wallet, Coins, Gifts, Refer, 2FA, Edit Profile** — zero widget/integration tests.
- **Zero automated browser E2E suite** (no Playwright / Cypress / `integration_test/`).
- **Zero physical mobile/macOS browser verification** (Android Chrome, iOS Safari PWA, macOS Safari).
