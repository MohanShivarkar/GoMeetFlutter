# LoveCloud (GoMeet) — Production Security & Go-Live Checklist

All items below are strictly separated into **Ready Locally** vs **Manual Production Actions Requiring Explicit Approval**. No production systems, databases, DNS records, or Firestore rules were modified during this hardening campaign.

---

## Phase A — Pre-Deployment Backup & Preparation (REQUIRES EXPLICIT PRODUCTION APPROVAL)

- [ ] **Create Lightsail Snapshot & MySQL Backup**
  ```bash
  mysqldump -u <db_user> -p <db_name> > ~/backup_pre_hardening_$(date +%F_%H%M).sql
  ```
- [ ] **Confirm PHP Extensions on Lightsail**
  - Verify `openssl`, `curl`, `mysqli`, `mbstring`, and `json` are enabled (`php -m`).
- [ ] **Confirm Apache Modules on Lightsail**
  - Enable compression & header modules if not already active:
    ```bash
    sudo a2enmod deflate headers expires rewrite
    # Optional if installed: sudo a2enmod brotli
    sudo systemctl reload apache2
    ```
  - Ensure `AllowOverride All` is enabled for `/var/www/html/app` and `/var/www/html/api` so `.htaccess` caching/security rules take effect.

---

## Phase B — Production Secrets & Environment Configuration (EXTERNAL CONFIGURATION PENDING)

Configure these in Apache VirtualHost (`SetEnv`) or server-only config (NEVER commit to Git):

- [ ] **`RAZORPAY_WEBHOOK_SECRET` (or `tbl_setting.razorpay_webhook_secret`)**
  - Generate a strong secret in **Razorpay Dashboard → Settings → Webhooks** pointing to `https://lovecloud24.com/api/razorpay_webhook.php` (events: `payment.captured`, `order.paid`).
  - Store the exact secret in `tbl_setting.razorpay_webhook_secret` or `SetEnv RAZORPAY_WEBHOOK_SECRET "..."`.
- [ ] **`LOVECLOUD_MFA_KEY`**
  - Generate a 32-byte random hex key (`openssl rand -hex 32`) and set `SetEnv LOVECLOUD_MFA_KEY "..."` for stable AES-256-GCM encryption of TOTP 2FA secrets.
- [ ] **`LOVECLOUD_ALLOWED_ORIGINS`**
  - Set `SetEnv LOVECLOUD_ALLOWED_ORIGINS "https://lovecloud24.com"` to lock down API CORS origins.
- [ ] **`LOVECLOUD_ENV`**
  - Set `SetEnv LOVECLOUD_ENV "production"`.
- [ ] **`firebase_service_account.json`**
  - Confirm `/var/www/html/admin_panel/inc/firebase_service_account.json` exists with `chmod 600` (owned by `www-data`), required for FCM Web Push AND `firebase_custom_token.php`.

---

## Phase C — Database Migration & Code Deployment (REQUIRES EXPLICIT PRODUCTION APPROVAL)

- [ ] **Apply Migration 006 on Production MySQL**
  ```bash
  mysql -u <db_user> -p <db_name> < admin_panel/migrations/006_security_and_ops.sql
  ```
  - Rollback script verified locally: `admin_panel/migrations/006_security_and_ops.down.sql`.
- [ ] **Deploy Hardened PHP Backend** (`admin_panel/api/`, `admin_panel/inc/`, `admin_panel/api/.htaccess`)
- [ ] **Deploy Release Flutter Web PWA** (`build/web/*` including `build/web/.htaccess`) to `/var/www/html/app/`
- [ ] **Verify Health & Feature Flags Endpoints Immediately After Deploy**
  - `GET https://lovecloud24.com/api/health.php` → Expect HTTP `200`, `"status": "healthy"` (or `"degraded"` only if Razorpay is intentionally in test mode), zero leaked secrets.
  - `GET https://lovecloud24.com/api/feature_flags.php` → Expect HTTP `200`, `"source": "database"`, 8 flags returned.

---

## Phase D — Staged Strict Enforcement (ONLY AFTER Phase C is Live & Verified)

- [ ] **Verify Firebase Custom Token Auth in Production**
  - Sign in on a test account and confirm `POST /api/firebase_custom_token.php` returns `200` and browser signs into Firebase Auth (`auth.currentUser.uid == uid`).
- [ ] **Run Firestore Emulator Rules Test Locally/CI**
  ```bash
  firebase emulators:exec "node test/firestore/firestore_rules.test.mjs"
  ```
- [ ] **Deploy `firestore.rules.strict` to Firebase** (REQUIRES EXPLICIT PRODUCTION APPROVAL)
  - Copy `firestore.rules.strict` → `firestore.rules` (after verifying active users have updated PWA build) and publish via `firebase deploy --only firestore:rules`.
- [ ] **Enable Strict Chat Media Authorization**
  - Once active users are on the updated PWA build passing Bearer/signed URLs, set `SetEnv LOVECLOUD_REQUIRE_MEDIA_AUTH "1"` in Apache and reload.

---

## Phase E — Operations, CDN & Process Recovery (EXTERNAL CONFIGURATION PENDING)

- [ ] **Configure Uptime Monitoring & Alerting**
  - Poll `https://lovecloud24.com/api/health.php` every 60 seconds (e.g., UptimeRobot / BetterStack / CloudWatch Synthetics); alert on HTTP `503` or `> 3s` response time.
- [ ] **Verify Service Auto-Recovery on Lightsail**
  - Confirm `systemd` restart policies (`Restart=on-failure`, `RestartSec=5`, `StartLimitBurst=5`) on `apache2.service` and `mysql.service` so crashes recover safely without uncontrolled restart loops.
- [ ] **Enable Cloudflare CDN (Optional Recommended)**
  - Point DNS through Cloudflare with `/api/*` set to **Bypass Cache** and `/app/*` respecting origin `Cache-Control` headers.
- [ ] **Operator Runbook — Disabling a Feature Without Redeploying**
  - To disable any feature immediately (takes effect within **60s** server cache / **5m** client cache):
    ```sql
    UPDATE tbl_feature_flags SET enabled = 0 WHERE flag_key = 'video_calling' AND environment = 'production';
    ```
  - To re-enable: set `enabled = 1`.
- [ ] **Razorpay Live Switch**
  - Replace test keys with live keys (`rzp_live_...`), set live webhook secret, and run one small ₹1 live verification transaction + refund before public announcement.
