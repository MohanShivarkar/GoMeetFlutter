# LoveCloud (GoMeet) — Security Hardening Progress Report

**Branch:** `sadik` (local implementation & verification — NO production deployments, NO production DB mutations, NO real payments)  
**Scope:** Flutter Web PWA (`lib/`, `web/`) + Backend PHP REST APIs (`admin_panel/api/`, `admin_panel/inc/`, `admin_panel/migrations/`). Native Android/iOS and Admin Panel UI excluded per campaign scope.

---

## Status Legend

- `IMPLEMENTED AND VERIFIED` — Code implemented and verified locally by executed tests/lints/build.
- `IMPLEMENTED, EXTERNAL CONFIGURATION PENDING` — Code implemented and verified locally; requires production env vars, secrets, DNS/CDN, or server config.
- `PARTIALLY IMPLEMENTED` — Implemented in part with documented remaining gaps.
- `NOT IMPLEMENTED` — Not implemented (reason documented).
- `REQUIRES EXPLICIT PRODUCTION APPROVAL` — Ready locally, intentionally not executed on production until explicitly approved.

---

## 1. Security Findings & Remediation Matrix

| ID | Finding | Severity | Affected Files | Fix Implemented | Status |
|---|---|---|---|---|---|
| SEC-01 | Direct client-side wallet inflation bypass (`wallet_up.php` credited arbitrary `wallet` amounts without payment verification) | **Critical** | `admin_panel/api/wallet_up.php` | Converted to fail-closed `403 PAYMENT_VERIFICATION_REQUIRED`; all wallet top-ups must go through server-verified Razorpay Orders/Verify/Webhook. | `IMPLEMENTED AND VERIFIED` |
| SEC-02 | Direct paid plan activation bypass (`plan_purchase.php` trusted client-supplied `plan_id`/`transaction_id` without checking verified payment) | **Critical** | `admin_panel/api/plan_purchase.php` | Enforced prepared statements + server lookup of `tbl_plan.amt`; paid plans (`amt > 0`) require a verified `status='paid'` row in `tbl_razorpay_orders` (returns `403 PAYMENT_VERIFICATION_REQUIRED` otherwise). | `IMPLEMENTED AND VERIFIED` |
| SEC-03 | Client-supplied coin package purchase bypass & race condition (`package_purchase.php`) | **Critical** | `admin_panel/api/package_purchase.php` | Rewrote with prepared statements and `SELECT ... FOR UPDATE` transaction; wallet-only atomic debit using server-authoritative `tbl_package.amt` (`402 INSUFFICIENT_WALLET_BALANCE` if short). | `IMPLEMENTED AND VERIFIED` |
| SEC-04 | Negative-coin gift theft, self-gifting & coin balance race (`giftbuy.php`) | **Critical** | `admin_panel/api/giftbuy.php` | Prepared statements, strict positive coin/quantity check, catalog price lookup, self-gift & bidirectional block check, deadlock-safe `ORDER BY id ASC FOR UPDATE` atomic transfer. | `IMPLEMENTED AND VERIFIED` |
| SEC-05 | Double-withdraw coin race & negative withdrawal (`request_withdraw.php`) | **High** | `admin_panel/api/request_withdraw.php` | Prepared statements, positive coin + server minimum threshold enforcement, `SELECT coin ... FOR UPDATE` atomic debit transaction. | `IMPLEMENTED AND VERIFIED` |
| SEC-06 | Plaintext password overwrite during profile edit (`edit_profile.php`) | **Critical** | `admin_panel/api/edit_profile.php` | Password updates now hashed via `password_hash(..., PASSWORD_BCRYPT)` (consistent with `password_verify` in `user_login.php`). | `IMPLEMENTED AND VERIFIED` |
| SEC-07 | Unrestricted file upload & password hash leak in `identity_doc.php` | **Critical** | `admin_panel/api/identity_doc.php` | Added strict magic-byte validation (JPEG/PNG/WebP only), 5 MB cap, prepared statements, and `lc_sanitize_user_for_client()` to strip `password` before responding. | `IMPLEMENTED AND VERIFIED` |
| SEC-08 | Raw SQL interpolation in 7 read APIs | **High** | `getdata.php`, `referdata.php`, `profile_view.php`, `u_notification_list.php`, `user_info.php`, `wallet_report.php`, `payout_list.php` | Converted all 7 endpoints to parameterized prepared statements (`lc_row`/`lc_rows`/`lc_statement`) with `Cache-Control: private, no-store`. Zero raw-SQL PWA APIs remain. | `IMPLEMENTED AND VERIFIED` |
| SEC-09 | Unauthenticated / cross-user chat media access (`chat_media_file.php`) | **High** | `admin_panel/api/chat_media_file.php` | Enforced Bearer token room-membership check (`uid` must be `uidA` or `uidB` → `403 MEDIA_ACCESS_DENIED`), HMAC signed-URL verification (`sig`/`exp`/`u`), plus staged `LOVECLOUD_REQUIRE_MEDIA_AUTH=1` strict enforcement toggle. | `IMPLEMENTED, EXTERNAL CONFIGURATION PENDING` |
| SEC-10 | Razorpay webhook replay, missing amount/currency verification & secret fallback | **Critical** | `admin_panel/api/razorpay_webhook.php` | Extracted testable `lc_process_razorpay_webhook()`: requires dedicated `razorpay_webhook_secret`, verifies raw-body HMAC-SHA256, rejects timestamps >300s old, deduplicates via `tbl_razorpay_webhook_events`, verifies `status=='captured'`, `amount_paise`, and `currency` against `tbl_razorpay_orders`. | `IMPLEMENTED, EXTERNAL CONFIGURATION PENDING` |
| SEC-11 | Missing Second-Factor Authentication (2FA) for password logins | **High** | `admin_panel/inc/TotpMfa.php`, `mfa_setup.php`, `mfa_verify.php`, `mfa_disable.php`, `user_login.php`, `two_factor_auth_screen.dart`, `login_screen.dart`, `onbording_cubit.dart` | Implemented RFC 6238 TOTP authenticator-app 2FA (zero SMS cost): encrypted TOTP secrets at rest (AES-256-GCM / Sodium / Encrypt-then-MAC fallback), 8 SHA-256 recovery codes, 5-min challenge TTL, 5-attempt lockout, time-step replay prevention, staged opt-in rollout (zero lockouts for existing users). | `IMPLEMENTED, EXTERNAL CONFIGURATION PENDING` |
| SEC-12 | Permissive Firestore rules (PHP Bearer auth vs Firebase Auth UID gap) | **Critical** | `admin_panel/inc/FirebaseCustomAuth.php`, `admin_panel/api/firebase_custom_token.php`, `lib/presentation/firebase/auth_firebase.dart`, `firestore.rules.strict`, `test/firestore/firestore_rules.test.mjs` | Implemented RS256 Firebase Custom Token minting + non-blocking client sign-in (`syncFirebaseCustomAuth`), authored restrictive deny-by-default `firestore.rules.strict` validating ownership/room membership & immutable fields, and verified 8 static rule invariants. **Not deployed to production.** | `REQUIRES EXPLICIT PRODUCTION APPROVAL` |
| SEC-13 | Missing CORS origin restriction, stateless API session lock contention & missing security headers | **Medium** | `admin_panel/inc/Connection.php`, `admin_panel/api/.htaccess`, `web/.htaccess` | Added `LOVECLOUD_ALLOWED_ORIGINS` allowlist support, skipped `session_start()` on stateless `/api/` endpoints, added `X-Content-Type-Options`, `X-Frame-Options`, `Referrer-Policy`, `Cache-Control: private, no-store`, and `.htaccess` blocks on `.sql`/`.env`/`.log`. | `IMPLEMENTED, EXTERNAL CONFIGURATION PENDING` |
| SEC-14 | Unstructured error logging & potential secret/PII leakage in logs | **Medium** | `admin_panel/inc/ErrorTracker.php`, `lib/core/error_tracker.dart`, `lib/core/api.dart`, `lib/main.dart` | Added end-to-end `X-Request-Id` correlation headers, recursive PII/secret redaction (`password`, `token`, `otp`, `signature`, `secret`, Bearer/JWT strings), global Flutter + PHP exception handlers, and bounded client error buffer. | `IMPLEMENTED AND VERIFIED` |
| SEC-15 | Missing runtime feature kill-switches & dependency health check endpoint | **Medium** | `admin_panel/inc/FeatureFlags.php`, `admin_panel/api/feature_flags.php`, `admin_panel/api/health.php`, `lib/core/feature_flag_service.dart` | Implemented DB-backed environment-scoped feature flags (60s server / 5m client cache + graceful fallback) and `/api/health.php` (PHP runtime, MySQL latency, storage, FCM config, Razorpay status without secret leaks). | `IMPLEMENTED AND VERIFIED` |
| SEC-16 | UX reliability: Dark mode system fallback, consistent toasts, inline validation & safe Undo | **Low** | `lib/core/app_toast.dart`, `lib/Logic/cubits/litedark/lite_dark_cubit.dart`, `lib/presentation/screens/auth/login_screen.dart`, `notification_page.dart`, `profile_page.dart` | Added OS dark-mode preference default, theme-aware deduplicated `AppToast`, inline validation + duplicate-submit guard on Login & MFA forms, and genuinely reversible Undo snackbars for notification dismissal and Dark Mode toggle (never on irreversible actions). | `IMPLEMENTED AND VERIFIED` |

---

## 2. Dependency & Vulnerability Audit (`flutter pub outdated --no-transitive`)

- **PHP Composer / Node npm:** No `composer.json` or `package.json` manifests exist in the repository (zero Composer or npm runtime dependencies; zero third-party JS build chains).
- **Flutter/Dart Direct Dependencies (Audited via `flutter pub outdated --no-transitive`):**
  - **15 patch/minor upgradable packages** locked in `pubspec.lock` (notably `dio` `5.10.0 -> 5.12.0`, `agora_rtc_engine` `6.5.4 -> 6.6.4`, `razorpay_flutter` `1.4.5 -> 1.4.7`, `provider` `6.1.5+1 -> 6.1.6`, `shared_preferences` `2.5.5 -> 2.5.6`).
  - **24 major-version-constrained packages** (e.g., `firebase_core` `3.15.2` vs `5.3.0`, `cloud_firestore` `5.6.12` vs `7.3.0`, `firebase_auth` `5.7.0` vs `7.2.0`, `flutter_bloc` `8.1.6` vs `9.1.4`, `go_router` `14.8.1` vs `18.2.1`).
  - **Discontinued transitive/legacy packages flagged:** `js` (replaced by `dart:js_interop` in newer web plugins) and `google_maps_flutter_ios` (iOS-only, out of PWA scope).
  - **Decision:** Preserved `pubspec.lock` without blind major-version upgrades to avoid breaking Firebase Web / Agora / Flutter 3.50.1 compatibility during this hardening campaign. Recommend a dedicated staged minor upgrade PR (`flutter pub upgrade`) for `dio`, `agora_rtc_engine`, and `razorpay_flutter` with full browser E2E testing.
  - **Status:** `PARTIALLY IMPLEMENTED` (full audit recorded; upgrades deferred to dedicated dependency-upgrade PR to avoid breaking lockfile stability).

---

## 3. Executed Local Verification & Test Results

| Test Suite / Command | Scope | Result |
|---|---|---|
| `php -l admin_panel/api/*.php admin_panel/inc/*.php` | Syntax check across all **94** PHP backend files | **PASS (0 syntax errors)** |
| `php test/security/php_security_hardening_test.php` | TOTP RFC 6238, ciphertext tamper rejection, ErrorTracker redaction, FeatureFlags fallback, Razorpay webhook (missing secret/sig, invalid HMAC, stale timestamp, non-capture, unknown order, duplicate event idempotency, amount mismatch, currency mismatch on local MySQL 8.0.46), static PHP invariants | **PASS (37 passed, 0 failed)** |
| `php test/security/db_explain_audit.php` | Local MySQL 8.0.46 (`gomeet_dev`) `EXPLAIN` plans before/after migrations `004` + `006`, full UP → DOWN (`006_security_and_ops.down.sql`) → re-UP reversibility test | **PASS (0 errors; 8/8 rollback statements, 9/9 re-apply statements)** |
| `php admin_panel/api/health.php` & `feature_flags.php` | Local CLI smoke test against `gomeet_dev` | **PASS (clean structured JSON, zero secret leaks, 0 ms local DB latency)** |
| `node test/firestore/firestore_rules.test.mjs` | Static invariant checks on `firestore.rules.strict` | **PASS (8/8 static invariants passed; Firebase Emulator not installed locally — emulator run pending)** |
| `flutter test test/security/hardening_services_test.dart test/firebase/` | Flutter `ErrorTracker`, `FeatureFlagService`, `AppToast.withUndo` widget test + existing Firebase chat/call regression suite | **PASS (13/13 tests passed)** |
| `dart analyze --no-fatal-warnings` (15 modified/new Dart files) | Static analysis on all touched Flutter client files | **PASS (0 errors)** |
| `flutter build web --release --base-href /app/ --no-wasm-dry-run` | Production Flutter Web PWA release compilation | **PASS (`build/web` built in 76.4s, `.htaccess` bundled)** |

---

## 4. Remaining Risks & Approval-Required Production Actions

1. **Production Deployment (`REQUIRES EXPLICIT PRODUCTION APPROVAL`):** None of the local PHP, SQL, `.htaccess`, or `build/web` changes have been uploaded to Lightsail.
2. **Production DB Migration (`REQUIRES EXPLICIT PRODUCTION APPROVAL`):** Run `admin_panel/migrations/006_security_and_ops.sql` on Lightsail MySQL only after taking a DB snapshot.
3. **Production Environment Secrets (`IMPLEMENTED, EXTERNAL CONFIGURATION PENDING`):**
   - Set `razorpay_webhook_secret` in `tbl_setting` (or `RAZORPAY_WEBHOOK_SECRET` env var) matching Razorpay Dashboard Webhook secret.
   - Set `LOVECLOUD_MFA_KEY` (32+ random bytes) in Apache/PHP environment for stable AES-256-GCM TOTP key derivation.
   - Set `LOVECLOUD_ALLOWED_ORIGINS=https://lovecloud24.com` in Apache environment.
   - After deploying the updated PWA client, enable `LOVECLOUD_REQUIRE_MEDIA_AUTH=1` for strict chat media auth enforcement.
4. **Firestore Strict Rules Deployment (`REQUIRES EXPLICIT PRODUCTION APPROVAL`):** Deploy `firestore.rules.strict` to Firebase ONLY AFTER deploying `firebase_custom_token.php` + updated PWA build and verifying `firebase_service_account.json` is active on Lightsail (so active users are signed in with Firebase Custom Tokens first). Run `firebase emulators:exec "node test/firestore/firestore_rules.test.mjs"` before publishing.
5. **External Error Sink & Process Supervision (`IMPLEMENTED, EXTERNAL CONFIGURATION PENDING`):** `ErrorTracker` supports plugging in Sentry/webhook via `onReport` without fake credentials; configure Lightsail systemd/monit restart policy and external uptime monitor polling `GET /api/health.php`.
