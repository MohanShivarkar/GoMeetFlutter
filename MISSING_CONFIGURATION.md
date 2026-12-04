# Missing and Unverified Configuration

Configuration status is based on this checkout and the local development setup. Do not put secrets in this repository.

| Integration | Current evidence | Missing or unverified |
|---|---|---|
| PHP API / MySQL | PHP API source and `database/gomeet_schema.sql` are present. A local `gomeet_local` database is configured outside the repository. | Production/local environment parity and authenticated user journeys remain unverified. Local API URL should be selected with the existing `API_BASE_URL` and `API_BASE_URL_API` build defines. |
| Firebase | Flutter Firebase options target project `lovecloud-bc2f8`; local app uses the cloud project. | Enabled Auth providers/domains, deployed Firestore/Storage configuration, and production parity are not verified. No local Firebase Emulator setup was established. |
| Agora | Agora call implementation and web bridge are present. | App ID, token issuance/backend configuration, and browser permissions are not verified. Calls must not be reported working until configured and tested. |
| Payments | Razorpay and other provider integrations are present in the codebase. | Sandbox credentials, webhook/signature validation, and successful/failed transaction confirmation are not verified. Do not run real transactions. |
| SMS / phone OTP | Firebase phone-auth code and PHP OTP endpoints are present. | Firebase provider/domain settings, SMS provider credentials, delivery, and quota behavior are not verified. |
| Notifications | OneSignal app identifier is defined in Flutter config; Firebase Messaging code is present. | Provider/server credentials, web push/VAPID setup, service-worker handling, token refresh, and click routing are not verified. Privileged credentials must remain server-side. |

Treat these as blockers only for the relevant feature. Continue implementing and validating unrelated local functionality where possible.
