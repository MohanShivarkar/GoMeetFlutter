# LoveCloud (GoMeet) — Complete Independent Application Audit & Master Feature Inventory

**Audit Date:** 2027-01-01  
**Repository:** `C:\Users\sadik\Personal\LoveCloud`  
**Git Branch / Head Verified:** `sadik` @ `e55e9d6` (`Fix macOS login compatibility and WhatsApp-style upward-growing multiline chat input (v1.0.16)`)  
**Audit Scope:** User-facing Flutter Web PWA (`lib/`, `web/`, `assets/`), PWA-supporting PHP REST APIs (`admin_panel/api/*.php`, `admin_panel/inc/*.php`), MySQL schema & migrations (`database/gomeet_schema.sql`, `admin_panel/migrations/*.sql`), Firebase/Firestore rules & Web Push, Agora WebRTC calling, Payment integrations, Performance, Dependencies, and Automated Tests.  
**Out of Scope:** Native Android/iOS builds and Admin Panel UI (only `admin_panel/api` and `admin_panel/inc` used by the PWA are included).  
**Methodology:** Independent, read-only source-code inspection across all 208 Dart files, 72 PHP API endpoints, 24 PHP `inc/` modules, 14 `web/` files, 39 test files, plus fresh execution of Flutter/PHP/Node test suites, `dart analyze`, `flutter pub outdated`, `build/web` measurement, and read-only Lightsail Apache/MySQL inspection. No prior AI status reports were trusted without verifying current code or live behavior.

---

## Executive Summary & Module Status Table

### Overall Application Verdict: **NOT PRODUCTION-READY FOR PUBLIC LAUNCH**

LoveCloud has a working core user journey in Chrome (onboarding, login, swipe discovery, 1:1 real-time chat, chat actions, Agora WebRTC calling in desktop Chrome, Razorpay test checkout, profile editing, block/report), **but independent source-code inspection uncovered severe production blockers** that were previously unreported or incomplete:

- **6 Critical Security Vulnerabilities:** Unauthenticated account takeover via `social_login.php` (zero OAuth verification, bypasses 2FA); plaintext password storage on new signups in `reg_user.php`; wide-open public `firestore.rules` exposing all user PII/chats/calls; unauthenticated private chat media download in `chat_media_file.php` + public webroot storage; `forget_password.php` failing open if `otp_auth != 'Yes'`; and `giftbuy.php` price-tampering bypass allowing free paid gifts.
- **Broken Core Features:** TOTP 2FA enrollment/recovery is 100% broken due to Flutter↔PHP API contract mismatches (`action: 'start'` vs `'begin'`, `code` vs `recovery_code`); mutual match screen (`like_match.dart`) crashes when tapping "Send a message"; Refer & Earn shares `signupcredit` instead of the user's code and never pays `rcredit`; Coin purchase/withdrawal permanently locks UI (`isLoad = true`) on error; Verification badges are inverted across 3 screens; and Foreground/Background Web Push breaks on Android Chrome and loses click deep-linking.
- **Missing Monetization Controls:** Zero server-side enforcement of premium plan entitlements (`filter_include`, `audio_video`, `Like_menu`, `direct_chat`), subscriptions never expire (`plan_end_date` is never checked), Razorpay webhook secret is unconfigured on Lightsail (`503`), and refunds/disputes are ignored.
- **Testing Gaps:** Although `177/177` Flutter tests and `56/56` PHP security tests pass, **0 of 72 PHP REST API endpoints have HTTP integration tests**, **0 browser E2E automation tests exist**, **Firestore rules emulator tests were never run locally** (Firebase CLI/Java absent), and **physical Android Chrome / iOS Safari / macOS Safari QA remains unverified**.

### Master Summary Table (Exact Feature Counts)

> **Counting Methodology:** Every distinct user-facing capability or architectural control discovered in the codebase is counted once (**86 total features** across 9 modules). Columns map strictly to the 8 primary audit statuses so `Verified + Partial + Broken + Missing + Untested == Total`:
> - **Verified** = Status **A** (`IMPLEMENTED AND VERIFIED`)
> - **Partial** = Status **B** (`IMPLEMENTED, PARTIALLY VERIFIED`: 24) + Status **C** (`PARTIALLY IMPLEMENTED`: 25)
> - **Broken** = Status **E** (`IMPLEMENTED BUT BROKEN`: 17)
> - **Missing** = Status **D** (`UI ONLY / PLACEHOLDER`: 3) + Status **F** (`NOT IMPLEMENTED`: 5)
> - **Untested / Blocked** = Status **G** (`BLOCKED BY EXTERNAL CONFIGURATION`: 3) + Status **H** (`NOT VERIFIED`: 0)
> *(Note: Features in Status B, C, and E also carry specific unverified browser/device/API test scenarios itemized in `LOVE_CLOUD_TEST_MATRIX.md` — 77 of 86 features lack complete E2E or real-device verification.)*

| Module | Total features | Verified (A) | Partial (B+C) | Broken (E) | Missing (D+F) | Untested / Blocked (G+H) |
|---|---:|---:|---:|---:|---:|---:|
| Authentication | 11 | 2 | 4 | 3 | 2 | 0 |
| Profiles & Settings | 11 | 4 | 4 | 2 | 1 | 0 |
| Discovery & Matching | 10 | 1 | 7 | 1 | 1 | 0 |
| Chat | 10 | 1 | 8 | 0 | 1 | 0 |
| Calling | 9 | 0 | 8 | 1 | 0 | 0 |
| Notifications | 7 | 1 | 4 | 2 | 0 | 0 |
| Monetization | 11 | 0 | 2 | 5 | 2 | 2 |
| PWA & Performance | 9 | 0 | 7 | 0 | 1 | 1 |
| Security | 8 | 0 | 5 | 3 | 0 | 0 |
| **TOTAL** | **86** | **9** | **49** | **17** | **8** | **3** |

---

## 1. Repository & Architecture Overview

### 1.1 Git Baseline (Read-Only Check)
- **Active branch:** `sadik` at commit `e55e9d6` (working tree clean for source code; 7 legacy root `.md`/`.csv` files locally deleted prior to this audit, `admin_panel/images/other_pic/` untracked).
- **Original template branch (`master`):** Untouched.
- **Tracked vs. Gitignored sensitive files:**
  - Properly gitignored: `LOCAL_CREDENTIALS.md`, `admin_panel/inc/firebase_service_account.json`.
  - **Still tracked in Git (Risk):** `admin_panel/inc/db_test.php` (debug DB dumper), `lib/firebase_accesstoken.dart` (client-side service-account env reader).

### 1.2 Codebase Inventory
- **Flutter / Dart (`lib/`):** 208 files (`206` Dart + 2 SVG assets in `lib/paypal/src/assets/icons/`).
  - State management: **3 frameworks simultaneously** — `flutter_bloc` (8 Blocs), `provider` (15 ChangeNotifiers), and `get` (legacy GetX usage in 10 files).
  - Web JS Interop (`web/`): `agora_web_helper.js`, `chat_media_helper.js`, `razorpay_web_helper.js`, `firebase-messaging-sw.js`, `flutter_bootstrap.js`, `index.html`, `manifest.json`, `version.json`, `.htaccess`.
- **PHP Backend (`admin_panel/api/`, `admin_panel/inc/`):**
  - 72 top-level PHP files under `admin_panel/api/` (plus vendored Twilio SDK under `admin_panel/api/src/Twilio/`).
  - 24 files under `admin_panel/inc/` (including `Connection.php`, `SessionAuth.php`, `UserAuth.php`, `DiscoveryMatch.php`, `RazorpayHelper.php`, `OtpAuth.php`, `TotpMfa.php`, `PushNotifier.php`, `AgoraRtcToken.php`, `ChatMedia.php`, `ProfileMedia.php`, `FirebaseCustomAuth.php`, `ErrorTracker.php`, `FeatureFlags.php`).
- **Database:** MySQL 8.0 (`gomeet` live on Lightsail `ap-south-1`, 34 tables; `gomeet_dev` local on port 3308). Base schema `database/gomeet_schema.sql` (20 tables) + 7 migrations (`001`–`007`, only `006` and `007` have `.down.sql`).
- **Hosting Topology (Live Verified):** Single-region AWS Lightsail Ubuntu (`Apache/2.4.52`, PHP, local MySQL 8.0) serving PWA at `https://lovecloud24.com/app/` and PHP APIs at `https://lovecloud24.com/api/`. **No CDN** (`cf-ray` / `Via` absent).

---

## 2. Complete Screen & Route Inventory

Bootstrap entry: `lib/main.dart:127` (`home: CorePwaHomeScreen()`, `onGenerateRoute: Routes.onGenerateRoute`, `onUnknownRoute: NotFoundScreen`).

### 2.1 Active Named Routes (`lib/core/routes.dart`)
| # | Screen File | Widget Class | Route Name | Reachability |
|---|---|---|---|---|
| 1 | `lib/presentation/screens/pwa/core_pwa_home_screen.dart` | `CorePwaHomeScreen` | `/` (overrides `SplashScreen`) | Active bootstrap/session router |
| 2 | `lib/presentation/screens/splash_bording/onbording_screens.dart` | `OnBoardingScreen` | `/OnBoardingScreen` | Active (first-time unauthenticated users) |
| 3 | `lib/presentation/screens/splash_bording/auth_screen.dart` | `AuthScreen` | `/authScreen` | Active auth landing |
| 4 | `lib/presentation/screens/auth/login_screen.dart` | `LoginScreen` | `/loginScreen` | Active |
| 5 | `lib/presentation/screens/splash_bording/creat_steps.dart` | `CreatSteps` | `/creatSteps` | Active (12-step signup + live selfie gate) |
| 6 | `lib/presentation/screens/BottomNavBar/bottombar.dart` | `BottomBar` | `/bottomBar`, `/homeScreen`, `/corePwaHome` | Active 5-tab shell |
| 7 | `lib/presentation/screens/BottomNavBar/home_screen.dart` | `HomeScreen` | Tab 0 in `BottomBar` | Active swipe deck |
| 8 | `lib/presentation/screens/BottomNavBar/notification_page.dart` | `NotificationPage` | `/notificationPage` | Active (Home bell) |
| 9 | `lib/presentation/screens/BottomNavBar/search_users_screen.dart` | `SearchUsersScreen` | `/searchUsers` | Active (Home search icon) |
| 10 | `lib/presentation/screens/other/editProfile/editprofile.dart` | `EditProfile` | `/editProfile` | Active |
| 11 | `lib/presentation/screens/other/premium/premium.dart` | `PremiumScreen` | `/premiumScreen` | Active |
| 12 | `lib/presentation/screens/other/premium/plandetials.dart` | `PlanDetils` | `/planDetils` | Active |
| 13 | `lib/presentation/screens/other/profileAbout/detailscreen.dart` | `DetailScreen` | `/detailScreen` | Active |
| 14 | `lib/presentation/screens/other/likeMatch/like_match.dart` | `LikeMatchScreen` | `/likeMatchScreen` | Active on mutual match (crashes on "Send a message") |
| 15 | `lib/presentation/screens/other/profileScreen/profile_page.dart` | `ProfilePage` | `/profilePage` & Tab 4 | Active |
| 16 | `lib/presentation/screens/other/profileScreen/faqpage.dart` | `FaqPage` | `/faqPage` | Active |
| 17 | `lib/presentation/screens/other/profileScreen/two_factor_auth_screen.dart` | `TwoFactorAuthScreen` | `/twoFactorAuth` | Active (enrollment broken — 400 error) |
| 18 | `lib/presentation/firebase/call_deeplink_screen.dart` | `CallDeepLinkScreen` | `/call` (prefix matched) | Active |

### 2.2 Active Screens via Direct `MaterialPageRoute` / Tab Shell
| # | Screen File | Widget Class | Entry Points |
|---|---|---|---|
| 19 | `lib/presentation/screens/BottomNavBar/mapscreen.dart` | `MapScreen` | Tab 1 in `BottomBar` |
| 20 | `lib/presentation/screens/BottomNavBar/match/browes.dart` | `BrowesPage` | Tab 2 in `BottomBar` |
| 21 | `lib/presentation/screens/BottomNavBar/chats.dart` | `ChatScreen` | Tab 3 in `BottomBar` |
| 22 | `lib/presentation/firebase/chat_page.dart` | `ChattingPage` | Chat list, Detail, Home, Push click |
| 23 | `lib/presentation/firebase/pickup_callpage.dart` | `PickUpCall` | `BottomBar` listener, `CallDeepLinkScreen`, Push |
| 24 | `lib/presentation/firebase/videocall_screen.dart` | `VideoCall` | `ChattingPage`, `PickUpCall` |
| 25 | `lib/presentation/screens/AudioCall/audio_callingscreen.dart` | `AudioCallingScreen` | `ChattingPage` |
| 26 | `lib/presentation/screens/AudioCall/audiocall_screen.dart` | `PickUpAudioCall` | `PickUpCall`, `AudioCallingScreen` |
| 27 | `lib/presentation/screens/other/profileScreen/blocklist_page.dart` | `Block_List` | `ProfilePage`, `profile_privacyy` |
| 28 | `lib/presentation/screens/other/profileScreen/profile_privacy.dart` | `profile_privacyy` | `ProfilePage` ("Account & Security") |
| 29 | `lib/presentation/screens/other/profileScreen/pagelist.dart` | `Loream` | `ProfilePage`, `profile_privacyy` |
| 30 | `lib/wallete_code/wallete_screen.dart` | `Wallete_Screen` | `ProfilePage` |
| 31 | `lib/by_coin_screen/coin_screen.dart` | `ByCoiin` | `ProfilePage` |
| 32 | `lib/by_coin_screen/coin_history.dart` | `CoinHistory` | `ByCoiin` |
| 33 | `lib/by_coin_screen/mygift.dart` | `Coin_Withdraw_Screen` | `ProfilePage` |
| 34 | `lib/by_coin_screen/refer_and_earn_screen.dart` | `Refer_And_Earn` | `ProfilePage`, `Wallete_Screen` |
| 35 | `lib/features/shell/screens/not_found_screen.dart` | `NotFoundScreen` | `MaterialApp.onUnknownRoute` (404) |
| 36 | `lib/payment/common_webview.dart` | `PaymentWebVIew` | Non-Razorpay gateways (crashes on Web) |
| 37 | `lib/payment/paypal_screen.dart` + `lib/paypal/*` | `UsePaypal` / `CompletePayment` | PayPal flow (crashes on Web) |

### 2.3 Dead, Unreachable, or Placeholder Screens (7 Files)
| # | Screen File | Status | Evidence |
|---|---|---|---|
| 38 | `lib/presentation/screens/splash_bording/splash_screen.dart` | Dead / Bypassed | `routes.dart:40` overrides `/` with `CorePwaHomeScreen`; never instantiated. |
| 39 | `lib/presentation/screens/splash_bording/recover_email.dart` | Unreachable Placeholder | Registered in `routes.dart:47`, 0 callers; Continue button (`line 107`) has no `onTap`. |
| 40 | `lib/presentation/screens/BottomNavBar/likes.dart` | Dead Placeholder | Commented out in `bottombar.dart:45`; both buttons have no `onTap`; typos (`"intrested"`, `"for Crusher"`). |
| 41 | `lib/presentation/push_notification_screen.dart` | Dead Placeholder | 0 imports in `lib/`; 4 `CupertinoSwitch` toggles are ephemeral local booleans. |
| 42 | `lib/extra_app_screen.dart` | Dead / Unreachable | Only called by dead `SplashScreen` -> `onbording_provider.nextPage()`. Maintenance mode is bypassed. |
| 43 | `lib/payment/stripweb.dart` | Dead / PCI Violation | All 3 callers commented out; leaks raw card/CVC in GET query string. |
| 44 | `lib/EMOJICODE.dart` | Dead Sample | Unused package sample; uninitialized `late final` fields would crash if instantiated. |

---

## 3. Complete Feature Inventory & Status Matrix (86 Features)

Status codes: **A** = Implemented & Verified | **B** = Implemented, Partially Verified | **C** = Partially Implemented | **D** = UI Only / Placeholder | **E** = Implemented but Broken | **F** = Not Implemented | **G** = Blocked by External Config | **H** = Not Verified.

### 3.1 Authentication (11 Features)
| ID | Feature | Status | Code Evidence | Key Defect / Verification Note |
|---|---|---|---|---|
| F-01 | Email / Mobile + Password Login | **B** | `login_screen.dart`, `onbording_cubit.dart:389`, `user_login.php`, `UserAuth.php` | Live Chrome + DB verified (v1.0.16 macOS fixes applied); missing login rate limiting; manual macOS Safari QA pending. |
| F-02 | New User Registration & Live Selfie Gate | **E** | `creat_steps.dart`, `live_selfie_camera*.dart`, `reg_user.php` | **Critical:** `reg_user.php:154` stores plaintext password; never sets `is_verify=1` (skips selfie queue); no 18+ age check; step 7/9/10/11 overflow & inverted validation toast. |
| F-03 | Unified Phone / SMS OTP | **B** | `otp_service.dart`, `otp_verification_sheet.dart`, `otp_send.php`, `otp_verify.php` | Live Firebase Blaze SMS OTP verified in Chrome; `OtpAuth.php:55` trusts spoofable `X-Forwarded-For`; legacy `msg_otp.php`/`twilio_otp.php` still exposed. |
| F-04 | Password Reset via Phone OTP | **B** | `login_screen.dart:206`, `onbording_provider.dart:307`, `forget_password.php` | Verified live (`otp_auth='Yes'` on Lightsail); fails open if `otp_auth!='Yes'`; new-password inputs not obscured (`onbording_provider.dart:318-323`). |
| F-05 | Email Password Recovery | **D** | `recover_email.dart:107` | Unreachable route; dead button; no backend email-reset API. |
| F-06 | Google Sign-In | **E** | `login_screen.dart:506` (commented), `auth_cubit.dart:28` (commented), `social_login.php` | UI disabled, **but live `social_login.php:8-39` accepts raw email with zero OAuth verification & bypasses 2FA (Critical ATO)**. |
| F-07 | Facebook & Apple Sign-In | **F** | `login_screen.dart:515-535`, `auth_cubit.dart:50-66` | Commented out in UI and cubit; no web OAuth implementation. |
| F-08 | Session Management & Bearer Auth | **A** | `localdatabase.dart`, `api.dart`, `SessionAuth.php` | Unit tested + live multi-device (Android + Mac) verified; 401 expiry interceptor tested. |
| F-09 | Logout & Multi-Token Revocation | **A** | `auth_cubit.dart:121`, `logout.php`, `fcm_token.php` | Revokes Bearer + FCM tokens, marks Firestore offline, clears local storage; verified live. |
| F-10 | Account Deletion | **B** | `profile_provider.dart:257`, `acc_delete.php` | Authenticated password/confirm-phrase deletion works; `profile_provider.dart:300` `.delete()` incompatible with `firestore.rules.strict`. |
| F-11 | Two-Factor Authentication (TOTP) | **E** | `two_factor_auth_screen.dart:107`, `onbording_cubit.dart:442`, `mfa_setup.php`, `mfa_verify.php`, `mfa_disable.php` | **Broken E2E:** Client sends `action:'start'` vs server `'begin'` (HTTP 400); recovery code sent as `code` instead of `recovery_code`; `mfa_disable.php` ignores recovery codes. |

### 3.2 Profiles & Settings (11 Features)
| ID | Feature | Status | Code Evidence | Key Defect / Verification Note |
|---|---|---|---|---|
| F-12 | Onboarding Carousel | **A** | `onbording_screens.dart`, `onbording_provider.dart` | 4-slide swipeable carousel verified in live Chrome; images oversized (3.71 MB). |
| F-13 | Profile Overview & Menu | **C** | `profile_page.dart:368,407,484` | Avatar ring shows another user's `matchRatio`; verified badge checks `isVerify=="1"` (Pending) instead of `"2"`; infinite spinner on error. |
| F-14 | Edit Profile & Photo Management | **C** | `editprofile.dart:488`, `edit_profile.php:105` | Photo/field edits work, but `Slider` crashes if `radius < 10`, saving without GPS wipes DB `lats`/`longs` to `''`, country code locked. |
| F-15 | Profile Avatar Upload | **A** | `profile_page.dart:159`, `profile_provider.dart:563`, `pro_image.php` | Magic-byte validated client+server, cleans old file, syncs MySQL+Firestore+local session. |
| F-16 | Identity / Selfie Verification | **E** | `identity_doc.php`, `reg_user.php:140`, `profile_page.dart:484`, `detailscreen.dart:1087`, `search_users_screen.dart:239` | `identiverifyApi` has 0 UI callers; `reg_user.php` leaves `is_verify=0`; badge checks inverted across 3 screens; KYC docs stored in public webroot. |
| F-17 | Dark & Light Mode | **B** | `lite_dark_cubit.dart`, `ui.dart`, `profile_page.dart:834` | Persists & unit tested; ~7 hardcoded light/black contrast defects remain in sub-screens. |
| F-18 | Language Selection & Localization | **C** | `language_bloc.dart`, `app_localization_setup.dart` | 8 languages load & persist, but Bengali uses wrong ISO code `'be'` (Belarusian) instead of `'bn'`; newer screens hardcode English. |
| F-19 | FAQ / Help Center | **A** | `faqpage.dart`, `faq.php` | Widget tested + live verified with error/retry/empty states. |
| F-20 | Privacy Policy & Legal Pages | **A** | `pagelist.dart`, `profile_privacy.dart`, `pagelist.php` | Widget tested + live verified with HTML rendering & retry states. |
| F-21 | Maintenance Mode Gate | **E** | `extra_app_screen.dart`, `core_pwa_home_screen.dart` | Completely bypassed since `SplashScreen` was replaced by `CorePwaHomeScreen`. |
| F-22 | Push Notification Preferences UI | **D** | `push_notification_screen.dart:16-19` | Unreachable stub; 4 local boolean switches with zero persistence or backend wiring. |

### 3.3 Discovery & Matching (10 Features)
| ID | Feature | Status | Code Evidence | Key Defect / Verification Note |
|---|---|---|---|---|
| F-23 | Home Swipe Deck | **B** | `home_screen.dart`, `home_cubit.dart:72`, `home_data.php`, `DiscoveryMatch.php:200` | Optimistic swipe + rollback verified in Chrome; `plandata!.amount!` null-bang crash risk; `minAge=16`; unbounded SQL; Star button conflates Premium/Direct Chat. |
| F-24 | Global User Search | **B** | `search_users_screen.dart:239`, `search_users.php` | Debounced search excluding blocked users verified; checks wrong `is_verify=='1'`; unescaped SQL `LIKE` wildcards. |
| F-25 | Discovery Filters | **C** | `homeprovier.dart:648-1315`, `filter.php` | `RangeSlider` allows age `0`; "Unverify" filter ignored by backend; Reset skips `selectverfy`; null-bangs if lookups unloaded; no server-side `filter_include` plan check. |
| F-26 | Nearby Map Discovery | **C** | `mapscreen.dart:368,745`, `map_info.php:25` | Web radar fallback works, but heart button is decorative; error state lacks Retry; `map_info.php` exposes exact GPS with unbounded radius. |
| F-27 | Match / Explore Tabs (`BrowesPage`) | **B** | `browes.dart`, `match_cubit.dart`, `new_match.php`, `like_me.php`, `favourite.php`, `passed.php` | Parallel load & optimistic rollback tested; missing server-side `Like_menu` entitlement check; unbounded SQL queries. |
| F-28 | Mutual Match Screen & Direct Message | **E** | `like_match.dart:36,208-209` | **"Send a message" crashes:** `Navigator.pop()` triggers `dispose()` clearing `likeMatchData`, then reads `likeMatchData[interIndex].profileImages.first` on popped context. |
| F-29 | User Profile Detail | **C** | `detailscreen.dart:223,723,1079,1087`, `detailprovider.dart:35` | Inverted verify badge (`isVerify=="0"`), long-name overflow, empty-images crash, no error state in `detailprovider`, block doesn't refresh Home deck. |
| F-30 | Block & Unblock Management | **A** | `blocklist_page.dart`, `profile_block.php`, `unblock.php`, `blocklist.php` | Transactional APIs, clean UI states, verified in 2-user live Chrome QA. |
| F-31 | User Reporting | **B** | `report.php`, `chat_page.dart:247`, `detailscreen.dart` | Authenticated persistence + modal UX verified live; `report_date` DATE truncation quirk; duplicate `id:7` in chat report list. |
| F-32 | Legacy Likes Screen | **D** | `likes.dart:40-47` | Dead screen commented out in `bottombar.dart`; dead buttons; typos. |

### 3.4 Chat (10 Features)
| ID | Feature | Status | Code Evidence | Key Defect / Verification Note |
|---|---|---|---|---|
| F-33 | Chat List & Search | **B** | `chats.dart` | Verified in 2-account live Chrome QA (unread badges, block filter, backoff reconnect); depends on open `firestore.rules`. |
| F-34 | 1:1 Real-Time Messaging & History | **B** | `chat_page.dart`, `chat_service.dart` | Two-account live Chrome messaging & history verified; lacks strict Firestore rules and physical mobile browser QA. |
| F-35 | Delivery & Read Receipts + Unread Counts | **A** | `chat_service.dart:902-1046`, `bottombar.dart:249`, `chat_bubble.dart:666` | Serialized Firestore transactions, unit/widget tested + 2-account live QA verified. |
| F-36 | Chat Actions (Reply/Edit/Delete/Forward/Clear/Copy/Paste/Multiline/Emoji) | **B** | `chatting_provider.dart`, `chat_service.dart`, `chat_bubble.dart` | Unit/widget tested + live Chrome verified (v1.0.5–v1.0.15); v1.0.16 multiline input awaits live browser QA; keyboard dismissed after every send; no Firestore sender-ownership rule. |
| F-37 | Image Attachments, Progress & Lightbox | **C** | `chat_media_upload.php`, `chat_media_file.php`, `chat_bubble.dart` | Upload progress & magic-byte validation verified; **private media served unauthenticated by default** & stored in public webroot. |
| F-38 | Voice Notes Recording & Playback | **C** | `chat_media_helper.js:97-324`, `chat_media_io_web.dart` | Works on Chrome; **iOS Safari cannot play `audio/webm` recordings**; media URL unauthenticated. |
| F-39 | Document Attachments & Downloads | **C** | `chat_media_helper.dart`, `ChatMedia.php` | Works on Web with magic-byte validation; media URL unauthenticated; `chat_media_helper.js` lacks `?v=` cache-buster. |
| F-40 | Orphaned Chat Media Cleanup on Delete | **F** | `chat_service.dart:472-526` | Soft-deleting message in Firestore never deletes file from `images/chat_media/`. |
| F-41 | Block & Unblock in Chat | **B** | `chat_page.dart:301-355`, `chat_media_upload.php:27`, `send_push.php` | UI gate + inline Unblock + PHP upload/push checks verified live; Firestore lacks block enforcement. |
| F-42 | Online / Last-Active Presence | **C** | `bottombar.dart:80`, `agora_web_helper.js:673-696` | 30s heartbeat works while open, but `beforeunload`/`visibilitychange` offline code uses nonexistent `window.firebase.firestore` (100% dead code). |

### 3.5 Audio & Video Calling (9 Features)
| ID | Feature | Status | Code Evidence | Key Defect / Verification Note |
|---|---|---|---|---|
| F-43 | Initiating Audio & Video Calls | **B** | `chat_page.dart:683-945`, `vc_provider.dart`, `audiocall_provider.dart` | Verified in 2-tab Chrome E2E; missing server-side `audio_video` plan check; 65s stale online window on tab close. |
| F-44 | Incoming Call Screen & Ringing | **C** | `pickup_callpage.dart:36`, `bottombar.dart:311`, `agora_web_helper.js:90` | 45s timeout & stale-call guard unit tested; fires duplicate browser notifications; Web Audio ringtone blocked by autoplay before user gesture. |
| F-45 | Accept / Reject / End Call Lifecycle | **C** | `pickup_callpage.dart:120`, `bottombar.dart:336`, `videocall_screen.dart` | Happy path works in Chrome, but accepting pops `PickUpCall` and resets `_isIncomingCallActive = false` mid-call, allowing incoming call hijacking. |
| F-46 | Camera & Microphone Permissions | **B** | `agora_web_helper.js:405-475`, `vc_provider.dart:41` | 720p→480p & audio-only camera-denial fallback implemented; physical Android Chrome & iOS/macOS Safari QA pending. |
| F-47 | Agora WebRTC Audio & Video | **B** | `agora_stub.dart`, `agora_web_helper.js` | Agora Web SDK NG v4.20.0 verified in 2-tab Chrome; `CriOS` excluded from Safari H.264 check; real 2-phone QA pending. |
| F-48 | Server-Side Agora RTC Token Generation | **B** | `agora_token.php`, `AgoraRtcToken.php`, `agora_token_service.dart` | `agora_app_certificate` SET on live Lightsail; participant + block checks enforced; missing `audio_video` entitlement check & schema column. |
| F-49 | In-Chat Call Logs | **B** | `chat_service.dart:638`, `chat_bubble.dart:411` | Unit/widget tested + live Chrome verified; caller-side only (lost on caller crash). |
| F-50 | Call Deep Links (`/call`) | **C** | `call_deeplink_screen.dart:138`, `core_pwa_home_screen.dart:64` | Unit/widget tested; drops `/call` if signed out; pushes duplicate `PickUpCall` when signed in (`BottomBar` listener races). |
| F-51 | WhatsApp Offline Call Notification | **E** | `notify_call_whatsapp.php:46-61` | **High/Critical PII Leak:** Returns `https://wa.me/<ccode><mobile>` exposing any user's private phone number without match or consent. |

### 3.6 Notifications (7 Features)
| ID | Feature | Status | Code Evidence | Key Defect / Verification Note |
|---|---|---|---|---|
| F-52 | In-App Notification History | **C** | `notification_page.dart:21,78`, `u_notification_list.php` | Authenticated fetch works, but dismiss is ephemeral in-memory only; infinite spinner on API error. |
| F-53 | Web Push Permission & Safari Compat | **C** | `push_notification_manager.dart:270`, `bottombar.dart:356` | Works on Desktop Chrome; auto-prompts without user gesture on `BottomBar.initState`, rejected by Safari / iOS 16.4+ PWA. |
| F-54 | FCM Token Registration, Refresh & Cleanup | **A** | `fcm_token.php`, `PushNotifier.php`, `push_notification_manager.dart` | Multi-device SHA-256 unique tokens, auto-prunes `UNREGISTERED`, clean logout deletion verified live. |
| F-55 | Foreground Web Notifications | **E** | `agora_web_helper.js:79`, `bottombar.dart:288`, `push_notification_manager.dart:396` | `new Notification()` throws `TypeError: Illegal constructor` on **Android Chrome**; fires **duplicate notifications** on Desktop Chrome. |
| F-56 | Background Web Push & Click Deep Links | **E** | `firebase-messaging-sw.js`, `PushNotifier.php:259-303`, `web_push_bridge_web.dart:16` | Sends `notification` + static `fcm_options.link: 'https://lovecloud24.com/app/'`, breaking `onBackgroundMessage` and stripping deep-link query params; SW registered at root `/` instead of `/app/`. |
| F-57 | Cross-User Push Dispatch Controls | **C** | `send_push.php:13-59` | Checks Bearer auth & blocks, but allows spamming any unblocked user with client-spoofed sender metadata and zero rate limiting. |
| F-58 | Legacy OneSignal Removal | **C** | `main.dart:78`, `like_dislike.php:90-119`, `push_notification_function.dart` | Stubbed on Web, but still runs on boot & adds synchronous OneSignal cURL latency in `like_dislike.php`. |

### 3.7 Monetization & Payments (11 Features)
| ID | Feature | Status | Code Evidence | Key Defect / Verification Note |
|---|---|---|---|---|
| F-59 | Premium Plans Catalog & Plan Details | **B** | `premium.dart:930`, `plandetials.dart`, `premium_bloc.dart:85` | Widget tested + Razorpay test checkout verified; `planId <= id` bug & `int.parse` decimal crash risk; `(route)=>true` stacks duplicate `BottomBar`s. |
| F-60 | Razorpay Checkout & Server Verification | **G** | `razorpay_create_order.php`, `razorpay_verify_payment.php`, `RazorpayHelper.php`, `razorpay_web_helper.js` | Verified in **TEST mode** on live site; blocked on Razorpay Live keys + needs DB transaction, `wallet_used` lock, and `status=1` filter. |
| F-61 | Razorpay Webhooks & Idempotency | **G** | `razorpay_webhook.php` | 37 PHP security tests pass locally, **but `razorpay_webhook_secret` is EMPTY on live Lightsail (`503`)** and 0 live events received. |
| F-62 | Payment Refunds & Dispute Handling | **F** | `razorpay_webhook.php:62` | Explicitly ignores all refund/dispute webhooks; refunded users retain entitlements/coins/wallet forever. |
| F-63 | Server-Side Entitlements & Plan Expiry | **F** | `filter.php`, `like_me.php`, `agora_token.php`, `user_info.php`, `DiscoveryMatch.php` | Zero server-side enforcement of `filter_include`, `audio_video`, `Like_menu`, `direct_chat`; `plan_end_date` is never checked. |
| F-64 | Wallet Balance, Top-Up & History | **B** | `wallete_screen.dart:1029`, `wallet_report.php`, `wallet_up.php` | `wallet_up.php` hardened (`403`); Razorpay test top-up verified; Refer banner shows `maintance_mode.json` Lottie; `FLOAT` DB columns. |
| F-65 | Coin Packages & History | **E** | `coin_screen.dart:1836`, `coin_provider.dart:54,87`, `coin_history.dart:38`, `package_purchase.php` | Backend hardened, but `coin_provider` never resets `isLoad=false` on error (permanent lockout), empty `double.parse` crash, wrong "Plan Purchase Successful!" text, `capitalize("")` crash. |
| F-66 | Coin Withdrawals / Payouts | **E** | `coin_screen.dart:2109`, `coin_provider.dart:238,257`, `request_withdraw.php` | Backend transactional/hardened, but UI pops sheet before API finishes -> dialog on disposed context + permanent `isLoad` lockout on error. |
| F-67 | Virtual Gifting | **E** | `giftbuy.php:50-51`, `mygift.dart:118`, `home_screen.dart:1116`, `detailscreen.dart:293` | **Price-tampering exploit** allows free paid gifts; `value['coin']` null crash on failure; `mygift.dart` hardcodes qty `"1"`. |
| F-68 | Refer & Earn | **E** | `refer_and_earn_screen.dart:226,262`, `getdata.php`, `reg_user.php:144` | Shares `signupcredit` instead of user's `code`; referrer bonus `rcredit` NEVER credited in backend; credits wallet while UI says coins; Copy has no feedback. |
| F-69 | Non-Razorpay Gateways & Public List API | **E** | `paymentgateway.php:4`, `stripweb.dart:78`, `common_webview.dart`, `paypal_screen.dart` | `paymentgateway.php` leaks `attributes` column publicly; all 12 non-Razorpay gateways crash on Web & fail 403/402 on mobile; Stripe code passes raw card/CVC in GET URL (PCI-DSS violation). |

### 3.8 PWA, Performance & Reliability (9 Features)
| ID | Feature | Status | Code Evidence | Key Defect / Verification Note |
|---|---|---|---|---|
| F-70 | PWA Manifest & Install Dialog | **B** | `manifest.json`, `index.html:24`, `app_download_helper*.dart` | Unit/widget tested & desktop Chrome verified; staging meta description leak; dead `/app/lovecloud.apk` link; real mobile A2HS QA pending. |
| F-71 | Offline App Shell & SW Precaching | **F** | `flutter_bootstrap.js`, `build/web/flutter_service_worker.js` | Self-unregistering dummy SW; zero asset precaching; offline launch/refresh fails completely. |
| F-72 | Offline Connectivity Banner | **B** | `offline_banner.dart`, `web_connectivity_bridge_web.dart` | Widget tested; works while tab open, does not detect captive portals or server 5xx outages. |
| F-73 | Release Cache Busting & Version Sync | **C** | `web/index.html:105,179`, `web/version.json`, `error_tracker.dart:54` | `chat_media_helper.js` lacks `?v=` cache-buster while cached 1–7 days; version numbers out of sync (`1.0.16` vs `1.0.14` vs `1.0.0+1`). |
| F-74 | CDN, Compression & HTTP Security Headers | **G** | `web/.htaccess`, Lightsail Apache, `vercel.json` | No CDN in front of Lightsail `ap-south-1`; `mod_brotli` loaded yet Apache serves `gzip`; missing HSTS & CSP; `vercel.json` CSP/proxy broken. |
| F-75 | Bundle Size, Code Splitting & Assets | **C** | `build/web/main.dart.js` (6.02 MB / 1.64 MB gz), `pubspec.yaml`, `assets/` | 0 `deferred as` imports; 5 unused packages + native bloat; 33 unused assets (3.0 MB); 3.71 MB unoptimized onboarding JPEGs; unresized Home swipe image; 7 startup API calls. |
| F-76 | Database Indexing & Schema Integrity | **C** | `004`, `005`, `006`, `database/gomeet_schema.sql` | Key indexes verified via `EXPLAIN`; duplicate index on `tbl_user_sessions`; broken MySQL 8.0 syntax in `005`; 0 foreign keys; `FLOAT` money; `latin1`/`TEXT` user cols; missing `.down.sql` for `001..005`. |
| F-77 | Health Check, Feature Flags & Connection Lifecycle | **B** | `health.php`, `feature_flags.php`, `Connection.php` | `/api/health.php` live `healthy`; `Connection.php` has connect/read timeouts & clean close (no true connection pooling; runs 2 extra queries per request); 7 of 8 feature flags unused in Flutter. |
| F-78 | Error Tracking & Observability | **C** | `error_tracker.dart:82`, `ErrorTracker.php`, `Connection.php:14` | PII redaction & `X-Request-Id` tested, **but `onReport` callback is NEVER wired** -> production web crashes lost on tab close; `Connection.php` suppresses PHP warnings (`error_reporting(0)`). |

### 3.9 Security Controls (8 Features)
| ID | Feature | Status | Code Evidence | Key Defect / Verification Note |
|---|---|---|---|---|
| F-79 | PHP API Auth & IDOR Protection | **C** | `SessionAuth.php`, 72 `admin_panel/api/*.php` | Majority hardened with Bearer + ownership, but `social_login.php`, `chat_media_file.php`, `notify_call_whatsapp.php`, `paymentgateway.php`, `forget_password.php` have Critical/High gaps. |
| F-80 | Firestore Security Rules | **E** | `firestore.rules`, `firestore.rules.strict` | Active `firestore.rules` is wide-open public read/write; `.strict` is undeployed, untested in live Emulator, has 4 Flutter incompatibilities + `datingUser` PII leak. |
| F-81 | SQL Injection Protection | **B** | `admin_panel/api/*.php`, `Gomeet.php` | Parameterized endpoints use prepared statements; `del_unlike.php` and `Gomeet.php` still have raw SQL concatenation helpers. |
| F-82 | Password Hashing & Upgrade | **E** | `reg_user.php:154`, `user_login.php`, `UserAuth.php` | `reg_user.php` stores plaintext passwords for new signups; `user_login.php` never upgrades legacy plaintext passwords. |
| F-83 | Upload Validation & Private Storage | **C** | `ChatMedia.php`, `ProfileMedia.php`, `admin_panel/images/.htaccess` | Magic-byte checks exist, but private chat media & KYC selfies are stored inside public webroot and `images/.htaccess` does NOT disable PHP execution. |
| F-84 | Brute-Force & Abuse Rate Limiting | **C** | `user_login.php`, `mobile_check.php`, `OtpAuth.php:55`, `send_push.php` | Zero rate limiting on login, mobile enumeration, forgot password, and push dispatch; OTP IP limit spoofable via `X-Forwarded-For`. |
| F-85 | Secrets & Credential Hygiene | **E** | `Connection.php:82`, `db_test.php`, `firebase_service_account.json`, `firebase_accesstoken.dart`, `TotpMfa.php:53` | Hardcoded DB fallback password; git-tracked `db_test.php` & `firebase_accesstoken.dart`; SA JSON inside `admin_panel/inc/`; weak MFA fallback key derivation. |
| F-86 | Dependency & HTTP Security Posture | **C** | `pubspec.lock`, `web/.htaccess`, `admin_panel/api/_cors.php` | 74 upgradable locked packages + 2 discontinued (`js`, `google_maps_flutter_ios`); `_cors.php` invalid `ACAO:*`+`ACAC:true` & missing `X-Request-Id`; missing HSTS/CSP. |

---

## 4. Backend API & Database Inventory Summary

### 4.1 PHP API Endpoints (`admin_panel/api/` — 72 Files)
- **Active PWA endpoints with Bearer Auth + Prepared Statements (43):** `acc_delete`, `agora_token`, `blocklist`, `chat_media_upload`, `coin_report`, `edit_profile`, `favourite`, `fcm_token`, `filter`, `firebase_custom_token`, `getblocklist`, `getdata`, `giftbuy`*(price bug)*, `home_data`, `identity_doc`, `like_dislike`, `like_me`, `map_info`*(exact GPS)*, `mfa_disable`, `mfa_setup`, `my_gift`, `new_match`, `notify_call_whatsapp`*(PII leak)*, `package_purchase`, `passed`, `payout_list`, `plan_purchase`, `pro_image`, `profile_block`, `profile_info`, `profile_view`, `razorpay_create_order`, `razorpay_verify_payment`, `report`, `request_withdraw`, `search_users`, `send_push`*(spam/spoofing)*, `u_notification_list`, `unblock`, `user_info`, `wallet_report`, `wallet_up`*(fail-closed 403)*, `del_unlike`*(uses raw `Gomeet` with int-casted `$uid`)*.
- **Public / Auth / Webhook Endpoints (25):** `faq`, `feature_flags`, `forget_password`*(fails open if `otp_auth!='Yes'`)*, `gift_list`, `goal`, `health`, `interest`, `languagelist`, `list_package`, `logout`, `mfa_verify`, `mobile_check`*(no rate limit)*, `msg_otp`*(legacy/bypassable)*, `otp_send`*(spoofable IP limit)*, `otp_verify`, `pagelist`, `paymentgateway`*(leaks `attributes`)*, `plan`, `razorpay_webhook`, `reg_user`*(plaintext password)*, `religionlist`, `sms_type`, `social_login`*(CRITICAL ATO)*, `twilio_otp`*(legacy/bypassable)*, `user_login`*(no rate limit)*.
- **Unauthenticated-by-Default Private Media Endpoint (1):** `chat_media_file.php` (`LOVECLOUD_REQUIRE_MEDIA_AUTH` defaults `false`).
- **Orphaned / Helper Files (3):** `_cors.php` (invalid CORS headers), `referdata.php` (duplicate of `getdata.php`, 0 callers), `session_check.php` (defined in `config.dart`, 0 callers).

### 4.2 Database Audit (Live MySQL 8.0 `gomeet` — 34 Tables, Read-Only Verified)
- **Connection Pooling:** **None.** `Connection.php` opens/closes one `mysqli` connection per HTTP request with 5s connect / 15s read timeouts (`DB_PERSISTENT=1` only enables sticky worker connections, not a pool) and executes 2 unconditional overhead queries (`tbl_meet`, `tbl_setting`) on every request.
- **Confirmed Live Schema & Index Findings:**
  - **0 Foreign Keys** across all 34 tables (`information_schema.key_column_usage` = 0 rows).
  - **Duplicate index on live `tbl_user_sessions`:** Both `idx_user_sessions_uid_active (uid, revoked_at, expires_at)` AND `idx_sessions_uid_revoked_exp (uid, revoked_at, expires_at)` exist.
  - **Broken MySQL 8.0 migration syntax:** `005_razorpay_orders.sql:5-7` uses MariaDB-only `ADD COLUMN IF NOT EXISTS`.
  - **Missing `.down.sql` rollbacks:** `001`–`005` have no down migrations; `004` & `006` use non-idempotent `CREATE INDEX`.
  - **Financial & Encoding Risks:** `FLOAT` on all wallet/coin/payout/plan amount columns; `INT` on `plan_purchase_history.amount`; `latin1` + `TEXT` on `tbl_user` identity/GPS columns (prevents `UNIQUE` on email/mobile/code and forces `CAST` full-scans on `lats`/`longs`).
  - **Missing Indexes:** `report(uid, reporter_id, report_date)`, `report(status, id)`, `payout_setting(status, id)`, `tbl_user(is_verify, id)`, `tbl_user(status, user_type, gender, birth_date)`, `tbl_action(uid, profile_id)`, `tbl_user_fcm_tokens(uid, updated_at)`, `tbl_razorpay_orders(uid, purpose, reference_id, payment_id, status)`.
  - **EXPLAIN Results Verified:** Login lookup (`idx_user_mobile_ccode`, `type=ref`, 1 row), action lookup (`idx_action_uid_action_profile`, `Using index`), notifications/wallet/coin/payout/report feeds (`Backward index scan`), while `tbl_user` discovery (`ORDER BY id DESC`) still triggers `Using filesort` and has no `LIMIT` pagination.

---

## 5. Security Audit Findings (Ranked by Severity)

| # | Severity | Issue | Affected File(s) | Implemented? | Tested? |
|---|---|---|---|---|---|
| S-01 | **CRITICAL** | Unauthenticated Account Takeover & 2FA Bypass (accepts raw `email` with zero OAuth verification) | `admin_panel/api/social_login.php:8-39` | No | No |
| S-02 | **CRITICAL** | Plaintext Password Storage on New Registrations (no `password_hash()`) | `admin_panel/api/reg_user.php:16,154` | No | No |
| S-03 | **CRITICAL** | Wide-Open Public Firestore Rules (global read/write on `datingUser`, `chat_rooms`, `message`, `user_calls`, `isVcAvailable`) | `firestore.rules:14-48` (`firestore.rules.strict` staged, incompatible with Flutter startup/OTP/delete) | Staged only | Static regex only (no Emulator) |
| S-04 | **CRITICAL** | Unauthenticated Private Chat Media Download + Public Webroot Storage | `admin_panel/api/chat_media_file.php:36-79`, `admin_panel/images/chat_media/` | Partial (opt-in flag off) | Static `strpos` only |
| S-05 | **CRITICAL** | Unauthenticated Password Reset if `otp_auth != 'Yes'` (fails open) | `admin_panel/api/forget_password.php:38-45` | Partial (`otp_auth='Yes'` live) | No |
| S-06 | **CRITICAL** | Gift Price-Tampering Bypass (unknown gift item falls back to client `coin: 0`) | `admin_panel/api/giftbuy.php:37-51` | No | No |
| S-07 | **CRITICAL** | Public `SELECT *` of `tbl_payment_list` Exposing Gateway `attributes`/Secrets + Legacy Stripe PCI-DSS GET-URL Card/CVC Leak | `admin_panel/api/paymentgateway.php:4`, `lib/payment/stripweb.dart:78`, `premium.dart:1357` | No | No |
| S-08 | **HIGH** | Mass Phone Number Harvesting (IDOR returning `wa.me/<phone>` for any UID) | `admin_panel/api/notify_call_whatsapp.php:12-62` | No | No |
| S-09 | **HIGH** | Non-Transactional Razorpay Fulfillment & Partial-Wallet Double-Spend Race + Unfiltered Inactive Plans | `admin_panel/inc/RazorpayHelper.php:205-355`, `razorpay_create_order.php:64-98` | Partial | No concurrency test |
| S-10 | **HIGH** | Zero Server-Side Premium Entitlement Enforcement & Non-Expiring Subscriptions (`plan_end_date` ignored) | `filter.php`, `like_me.php`, `agora_token.php`, `user_info.php`, `DiscoveryMatch.php` | No | No |
| S-11 | **HIGH** | Secrets & Debug Hygiene: Hardcoded DB fallback password, git-tracked `inc/db_test.php` & `lib/firebase_accesstoken.dart`, live Firebase SA JSON inside `admin_panel/inc/` | `Connection.php:82`, `db_test.php`, `firebase_accesstoken.dart`, `admin_panel/inc/firebase_service_account.json` | Partial (`db_test.php` returns 403 live) | No |
| S-12 | **HIGH** | Missing Rate Limiting on Login / Mobile Enumeration / Push Spam + Spoofable `X-Forwarded-For` OTP IP Limit + Legacy `msg_otp`/`twilio_otp` | `user_login.php`, `mobile_check.php`, `OtpAuth.php:55`, `send_push.php`, `msg_otp.php`, `twilio_otp.php` | Partial | No |
| S-13 | **HIGH** | Exact GPS Coordinate Disclosure (unbounded radius) & Public Webroot KYC Selfies | `map_info.php:25-39`, `identity_doc.php:43`, `reg_user.php:111` | No | No |
| S-14 | **HIGH** | Firestore `datingUser` Exposes `email`, `number`, `token` to All Signed-In Users Even Under `.strict` | `auth_firebase.dart:60-69`, `firestore.rules.strict:45` | No | No |
| S-15 | **MEDIUM** | Upload Dir `admin_panel/images/.htaccess` Does Not Disable PHP Execution; `_cors.php` Invalid `ACAO:*`+`ACAC:true`; Missing HSTS & CSP | `admin_panel/images/.htaccess`, `admin_panel/api/_cors.php`, `web/.htaccess` | Partial | No |
| S-16 | **MEDIUM** | Fragile AES/HMAC Key Fallback (`__DIR__` / rotatable SA JSON) & Legacy `LOVECLOUD_ALLOW_LEGACY_UID` Flag | `TotpMfa.php:53-65`, `chat_media_file.php:51`, `SessionAuth.php:205` | Partial (`LOVECLOUD_MFA_KEY` set live) | Unit tested |
| S-17 | **LOW** | 74 Upgradable Locked Flutter Packages, 2 Discontinued (`js`, `google_maps_flutter_ios`); Raw SQL Helpers in `Gomeet.php` | `pubspec.lock`, `Gomeet.php:57-118`, `del_unlike.php:19` | Partial | `pub outdated` run |

---

## 6. UI/UX Issue Inventory (Source-Verified)

*(Visual browser QA was NOT re-run in this read-only audit; issues below are verified directly in Dart source code.)*

| # | Severity | Screen / File | Defect Description |
|---|---|---|---|
| U-01 | **High** | `like_match.dart:36,208-209` | Tapping "Send a message" pops route (clearing `likeMatchData`), then crashes reading `.first` on cleared list/popped context. |
| U-02 | **High** | `coin_provider.dart:54,238` & `coin_screen.dart:1836,2109` | `isLoad` never resets on error (permanently locks Coin purchase/withdraw); `double.parse` crash on empty input; withdraw pops sheet before API finishes -> disposed context dialog. |
| U-03 | **High** | `editprofile.dart:488` | `Slider(min: 10, max: 500)` throws assertion crash if user's saved `radius_search < 10`. |
| U-04 | **High** | `creat_steps.dart:252,466,595,824,878,1222,1277,1385,1445` | Steps 7/9/10/11 overflow (bare `Column`); inverted language validation toast; plaintext signup password; no 18+ `maximumDate` on DOB picker; null-bangs on unloaded lookup lists; typos (`"Frist Name"`, `"on Datify"`, wrong step subtitles). |
| U-05 | **High** | `profile_page.dart:368,407,484` & `detailscreen.dart:1079,1087` & `search_users_screen.dart:239` | Verification badge inverted (`detailscreen` shows for `0`, `profile_page`/`search_users` show for `1`, hide for `2`); own avatar ring shows another user's `matchRatio`; long name overflows `Row`; infinite spinner on error. |
| U-06 | **Medium** | `notification_page.dart:78`, `detailprovider.dart:35`, `mapscreen.dart:368,745` | Infinite loading spinners with no error/retry state on Notification & Detail screens; Map error has no Retry; Map heart button is decorative only. |
| U-07 | **Medium** | `home_cubit.dart:72`, `homeprovier.dart:697,765,880`, `home_screen.dart:1116` | `plandata!.amount!` and filter lookup null-bangs; `RangeSlider` min age `0`; `giftbuyApi` null crash on failure; `Reset` skips `selectverfy`. |
| U-08 | **Medium** | Dark Mode Contrast (7 files) | Hardcoded black/white colors break dark mode in `creat_steps.dart:510,792`, `homeprovier.dart:697`, `mapscreen.dart:854`, `home_screen.dart:466`, `blocklist_page.dart:105`, `browes.dart:152`, `wallete_screen.dart` Stripe sheet. |
| U-09 | **Medium** | `refer_and_earn_screen.dart:226,262` & `wallete_screen.dart:1029` & `coin_provider.dart:87` | Shares `signupcredit` instead of referral `code`; Copy gives no toast; Wallet Refer banner shows `maintance_mode.json` Lottie; Coin purchase says "Plan Purchase Successful!". |
| U-10 | **Low** | `chatting_provider.dart:1596,1623` & `mygift.dart:118` & `coin_history.dart:38` | Keyboard dismissed after every sent chat message; `mygift.dart` hardcodes qty `"1"`; `coin_history.dart` `capitalize("")` RangeError. |

---

## 7. Performance & PWA Findings

### Measured Metrics (2027-01-01)
| Metric | Measured Value | Target / Finding |
|---|---|---|
| Total `build/web/` size | **52.9 MB** (`55,466,552` bytes) | Includes 36.27 MB CanvasKit + 10.11 MB assets |
| `main.dart.js` uncompressed / gzipped | **6.02 MB** (`6,019,760` B) / **1.64 MB** (`1,718,089` B) | Single monolithic bundle; **0 `deferred as` splits** |
| Unused bundled assets | **33 files (~3.00 MB)** | `img1..3.jpg` + `onborading1..4.png` = 2.68 MB dead weight |
| Duplicate bundled assets | **2 pairs (759 KB)** | `onboard_opt3_4.jpg == auth_option3.jpg` (677 KB); `block.json == maintance_mode.json` |
| Active onboarding JPEGs | **3.71 MB** (5 files, 677–827 KB each) | Convert to 960px WebP -> saves ~3.2 MB |
| Live compression on `lovecloud24.com` | **`Content-Encoding: gzip`** (Brotli NOT negotiated despite `mod_brotli` loaded) | Fix Apache Brotli config + add CDN |
| Live CDN | **None** (direct Lightsail `ap-south-1` Apache) | Add Cloudflare CDN in front of origin |
| Startup waterfall post-login | **7+ HTTP API calls + 4 Firestore writes/listeners** on `HomeScreen` mount (including 4-hop sequential `.then()` lookup chain) | Lazy-load Edit/Filter lookups on demand & cache `sms_type` |
| Unused / dead Dart packages | **5 completely unused** (`go_router`, `firebase_app_check`, `flutter_localization`, `timeago`, `cupertino_icons`) + native-only/legacy bloat (`google_mobile_ads`, `onesignal_flutter`, `googleapis_auth`, `get`, `webview_flutter`) | Prune to shrink `main.dart.js` and unblock Wasm |
| Offline PWA launch | **FAILS** (self-unregistering dummy `flutter_service_worker.js`) | Add Workbox / precaching SW for app shell |

---

## 8. External Dependencies Inventory (Zero Secret Values Disclosed)

| Integration | Required Config | Local Status | Live Lightsail Status | Tested? | Live Creds Needed? | Approval Required? |
|---|---|---|---|---|---|---|
| **Firebase Project & Auth** | `firebase_options.dart`, Authorized Domains, Blaze Plan (SMS OTP) | Configured | Active (`sms_type=Firebase`, `otp_auth=Yes`) | Live Chrome SMS OTP tested | Active | No |
| **Firebase Service Account** | `firebase_service_account.json` (move outside webroot to `/etc/lovecloud/`) | Present (gitignored) | Present in `/var/www/lovecloud-api/inc/` (`chmod 600`) | Live FCM push & custom token tested | Active | Yes (move path + Apache env) |
| **Firebase Web VAPID Key** | `FIREBASE_VAPID_KEY` in `config.dart` | Configured | Configured | Desktop Chrome tested | Active | No |
| **Firestore Security Rules** | Deploy hardened `firestore.rules.strict` (after Flutter fixes) | Both `.rules` & `.strict` in repo | Permissive rules live | Static regex only (no live Emulator) | N/A | **YES (Mandatory)** |
| **Agora WebRTC** | `agora_app_id` + `agora_app_certificate` (`tbl_setting`) | Test ID | Both **SET** on live Lightsail | 2-tab Chrome tested; 2-phone pending | Active | No |
| **Razorpay Checkout** | `key_id` (`tbl_payment_list`), `razorpay_key_secret` (`tbl_setting`) | Test mode | **TEST MODE (`rzp_test_...`)** | Chrome Test Mode verified | **YES (Live KYC keys)** | **YES (Mandatory)** |
| **Razorpay Webhooks** | `razorpay_webhook_secret` + Dashboard webhook URL | Local unit test only | **EMPTY (`503` on live)** | Local PHP test only (0 live events) | **YES** | **YES (Mandatory)** |
| **CDN & DNS (Cloudflare)** | Proxy DNS + Brotli + HSTS + Cache Rules | Not configured | Direct Lightsail Apache (No CDN) | Verified absent via headers | **YES (DNS/CF account)** | **YES (Mandatory)** |
| **Apache Environment Vars** | `DB_*`, `LOVECLOUD_ALLOWED_ORIGINS`, `LOVECLOUD_MFA_KEY`, `LOVECLOUD_MEDIA_SIGNING_SECRET`, `LOVECLOUD_ENV` | Partial | 8 vars set; missing `LOVECLOUD_MEDIA_SIGNING_SECRET` & `FIREBASE_SERVICE_ACCOUNT_JSON` | Verified key names | Yes | Yes |
| **Error Tracking Provider (Sentry)** | DSN + `ErrorTracker.instance.onReport` | Not configured | Not configured (local RAM buffer only) | Not tested | Optional/Recommended | Yes |
| **SMS Backup (MSG91 / Twilio)** | `tbl_setting` credentials | Columns set | Present in `tbl_setting` (inactive; `sms_type=Firebase`) | Not tested live | Only if leaving Firebase | Yes |

---

## 9. Top Production Blockers & Recommended Implementation Order

See **`LOVE_CLOUD_REMAINING_WORK.md`** for full acceptance criteria, dependencies, complexity estimates, and required verification tests for every item.

1. **Wave 1 — P0 Critical Security Stoppers (MUST FIX BEFORE PUBLIC LAUNCH):**
   - Lock down `social_login.php`, `forget_password.php` (fail-closed), `reg_user.php` (bcrypt hashing + login auto-upgrade), `giftbuy.php` (strict catalog pricing), `paymentgateway.php` (strip secrets), `notify_call_whatsapp.php` (remove raw phone leak), `chat_media_file.php` + move private chat/KYC uploads outside webroot + disable PHP execution in `images/.htaccess`, delete `db_test.php` & `firebase_accesstoken.dart`, remove hardcoded DB fallback password, move `firebase_service_account.json` outside webroot.
2. **Wave 2 — P0/P1 Firestore Strict Rules + Payment Integrity:**
   - Wire `syncFirebaseCustomAuth()` on cold start & post-OTP, strip PII (`email`/`number`/`token`) from `datingUser`, fix account-delete & call-hangup rules compatibility, run live Firebase Emulator suite, then deploy `firestore.rules.strict`.
   - Wrap `RazorpayHelper.php` fulfillment in DB transaction + `FOR UPDATE` + `wallet_used` reservation, add refund/dispute webhook handlers, configure `razorpay_webhook_secret`, and implement server-side premium entitlement + `plan_end_date` expiry checks.
3. **Wave 3 — P1 Broken Core Features:**
   - Fix 2FA contract mismatches (`mfa_setup`, `mfa_verify`, `mfa_disable`), fix `like_match.dart` message crash, fix `coin_provider`/`coin_screen` lockout & withdraw bugs, fix `refer_and_earn` code sharing + `rcredit` payout, fix verification badge status (`0/1/2`) & signup `is_verify=1`, fix Web Push SW path + data-only deep-linking + Android Chrome `ServiceWorkerRegistration.showNotification()`, fix `edit_profile.php` GPS wipe & `Slider` crash, add login/push rate limiting & fix `OtpAuth` IP extraction.
4. **Wave 4 — P2 Cross-Browser, Schema & PWA Reliability:**
   - Fix iOS Safari voice-note codec (MP4/AAC fallback or server transcode), Safari gesture-gated push permission prompt, dead presence `beforeunload` handler, call hijack race (`_isIncomingCallActive`), `CallDeepLinkScreen` duplicate pickup, database schema migrations (`005` MySQL 8.0 fix, drop duplicate index, add `.down.sql`, `DECIMAL` money, `utf8mb4`), offline PWA service worker, and external error tracking (`onReport`).
5. **Wave 5 — P3 Performance, Cleanup & Real-Device QA:**
   - Configure Cloudflare CDN + Apache Brotli + HSTS/CSP, remove 33 unused assets & compress onboarding JPEGs to WebP, prune unused packages & add `deferred as` splits, add HTTP API + Playwright E2E tests, and complete physical **Android Chrome, iOS Safari, and macOS Safari** manual QA.
