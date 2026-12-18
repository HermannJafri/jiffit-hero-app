/// Countdown expiry is presentation-only. The server owns the PENDING ->
/// EXPIRED transition, so the app only refetches authoritative state.
Future<void> handleTeamRequestCountdownExpiry({
  required Future<void> Function() refetch,
}) => refetch();
