# Hero OTP Integration Report

Date: 2026-07-13
Branch: `feature/project-brain-remediation`
Live SMS: **NOT RUN**

## Verified Contract and Gating

- Request: `POST /api/v1/auth/hero/send-otp`
- Verify: `POST /api/v1/auth/hero/verify-otp`
- Refresh: `POST /api/v1/auth/hero/refresh`
- Verified heroes still enter the main app.
- Pending/submitted heroes remain on the pending screen.
- Draft/incomplete heroes remain in onboarding.
- Language selection and gating were not redesigned.
- Access/refresh tokens and cached Hero state remain persisted.
- Session restoration remains intact.
- Logout continues to unregister the device where possible, delete the local FCM token, and clear the local Hero session.
- The app contains no Fast2SMS endpoint, API key, or provider code.

## Confirmed Fixes

- Phone validation now requires exactly ten digits beginning with 6–9.
- Delivery, invalid, expired, consumed, cooldown, request-limit, attempt-limit, and lockout errors map to readable safe messages.
- Timeout and no-internet failures no longer expose raw Dio details.
- Resend failures are no longer silently swallowed.
- Resend remains behind the 30-second cooldown and is disabled while a resend request is in progress.
- Existing layout, language behavior, onboarding gates, and token behavior were preserved.

## Tests and Build

| Command | Result |
|---|---|
| `flutter pub get` | PASS |
| `flutter analyze` | NONZERO — 22 pre-existing info-level findings |
| `flutter test` | PASS — 4 tests |
| `flutter build apk --debug` | PASS |

APK: `build/app/outputs/flutter-apk/app-debug.apk`

The analyzer findings are unrelated existing style/async-context items; none originated in the changed OTP files. Tests cover phone validation, backend OTP code mapping, delivery failure, no internet, and safe messages.

## Files Changed

- `lib/core/otp_error_message.dart`
- `lib/features/auth/screens/phone_screen.dart`
- `lib/features/auth/screens/otp_screen.dart`
- `test/otp_error_message_test.dart`
- `hero-otp-integration-report.md`

No provider secret or OTP is logged by this app. No live SMS was sent.
