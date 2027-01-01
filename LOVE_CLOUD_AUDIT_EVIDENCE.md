# LoveCloud (GoMeet) — Independent Audit Evidence Log

**Audit Date:** 2027-01-01  
**Workspace:** `C:\Users\sadik\Personal\LoveCloud`  
**Git Branch / Commit:** `sadik` @ `e55e9d6a5b980ebe370b02bdabd1ef3264e9af04`  
**Rule:** Every command, count, and finding below reflects actual execution output or direct source inspection performed during this audit. All secrets are redacted.

---

## 1. Git & Repository Baseline Evidence

### Command
```powershell
git branch --show-current; git log -1 --oneline; git status -s
git ls-files LOCAL_CREDENTIALS.md admin_panel/inc/firebase_service_account.json lib/firebase_accesstoken.dart admin_panel/inc/db_test.php .env admin_panel/.env
```
### Actual Output
```text
sadik
e55e9d6 Fix macOS login compatibility and WhatsApp-style upward-growing multiline chat input (v1.0.16)
 D IMPLEMENTATION_PROGRESS.md
 D MISSING_CONFIGURATION.md
 D PRODUCTINFO.MD
 D Project_Features.csv
 D REGRESSION_TESTS.md
 D UI_AUDIT_PROGRESS.md
 D USER_FACING_PRODUCTION_READINESS.md
?? admin_panel/images/other_pic/

Tracked sensitive/debug files:
admin_panel/inc/db_test.php
lib/firebase_accesstoken.dart
(LOCAL_CREDENTIALS.md and admin_panel/inc/firebase_service_account.json are gitignored and NOT tracked.)
```

### Source Counts
- `lib/`: **208 files** (206 `.dart` + 2 `.svg`)
- `web/`: **14 files**
- `admin_panel/api/`: **72 top-level PHP files** (plus vendored `src/Twilio/`)
- `admin_panel/inc/`: **24 files**
- `admin_panel/migrations/`: **9 SQL files** (`001`–`007` + `006.down`, `007.down`)
- `test/`: **39 test files** (35 Dart, 3 PHP, 1 Node.js `.mjs`; `test/backend/` empty)

---

## 2. Executed Automated Test Evidence (2027-01-01)

### 2.1 Full Flutter Test Suite
- **Command:** `flutter test -r expanded` (plus targeted verification run on 4 fast files: `flutter test -r expanded test/core/performance_optimistic_test.dart test/core/push_notification_manager_test.dart test/features/profile_edit_media_test.dart test/presentation/call_signal_helper_test.dart`)
- **Result:** **Exit code 0 — 177 passed, 0 failed** (Duration: 1m44s; targeted 4-file confirmation: **15 passed, 0 failed**, 12s).
- **Exact File Breakdown:** See `LOVE_CLOUD_TEST_MATRIX.md` §3.1 (all 35 files accounted for).

### 2.2 Full Project Static Analysis
- **Command:** `dart analyze --no-fatal-warnings`
- **Result:** **Exit code 0 — 757 issues total: `errors=0`, `warnings=40`, `infos=717`** (Duration: 1m43s).
- *(Infos are predominantly Flutter 3.47+ deprecation notices for `package:flutter/material.dart` -> `material_ui`, `withOpacity`, and `indicatorColor`.)*

### 2.3 PHP Security Hardening Test Suite
- **Command:** `php test/security/php_security_hardening_test.php`
- **Result:** **Exit code 0 — `Summary: 37 passed, 0 failed.`** (Connected to local MySQL 8.0.46 `gomeet_dev`).
  - Section 1 (TOTP RFC 6238 & AES-256-GCM): 12 passed
  - Section 2 (ErrorTracker redaction & correlation ID): 7 passed
  - Section 3 (FeatureFlags fallback/defaults): 2 passed
  - Section 4 (Razorpay webhook signature/replay/event): 7 passed
  - Section 5 (Local DB webhook idempotency/amount/currency): 4 passed
  - Section 6 (Static invariants on 5 PHP files): 5 passed

### 2.4 Admin Panel Security Test Suite
- **Command:** `php test/security/admin_panel_security_test.php`
- **Result:** **Exit code 0 — `Summary: 19 passed, 0 failed.`** (Connected to local MySQL 8.0.46 `gomeet_dev`).
  - Section 1 (XSS `lc_h`, CSRF, magic-byte upload): 6 passed
  - Section 2 (SQLi block, bcrypt, Migration 007 UP/DOWN/UP): 9 passed
  - Section 3 (Static invariants on `Operation.php`, `logout.php`, `razorpay_settings.php`): 4 passed

### 2.5 PHP Syntax Lint (All API & Inc Files)
- **Command:** `php -l` across all `admin_panel/api/*.php` and `admin_panel/inc/*.php`
- **Result:** **`PHP lint errors: 0`**

### 2.6 Local DB EXPLAIN & Migration Rollback Audit
- **Command:** `php test/security/db_explain_audit.php`
- **Result:** Exit code 0 (Local MySQL 8.0.46 `gomeet_dev`):
  - All 10 queries used indexes (`discovery_users=idx_user_discovery`, `user_login_mobile=idx_user_mobile_ccode`, `notifications_feed=idx_notification_uid_id`, `wallet_history=idx_wallet_report_uid_id`, `coin_history=idx_coin_report_uid_id`, `block_lookup=idx_action_uid_action_profile`, `razorpay_orders_user=idx_rzp_uid_status`, `payout_user=idx_payout_setting_uid_id`, `report_lookup=idx_report_reporter_id`).
  - Rollback `006_security_and_ops.down.sql`: `ok=8, skipped=0, errors=0`; Re-apply `006`: `ok=9, skipped=0, errors=0`.
  - FeatureFlags local DB read: `source=database env=production count=8`.
  - **Audit Caveat:** Script contains zero assertions (prints results and always exits 0).

### 2.7 Firestore Security Rules Script & Emulator Availability
- **Commands:** `node -v`, `firebase --version`, `java -version`, `node test/firestore/firestore_rules.test.mjs`
- **Result:**
  - `node`: `v22.22.3`
  - `firebase`: **NOT INSTALLED**
  - `java`: **NOT INSTALLED**
  - `node test/firestore/firestore_rules.test.mjs`: `PASS: All 8 static security rule invariants passed. INFO: FIRESTORE_EMULATOR_HOST not set — skipping live emulator execution. EXIT=0`
  - **Audit Caveat:** Script checks `firestore.rules.strict` only — NOT active `firestore.rules`.

### 2.8 Dependency Outdated Audit
- **Command:** `flutter pub outdated`
- **Result:** **74 upgradable locked dependencies**, **51 major-version constrained**, **2 discontinued packages** (`js`, `google_maps_flutter_ios`).

---

## 3. Read-Only Live Lightsail Infrastructure & Database Evidence (2027-01-01)

Executed read-only via SSH to `ubuntu@3.108.154.25` (zero mutations; zero secret values printed):

### 3.1 HTTP Headers, Compression & Build Sizes
```text
Apache loaded modules: brotli_module, deflate_module, expires_module, headers_module, rewrite_module, ssl_module

curl -sSI -H 'Accept-Encoding: br, gzip' https://lovecloud24.com/app/
  HTTP/1.1 200 OK
  Server: Apache/2.4.52 (Ubuntu)         <-- Direct origin, NO CDN (no cf-ray / Via)
  X-Content-Type-Options: nosniff
  X-Frame-Options: SAMEORIGIN
  Content-Encoding: gzip                 <-- Served gzip despite Accept-Encoding: br
  Cache-Control: no-cache, no-store, must-revalidate
  (Missing: Strict-Transport-Security, Content-Security-Policy)

curl -sSI -H 'Accept-Encoding: br, gzip' https://lovecloud24.com/app/main.dart.js
  Content-Encoding: gzip
  Cache-Control: no-cache, must-revalidate
  Gzipped transfer bytes: 1,718,089 (1.64 MB)  |  Local uncompressed: 6,019,760 (5.74 MB / 6.02 MB)

curl -sSo /dev/null -w "HTTP %{http_code}\n" https://lovecloud24.com/inc/db_test.php
  HTTP 403                               <-- Blocked by Apache, still tracked in Git

Local build/web total: 55,466,552 bytes (52.9 MB)
Top assets: onboard_opt3_3.jpg (827 KB), onboard_opt3_2.jpg (793 KB), onboard_opt3_1.jpg (738 KB),
            onboard_opt3_4.jpg (677 KB), auth_option3.jpg (677 KB), img1.jpg (448 KB, unused)
```

### 3.2 Live Config Presence (Boolean Flags Only — Zero Secrets)
```text
Apache SetEnv variable names present:
  DB_HOST, DB_NAME, DB_PASS, DB_PORT, DB_USER, LOVECLOUD_ALLOWED_ORIGINS, LOVECLOUD_ENV, LOVECLOUD_MFA_KEY
  (Missing: FIREBASE_SERVICE_ACCOUNT_JSON, LOVECLOUD_MEDIA_SIGNING_SECRET, SENTRY_DSN)

/var/www/lovecloud-api/inc/firebase_service_account.json:
  -rw------- 1 www-data www-data 2385 Dec 10 12:37 (exists inside web-adjacent inc/)

Live tbl_setting flags:
  sms_type=Firebase | otp_auth=Yes | slogin=Yes | coin_fun=Enabled | admob=Yes | show_dark=1
  agora_app_id=SET | agora_cert=SET | map_key=SET | rzp_secret=SET | rzp_webhook_secret=EMPTY

Live tbl_payment_list:
  id=1 Razorpay status=1 p_show=1 rzp_mode=TEST (rzp_test_...)
  13 other gateways (Paypal, Stripe, Wallet, PayStack, FlutterWave, Paytm, SenangPay, Free, Payfast, Midtrans, 2checkout, Khalti, MercadoPago): status=0
```

### 3.3 Live MySQL `gomeet` Schema & EXPLAIN Evidence
```text
Tables: 34 total (tbl_user: 25 rows, tbl_action: 214, tbl_notification: 247, tbl_user_sessions: 28,
        tbl_razorpay_orders: 8, tbl_razorpay_webhook_events: 0, tbl_user_mfa: 0, tbl_mfa_challenges: 0,
        tbl_user_fcm_tokens: 3, report: 2, payout_setting: 0)

Foreign Keys: 0 rows in information_schema.key_column_usage

Duplicate Index Confirmed on Live tbl_user_sessions:
  idx_user_sessions_uid_active   (uid,revoked_at,expires_at)
  idx_sessions_uid_revoked_exp   (uid,revoked_at,expires_at)

Live EXPLAIN Queries:
  tbl_user (mobile, ccode)       -> type=ref  key=idx_user_mobile_ccode       rows=1   Using where
  tbl_action (uid=23)            -> type=ref  key=idx_action_uid_action_profile rows=10 Using index
  tbl_user (status=1 ORDER BY id DESC LIMIT 20) -> type=ref key=idx_user_discovery rows=27 Using index condition; Using filesort
```

---

## 4. Source-Code File & Line Reference Index (Critical Findings)

| Finding | Exact File & Line Reference |
|---|---|
| Unauthenticated Social Login ATO + 2FA Bypass | `admin_panel/api/social_login.php:8-39` |
| Plaintext Password on New Signup | `admin_panel/api/reg_user.php:16,154` |
| Forgot Password Fails Open When `otp_auth != 'Yes'` | `admin_panel/api/forget_password.php:38-45` |
| Wide-Open Active Firestore Rules | `firestore.rules:14-48` |
| Firestore `.strict` Flutter Incompatibilities | `lib/presentation/firebase/auth_firebase.dart:18-69`, `lib/core/otp_service.dart:337`, `lib/presentation/screens/other/profileScreen/profile_provider.dart:300`, `lib/presentation/firebase/videocall_screen.dart:124` |
| Unauthenticated Chat Media Download | `admin_panel/api/chat_media_file.php:36-79`, `lib/presentation/firebase/chat_media_helper.dart:199-225` |
| Gift Free-Item Price Tampering | `admin_panel/api/giftbuy.php:37-51` |
| Public `SELECT *` Gateway Secret Exposure | `admin_panel/api/paymentgateway.php:4` |
| Legacy Stripe PCI-DSS GET-URL Card/CVC Leak | `lib/payment/stripweb.dart:78`, `lib/presentation/screens/other/premium/premium.dart:1357`, `lib/wallete_code/wallete_screen.dart:1416`, `lib/by_coin_screen/coin_screen.dart:1688` |
| WhatsApp Call Target Phone PII Leak (IDOR) | `admin_panel/api/notify_call_whatsapp.php:46-61` |
| Non-Transactional Razorpay Fulfillment & Wallet Race | `admin_panel/inc/RazorpayHelper.php:205-355`, `admin_panel/api/razorpay_create_order.php:64-98` |
| Ignored Payment Refunds / Disputes | `admin_panel/api/razorpay_webhook.php:62` |
| Zero Server-Side Entitlement & Expiry Enforcement | `admin_panel/api/filter.php`, `like_me.php`, `agora_token.php`, `user_info.php:33-40`, `admin_panel/inc/DiscoveryMatch.php:506-547` |
| Broken 2FA Enrollment & Recovery Code Contracts | `lib/presentation/screens/other/profileScreen/two_factor_auth_screen.dart:107,610`, `lib/Logic/cubits/onBording_cubit/onbording_cubit.dart:442`, `admin_panel/api/mfa_setup.php:35`, `mfa_verify.php:58-77`, `mfa_disable.php:33-44` |
| Match Screen "Send a message" Crash | `lib/presentation/screens/other/likeMatch/like_match.dart:36,208-209` |
| Coin `isLoad` Permanent Lockout & Withdraw Crash | `lib/by_coin_screen/coin_provider.dart:54,87,238,257`, `lib/by_coin_screen/coin_screen.dart:1836,2109`, `lib/by_coin_screen/coin_history.dart:38,289` |
| Refer & Earn Wrong Share Code & Missing `rcredit` | `lib/by_coin_screen/refer_and_earn_screen.dart:226,262`, `admin_panel/api/reg_user.php:144` |
| Verification Badge Inverted & Signup `is_verify=0` | `admin_panel/api/reg_user.php:140`, `admin_panel/selfie_verification.php:20-26`, `lib/presentation/screens/other/profileScreen/profile_page.dart:484`, `lib/presentation/screens/other/profileAbout/detailscreen.dart:1087`, `lib/presentation/screens/BottomNavBar/search_users_screen.dart:239` |
| Edit Profile GPS Wipe & Slider Crash | `admin_panel/api/edit_profile.php:105-107`, `lib/presentation/screens/other/editProfile/editprofile.dart:488` |
| Foreground Android Chrome Notification Crash & Duplicates | `web/agora_web_helper.js:79`, `lib/presentation/screens/BottomNavBar/bottombar.dart:288,311`, `lib/core/push_notification_manager.dart:396` |
| Background Web Push Deep-Link & Root SW Path Bugs | `admin_panel/inc/PushNotifier.php:259-303`, `lib/platform/notifications/web_push_bridge_web.dart:16`, `web/firebase-messaging-sw.js:30,52` |
| Dead Presence `beforeunload` & Voice WebM iOS Bug | `web/agora_web_helper.js:673-696`, `web/chat_media_helper.js:97-111,237` |
| Call Hijack Premature Reset & Duplicate Deep-Link Pickup | `lib/presentation/firebase/pickup_callpage.dart:120`, `lib/presentation/screens/BottomNavBar/bottombar.dart:336`, `lib/presentation/firebase/call_deeplink_screen.dart:138-149` |
| Hardcoded DB Password, Tracked Debug & Client SA Files | `admin_panel/inc/Connection.php:82`, `admin_panel/inc/db_test.php`, `lib/firebase_accesstoken.dart:8-22`, `admin_panel/inc/TotpMfa.php:53-65` |
| Spoofable OTP IP Rate Limit & Exact GPS Leak | `admin_panel/inc/OtpAuth.php:53-62`, `admin_panel/api/map_info.php:25-39` |
| Broken Migration `005` & Duplicate Index `001`/`006` | `admin_panel/migrations/005_razorpay_orders.sql:5-7`, `001_user_sessions.sql:15`, `006_security_and_ops.sql:71` |
| Dummy Offline SW & Unwired ErrorTracker `onReport` | `web/flutter_bootstrap.js:1-9`, `build/web/flutter_service_worker.js:1-31`, `lib/core/error_tracker.dart:54,82` |

---

## 5. Prior Automated Browser QA Sessions (Historical Context — Not Re-Run in This Read-Only Audit)

Previous automated Chrome DevTools QA sessions on live `https://lovecloud24.com/app/` (Dec 20–28, 2026) verified happy-path flows on **Desktop Chrome** for:
- Onboarding, Firebase Blaze SMS OTP, Live Camera Selfie UI, Login/Logout
- Home swipe deck, Search, Profile Detail, Block/Unblock, Report modal, Dark/Light mode, FAQ & Legal pages
- Two-account real-time chat (text, image, voice note, document, delivery/read receipts, unread counts, edit/delete/forward/clear/reply)
- Two-tab Desktop Chrome Agora audio/video call signaling & media
- Razorpay Test Mode checkout for Plans, Wallet top-up, and Coin packages

**What has NEVER been verified in a browser:**
- Physical **Android Chrome** (foreground push, voice notes, camera selfie, A2HS PWA install, Agora call)
- Physical **iOS Safari & installed iOS PWA** (push permission gesture, voice note WebM playback, camera/mic permissions, Agora call, A2HS)
- Physical **macOS Safari & macOS Chrome** (`v1.0.16` login & multiline chat input)
- TOTP 2FA enrollment/login flow (broken in source)
- Razorpay Live Mode checkout & live webhook delivery
- Offline PWA cold launch / reload
