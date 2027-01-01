# LoveCloud (GoMeet) — Prioritized Remaining Work & Production Blockers

**Audit Date:** 2027-01-01 | **Baseline:** `sadik` @ `e55e9d6`  
Contains ONLY items that are **broken, incomplete, insecure, blocked by external config, or insufficiently tested**.

---

## Priority Legend
- **P0:** Critical security vulnerability, account takeover, PII leak, or financial/data-loss risk (blocks public launch).
- **P1:** Broken core user feature or serious production blocker.
- **P2:** Important missing functionality, schema integrity, or incomplete cross-browser integration.
- **P3:** UI/UX polish, dark-mode contrast, performance & bundle optimization.
- **P4:** Optional / post-launch engineering improvements.

---

## P0 — Critical Security & Financial Stoppers (Must Complete Before Public Launch)

### P0-01: Eliminate Unauthenticated Account Takeover in `social_login.php`
- **Reason it matters:** Any attacker knowing a user's email gets a 30-day Bearer token without a password or 2FA (`admin_panel/api/social_login.php:8-39`).
- **Dependencies:** Firebase ID token verifier (`lc_otp_verify_firebase_id_token` in `OtpAuth.php`) or Google JWKS verification; or disable endpoint with `410 Gone` until social login is launched.
- **Complexity:** Low (2–3 hours).
- **Acceptance Criteria:** Endpoint rejects any request without a server-verified OAuth/Firebase ID token whose `email_verified == true` and `email` matches the account, AND enforces `lc_mfa_is_enabled()` before issuing a session token (or returns `410` while social UI is disabled).
- **Test Required:** PHP HTTP integration test proving forged/missing token returns `401`/`410`, unverified email rejected, and MFA-enabled user receives MFA challenge.

### P0-02: Hash Passwords on Registration (`reg_user.php`) & Auto-Upgrade Legacy Plaintext
- **Reason it matters:** Every new signup currently stores raw plaintext password in `tbl_user.password` (`admin_panel/api/reg_user.php:16,154`).
- **Dependencies:** None.
- **Complexity:** Low (1–2 hours).
- **Acceptance Criteria:** `reg_user.php` stores `password_hash($password, PASSWORD_DEFAULT)` (without `strip_tags`); `user_login.php` transparently re-hashes legacy plaintext passwords into bcrypt upon valid login; one-time DB script migrates existing plaintext rows safely.
- **Test Required:** PHP test registering a user and asserting `password_get_info($row['password'])['algo'] !== null` + login round-trip + legacy plaintext upgrade test.

### P0-03: Fail Closed on `forget_password.php` (Never Allow Unauthenticated Password Reset)
- **Reason it matters:** Currently `forget_password.php:38-45` skips OTP verification whenever `tbl_setting.otp_auth != 'Yes'` — a single admin misconfiguration opens global account takeover.
- **Dependencies:** None.
- **Complexity:** Low (1 hour).
- **Acceptance Criteria:** `forget_password.php` ALWAYS requires a verified single-use `otp_token` (or returns `503` if OTP is disabled); add IP/phone rate limiting.
- **Test Required:** PHP HTTP test confirming `forget_password.php` returns `401`/`503` without valid `otp_token` even when `otp_auth = 'No'`.

### P0-04: Fix `giftbuy.php` Free Paid-Gift Price-Tampering Exploit
- **Reason it matters:** Sending one invalid image string in `gift_img` alongside a paid gift bypasses catalog pricing (`admin_panel/api/giftbuy.php:50-51`) and charges client-supplied `coin: 0`.
- **Dependencies:** None.
- **Complexity:** Low (1 hour).
- **Acceptance Criteria:** `giftbuy.php` rejects any request where any requested gift is missing/inactive in `tbl_gift` with HTTP `422`; never uses client `$requestedCoin`.
- **Test Required:** PHP API test sending mixed valid+bogus `gift_img` with `coin: 0` asserting HTTP `422` and zero coin/gift mutations.

### P0-05: Strip Secrets from `paymentgateway.php` & Remove Legacy PCI-Violating/Broken Gateways
- **Reason it matters:** `admin_panel/api/paymentgateway.php:4` publicly exposes `tbl_payment_list.attributes` (gateway secrets); `lib/payment/stripweb.dart:78` & payment screens transmit raw card/CVC in GET URLs; 12 non-Razorpay gateways crash on Web and fail 403/402 on mobile.
- **Dependencies:** Razorpay-only web checkout confirmed.
- **Complexity:** Medium (3–4 hours).
- **Acceptance Criteria:** `paymentgateway.php` returns ONLY `{id, title, img, subtitle, status, p_show}` plus public `key_id` for Razorpay (never `attributes`); Flutter filters payment list to web-supported Razorpay/Wallet; remove `stripweb.dart` card-in-URL flow.
- **Test Required:** PHP API test asserting response JSON never contains secret keys/attributes; Flutter widget test verifying only supported gateways render.

### P0-06: Fix Private Chat Media Exposure (`chat_media_file.php`) & Relocate Private Uploads
- **Reason it matters:** `chat_media_file.php:37` defaults `LOVECLOUD_REQUIRE_MEDIA_AUTH` to `false` (anyone can download any room's private images/voice/docs), and files sit in public webroot `admin_panel/images/chat_media/` & `images/profile/` (KYC selfies) without PHP execution disabled.
- **Dependencies:** Set `LOVECLOUD_MEDIA_SIGNING_SECRET` on Lightsail; update `ChatMediaHelper.resolveMediaUrl` / upload response to return short-lived HMAC-signed URLs (`u`, `exp`, `sig`).
- **Complexity:** High (1–2 days).
- **Acceptance Criteria:** Direct Apache access to `images/chat_media/` and `images/kyc/` returns `403`; `admin_panel/images/.htaccess` disables PHP execution; `chat_media_file.php` enforces auth/signed URL unconditionally (`401`/`403` when missing/expired/tampered); Flutter renders images/audio/downloads via signed URLs.
- **Test Required:** PHP security test verifying unauthenticated & cross-room requests return `401`/`403` and valid signed URL returns `200`; live browser QA of image/voice/document rendering.

### P0-07: Remove Raw Phone PII Leak from `notify_call_whatsapp.php`
- **Reason it matters:** Any authenticated user can iterate `target_uid` on `/api/notify_call_whatsapp.php` and harvest every user's `ccode + mobile` via `https://wa.me/<phone>` (`lines 46-61`).
- **Dependencies:** Decide product behavior (server-side WhatsApp Business API template vs. mutual-match + explicit opt-in vs. remove WhatsApp phone link in favor of FCM call push).
- **Complexity:** Low–Medium (2–4 hours).
- **Acceptance Criteria:** Endpoint NEVER returns raw phone numbers for non-consented/non-matched users; rejects GET query params (`$_REQUEST`).
- **Test Required:** PHP API test asserting non-matched user receives `403` and response never contains target's mobile number.

### P0-08: Make Flutter Compatible with `firestore.rules.strict` & Deploy Strict Firestore Rules
- **Reason it matters:** Live `firestore.rules` allows unauthenticated global read/write on ALL users' emails/phones/FCM tokens, private chats, and active calls.
- **Dependencies:** Firebase CLI + Java for live Emulator testing; explicit production approval before `firebase deploy --only firestore:rules`.
- **Complexity:** High (1–2 days).
- **Acceptance Criteria:**
  1. Call `FirebaseAuthService.syncFirebaseCustomAuth(uid)` on cold app startup (`CorePwaHomeScreen`/`BottomBar`) AND immediately after any Firebase Phone OTP `signInWithCredential`.
  2. Stop writing `email`, `number`, and `token` to public-readable `datingUser/{uid}` (keep only `{uid, name, pro_pic, isOnline, lastActive}`).
  3. Update `profile_provider.dart:300` account delete to clear/anonymize (or allow owner delete in `.strict`).
  4. Include `callerId` in call-ended `user_calls` writes (`videocall_screen.dart:124`, `audio_callingscreen.dart:113`, `audiocall_screen.dart:127`).
  5. Verify `chat_rooms` list query (`where('participants', arrayContains: uid)`) passes real Firestore Emulator (split `allow get`/`allow list` if needed).
  6. Deploy `firestore.rules.strict` to Firebase project `lovecloud-bc2f8`.
- **Test Required:** Live `firebase emulators:exec "node test/firestore/firestore_rules.test.mjs"` with full allowed/denied coverage (including `user_calls`, `isVcAvailable`, `chat_rooms` list query) + 2-account live browser regression test.

### P0-09: Clean Up Tracked Debug/Secret Risks & Relocate Service Account JSON
- **Reason it matters:** `admin_panel/inc/Connection.php:82` has a hardcoded fallback DB password; `admin_panel/inc/db_test.php` and `lib/firebase_accesstoken.dart` are tracked in Git; live `firebase_service_account.json` sits inside web-adjacent `admin_panel/inc/`; `TotpMfa.php` falls back to predictable `__DIR__`.
- **Dependencies:** Apache env var `FIREBASE_SERVICE_ACCOUNT_JSON=/etc/lovecloud/firebase_service_account.json` on Lightsail (production approval).
- **Complexity:** Low (2 hours).
- **Acceptance Criteria:** Delete `admin_panel/inc/db_test.php` and `lib/firebase_accesstoken.dart`; remove hardcoded password from `Connection.php` (fail closed in prod); move SA JSON outside `/var/www/`; add `.json` to `admin_panel/.htaccess` `<FilesMatch>`; fail closed in `TotpMfa.php` when `LOVECLOUD_MFA_KEY` is unset in production; rotate weak admin password.
- **Test Required:** `git grep` secret scan, HTTP 404/403 check on `/inc/`, PHP security test verifying fail-closed behavior.

### P0-10: Wrap Razorpay Fulfillment in Atomic DB Transaction & Fix Wallet Double-Spend Race
- **Reason it matters:** `RazorpayHelper.php:205-355` marks order `paid` outside a transaction before crediting (risking paid-but-uncredited users on crash) and clamps negative wallet to `0.0` (allowing parallel orders to spend the same wallet balance multiple times); `razorpay_create_order.php` ignores `status = 1` on plans/packages.
- **Dependencies:** None.
- **Complexity:** Medium (4–6 hours).
- **Acceptance Criteria:** Single `begin_transaction()` + `SELECT ... FOR UPDATE` on `tbl_razorpay_orders` and `tbl_user`; reject fulfillment (or flag for refund) if wallet < `wallet_used` instead of clamping to `0`; enforce `status = 1` on plan/package lookup.
- **Test Required:** PHP concurrency/transaction test verifying idempotent single credit, rollback on failure, and rejection of double-spent wallet balance.

---

## P1 — Broken Core Features & Serious Production Blockers

### P1-01: Fix Two-Factor Authentication (TOTP) Flutter↔PHP Contract Mismatches
- **Reason it matters:** 2FA enrollment fails 100% with HTTP `400` (`action: 'start'` vs `'begin'`), recovery-code login fails (`code` vs `recovery_code`), and recovery-code disable is unsupported.
- **Dependencies:** None.
- **Complexity:** Low (2 hours).
- **Acceptance Criteria:** `two_factor_auth_screen.dart:107` sends `'begin'`; `onbording_cubit.dart:442` routes 8+/hyphenated recovery codes to `'recovery_code'` (and `mfa_verify.php` accepts both cleanly); `mfa_disable.php` supports recovery codes or UI copy matches backend.
- **Test Required:** Full E2E enroll -> logout -> login with TOTP -> login with recovery code -> disable test in browser + PHP API test.

### P1-02: Enforce Server-Side Premium Entitlements & Subscription Expiration (`plan_end_date`)
- **Reason it matters:** Free users can directly call `filter.php`, `like_me.php`, and `agora_token.php`, and paid subscriptions never expire (`plan_end_date` is never checked).
- **Dependencies:** Confirm exact free vs. paid rules with client.
- **Complexity:** Medium (4–6 hours).
- **Acceptance Criteria:** Shared helper `lc_user_effective_plan($dating, $user)` treats plans with `plan_end_date < CURDATE()` as expired (`is_subscribe = 0`); enforce `filter_include` in `filter.php`, `Like_menu` in `like_me.php`, `audio_video` in `agora_token.php`, and reflect expiry in `user_info.php` & `home_data.php`.
- **Test Required:** PHP API tests proving expired/free users receive `403 PLAN_REQUIRED` while active subscribers succeed.

### P1-03: Configure Razorpay Live Keys, Webhook Secret & Implement Refund/Dispute Handlers
- **Reason it matters:** Live Lightsail is still in `TEST` mode, `razorpay_webhook_secret` is empty (`503`), and `razorpay_webhook.php:62` ignores `refund.processed` / `payment.refunded` / `payment.dispute.created`.
- **Dependencies:** Client Razorpay Live KYC approval + webhook registration in Razorpay Dashboard (explicit approval required).
- **Complexity:** Medium (4–6 hours).
- **Acceptance Criteria:** Add transactional refund/dispute reversal handler in `razorpay_webhook.php` (deducts coins/wallet or revokes plan + logs audit entry); configure live keys & webhook secret; verify real ₹1 test transaction + webhook delivery.
- **Test Required:** PHP webhook tests for `payment.refunded` / `refund.processed` + live Razorpay webhook delivery test.

### P1-04: Fix Mutual Match Screen Crash (`like_match.dart:208-209`)
- **Reason it matters:** Tapping "Send a message" after matching crashes due to popping route (clearing `likeMatchData` in `dispose()`) before reading `likeMatchData[interIndex].profileImages.first`.
- **Dependencies:** None.
- **Complexity:** Low (30 min).
- **Acceptance Criteria:** Capture recipient ID/name/safe primary photo before navigation, use `Navigator.pushReplacement`, handle empty `likeMatchData` and empty `profileImages` gracefully.
- **Test Required:** Flutter widget test tapping "Send a message" on `LikeMatchScreen` with 0 and 1+ images.

### P1-05: Fix Coin Purchase/Withdrawal Lockout & Crash Bugs
- **Reason it matters:** `coin_provider.dart:54,238` permanently locks UI (`isLoad = true`) on any error; `coin_screen.dart:1836` crashes on empty `double.parse`; `coin_screen.dart:2109` pops bottom sheet before withdrawal completes; `coin_history.dart:38` throws `RangeError` on empty status; `coin_provider.dart:87` shows "Plan Purchase Successful!" on coin buys.
- **Dependencies:** None.
- **Complexity:** Low (2 hours).
- **Acceptance Criteria:** Wrap `isLoad` in `try/finally`; use `double.tryParse`; await withdrawal before popping sheet; guard empty status strings; fix confirmation copy and `coin_history.dart:289` double-slash URL.
- **Test Required:** Widget/unit tests for failed purchase/withdraw resetting `isLoad` + empty input validation.

### P1-06: Fix Refer & Earn Sharing Bug & Implement Missing Referrer Credit (`rcredit`)
- **Reason it matters:** `refer_and_earn_screen.dart:262` shares `signupcredit` (e.g. `"50"`) instead of the user's referral `code`; `rcredit` is never credited anywhere in PHP; UI says "coins" while `reg_user.php:144` credits `wallet`; Copy gives no toast.
- **Dependencies:** Confirm with client whether referral rewards credit wallet (₹) or coins.
- **Complexity:** Medium (3–4 hours).
- **Acceptance Criteria:** Share actual `referCode`; show toast on Copy; credit referrer `rcredit` once on referred user's first paid plan/signup (idempotent); align UI copy with actual balance credited; replace wrong `maintance_mode.json` Lottie in `wallete_screen.dart:1029`.
- **Test Required:** PHP API test verifying referrer receives `rcredit` once + Flutter widget test verifying shared text contains user's referral code.

### P1-07: Unify Verification Status (`0=unverified, 1=pending, 2=approved`) Across Signup, Admin & App UI
- **Reason it matters:** `reg_user.php` saves live selfies with `is_verify = 0` (so signups never appear in admin's Pending Review queue); `profile_page.dart:484` & `search_users_screen.dart:239` show badge for `"1"` (Pending) and hide for `"2"` (Approved); `detailscreen.dart:1087` shows badge for `"0"` (Unverified!).
- **Dependencies:** None.
- **Complexity:** Low (2 hours).
- **Acceptance Criteria:** `reg_user.php` sets `is_verify = 1` when `live_selfie` is captured; all Flutter screens display Verified badge ONLY when `is_verify == "2"`; remove or wire dead `identity_doc.php` UI.
- **Test Required:** PHP registration test asserting `is_verify == 1` + Flutter widget tests checking badge visibility for `"0"`, `"1"`, `"2"`.

### P1-08: Fix Foreground & Background Web Push Notifications (Android Chrome & Deep Links)
- **Reason it matters:** `web/agora_web_helper.js:79` uses `new Notification()` which throws `TypeError: Illegal constructor` on Android Chrome; Desktop Chrome shows duplicate notifications; `PushNotifier.php:259-303` sends `notification` + static `fcm_options.link: 'https://lovecloud24.com/app/'` breaking `onBackgroundMessage` and click deep-linking; `web_push_bridge_web.dart:16` registers root `/firebase-messaging-sw.js` instead of `/app/`.
- **Dependencies:** Verify Apache rewrite / SW scope for `/app/firebase-messaging-sw.js`.
- **Complexity:** Medium (4–6 hours).
- **Acceptance Criteria:** Use `ServiceWorkerRegistration.showNotification()` on Android Chrome; deduplicate foreground notifications between `BottomBar` and `PushNotificationManager`; send data-only webpush (or include `?push_type=...&push_uid=...` in `fcm_options.link`); add user-gesture push opt-in button for iOS/macOS Safari PWA.
- **Test Required:** Real-device test on Android Chrome & iOS Safari PWA (foreground + closed-app background notification click deep-link).

### P1-09: Fix Registration & Edit Profile Data/Crash Bugs
- **Reason it matters:** `edit_profile.php:105-107` overwrites existing DB `lats`/`longs` with `''` when GPS is unavailable; `editprofile.dart:488` `Slider` crashes when `radius < 10`; `creat_steps.dart` allows under-18 DOBs, shows plaintext password, has inverted language error toast (`line 252`), and overflows on steps 7/9/10/11.
- **Dependencies:** None.
- **Complexity:** Medium (3–4 hours).
- **Acceptance Criteria:** Preserve existing `lats`/`longs` when empty in `edit_profile.php`; clamp `radius` to `10..500`; enforce `age >= 18` in `creat_steps.dart`, `reg_user.php`, and `DiscoveryMatch.php` (`minAge = 18`); obscure signup/reset passwords; wrap steps 7/9/10/11 in `SingleChildScrollView`; fix inverted toast & typos.
- **Test Required:** PHP API test for GPS preservation & 18+ enforcement + Flutter widget tests on `CreatSteps` & `EditProfile`.

### P1-10: Add Rate Limiting to Auth/Push Endpoints & Remove Legacy SMS/Push Abuse Vectors
- **Reason it matters:** Zero brute-force protection on `user_login.php` & `mobile_check.php`; `OtpAuth.php:55` trusts spoofable `X-Forwarded-For`; `msg_otp.php` & `twilio_otp.php` bypass `otp_auth`/`sms_type`; `send_push.php` lets any user spam arbitrary unblocked users with spoofed sender metadata.
- **Dependencies:** None.
- **Complexity:** Medium (4–6 hours).
- **Acceptance Criteria:** Add IP+identifier lockout on `user_login.php` & `mobile_check.php`; derive IP from `REMOTE_ADDR` (or trusted proxy allowlist) in `OtpAuth.php`; deprecate/remove `msg_otp.php` & `twilio_otp.php`; enforce rate limit + server-authoritative `sender_name`/`sender_pic` + match/chat check in `send_push.php`; remove OneSignal cURL from `like_dislike.php:90-119`.
- **Test Required:** PHP security tests asserting `429` after threshold and spoofed `X-Forwarded-For` / `sender_name` ignored.

---

## P2 — Important Missing Functionality, Cross-Browser & Schema Integrity

### P2-01: Fix Cross-Platform Voice Note Playback for iOS Safari
- **Reason it matters:** Chrome records `audio/webm;codecs=opus` (`web/chat_media_helper.js:97`), which iOS Safari `<audio>` fails to decode — Android/Desktop→iOS voice notes fail to play.
- **Dependencies:** `ffmpeg` on Lightsail (for server-side WebM→M4A/AAC transcode) OR client-side MP4/AAC recording where supported.
- **Complexity:** Medium (4–6 hours).
- **Acceptance Criteria:** Voice notes recorded on Desktop Chrome and Android Chrome play cleanly on iOS Safari and macOS Safari.
- **Test Required:** Real cross-device test (Android Chrome → iOS Safari and iOS Safari → Android Chrome).

### P2-02: Fix Calling Concurrency & Presence Bugs
- **Reason it matters:** Accepting a call resets `_isIncomingCallActive = false` mid-call (`pickup_callpage.dart:120` + `bottombar.dart:336`); `CallDeepLinkScreen` pushes a duplicate `PickUpCall` when signed in and drops `/call` when signed out; `agora_web_helper.js:673-696` `beforeunload` offline presence uses dead `window.firebase.firestore`; `CriOS` excluded from Safari H.264 detection.
- **Dependencies:** None.
- **Complexity:** Medium (4–6 hours).
- **Acceptance Criteria:** Track active call state across `VideoCall`/`PickUpAudioCall` lifecycles; deduplicate deep-link pickup & preserve `/call` across login; send `navigator.sendBeacon` or Dart lifecycle offline update; include `crios` in WebKit H.264 detection.
- **Test Required:** 2-device call test (including 3rd caller during active call + deep-link launch + tab close presence).

### P2-03: Fix Database Migrations, Duplicate Index, Privacy & Schema Types
- **Reason it matters:** `005_razorpay_orders.sql` fails on MySQL 8.0 (`ADD COLUMN IF NOT EXISTS`); live `tbl_user_sessions` has duplicate index `idx_sessions_uid_revoked_exp`; `001`–`005` lack `.down.sql`; `map_info.php` exposes exact GPS with unbounded radius; 0 foreign keys; `FLOAT` financial columns; unbounded discovery/match SQL queries.
- **Dependencies:** Maintenance window & DB backup before production schema alteration (approval required).
- **Complexity:** High (1–2 days).
- **Acceptance Criteria:** Fix `005` for MySQL 8.0; drop duplicate `idx_sessions_uid_revoked_exp`; add missing composite indexes & `.down.sql` for `001`–`005`; round/fuzz `map_info.php` GPS & cap `radius_search`; add `LIMIT` pagination to discovery/match queries; plan `FLOAT`→`DECIMAL(12,2)` and `latin1`→`utf8mb4` migration.
- **Test Required:** Clean migration UP/DOWN/UP on MySQL 8.0 + `db_explain_audit.php` upgraded with strict assertions.

### P2-04: Implement Offline App Shell Service Worker & Wire Production Error Tracking
- **Reason it matters:** Launching/refreshing the installed PWA offline fails completely (dummy self-unregistering SW), and `ErrorTracker.instance.onReport` is never wired (all production browser crashes are lost on tab close).
- **Dependencies:** Sentry DSN (or lightweight PHP `/api/client_error.php` endpoint) for error tracking; Workbox/custom SW for offline shell.
- **Complexity:** Medium (1 day).
- **Acceptance Criteria:** Installed PWA renders an offline shell cleanly when opened offline; `ErrorTracker.instance.onReport` ships redacted release errors with `X-Request-Id` and synced release version (`1.0.16`).
- **Test Required:** Chrome DevTools offline reload test + synthetic error delivery check.

### P2-05: Fix `_cors.php`, Unversioned `chat_media_helper.js`, Orphan Media Cleanup & Map/Filter Bugs
- **Reason it matters:** `_cors.php` sends invalid `ACAO:*`+`ACAC:true` and omits `X-Request-Id`; `chat_media_helper.js` has no `?v=` query string while cached 1–7 days; deleting chat media leaves files orphaned on disk; `homeprovier.dart` filter has age `0` min, broken "Unverify" filter, and lookup null-bangs; `mapscreen.dart` heart button is dead.
- **Dependencies:** None.
- **Complexity:** Medium (4–6 hours).
- **Acceptance Criteria:** Unify CORS via `Connection.php`; add `?v=` to `chat_media_helper.js`; add media delete endpoint or cron GC; fix filter `min: 18`, `selectverfy` reset & backend `0` handling, and wire/remove Map heart button.
- **Test Required:** Browser preflight & filter/map QA + unit tests.

### P2-06: Configure CDN (Cloudflare), Apache Brotli, HSTS & CSP
- **Reason it matters:** Direct single-region Lightsail (`ap-south-1`) serves `gzip` (not `br`) with zero CDN, zero HSTS, and zero CSP; `vercel.json` has broken CSP & legacy `gomeet.cscodetech.cloud` proxy.
- **Dependencies:** DNS/Cloudflare access (explicit production approval required).
- **Complexity:** Medium (3–4 hours).
- **Acceptance Criteria:** Cloudflare proxying `lovecloud24.com` with Brotli enabled, HSTS (`max-age=31536000`), valid CSP allowing Agora/Razorpay/Firebase/gstatic, and `vercel.json` fixed or deleted.
- **Test Required:** `curl -sSI -H 'Accept-Encoding: br, gzip'` confirming `cf-ray`, `content-encoding: br`, `strict-transport-security`, and `content-security-policy`.

---

## P3 — UI/UX Polish, Bundle Performance & Automated Test Coverage

### P3-01: Fix Remaining UI/UX, Null-Safety, Dark Mode & Localization Defects
- **Items:** Fix `profile_page.dart` avatar ring (`matchRatio` -> actual profile completion %), infinite spinners (`profile_page`, `notification_page`, `detailprovider`, `mapscreen` retry), `detailscreen.dart` long-name overflow & empty-images guard & post-block deck refresh, `home_cubit.dart:72` `plandata!.amount!`, `home_screen.dart:1116` gift null crash, 7 dark-mode contrast defects, Bengali ISO code (`'be'`->`'bn'`), hardcoded English strings, chat keyboard dismiss on send, `notification_page` persistent dismiss, and remove/fix dead screens (`recover_email`, `likes`, `push_notification_screen`, `splash_screen`, `EMOJICODE`, `extra_app_screen`).
- **Complexity:** Medium (1–2 days).
- **Test Required:** Light + Dark mode visual QA at 360px, 390px, 480px, 1280px viewports.

### P3-02: Shrink PWA Bundle & Optimize Startup Waterfall
- **Items:** Remove 33 unused assets (3.00 MB) + 2 duplicate assets (759 KB); convert 5 onboarding/auth JPEGs (3.71 MB) to 960px WebP; resize `home_screen.dart:826` primary swipe `NetworkImage` with `ResizeImage`; remove 5 unused packages (`go_router`, `firebase_app_check`, `flutter_localization`, `timeago`, `cupertino_icons`) + native-only/legacy bloat (`google_mobile_ads`, `onesignal_flutter`, `googleapis_auth`, `get`); add `deferred as` splits for Chat/Calling/Premium/Wallet/Map; replace 4-hop sequential `.then()` lookup waterfall on `HomeScreen` with lazy on-demand loading; fix `web/index.html:24` staging meta description & dead `/app/lovecloud.apk` link.
- **Complexity:** High (2–3 days).
- **Test Required:** Measure `build/web/main.dart.js` & Lighthouse Performance/PWA scores before and after.

### P3-03: Build Real HTTP PHP API Tests & Browser E2E Suite
- **Items:** Populate `test/backend/` with automated HTTP tests covering auth, IDOR, payments, uploads, rate limiting, and 2FA across all critical endpoints; fix tautological `test/main_firebase_init_test.dart`; remove dead-code platform tests; add Playwright E2E tests for Login, Registration, Swipe, 2-user Chat, Razorpay Test Checkout, and Mobile Viewports; execute manual physical QA on **Android Chrome, iOS Safari PWA, and macOS Safari**.
- **Complexity:** High (2–3 days).
- **Test Required:** CI-ready test run passing all Dart, PHP HTTP, Firestore Emulator, and Playwright E2E tests.

---

## P4 — Optional Post-Launch Improvements
- **P4-01:** Migrate deprecated `dart:html` / `dart:js` web interop files to `package:web` + `dart:js_interop` to unlock Flutter WebAssembly (`--wasm` / `skwasm`).
- **P4-02:** Evaluate MySQL connection pooling (ProxySQL) and cache `tbl_setting`/`tbl_meet` in APCu/Redis to eliminate 2 unconditional queries per API request at >500 concurrent users.
- **P4-03:** Implement real Facebook/Apple/Google OAuth sign-in on Web (if required by product roadmap) and persistent per-category notification preferences.
- **P4-04:** Upgrade the 74 locked/outdated Dart dependencies and replace discontinued `js` / `google_maps_flutter_ios` packages.
