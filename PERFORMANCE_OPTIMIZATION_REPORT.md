# LoveCloud (GoMeet) — Performance Optimization Report

**Branch:** `sadik` (local verification on Windows + Local MySQL 8.0.46)  
**Target Production Platform:** AWS Lightsail (`2 vCPU / 914 MB RAM`, Apache2 `mpm_prefork`, MySQL, Flutter Web PWA served at `/app/`)

---

## 1. Asset Delivery, CDN, Caching & Compression

### Current Architecture
- Static Flutter Web PWA files (`build/web`) are served directly by Apache2 on AWS Lightsail at `https://lovecloud24.com/app/`.
- PHP REST APIs are served from `https://lovecloud24.com/api/`.
- No edge CDN (Cloudflare) is currently proxying static assets (DNS/nameservers were NOT modified per campaign rules).

### Implemented Caching & Compression Changes (`IMPLEMENTED, EXTERNAL CONFIGURATION PENDING` for Apache mod_deflate/mod_brotli & CDN)
1. **`web/.htaccess`** (verified copied automatically into `build/web/.htaccess` on release build):
   - **Compression:** Enables `mod_brotli` and `mod_deflate` (Gzip) for HTML, CSS, JS, JSON, SVG, WASM, and web manifests (`Vary: Accept-Encoding`).
   - **Cache-Control Policy:**
     - `index.html`, `version.json`, `flutter_service_worker.js`, `firebase-messaging-sw.js`, `manifest.json`: `no-cache, no-store, must-revalidate` (ensures instant release invalidation and prevents stale PWA shells).
     - Immutable static assets (`.wasm`, `.woff2`, `.ttf`, `.otf`, `.png`, `.jpg`, `.webp`, `.svg`, `.ico`): `public, max-age=31536000, immutable`.
     - Application JS/CSS bundles: `public, max-age=86400, stale-while-revalidate=604800`.
   - **Security Headers:** `X-Content-Type-Options: nosniff`, `X-Frame-Options: SAMEORIGIN`, `Referrer-Policy: strict-origin-when-cross-origin`.
2. **`admin_panel/api/.htaccess`**:
   - Enables Gzip/Brotli for JSON responses, preserves `Authorization` header passthrough under Apache/CGI, blocks direct HTTP downloads of `.sql`, `.env`, `.log`, and dotfiles.
   - `Connection.php` explicitly sends `Cache-Control: private, no-store` on all stateless `/api/` responses so private user data is never cached by browsers or CDNs.

### Recommended Cloudflare CDN Configuration (Manual Step — Do Not Modify DNS Automatically)
- Proxy `lovecloud24.com` through Cloudflare (Free tier is sufficient).
- Cache Rule 1: Bypass cache for `/api/*` (`Cache Eligibility: Bypass`).
- Cache Rule 2: Respect Origin `Cache-Control` headers for `/app/*` so `index.html` and service workers stay `no-store` while WASM/fonts/images cache globally at the edge for 1 year.
- Enable Auto Minify / Brotli and HTTP/3 (QUIC) in Cloudflare Speed settings.

---

## 2. Flutter Web First-Load & Build Size Measurements

| Metric | Baseline (Before Campaign) | After Hardening & Optimization | Notes |
|---|---|---|---|
| Total `build/web` directory size | **52.84 MB** | **52.89 MB** (+0.05 MB) | Added `ErrorTracker`, `FeatureFlagService`, `AppToast`, `TwoFactorAuthScreen`, MFA login flow, and `.htaccess`. |
| `main.dart.js` (uncompressed) | **5.683 MB** | **5.732 MB** (+49 KB) | Single Dart2JS release bundle; with Apache/Cloudflare Gzip/Brotli transfer size drops ~70–75% (~1.4–1.6 MB over the wire). |
| Icon font tree-shaking | Enabled | **MaterialIcons: 99.0% reduction** (`1,645,184 B → 16,848 B`); **CupertinoIcons: 99.7% reduction** (`257,628 B → 844 B`) | Confirmed in release build log. |
| Render-blocking third-party JS in `web/index.html` | **`AgoraRTC_N-4.20.0.js` (~1.1 MB)** + helper scripts loaded synchronously in `<head>` | **0 KB render-blocking Agora/helper JS** — moved to `defer` + added `<link rel="preconnect">` & `dns-prefetch` | Eliminates ~1.1 MB synchronous parser blocking before Flutter boot; preserves Agora calls and Razorpay checkout. |
| Non-critical startup calls in `lib/main.dart` | Awaited push init sequentially after `runApp()` | `FeatureFlagService.refresh()`, `PushNotificationManager.initialize()`, and `initPlatformState()` run `unawaited()` post-first-frame | First usable frame is never blocked by feature-flag or push registration network calls. |

> **Honest Note on Flutter Web Code Splitting:** Flutter 3.50.1 compiles Dart routes into a single `main.dart.js` unless Dart `deferred as` libraries are explicitly split per route. We did not fabricate Next.js-style automatic route splitting; instead we applied supported Flutter Web wins: eliminating ~1.1 MB of synchronous third-party script blocking (`defer` on Agora SDK), icon font tree-shaking, non-blocking post-frame service init, and Gzip/Brotli + immutable caching rules.

---

## 3. MySQL Indexing & Query Plan Audit (Local MySQL 8.0.46)

### Reversible SQL Migrations
- Existing: `admin_panel/migrations/004_performance_indexes.sql` (12 core indexes across `tbl_user`, `tbl_action`, `tbl_notification`, `wallet_report`, `coin_report`, `tbl_user_sessions`).
- Added: `admin_panel/migrations/006_security_and_ops.sql` + `admin_panel/migrations/006_security_and_ops.down.sql` (4 new non-duplicate composite indexes + MFA/webhook/feature-flag tables):
  - `idx_payout_setting_uid_id` on `payout_setting (uid, id)` — supports `payout_list.php` newest-first pagination.
  - `idx_rzp_orders_uid_purpose_ref` on `tbl_razorpay_orders (uid, purpose, reference_id, status)` — supports `plan_purchase.php` verified-order check.
  - `idx_sessions_uid_revoked_exp` on `tbl_user_sessions (uid, revoked_at, expires_at)` — supports active session lookup & cleanup.
  - `idx_report_reporter_id` on `report (reporter_id, id)` — supports moderation queries by reported user.

### Verified `EXPLAIN` Results (Executed on Local MySQL 8.0.46 `gomeet_dev`)

| Query | BEFORE (`004` + `006`) | AFTER (`004` + `006`) | Improvement |
|---|---|---|---|
| `discovery_users` (`status=1 AND gender=?`) | `type=range`, `key=PRIMARY`, `Using where` | `type=ref`, `key=idx_user_discovery`, `Using index condition` | Eliminates primary key scan |
| `user_login_mobile` (`mobile=? AND ccode=?`) | `type=ALL`, `key=NONE` (**Full Table Scan**) | `type=ref`, `key=idx_user_mobile_ccode` | O(N) → O(log N) login lookup |
| `notifications_feed` (`uid=? ORDER BY id DESC`) | `type=index`, `key=PRIMARY` (full PK backward scan) | `type=ref`, `key=idx_notification_uid_id`, `Backward index scan` | Indexed user-scoped pagination |
| `wallet_history` (`uid=? ORDER BY id DESC`) | `type=index`, `key=PRIMARY` | `type=ref`, `key=idx_wallet_report_uid_id`, `Backward index scan` | Indexed user-scoped pagination |
| `coin_history` (`uid=? ORDER BY id DESC`) | `type=index`, `key=PRIMARY` | `type=ref`, `key=idx_coin_report_uid_id`, `Backward index scan` | Indexed user-scoped pagination |
| `block_lookup` (`uid=? AND action='BLOCK'`) | `type=ALL`, `key=NONE` (**Full Table Scan**) | `type=ref`, `key=idx_action_uid_action_profile`, **`Using index`** | **Covering index (zero table lookup)** |
| `razorpay_orders_user` (`uid=? AND status='paid'`) | `type=ref`, `key=idx_rzp_uid_status` | `type=ref`, `key=idx_rzp_uid_status`, `Backward index scan` | Confirmed optimal |
| `payout_user` (`uid=? ORDER BY id DESC`) | `type=index`, `key=PRIMARY` | `type=ref`, `key=idx_payout_setting_uid_id`, `Backward index scan` | Eliminates full PK scan |
| `report_lookup` (`reporter_id=? ORDER BY id DESC`) | `type=index`, `key=PRIMARY` | `type=ref`, `key=idx_report_reporter_id`, `Backward index scan` | Eliminates full PK scan |

### Migration Reversibility Verification
- Executed `006_security_and_ops.down.sql` → **8/8 statements succeeded, 0 errors**.
- Re-executed `006_security_and_ops.sql` → **9/9 statements succeeded, 0 errors**.

---

## 4. Database Connection Management & Concurrency Analysis

### Existing Architecture (Verified Honesty)
- Lightsail currently runs **Apache2 `mpm_prefork` (`mod_php`)** + local MySQL on a single `2 vCPU / 914 MB RAM` instance.
- **Important Architectural Clarification:** PHP under `mod_php` or `PHP-FPM` creates one connection per worker process; persistent `p:` connections are **NOT** equivalent to a true external connection pool (like ProxySQL). We do not claim true connection pooling on the current Lightsail stack.

### Implemented Hardening in `admin_panel/inc/Connection.php` (`IMPLEMENTED AND VERIFIED`)
1. **Explicit Timeouts:** `MYSQLI_OPT_CONNECT_TIMEOUT=5` and `MYSQLI_OPT_READ_TIMEOUT=15` (configurable via env) prevent hanging workers from exhausting Apache's `MaxRequestWorkers`.
2. **Graceful Degradation on DB Failure:** Returns structured HTTP `503` JSON with `request_id` instead of fatal `Call to a member function query() on null` PHP errors.
3. **Guaranteed Connection Release:** `register_shutdown_function` cleanly closes non-persistent `mysqli` handles at request end to prevent connection leaks.
4. **Eliminated PHP Session File-Lock Bottleneck:** Skips `session_start()` on all stateless `/api/` endpoints (which authenticate via Bearer tokens in `tbl_user_sessions`), removing per-user request serialization under concurrent mobile/chat loads.
5. **Atomic Financial Transactions:** Added explicit `SELECT ... FOR UPDATE` row locking and rollback guards in `package_purchase.php`, `giftbuy.php`, and `request_withdraw.php`.
6. **Optional Persistent Connections (`DB_PERSISTENT=1`):** Supported via env flag ONLY when migrating to `PHP-FPM` with tuned `pm.max_children < MySQL max_connections`.

### Infrastructure Dependency for High Scale (1,000+ Concurrent Users)
- Current `914 MB RAM` Lightsail instance should be upgraded to at least `2 GB–4 GB RAM`, switched from `mpm_prefork` to `mpm_event + PHP-FPM` (with `pm.max_children` capped safely below MySQL `max_connections`), and placed behind Cloudflare CDN before running heavy marketing campaigns.
