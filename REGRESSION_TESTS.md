# Regression Test Record

Only record an end-to-end journey as passing after executing it against the real integration used by the app. No production account or payment should be used.

## Current checks

| Scenario | Expected result | Actual result | Status |
|---|---|---|---|
| Full `flutter analyze` | No analyzer errors | Not rerun project-wide this pass; prior run reported 844 issues (44 errors, 39 warnings, 761 infos). | Fail (prior run) |
| Targeted `dart analyze` on the discovery/match Dart files | No analyzer errors in changed files | 0 errors; 70 warnings/info diagnostics remain (mostly existing deprecations, `print`, and async-context findings). Command exited 0. | Pass with existing warnings |
| `flutter test` | All test files load and pass | 50 passed; 4 test files failed to load: `offline_banner_test.dart` has connectivity stream type mismatches; two PWA tests cannot resolve `package:test/test.dart`; `widget_test.dart` references missing `MyApp`. | Fail |
| PHP syntax checks for discovery/match APIs and helper | All changed PHP files parse | Passed for all checked endpoints/helper | Pass |
| `flutter test test/features/like_action_result_test.dart` | Action response flags are parsed and invalid results cannot report matches | 3 tests passed | Pass |
| `flutter build web --release --no-wasm-dry-run` | Release web build completes | Passed after discovery/match changes | Pass |
| Authentication/session code path | Persist session and attempt Firestore directory sync before publishing auth success | Implemented and compiled; no live account/browser journey run | Pending E2E |
| Location denied/unavailable | Registration remains possible without fabricated coordinates; discovery omits distance calculations and shows unavailable distance | PHP syntax checks passed; modified Dart files have no analyzer errors; release web build passed. Browser/database journey not run. | Pending E2E |
| New user journey | Registration → login → onboarding → profile/photo → discovery | Not run | Blocked: requires interactive non-production account and API/backend |
| Matching journey | Two users like one another and see a persistent match | Passed against two local signup-created accounts through the local PHP APIs. Browser login/restart was not exercised. | Pass (local API; UI E2E pending) |
| Chat journey | Send/receive, unread/read state, refresh persistence | Not run | Blocked: requires two accounts and Firebase interaction |
| Call journey | Initiate, receive, accept, communicate, end | Not run | Blocked: Agora configuration and supported browser/device verification |
| Account/settings journey | Update, logout, login, verify persisted settings | Not run | Pending |
| Sandbox payment journey | Complete/cancel sandbox flow and verify entitlement | Not run | Blocked: sandbox credentials and backend confirmation setup |

## Current implementation pass

| Scenario | Expected result | Actual result | Status |
|---|---|---|---|
| Login/registration and web directory sync | Session is durable and existing `datingUser` sync is attempted before auth completion | Code ordering validated; Firebase/API interaction not exercised. Two local PHP-only discovery test accounts were created; no Firebase account was created. | Blocked: no emulator or designated non-production Firebase accounts. |

## Discovery, likes, and matching implementation pass

| Scenario | Expected result | Actual result | Status |
|---|---|---|---|
| Discovery eligibility and preferences | Exclude self, unavailable/non-real profiles, liked/passed profiles and either-direction blocks; preserve gender, age, radius, and explicit filters | Passed with two accounts created through local signup. Tested self-exclusion, stored gender preference, age filter, explicit gender override, and that viewing a profile does not hide it. | Pass (local API) |
| Missing location | Discovery continues; distance is shown as unavailable and radius is not applied without coordinates | Passed with empty stored/request coordinates and a positive radius filter; profile remained discoverable with `Distance unavailable`. | Pass (local API) |
| One-way and repeated like | First like stays one-way; repeats do not add duplicate directional actions | Passed: first like did not match; incoming-like listing updated; repeated likes retained exactly one action row in each direction. | Pass (local API + DB count) |
| Reciprocal like and persistence | Second user's like creates one match; both users' match lists retain it after refresh | Passed: only the reciprocal action reported `match_created=true`; repeats reported false; both `favourite.php` and fresh `home_data.php` reads showed the match for both users. Browser/app restart was not exercised. | Pass (local API persistence) |
| Pass and block | Pass removes mutual status for that user; blocked profiles are hidden and cannot be liked | Passed: pass removed the match from both lists and discovery, appeared in passed history, and an empty discovery list was returned. Block/unblock, duplicate block, and blocked-like rejection also passed. | Pass (local API) |
| Unavailable profile | Inactive profiles cannot be liked | Passed: marking the local test profile inactive caused the like endpoint to return 404; status was restored afterward. | Pass (local API) |
| MySQL schema | Reuse existing relationship tables; do not add a match table or schema changes | Local schema review confirmed directional `tbl_action` rows and no match table/composite pair constraint. No schema change was made. Two local signup records remain; test relationship rows were cleared after checks. | Pass |
| PHP syntax | All changed APIs/helper parse | Passed for 9 API files and `admin_panel/inc/DiscoveryMatch.php`. | Pass |
| Focused Flutter response tests | Match flags reflect only successful API actions | 3 tests passed. | Pass |
| Targeted Dart analysis | No compile/analyzer errors in changed Flutter files | 0 errors; 70 warnings/info diagnostics; command exited 0. | Pass with existing warnings |
| Release web build | Web release build completes | `flutter build web --release --no-wasm-dry-run` passed. | Pass |
| Required two-account journey | A discovers/likes B; only B's reciprocal like creates one durable match; fresh reads, repeat-like, pass, block/unavailable cases work | Passed against two independent local signup-created accounts via the local PHP API. All relationship rows created for the test were cleared afterward; accounts remain local. The UI/browser/Firebase chat journey was not run. No production endpoint was contacted. | Pass (API E2E; UI/chat verification pending) |
