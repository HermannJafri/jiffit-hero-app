# Hero App Staging Test Report

## Status

**BLOCKED BY DEPLOYED STAGING OTP DELIVERY**

The app and APK build successfully. Authenticated read-only Hero flows pass through the fixed local backend using real `jiffit_v2` data, but the deployed public backend cannot currently create a usable OTP challenge without successful SMS delivery.

## Configuration

- Branch: `feature/project-brain-remediation`.
- Default API: public DigitalOcean staging backend `/api/v1`.
- Optional override: `--dart-define=JIFFIT_API_BASE_URL=<url>`.
- Socket origin continues to derive from the centralized API URL.

## Validation

| Command | Result |
|---|---|
| `flutter pub get` | PASS; 98 incompatible newer versions reported |
| `flutter analyze` | FAIL gate; 22 info-level findings |
| `flutter test` | PASS; 1 smoke test |
| `flutter build apk --debug` | PASS; Java 8/deprecation warnings |

APK: `build/app/outputs/flutter-apk/app-debug.apk`.

## Tested Flows

- PASS: launch/build smoke and staging configuration.
- PASS through fixed backend: verified-hero OTP, profile, bookings, history, stats, attendance reads, support tickets, work schedule, refresh token.
- PASS SECURITY: another hero's booking returned 404.
- PASS CONTRACT: onboarding/profile documents, attendance multipart requests, accept/decline/on-the-way/arrived/start/complete, start OTP body, before/after photos, team, leaves, content, support, FCM token.
- BLOCKED: deployed public OTP, physical attendance/location/selfie, assigned booking mutations, invalid transition live probes, start-service OTP, images, completion/payment, notifications, socket UI, logout/reopen/session expiry.

## Confirmed Bug Impact

Hero and Customer OTP share the same delivery layer. The tested backend fix simulates only delivery while explicitly authorized temporary master mode is active and preserves all OTP protections. It must be deployed before Hero App staging acceptance.

## Files Changed

- `lib/core/api_endpoints.dart`
- `hero-app-staging-test-report.md`

Pre-existing `.gitignore` changes were preserved.

## Decision

Not ready for client staging testing until the backend OTP fix is deployed, Hero analyze debt is triaged, and a physical/emulator booking lifecycle including photos is completed.
