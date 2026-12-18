# Hero ETA Offer and Reminder Fix Report

Date: 2026-07-13\
Repository: `jiffit-hero-app`\
Branch: `feature/project-brain-remediation`

## Outcome

The Hero app now consumes server-authoritative scheduled offers and reminders. It no longer treats a local timer as authority and retains socket, FCM, cold-start, and Offers/Upcoming inbox recovery paths.

## Implemented behavior

- Added a typed offer model for `offerId`, stable `eventId`, persisted `offerExpiresAt`, scheduled start, ETA, distance, expected arrival, payout, role, team count, dispatch state, and safe area.
- Added provider-level single-flight and screen-level action guards. Rapid or cross-widget duplicate accept/reject actions issue one request per offer.
- Offer mutation requests disable automatic auth retry. A failed action can be retried; a successful/terminal offer cannot.
- Server expiry drives the countdown. Client expiry refreshes the active-offer inbox and never auto-declines.
- Added active-offer inbox loading on session/socket startup and booking screens.
- Socket and FCM handlers deduplicate stable event IDs and support foreground, background, notification-open, and cold-start offer paths.
- Terminal events clear alerts, remove inbox entries, and cancel local notifications, including acceptance on another device and cancellation.
- Final reminders use a high-priority/full-screen-capable local notification with heads-up/inbox fallback.
- Booking models consume backend on-the-way capability fields; the button stays disabled until `canMarkOnTheWay` is true.
- Pending offer UI shows only privacy-safe service, schedule, ETA, distance, expected arrival, payout, role, worker count, and safe area. It does not receive start OTP or pending-customer contact details.

## Files changed

- `lib/core/api_endpoints.dart`
- `lib/core/booking_notification_service.dart`
- `lib/core/global_socket_manager.dart`
- `lib/features/bookings/models/booking_model.dart`
- `lib/features/bookings/models/booking_offer_model.dart`
- `lib/features/bookings/offer_action_single_flight.dart`
- `lib/features/bookings/providers/booking_provider.dart`
- `lib/features/bookings/screens/booking_alert_screen.dart`
- `lib/features/bookings/screens/booking_detail_screen.dart`
- `lib/features/bookings/screens/my_bookings_screen.dart`
- `lib/main.dart`
- `test/booking_offer_model_test.dart`
- `test/offer_action_single_flight_test.dart`

The pre-existing `.gitignore`, unrelated reports, and unrelated portions of `api_endpoints.dart` were preserved.

## Validation

- `flutter analyze --no-fatal-infos`: passed with 0 errors, 0 warnings, and 21 unrelated info-level findings. No changed booking/dispatch file has an analyzer finding.
- `flutter test`: passed, 30 tests.
- `flutter build apk --debug`: passed.
- `git diff --check`: passed (line-ending warnings only).

## Remaining risk

Model and single-flight behavior are automated. Dedicated widget/integration tests for full-screen notification fallback, cold-start deep link, reminder rendering, inbox restoration after process death, and an actual two-device backend outcome remain part of shadow-staging verification.

Readiness: **READY FOR SHADOW STAGING** only.
