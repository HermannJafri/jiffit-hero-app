# Hero Team Sync and Role Fix Report

Date: 2026-07-13
Branch: `feature/project-brain-remediation`

## Outcome

The Hero app now consumes the privacy-minimized team invitation contract, treats invitation countdown as display-only, synchronizes terminal team state in real time, and renders operational controls from backend participant capabilities.

## Changes

- Added `TeamRequestPreview` for booking reference, service, scheduled window, duration, primary display, helper role/skills, aggregate counts, approximate area, and expiry.
- Removed customer identity/address usage from pending request list and full-screen alert UI.
- Flattened only the safe preview fields for local Android notifications.
- Countdown expiry stops ringing, dismisses the local notification, clears the alert, and refetches server state; it never calls reject.
- Added `hero:booking_team_state` listener to dismiss terminal notifications and reload team/bookings for sender and accepted helper synchronization.
- Added required-worker snapshot/readiness and participant-capability models.
- Team management uses `canInviteTeam`.
- Helpers do not see global lifecycle, payment, completion, decline, accept, or invite controls.
- Helper navigation opens without primary-only arrival mode.
- Evidence controls use backend upload capabilities.
- No start OTP field exists in the Hero booking model or invitation UI.

## Files changed

- `lib/core/booking_notification_service.dart`
- `lib/core/global_socket_manager.dart`
- `lib/features/bookings/models/booking_model.dart`
- `lib/features/bookings/screens/booking_detail_screen.dart`
- `lib/features/team/providers/team_provider.dart`
- `lib/features/team/screens/my_team_screen.dart`
- `lib/features/team/screens/team_request_alert_screen.dart`
- `lib/features/team/team_request_expiry.dart`
- `test/team_phase_a_contract_test.dart`

Pre-existing `.gitignore`, API endpoint, and report changes were preserved and were not part of this implementation.

## Validation

- `flutter analyze`: completed with 0 errors, 0 warnings, and the same 22 known info-level findings.
- `flutter test`: passed.
- `flutter test test/team_phase_a_contract_test.dart`: 3 passed.
- `flutter build apk --debug`: passed.

The generated APK was not staged, committed, copied, or pushed.

## Staging checks

- Primary and invitee devices immediately reflect accepted/rejected/expired state.
- Accepted helper receives the booking without relaunch.
- Removed helper loses the booking after the event/refetch.
- Expired countdown does not create a `REJECTED` request.
- Pending notification contains no customer phone, identity, full address, coordinates, price, or OTP.
- Helper sees navigation/evidence only; primary retains global workflow.

No commit or push was performed.
