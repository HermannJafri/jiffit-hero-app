import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/booking_model.dart';
import 'booking_provider.dart';

/// A job the hero has taken and not yet finished, and the screens it allows.
///
/// Once a hero accepts, the work is theirs and the app belongs to it: the
/// booking, its map, its team, its photos and its payment, and nothing else.
/// Heroes were accepting a job and then wandering off into Earnings, Shop or
/// Social with a customer waiting, and a job half-done is the one thing the
/// app should be hard to walk away from.
///
/// Two ways out are deliberately left open, because a lock with no exit is how
/// a hero ends up stranded:
///
///  * **Punch out.** A shift has to be able to end. /home stays reachable and
///    shows the locked view (see HomeScreen), which offers the job back, the
///    punch-out sheet and nothing else.
///  * **Help.** Support chat is how a hero reports the job they cannot
///    finish — the customer was out, the OTP will not come, the address is
///    wrong. Taking that away would leave the phone as the only recourse.
///
/// Incoming alerts stay reachable too. They are pushed at the hero rather than
/// navigated to, and swallowing one would lose a team request or a booking
/// offer rather than merely hide it.
class JobLock {
  const JobLock({this.booking});

  /// The unfinished job, or null when the hero is free.
  final BookingModel? booking;

  bool get isLocked => booking != null;

  /// Where the hero belongs right now: the team screen while the job cannot
  /// legally start for want of people, the booking itself once it can.
  ///
  /// Only for the hero leading the job. A helper cannot invite anybody — the
  /// server refuses it and the screen would have nothing on it they could
  /// act on — so being short-handed is the lead's problem to fix and the
  /// helper simply waits on the booking.
  String get home {
    final job = booking;
    if (job == null) return '/bookings';
    final needsTeam = !job.readiness.canStartWork && job.capabilities.canInviteTeam;
    return needsTeam ? '/booking/${job.id}/team' : '/booking-detail/${job.id}';
  }

  /// Whether [location] may be opened while the job is running.
  bool allows(String location) {
    final job = booking;
    if (job == null) return true;
    final path = location.split('?').first;

    for (final prefix in _alwaysAllowed) {
      if (path == prefix || path.startsWith('$prefix/')) return true;
    }

    // The job's own screens, and only this job's — a hero halfway through one
    // booking has no business opening the detail screen of another.
    for (final route in [
      '/booking-detail/${job.id}',
      '/booking/${job.id}/team',
      '/payment/${job.id}',
      '/complete-task/${job.id}',
    ]) {
      if (path == route || path.startsWith('$route/')) return true;
    }

    return false;
  }

  static const _alwaysAllowed = <String>[
    // The list of the hero's own jobs. Several error paths land here, and it
    // shows nothing but their own work.
    '/bookings',
    // Opened with the booking passed in `extra`, so it carries no id of its own.
    '/booking-map',
    // Pushed at the hero, not chosen by them. Losing one loses the offer.
    '/booking-alert',
    '/team-request-alert',
    // The way out when the job cannot be finished, and the way to end a shift.
    '/profile/help',
    '/home',
    // Sign-in and the gates in front of it. A lock must never outlive a
    // session or stand between a hero and a permission the app needs.
    '/',
    '/welcome',
    '/permissions',
    '/access-blocked',
  ];
}

/// Statuses where the job is the hero's and is not over.
///
/// ASSIGNED is not among them: the job has been offered, not taken, and the
/// hero has not agreed to anything yet.
const _runningStatuses = ['IN_PROGRESS', 'ARRIVED', 'ON_THE_WAY', 'ACCEPTED'];

/// A job the hero has physically begun. Whatever day it was booked for, they
/// are in the middle of it and the app follows them there.
const _underWayStatuses = {'IN_PROGRESS', 'ARRIVED', 'ON_THE_WAY'};

bool _isToday(String? scheduledDate) {
  if (scheduledDate == null) return false;
  final date = DateTime.tryParse(scheduledDate);
  if (date == null) return false;
  final now = DateTime.now();
  return date.year == now.year && date.month == now.month && date.day == now.day;
}

/// Which job, if any, the app is locked to.
///
/// Ordered by how far along the work is, so a hero holding two jobs is sent to
/// the one they are standing in rather than whichever the list happened to
/// return first.
///
/// A booking only locks when it is today's work or already under way. Without
/// that, one job left ACCEPTED and never finished — a hero who forgot, a
/// customer who cancelled at the door — would lock the hero out of the whole
/// app every day after, with no way to clear it from the phone. A stale
/// yesterday is the office's problem to tidy, not a reason to brick a shift.
final jobLockProvider = Provider<JobLock>((ref) {
  final bookings = ref.watch(bookingProvider).bookings;
  for (final status in _runningStatuses) {
    for (final booking in bookings) {
      if (booking.status != status) continue;
      if (_underWayStatuses.contains(status) || _isToday(booking.scheduledDate)) {
        return JobLock(booking: booking);
      }
    }
  }
  return const JobLock();
});
