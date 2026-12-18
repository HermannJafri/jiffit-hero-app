# Hero OTP Login and Gating Investigation Report

Date: 2026-07-13

## Executive Summary

### What is working

- Hero send and verify use the shared hardened OTP service under a separate `HERO` context.
- Challenges are hashed, expire, are consumed once, and are protected by cooldown, request limits, attempt limits, and lockout.
- A replayed correct OTP returns `OTP_ALREADY_USED`; this is correct backend security behavior.
- Fast2SMS delivery failures are converted to `OTP_DELIVERY_FAILED` without exposing provider details.
- The app parses the returned Hero and tokens for the normal successful response.
- A verified Hero routes to Home; `PENDING_APPROVAL` routes to Pending; a newly created `INCOMPLETE` Hero routes to onboarding.
- Primary booking REST handlers and socket rooms derive Hero identity from the signed token instead of accepting another Hero ID from the app.

### What is broken

- The OTP screen has two verification triggers: six-digit `onCompleted` and a visible Verify button. There is no screen in-flight guard, provider single-flight operation, success latch, or navigation-once latch.
- The global 401 interceptor can replay the verify-OTP POST after refreshing a stale session.
- Backend Hero verification, refresh, `/me`, and authentication middleware do not enforce `isActive`, `isBlacklisted`, `deletedAt`, or allowed Hero status.
- Inactive, blacklisted/suspended, rejected, and soft-deleted Heroes can receive OTPs and tokens. Their refresh tokens also remain usable while their row exists.
- The app does not model `isActive` or `isBlacklisted`, and maps every status other than `VERIFIED` and `PENDING_APPROVAL` to onboarding.
- `REJECTED` and `SUSPENDED` Heroes therefore enter onboarding instead of a rejection/access-blocked screen. A verified but inactive/deleted record can enter Home because the app only checks `status`.
- The app ignores backend `retryAfterSeconds`, always starts a local 30-second resend timer, and does not display the actual lockout/window duration.
- Token/profile persistence is not atomic. Setter results are ignored and partial credentials are not rolled back.
- Language synchronization happens after authentication state is set but before `verifyOtp` returns. A local failure can produce a generic error and suppress navigation after backend verification succeeded.
- Session restoration clears a valid session for every exception, including transient network failure. Conversely, interceptor-driven session clearing does not update Riverpod auth state or immediately disconnect the socket.
- Logout does not revoke backend refresh tokens and does not reset the onboarding provider. A later account in the same process can inherit referral/onboarding state.
- Hero OTP requests do not send the installation/device ID, so the backend device-scope request limit is not applied to normal Hero App requests.

### Main risks

1. The same OTP can be submitted twice, yielding a successful first response followed by `OTP_ALREADY_USED`.
2. Disabled, blocked, rejected, or deleted Heroes can obtain general Hero tokens and reach routes guarded only by token type.
3. A correctly verified OTP can be followed by generic app failure, partial session storage, stale navigation, or no navigation.
4. Pending and restored sessions can remain stale after an interceptor clears local credentials.

Both backend and Hero App changes are required.

## Current Hero Authentication Flow

1. Splash waits two seconds, calls `AuthNotifier.loadFromStorage`, refreshes app settings, enforces device permissions, then routes from cached/refreshed `Hero.status`.
2. With no restored Hero, Welcome shows `Get Started` and `Login as existing Hero`. Both buttons open the same phone screen; no mode is sent to the backend.
3. Phone validates an Indian mobile number and terms acceptance. An optional referral is stored only in the in-memory onboarding provider.
4. `AuthNotifier.sendOtp` posts only `phone` to `/auth/hero/send-otp`. It does not send the installation/device ID.
5. Backend creates a `HERO` OTP challenge and calls the shared SMS delivery path. It does not look up or disclose Hero existence.
6. The OTP screen starts a fixed 30-second local timer.
7. Entering six digits calls `_verify()` automatically. The visible `Verify & Continue` button calls the same method.
8. `AuthNotifier.verifyOtp` posts phone, OTP, and optional referral to `/auth/hero/verify-otp`.
9. Backend consumes the valid challenge first, then finds the Hero by unique phone. If absent, it creates an `INCOMPLETE` Hero. It performs no active/blocked/deleted/status gate.
10. Backend creates and stores a hashed refresh token, fetches the full Hero with city/hub, and returns `{ hero, accessToken, refreshToken }`.
11. The app parses the response, writes access token, refresh token, and full Hero JSON to SharedPreferences, updates auth state, synchronizes language, and starts FCM registration in the background.
12. The OTP screen routes by locally derived status:
    - `VERIFIED` -> `/home`
    - `PENDING_APPROVAL` -> `/pending`
    - every other status -> `/onboarding/language`
13. GlobalSocketManager connects whenever `hero` and `accessToken` are non-null, including incomplete, pending, rejected, and suspended sessions.
14. Pending polls `/auth/hero/me` every ten seconds. Verification transitions to a success screen and then Home. Rejection is displayed only when the user is already on Pending and the refreshed state reaches `REJECTED`.
15. On restart, Splash uses a different fallback: every non-verified/non-pending status opens `/onboarding/name`, skipping the language step.

## Hero Account-State Matrix

This table separates actual behavior from the safe intended behavior inferred from the stated product rules. The code does not currently define structured account-gating outcomes.

| Hero state | Send OTP allowed now | Verify allowed / tokens now | Current app destination | Current backend response | Safe intended behavior |
|---|---|---|---|---|---|
| No Hero record | Yes | Yes; creates one `INCOMPLETE` Hero and issues general tokens | Language onboarding immediately; Name onboarding after restart | Success with raw Hero and both tokens | Create one draft after ownership proof, return explicit onboarding fields, and restrict operational APIs until verified |
| `INCOMPLETE` draft | Yes | Yes; tokens issued | Language immediately; Name after restart | Success with raw Hero and tokens | Resume the exact required onboarding step |
| `PENDING_APPROVAL` | Yes | Yes; tokens issued | Pending | Success with raw Hero and tokens | Pending screen with explicit application status; operational APIs restricted |
| `VERIFIED`, active, not blacklisted | Yes | Yes; tokens issued | Home | Success with raw Hero and tokens | Main app |
| Inactive Hero | Yes | Yes; no `isActive` check | Determined only by status; a `VERIFIED` inactive Hero reaches Home | Success; no structured gate | Structured inactive/suspended outcome; no general operational access |
| Blacklisted Hero | Yes | Yes; blacklist currently also sets `SUSPENDED` and inactive | Onboarding, because `SUSPENDED` is unrecognized | Success; no structured gate | Structured blocked outcome; no general operational access |
| `REJECTED` application | Yes | Yes; tokens issued | Onboarding after OTP/restart; rejection UI only if status changes while already on Pending | Success; no explicit rejection fields beyond raw Hero | Rejection/reapplication screen using explicit status and reason policy |
| `SUSPENDED` | Yes | Yes; tokens issued | Onboarding | Success; no structured gate | Suspended/access-blocked screen; no general operational access |
| Soft-deleted/deletion-requested | Yes | Yes; lookup ignores `deletedAt` and deletion flags | Status-dependent | Success; no structured gate | Structured unavailable/deleted outcome and refresh revocation |

The current `softDeleteHero` implementation sets inactive plus `INCOMPLETE` but does not populate `deletedAt`; nevertheless, OTP lookup would also ignore a non-null `deletedAt` if one existed.

## OTP Submission Analysis

### Verify call sites

Only one app API call site exists: `AuthNotifier.verifyOtp`. It is invoked from `_OtpScreenState._verify`.

`_verify` has two UI entry points:

1. `PinCodeTextField.onCompleted`
2. `Verify & Continue` button

No keyboard `onSubmitted`, provider listener, route redirect, widget-build callback, or lifecycle callback directly calls verification.

### Auto-submit and button behavior

- Six digits auto-submit.
- A visible Verify button remains enabled until an auth-state rebuild observes loading.
- `JiffitButton` disables itself when `loading=true`, but this is UI timing protection rather than a strict operation guard.
- Failed verification leaves the entered OTP editable and allows later retry, which is correct.

### Retry/interceptor behavior

The global Dio interceptor handles every 401. If a refresh token exists, it refreshes the access token and retries the original `RequestOptions`, including POST bodies. Verify OTP is not excluded and is not marked non-retryable. The backend verify route normally does not emit 401, but a proxy/auth-policy change or unexpected 401 would make the sensitive POST replayable.

### Duplicate-submission risk

| Scenario | Risk |
|---|---|
| Rapid Verify button taps | Reduced by loading rebuild, but not protected by a strict screen/provider operation guard |
| `onCompleted` followed by button tap | Confirmed race window; both call `_verify` |
| Widget rebuild | No direct submit from `build`; PinCode callback behavior is not latched by the app |
| Slow network | Increases dual-trigger window |
| 401 retry | Verify POST is eligible for automatic replay |
| Late response after leaving screen | Provider can persist/login, but `mounted=false` prevents navigation, causing authenticated state with no intended destination |
| Background/foreground | No lifecycle submit call, but no success latch protects late callbacks |

The backend correctly allows only one challenge consumption. Therefore duplicate client requests produce the exact symptom under investigation: one request can succeed and a later identical request can receive `OTP_ALREADY_USED`.

## Backend Findings

### Routes

- `POST /api/v1/auth/hero/send-otp`
- `POST /api/v1/auth/hero/verify-otp`
- `POST /api/v1/auth/hero/refresh`
- `GET /api/v1/auth/hero/me`
- `PATCH /api/v1/auth/hero/fcm-token`
- `DELETE /api/v1/auth/hero/fcm-token`

### Hero lookup and OTP-consumption ordering

`verifyHeroOtp` calls the shared `verifyOtp` first. The challenge is consumed before Hero lookup, creation, referral backfill, token creation, and full-profile fetch. Unlike the former Customer bug, the service does not return null for an unknown phone: it creates an `INCOMPLETE` Hero. The controller's generic `Invalid or expired OTP` null branch is therefore normally unreachable.

A verified-then-generic failure remains possible if Hero creation/referral backfill, refresh-token persistence, full-Hero fetch, or an unexpected server error fails after consumption.

### Account-state gating

There is no check for:

- `isActive`
- `isBlacklisted`
- `deletedAt`
- `deleteRequestedAt`
- `SUSPENDED`
- `REJECTED`
- allowed onboarding/application states

The same is true for refresh-token issuance/refresh and `/me`. `authenticateHero` validates JWT signature and `type=hero` only; it does not hydrate the database Hero or enforce current status. Many operational routes use only this middleware.

Primary booking handlers correctly derive the Hero ID from the JWT and pass it into ownership-filtered service calls. Socket room joining also prevents joining another Hero room. This is good horizontal-authorization behavior, but it does not solve disabled-account or pre-verification access.

### Response contract

Verify returns the raw full Hero plus access and refresh tokens. It does not return explicit fields such as:

- `isVerified`
- `requiresOnboarding`
- `onboardingStep`
- `applicationStatus`
- `profileComplete`
- `accessLevel`

Only OTP security failures have structured OTP codes. Hero account-state failures have no structured contract because those states are not rejected or gated.

### Refresh and logout

Refresh checks JWT validity, the stored refresh-token hash, expiry, and Hero existence. It does not check current account eligibility. There is no backend logout/revoke endpoint in the inspected Hero auth routes. Local logout removes local credentials, but previously issued refresh tokens remain valid until expiry or database cleanup.

## Hero App Findings

### Response parsing and navigation

The Hero model safely defaults missing `status` to `INCOMPLETE` and tolerates nullable profile/hub fields. The app derives routing only from raw `status`; it does not parse active/blacklist/deletion state or explicit onboarding fields.

Immediate post-OTP routing and restart routing are inconsistent:

- Immediate incomplete/rejected/suspended -> Language
- Restart incomplete/rejected/suspended -> Name

Onboarding progress is held in an in-memory Riverpod provider and is not reconstructed from Hero profile completeness. A restart can lose the correct step.

### Token persistence and verified-but-not-logged-in causes

- Three SharedPreferences writes occur sequentially; Boolean success results are ignored.
- No rollback clears partial access/refresh/profile data on failure.
- Auth state is set before language sync completes.
- Language sync failure is caught as a verification failure even though tokens and Hero state may already be set.
- Leaving the screen while verify is in flight suppresses navigation after a successful provider update.
- FCM registration is background and swallowed, so it does not block navigation.
- Socket connection starts from auth state and does not block navigation, but it starts for every status rather than verified-only.

These paths can explain Fast2SMS success plus backend OTP verification success followed by generic app failure or no destination transition.

### Session restoration

The app optimistically loads cached Hero/token, then calls `/me`. Every exception clears tokens, cached Hero, and the local FCM token—even a temporary timeout or offline condition. If either the token or cached Hero is missing, the method returns without cleaning a partial session.

When the interceptor fails refresh, it clears persisted session data but does not update `AuthState`; screens and sockets can continue using stale in-memory state until another lifecycle event/restart. A successful interceptor refresh updates SharedPreferences but not the provider's `accessToken`, so a later socket rebuild can use the old token.

Pending-screen refresh swallows errors, which can leave stale pending/rejected/verified UI after session loss.

### Resend and errors

- Backend cooldown: 30 seconds.
- App default timer: 30 seconds.
- Backend can return longer `retryAfterSeconds` for request windows and lockouts.
- App ignores `retryAfterSeconds`, showing fixed generic text.
- Resend has a local `_resending` guard and does not auto-resend.
- Initial phone send relies on provider loading/UI rebuild and has no explicit local/provider single-flight guard.
- Hero App does not send a device ID, so device request limits are not engaged.
- Failed SMS delivery invalidates the challenge but does not roll back already-applied request count/cooldown. A delivery failure can therefore be followed by cooldown/rate-limit responses.
- Known OTP codes map to safe text; other backend, parsing, storage, and language failures become generic `Something went wrong`.

### Logout and account switching

Logout attempts device unregister, deletes local access/refresh/Hero data and the FCM token, then clears auth state. Auth-state listeners disconnect sockets and stop location tracking.

Gaps:

- Server refresh token is not revoked.
- A failure while clearing local session can prevent auth state from being cleared.
- Onboarding provider state is not reset.
- Referral code from a previous session can remain in memory. A later unknown Hero who enters no referral can submit the stale referral because OTP verification reads the shared onboarding provider.
- Other pending alert/provider caches are not explicitly reset by auth logout.

## Root Cause Analysis

### Confirmed issues

1. Dual OTP triggers with no strict single-flight/success/navigation latch.
2. Verify POST is eligible for automatic 401 replay.
3. Backend issues/refreshes tokens without current Hero account-state gating.
4. Rejected, suspended, inactive, blacklisted, and deleted semantics are not represented safely in app routing.
5. Fixed resend countdown ignores server retry duration.
6. Token/profile persistence is non-atomic and post-auth language failure is mislabeled as OTP failure.
7. Session restoration destroys credentials on transient errors and interceptor clearing leaves stale in-memory auth.
8. Device-scope OTP rate limiting is not used by the Hero App.
9. Logout does not revoke refresh tokens or reset onboarding/account-switch state.
10. Backend has no explicit profile-completeness/onboarding-step contract and does not validate completeness before moving an incomplete profile to pending.

### Likely issues

- Duplicate verification explains a first successful backend `verified` event followed by `OTP_ALREADY_USED` in staging.
- A local storage or language-sync failure can explain verified backend logs with generic app failure/no navigation.
- Slow network increases the probability of the dual-trigger race.
- Stale pending state can persist after a failed refresh/session clear.

### Unknowns

- Whether product policy intentionally allows an unknown number entered through `Login as existing Hero` to start a new application. Both Welcome buttons are currently labels for the same flow.
- Whether rejected Heroes may edit/reapply or must be fully denied.
- Whether pending/incomplete Heroes should receive a limited-scope token or a general Hero token.
- Whether staging contains records with non-null `deletedAt`; the current dashboard soft-delete path does not set it.
- Actual frequency of SharedPreferences/language failures on staging devices.

## Comparison With Customer OTP Issue

- **Duplicate verification:** Yes, the Hero App has the same class of duplicate-submission risk and currently has fewer protections than the remediated Customer App.
- **Successful verification followed by `OTP_ALREADY_USED`:** Yes, possible from dual UI submission or automatic POST replay. The backend security response is correct.
- **Exact verified-then-account-not-found bug:** No. Unknown Hero verification creates an `INCOMPLETE` Hero instead of returning a generic invalid-OTP error.
- **Verified-then-generic-error symptom:** Still possible from post-consumption database/token work and app parsing/storage/language setup.
- **Account-state gating:** Hero has a broader backend problem: restricted states are not gated at verification, refresh, middleware, or `/me`.

## Recommended Fix Plan

No fix was implemented during this investigation.

### Backend

1. Define a canonical Hero access-state contract covering onboarding, pending, verified, rejected, suspended, inactive, blacklisted, deletion-requested, and deleted.
2. Keep send-OTP existence-private.
3. After OTP ownership proof, return explicit `applicationStatus`, `requiresOnboarding`, `onboardingStep`, `profileComplete`, and `accessLevel` fields.
4. Decide whether incomplete/pending sessions use limited-scope tokens. Enforce verified/active/not-blacklisted/not-deleted status for operational routes and sockets.
5. Return structured safe account codes such as `HERO_INACTIVE`, `HERO_SUSPENDED`, `HERO_REJECTED`, and `HERO_DELETED` where policy denies authentication.
6. Apply the same database state checks during refresh and `/me`; revoke refresh tokens when a Hero is blocked, rejected under a deny policy, deactivated, or deleted.
7. Add a logout/revoke endpoint.
8. Make unknown-Hero creation/referral allocation concurrency-safe and define whether existing-login and new-application labels are merely UI labels.
9. Define and validate onboarding completeness before transition to `PENDING_APPROVAL`.
10. Preserve all current OTP controls and `OTP_ALREADY_USED` behavior.

### Hero App

1. Add screen and provider single-flight guards, a success latch, and navigation-once handling.
2. Keep six-digit auto-submit and remove the Verify button, or make it an inaccessible/non-duplicating fallback.
3. Explicitly exclude verify-OTP and other sensitive POSTs from interceptor replay.
4. Navigate exclusively from the explicit backend state contract, including rejected/suspended/inactive screens and exact onboarding step.
5. Parse `retryAfterSeconds`, update multi-minute countdowns, and send installation ID with OTP requests.
6. Make session persistence atomic; clear partial tokens and show a distinct post-auth session setup error.
7. Separate transient restoration failures from definitive 401/403/account-state failures.
8. Synchronize provider state and sockets when the interceptor refreshes or clears a session.
9. Reset onboarding/referral/alert state on logout and support clean account switching.
10. Revoke the backend session on logout before local cleanup, with safe local cleanup even when network revocation fails.

## Automated Test Gaps

### Backend missing tests

- Existing verified active Hero OTP login
- Unknown Hero creation and explicit onboarding response
- Incomplete and pending access scopes
- Inactive, blacklisted, suspended, rejected, deletion-requested, and deleted gating
- Refresh denial after status changes
- Refresh-token revocation/logout
- Concurrent unknown verification creates one Hero
- Account-state error after OTP ownership proof
- Operational route denial for non-verified Heroes
- REST authorization against another Hero's booking/team/profile data

### Flutter missing tests

- Six digits auto-submit exactly once
- `onCompleted` plus button/rapid callbacks cannot duplicate
- Failure releases the guard; success navigates once
- Verify POST is never replayed
- Every backend Hero state maps to the intended screen
- Retry countdown uses `retryAfterSeconds`
- Delivery failure does not resend automatically
- Atomic token/profile persistence and cleanup
- Transient versus definitive restoration failures
- Pending polling after session loss
- Logout resets onboarding/referral/provider/socket state
- Logout followed by a different Hero login
- FCM/device registration failure does not block login

Current Hero App tests cover only mobile validation/error text plus a placeholder smoke test.

## Manual Staging Test Plan

Use only designated, masked test Heroes and a controlled SMS/test configuration approved for staging.

1. Prepare one masked test record per state: incomplete, pending, verified active, rejected, suspended/blacklisted, inactive, and deletion-marked.
2. For each, request one OTP and verify once. Record only status codes, structured codes, route, and masked identifier.
3. Confirm verified active reaches Home once.
4. Confirm incomplete resumes the expected onboarding step after login and restart.
5. Confirm pending stays Pending after login and restart.
6. Confirm rejected/blocked/inactive/deleted states show their intended safe screens and cannot access operational endpoints.
7. Use UI automation/mock transport to fire rapid completion plus button callbacks and assert one verify request.
8. Simulate cooldowns and longer lockouts; verify server countdown display and no automatic resend.
9. Simulate delivery failure, timeout, token-write failure, language-sync failure, FCM failure, and socket failure separately.
10. Restart after successful login, logout, then log in as a different masked Hero. Confirm no old referral, Hero cache, notification, device, or socket state remains.
11. Attempt another Hero's booking ID and socket room using the designated test account; expect denial/not-found without data leakage.

No live SMS or staging mutation was performed in this investigation.

## Security Notes

- OTP replay prevention is working and must not be weakened.
- Send OTP currently preserves Hero existence privacy.
- Logs use hashed identifiers and do not print OTP values in the tested path.
- Horizontal booking/socket ownership is derived from the authenticated Hero identity in the primary inspected paths.
- Account-state authorization is insufficient: token signature/type is not equivalent to active, verified authorization.
- The full Hero response is cached in SharedPreferences. Because the backend returns the full model, this may include sensitive profile/financial fields; storage minimization and secure storage should be reviewed separately.
- No OTP, full phone number, API key, token, or raw provider response is included in this report.

## Safe Local Verification

- Backend `npm test`: passed, 77/77, using the guarded disposable `jiffit_test` configuration and simulated/mocked OTP delivery.
- Hero App `flutter test`: passed, 4/4. These tests do not exercise the auth flow.
- No live SMS was sent.
- No deployed database was accessed or modified.
- No runtime code was modified.
- No commit or push was performed.

## Decision

**BOTH FIXES NEEDED**
