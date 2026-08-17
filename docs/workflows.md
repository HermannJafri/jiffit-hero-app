# Hero app workflows

Expo + TypeScript rebuild of the Flutter hero app. Brand purple `#803BA3`.

## Access

Splash → permissions → phone OTP → onboarding steps from server → pending verification → home.

Blocked: inactive / blacklisted / suspended.

## Job

Offer (sound + full-screen) → accept/decline with location → on-the-way map/nav → geofenced arrived → start OTP → before photo → after photo → cash or Zoho QR → complete.

## Ops extras

Attendance check-in/out, live location while on duty, team, leaves, lunch break, earnings, shop, social, training, certificates, support, EN/HI/Hinglish.

Native ringing on Android was a Flutter plugin (`booking_alert_native`). Expo rebuild should use a foreground notification + full-screen intent equivalent; document if a native module is still required.
