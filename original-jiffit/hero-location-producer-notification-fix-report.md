# Hero Location Producer and Notification Fix Report

Date: 2026-07-18
Scope: Phase A Hero app producer
Decision: **READY WITH CONDITIONS**

## Outcome

The Hero app no longer writes dashboard location directly to Firestore. A single `HeroLocationService` owns duty and active-booking tracking and uploads authenticated samples to `/hero-location`. Duty starts only after the backend check-in response changes attendance state to online, sends immediately, then uses low-frequency/movement-aware updates. App resume and socket reconnection request an immediate sample. Checkout, forced duty end, logout, or loss of operational auth stops the service.

On restored sessions, the producer now reconciles already-loaded booking state after duty starts, preventing an `ON_THE_WAY` booking from being missed due to provider load order.

## Duty and active-booking behavior

- Duty default: 180 seconds, configurable but clamped to 120–300 seconds, medium accuracy, 150-metre movement filter.
- Active booking: starts only for `ON_THE_WAY`, not acceptance; uses high accuracy, 10-second interval, and 15-metre movement filter.
- Active samples include booking ID and participant role. Arrival, completion, cancellation, or loss of the qualifying booking downgrades to duty while attendance remains open.
- One stream owns both modes; booking map widget lifecycle no longer owns operational tracking.
- Payload includes coordinates, accuracy, speed, heading, altitude, device timestamp, mock flag, mode, attendance/booking context, permission/provider state, and a random opaque installation identifier. It excludes phone/customer identity/address.
- Uploads have a single in-flight guard and at most three attempts, retrying only network/5xx failure. Backend rejections are exposed through an internal safe health state.
- Debug logging contains safe error codes only and never coordinates.

## Notification cleanup

The optional hardcoded `You're Online` notification path was removed. Legacy notification ID `999000001` and its channel are explicitly cancelled/deleted during transition. The Geolocator Android foreground-service notification remains mandatory whenever background tracking is active. Dashboard settings may supply approved title/body/channel text, with safe fallbacks, but cannot remove the foreground notification configuration.

The Firestore location service was deleted and `cloud_firestore` was removed from dependencies. Firestore is no longer the Hero-to-dashboard location source.

## Phase A Hero app files

- `lib/core/api_endpoints.dart`
- `lib/core/booking_notification_service.dart`
- `lib/core/firestore_location_service.dart` (deleted)
- `lib/core/global_socket_manager.dart`
- `lib/core/hero_location_service.dart` (new)
- `lib/features/app_settings/app_settings_provider.dart`
- `lib/features/attendance/providers/attendance_provider.dart`
- `lib/features/bookings/screens/booking_map_screen.dart`
- `lib/features/home/screens/home_screen.dart`
- `pubspec.yaml`
- `pubspec.lock`
- `test/duty_notification_contract_test.dart`
- `test/hero_location_service_test.dart`

The worktree also contains unrelated earlier ETA/booking changes. They were preserved and were not staged, committed, reset, or pushed.

## Automated validation

- `dart format` on changed location test/manager files: passed.
- `flutter analyze`: zero errors, zero warnings. It exits non-zero for 21 pre-existing info-level findings in untouched files; no finding is in a changed location/notification file.
- `flutter test`: passed, 38/38 tests. New coverage verifies authenticated duty payload and mock flag, acknowledgement health, mandatory FGS fallback, active start/downgrade and role context, attendance/resume/reconnect/restoration ownership, stop behavior, safe rejection health, and removal/cancellation of the duplicate notification.
- `flutter build apk --debug`: passed after the final lifecycle reconciliation change; debug APK built successfully. The generated APK/build directory was not staged or committed.

## Manual staging plan

1. Install the staging build on physical Android devices covering at least Android 10, 12/13, and 14+.
2. With a synthetic Hero, check in and verify exactly one ongoing approved foreground-service notification and one immediate backend acknowledgement.
3. Leave the app foregrounded, backgrounded, screen-off, network-disconnected/reconnected, and resumed; verify bounded updates and health recovery without duplicate streams.
4. Disable permission and provider separately and confirm safe health/error state; re-enable and confirm recovery.
5. Verify accepted booking remains duty, `ON_THE_WAY` switches active, and arrived/completed/cancelled/reassigned returns to duty.
6. Kill and relaunch during open attendance and during `ON_THE_WAY`; confirm restored attendance/booking state recreates the correct single stream.
7. Checkout, force duty end, and logout; confirm tracking stops and the ongoing notification disappears.
8. Use a test device that reports a synthetic/mock position; confirm the flag reaches authorized dashboard view without blocking the Hero.
9. Confirm no exact coordinates or PII appear in app logs.

## Deployment and rollback

Deploy only after the backend migrations and ingestion endpoint are live. Then distribute the Hero build to a limited staging cohort before dashboard-wide validation.

Rollback by reverting the Hero app to the prior build. Keep backend additive schema intact. If location upload causes operational issues, stop the new client rollout and revert app/backend code; do not destructively remove migration objects during rollback.

## Remaining work and conditions

- Phase C must harden/validate OS kill, reboot, boot receiver, background permission, and OEM battery-optimization behavior across real devices.
- A server-initiated audited refresh request was not added.
- Advanced route history, route deviation, and enforcement are excluded.
- Full location retention cleanup remains Phase E.

No commit, push, merge, deployment, real notification send, SMS, or production/staging data mutation was performed.
