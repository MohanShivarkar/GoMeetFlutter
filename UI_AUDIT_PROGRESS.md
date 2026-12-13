# LoveCloud (GoMeet) — Complete UI Audit & Fix Progress

**Date:** 2026-12-13  
**Branch:** `sadik` (verified; `master` untouched; no commits/pushes performed; no production deployments/DB writes performed during this campaign)  
**Scope:** Flutter Web PWA (`lib/`, `web/`) — Desktop Chrome/Edge, Android Chrome, iOS Safari.

---

## 1. Complete Screen & Route Inventory (34 Reachable Screens / Views)

| # | Screen / View | File | Route / Entry | Audit Status |
|---|---|---|---|---|
| 1 | Core PWA Home / Session Gate | `lib/presentation/screens/pwa/core_pwa_home_screen.dart` | `/` (`home`) | Audited — Clean |
| 2 | Splash Screen (Legacy) | `lib/presentation/screens/splash_bording/splash_screen.dart` | `/splashScreen` | Audited — Redirects to CorePwaHome |
| 3 | Onboarding Carousel | `lib/presentation/screens/splash_bording/onbording_screens.dart` | `/onBoardingScreen` | Audited — Clean |
| 4 | Auth Landing Screen | `lib/presentation/screens/splash_bording/auth_screen.dart` | `/authScreen` | Fixed (CTA ellipsis + Login tap target) |
| 5 | Login + Forgot Password | `lib/presentation/screens/auth/login_screen.dart` | `/loginScreen` | Fixed (unified OTP sheet + dark-mode cursor) |
| 6 | Recover Email | `lib/presentation/screens/splash_bording/recover_email.dart` | `/recoverEmail` | Fixed (keyboard overlap, alignment, contrast, controller dispose) |
| 7 | Create Account / 11-Step Onboarding | `lib/presentation/screens/splash_bording/creat_steps.dart` | `/creatSteps` | Fixed (4 `Image.network` errorBuilders, 6 `ResizeImage` previews, unified OTP) |
| 8 | 404 Not Found Screen | `lib/features/shell/screens/not_found_screen.dart` | `onUnknownRoute` | Fixed (scrollable on landscape viewports) |
| 9 | Bottom Navigation Shell | `lib/presentation/screens/BottomNavBar/bottombar.dart` | `/bottomBar` | Fixed (responsive `Row` + `Expanded` + bottom `SafeArea`, no narrow-screen overflow) |
| 10 | Home / Discovery Swipe Deck | `lib/presentation/screens/BottomNavBar/home_screen.dart` | Tab 0 | Fixed (11px AppBar greeting overflow via `SafeArea` + `vertical: 8`) |
| 11 | Discovery Filter Sheet | `lib/presentation/screens/BottomNavBar/homeProvider/homeprovier.dart` | Modal from Home | Fixed (Interest & Language chip `Image.network` errorBuilders) |
| 12 | Map / Nearby Users | `lib/presentation/screens/BottomNavBar/mapscreen.dart` | Tab 1 | Fixed (styled no-location empty state + dark/light theming) |
| 13 | Match / Likes / Favourites / Passed | `lib/presentation/screens/BottomNavBar/match/browes.dart` | Tab 2 | Audited — Clean (`ProfileMatchCard` responsive grid) |
| 14 | Likes Screen (Legacy) | `lib/presentation/screens/BottomNavBar/likes.dart` | Legacy widget | Audited |
| 15 | Mutual Match Celebration | `lib/presentation/screens/other/likeMatch/like_match.dart` | `/likeMatchScreen` | Fixed (`100%` progress ring math bug + image `onError`/empty guards) |
| 16 | User Profile Details | `lib/presentation/screens/other/profileAbout/detailscreen.dart` | `/detailScreen` | Fixed (floating action pill overflow + dark-mode `SliverAppBar` + chip `errorBuilder`) |
| 17 | Chat List | `lib/presentation/screens/BottomNavBar/chats.dart` | Tab 3 | Audited — Clean |
| 18 | Individual Chat + Media | `lib/presentation/firebase/chat_page.dart` | Push from Chats/Detail | Audited — Clean (real-time Online/Offline heartbeat presence) |
| 19 | Chat Bubble + Lightbox/Audio/File | `lib/presentation/firebase/chat_bubble.dart` | Inside ChatPage | Audited — Clean (now constrained to 480px `MediaQuery`) |
| 20 | Incoming Call Screen | `lib/presentation/firebase/pickup_callpage.dart` | Push from BottomBar/DeepLink | Audited — Clean |
| 21 | Audio Outgoing Ringing Screen | `lib/presentation/screens/AudioCall/audio_callingscreen.dart` | Push from ChatPage | Audited — Clean |
| 22 | Active Audio Call Screen | `lib/presentation/screens/AudioCall/audiocall_screen.dart` | Push from Ring/PickUp | Audited — Clean (Agora token wired) |
| 23 | Active Video Call Screen | `lib/presentation/firebase/videocall_screen.dart` | Push from ChatPage/PickUp | Audited — Clean (Agora token wired) |
| 24 | WhatsApp Call Deep Link | `lib/presentation/firebase/call_deeplink_screen.dart` | `/call` | Audited — Clean |
| 25 | Notifications List | `lib/presentation/screens/BottomNavBar/notification_page.dart` | `/notificationPage` | Fixed (`addPostFrameCallback`, null-safe list, empty state, pull-to-refresh, card borders) |
| 26 | Profile & Settings | `lib/presentation/screens/other/profileScreen/profile_page.dart` | Tab 4 / `/profilePage` | Fixed (`addPostFrameCallback` preventing `setState during build`) |
| 27 | Edit Profile | `lib/presentation/screens/other/editProfile/editprofile.dart` | `/editProfile` | Fixed (6 `Image.network` errorBuilders, `ResizeImage` previews, `onError` on tiles) |
| 28 | Privacy & Safety Settings | `lib/presentation/screens/other/profileScreen/profile_privacy.dart` | Push from Profile | Audited — Clean |
| 29 | Blocked Users List | `lib/presentation/screens/other/profileScreen/blocklist_page.dart` | Push from Privacy | Audited — Clean |
| 30 | Help Center (FAQ) | `lib/presentation/screens/other/profileScreen/faqpage.dart` | `/faqPage` | Audited — Clean |
| 31 | Legal / Policy Pages (`Loream`) | `lib/presentation/screens/other/profileScreen/pagelist.dart` | Push from Profile/Privacy | Audited — Clean |
| 32 | Premium Plans & Checkout | `lib/presentation/screens/other/premium/premium.dart` | `/premiumScreen` | Fixed (gateway logo `Image.network` errorBuilder + ClipRRect) |
| 33 | Active Plan Details | `lib/presentation/screens/other/premium/plandetials.dart` | `/planDetils` | Audited — Clean |
| 34 | Wallet, Coins, History, Gifts, Refer & Earn | `lib/wallete_code/wallete_screen.dart`, `lib/by_coin_screen/{coin_screen,coin_history,mygift,refer_and_earn_screen}.dart` | Push from Profile | Fixed (gateway/gift/proof `errorBuilder` + dark-mode `TabBar` `unselectedLabelColor`) |

---

## 2. Issues Discovered & Fixed by Severity (29 Total — 29 Fixed)

### P0 — Critical (2 Fixed)
1. **Unconstrained `MediaQuery` inside 480px Web Shell (`lib/main.dart`)**: Desktop viewports passed `1440px–1920px` `MediaQuery.size.width` into a `480px` `ConstrainedBox`, breaking `SizBoxW`, dialogs, sheets, and floating bars app-wide. Fixed by overriding `MediaQuery.size.width` to `<= 480px`, adding themed backdrop + `ClipRect`, and aligning `OfflineBanner` inside the shell.
2. **`DetailScreen` Floating Bottom Action Pill Overflow (`detailscreen.dart`)**: `SizBoxW(size: 0.05)` expanded to ~96px per gap on desktop, clipping the red Heart button off-screen. Replaced with fixed `14px` gaps + `FittedBox(fit: BoxFit.scaleDown)`.

### P1 — High (17 Fixed)
3. **Light-mode `title1`/`title2` text invisible (`lib/core/ui.dart`)**: Used `#EAEAEA` (`borderColor`) on white background (~1.2:1 contrast); changed to `AppColors.text1Light`.
4. **Dark-mode `OutlinedButton` border & `labelMedium` text (`lib/core/ui.dart`)**: Fixed dark border (`darkBorderColor`), dark-mode button text color (`textDark`), consistent `50px` button heights, `surfaceTintColor: Colors.transparent`, and `DialogThemeData`.
5. **Unsafe `!` theme assertions in shared buttons (`main_button.dart`, `fillbutton.dart`, `loginwith_button.dart`)**: Added null-safe theme fallbacks and `Flexible` + `ellipsis` to `FillButton`.
6. **Unsafe `dividerTheme.color!` & empty prefix in `TextFieldPro` (`textfield.dart`)**: Fixed null safety and omitted empty `prefix: Text("")`.
7. **Tiny 25×25 `BackButtons` tap target & unguarded `Navigator.pop` (`other_widget.dart`)**: Upgraded to `44×44` tap target with `Navigator.canPop` guard and softened `commonSimmer`.
8. **`appbarr.dart` title overflow & SafeArea height**: Added `Expanded` + `ellipsis` and fixed `PreferredSize(64)`.
9. **`SizBoxW` unclamped width (`sizeboxx.dart`)**: Clamped width to `<= 480.0`.
10. **`BottomBar` narrow-screen horizontal overflow (`bottombar.dart`)**: Replaced `ListView.builder` (`maxWidth * 0.1833` × 5) with responsive `Row` + `Expanded` + `SafeArea(top: false)`.
11. **`LikeMatchScreen` 100% progress ring bug & image crashes (`like_match.dart`)**: Fixed `double.parse("0.100")` (`10%` instead of `100%`) and added `onError` / empty-list guards.
12. **`DetailScreen` dark-mode `SliverAppBar` (`detailscreen.dart`)**: Replaced hardcoded `Colors.white` with `Theme.of(context).scaffoldBackgroundColor`.
13. **`RecoverEmail` keyboard overlap & layout (`recover_email.dart`)**: Replaced `Stack` with scrollable `Column`, fixed `BackButtons` alignment, replaced empty 50px gap with icon, and disposed `TextEditingController`.
14. **`NotificationPage` build-phase call & null crash (`notification_page.dart`)**: Wrapped `notificationApi()` in `addPostFrameCallback`, guarded nullable list, added polished empty state and `RefreshIndicator`.
15. **`CoinHistory` dark-mode invisible tabs (`coin_history.dart`)**: Replaced `unselectedLabelColor: Colors.black` with `Theme.of(context).indicatorColor`.
16. **Unguarded `Image.network` / `NetworkImage` across 7 screens (`creat_steps.dart`, `editprofile.dart`, `homeprovier.dart`, `detailscreen.dart`, `coin_screen.dart`, `premium.dart`, `wallete_screen.dart`, `mygift.dart`, `coin_history.dart`)**: Added `errorBuilder` / `onError` across all chips, payment logos, gift icons, and payout proofs.
17. **WebGL GPU crashes on large gallery picks (`creat_steps.dart`, `onbording_provider.dart`, `editprofile.dart`)**: Added `1280×1280` picker cap and `ResizeImage(..., width: 480)` previews.
18. **`HomeScreen` 11px header bottom overflow (`home_screen.dart`)**: Replaced 20px vertical margin with `SafeArea` + 8px vertical padding.
19. **`ProfilePage` `setState during build` (`profile_page.dart`)**: Deferred `initState` provider calls via `addPostFrameCallback`.

### P2 — Medium (10 Fixed)
20. **`AuthScreen` CTA text clipping on 320px screens (`auth_screen.dart`)**: Added horizontal padding + `ellipsis`.
21. **`AuthScreen` small Login tap target (`auth_screen.dart`)**: Added `12×8` padding + rounded `InkWell`.
22. **`LoginScreen` dark-mode invisible cursor in Forgot Password phone field (`login_screen.dart`)**: Changed `Colors.black` → `AppColors.appColor`.
23. **`NotFoundScreen` landscape overflow (`not_found_screen.dart`)**: Wrapped in `SingleChildScrollView`.
24. **`MapScreen` unstyled no-location empty state (`mapscreen.dart`)**: Added icon, themed typography, and `MainButton`.
25. **`OfflineBanner` web responsiveness & recovery (`offline_banner.dart`, `web_connectivity_bridge*.dart`)**: Instant `window.onOnline`/`onOffline` + green `"Back online"` strip.
26. **`AppDownloadHelper` platform-aware install UX (`app_download_helper*.dart`, `web/index.html`)**: Removed browser `alert()`, added standalone detection & Android/iOS cards.
27. **`web/manifest.json` subpath PWA metadata**: Added `id: "/app/"`, `scope: "."`, `display_override`, `categories`.
28. **Standalone mobile CSS (`web/index.html`)**: Added `overscroll-behavior-y: none` and `-webkit-tap-highlight-color: transparent`.
29. **`OtpVerificationSheet` overflow & null-theme safety (`otp_verification_sheet.dart`)**: Wrapped in `SingleChildScrollView`, added Resend OTP auto-clear & status text.

---

## 3. Verification Results

- **Targeted `dart analyze --no-fatal-warnings` (22 modified UI files):** **0 errors** (exit code 0).
- **Complete Repository `flutter test`:** **158 / 158 PASSED** (exit code 0).
- **Production Web Release Build (`flutter build web --release --base-href /app/ --no-wasm-dry-run`):** **PASS** (`√ Built build\web` in 85.8s, exit code 0; CupertinoIcons tree-shaken 99.7%, MaterialIcons tree-shaken 99.2%).
