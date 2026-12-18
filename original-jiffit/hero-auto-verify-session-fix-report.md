# Hero Auto-Verify and Session Fix Report

Date: 2026-07-13
Branch: `feature/project-brain-remediation`
Repository: `jiffit-hero-app`

## Outcome

The Hero OTP screen now auto-verifies at six digits with no visible Verify button. Screen and provider single-flight guards coalesce duplicate callbacks, successful verification is latched, and navigation can occur only once. The app now routes and restores sessions from the backend access-level contract, synchronizes interceptor refresh results into Riverpod state, and disconnects operational services when auth is cleared.

No live SMS was sent and no deployed-service change was performed during implementation.

## Auth-state navigation

Immediate OTP success and app-restart restoration use the same `heroAuthDestination` function:

| Backend access level | Destination |
| --- | --- |
| `VERIFIED` | `/home` |
| `ONBOARDING` | Exact `/onboarding/{onboardingStep}` route |
| `PENDING` | `/pending` |
| `REJECTED` | `/pending`, where the existing screen renders rejection/contact-HR content |
| Unknown/blocked | `/access-blocked` |

Structured verification errors for inactive, blacklisted, suspended, deleted, or unavailable accounts route directly to the access-blocked screen.

## OTP submission and retry behavior

- Six-digit `onCompleted` remains the only submit trigger.
- The visible Verify button was removed.
- A screen-level guard ignores callbacks while verification is active or after success.
- A provider-level in-flight future coalesces rapid duplicate calls.
- Screen and provider success latches prevent late duplicate responses and repeat navigation.
- Failed verification releases both guards and permits correction/retry.
- Send-OTP and verify-OTP include the stable installation ID.
- Dio never automatically replays send-OTP, verify-OTP, refresh, or logout POSTs.
- The resend control parses backend `retryAfterSeconds`, supports multi-minute countdown text, and never auto-resends.

## Session behavior

- Access token, refresh token, Hero profile, and canonical auth outcome are persisted as one required session set.
- Partial or corrupt sessions are cleared during load.
- A failed required write rolls back the session and produces a session-setup error, not an invalid-OTP message.
- Language synchronization and FCM registration run outside the critical verification path; either may fail without turning successful OTP verification into login failure.
- A complete cached session is preserved on timeout/offline restoration failures.
- Definitive 401/403/410 or structured blocked-state denial clears credentials and FCM token state.
- Refresh success updates storage and publishes an event that updates the Riverpod auth provider.
- Refresh failure or blocked-state response clears storage and publishes an event that immediately removes auth state.
- `/me` consumers were updated for the canonical response envelope, including the personal/financial profile screen.

## Socket, location, and logout behavior

- The global socket manager connects only when `accessLevel == VERIFIED`.
- Losing verified access or clearing auth disconnects Socket.IO and stops Firestore location tracking.
- Logout attempts FCM/device unregister and backend refresh-token revoke, but always completes local cleanup if either network call fails.
- Logout clears the stored auth set and FCM token, emits session-cleared state, disconnects socket/location through the global auth listener, clears booking/team alerts, and resets onboarding/referral state.
- The phone screen clears an omitted referral code, preventing an account switch from inheriting a prior code.

## Files changed for this fix

### Runtime

- `lib/core/api_client.dart`
- `lib/core/api_endpoints.dart`
- `lib/core/app_language.dart`
- `lib/core/auth_exceptions.dart`
- `lib/core/constants.dart`
- `lib/core/global_socket_manager.dart`
- `lib/core/hero_session_events.dart`
- `lib/core/hero_session_store.dart`
- `lib/core/otp_error_message.dart`
- `lib/core/router.dart`
- `lib/core/session_storage.dart`
- `lib/features/auth/models/hero_auth_outcome.dart`
- `lib/features/auth/otp_verification_single_flight.dart`
- `lib/features/auth/providers/auth_provider.dart`
- `lib/features/auth/screens/access_blocked_screen.dart`
- `lib/features/auth/screens/otp_screen.dart`
- `lib/features/auth/screens/phone_screen.dart`
- `lib/features/auth/screens/splash_screen.dart`
- `lib/features/onboarding/providers/onboarding_provider.dart`
- `lib/features/profile/screens/personal_financial_screen.dart`

### Tests and report

- `test/api_client_auth_retry_test.dart`
- `test/auth_provider_test.dart`
- `test/hero_auth_outcome_test.dart`
- `test/hero_session_store_test.dart`
- `test/onboarding_logout_reset_test.dart`
- `test/otp_error_message_test.dart`
- `test/otp_screen_contract_test.dart`
- `test/otp_verification_single_flight_test.dart`
- `test/support/hero_auth_test_support.dart`
- `hero-auto-verify-session-fix-report.md`

Pre-existing unrelated `.gitignore` changes and untracked reports were preserved.

## Test coverage

The 24 passing Flutter tests cover:

- sensitive auth POST non-replay
- refresh storage/provider synchronization
- provider and screen single-flight behavior
- six-digit auto-submit contract and no Verify button
- success latch/navigation-once behavior
- failed verification retry
- every auth-state destination and immediate/restart parity
- multi-minute retry metadata
- complete/partial/failed session persistence behavior
- language failure outside login success
- transient restore preservation and definitive denial cleanup
- local logout despite revoke failure
- device-removal attempt
- onboarding/referral reset for account switching

## Validation results

- `flutter analyze`: completed with the same 22 pre-existing info-level findings documented before this fix. There are 0 errors, 0 warnings, and 0 new findings in the changed OTP/session code. Flutter returns exit code 1 when info findings are present.
- `flutter test`: PASS. 24 tests passed, 0 failed.
- `flutter build apk --debug`: PASS.
- APK: `build/app/outputs/flutter-apk/app-debug.apk`
- No live SMS request was made.

## Remaining product-policy decisions

- `REJECTED` currently uses the existing rejection/contact-HR content in `PendingScreen`. A future reapply flow needs a product-approved screen and backend endpoint before navigation or edit access should change.
- Pending sessions retain the existing personal/financial/document collection flow; they do not receive operational or socket access.

## Readiness decision

Ready for coordinated staging validation with the matching backend contract. The implementation removes duplicate verification paths, gates operational behavior by backend access level, preserves secure OTP behavior, builds successfully, and has targeted regression coverage. Production release still requires the normal mobile/backend coordinated rollout and product confirmation for any future rejected-Hero reapply policy.
