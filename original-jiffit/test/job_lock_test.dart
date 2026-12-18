import 'package:flutter_test/flutter_test.dart';
import 'package:jiffit_hero_app/features/bookings/models/booking_model.dart';
import 'package:jiffit_hero_app/features/bookings/providers/job_lock.dart';

/// Which screens a hero on an unfinished job may open.
///
/// The rule is easy to state and easy to get wrong in a way nobody notices
/// until a hero is stranded: too loose and the lock does nothing, too tight
/// and a hero with a job they cannot finish has no way to punch out, report it
/// or even be handed the next offer.

BookingModel job({
  int id = 41,
  String status = 'ACCEPTED',
  BookingReadiness readiness = const BookingReadiness(),
  bool canInviteTeam = true,
}) {
  return BookingModel(
    id: id,
    bookingNo: 'JF-2026-9100',
    customerName: 'Rahul Sharma',
    customerPhone: '9876543210',
    payableTotal: 1416,
    status: status,
    paymentStatus: 'UNPAID',
    serviceAddress: 'B-12, Sector 4',
    readiness: readiness,
    capabilities: BookingCapabilities(canInviteTeam: canInviteTeam),
  );
}

void main() {
  group('a hero with no job', () {
    const free = JobLock();

    test('is not locked and may go anywhere', () {
      expect(free.isLocked, isFalse);
      for (final route in ['/home', '/shop', '/social', '/earnings-attendance', '/profile']) {
        expect(free.allows(route), isTrue, reason: route);
      }
    });
  });

  group('a hero on a job', () {
    final lock = JobLock(booking: job());

    test('is locked', () => expect(lock.isLocked, isTrue));

    test('cannot wander off into the rest of the app', () {
      for (final route in [
        '/shop',
        '/shop/cart',
        '/social',
        '/earnings-attendance',
        '/profile',
        '/profile/work-history',
        '/leaves/apply',
        '/holidays',
        '/break',
        '/share-earn',
        '/team',
      ]) {
        expect(lock.allows(route), isFalse, reason: route);
      }
    });

    test('may open the job it is locked to', () {
      for (final route in [
        '/booking-detail/41',
        '/booking/41/team',
        '/payment/41',
        '/payment/41/qr',
        '/complete-task/41',
        '/booking-map',
        '/bookings',
      ]) {
        expect(lock.allows(route), isTrue, reason: route);
      }
    });

    test('may not open somebody else\'s job', () {
      // Half way through one booking is no time to be reading another.
      for (final route in ['/booking-detail/99', '/booking/99/team', '/payment/99']) {
        expect(lock.allows(route), isFalse, reason: route);
      }
    });

    test('can still punch out and still get help', () {
      // The two ways out. A lock with no exit is how a hero ends up stranded
      // mid-shift with a job that cannot be finished.
      expect(lock.allows('/home'), isTrue, reason: 'punch out lives here');
      expect(lock.allows('/profile/help'), isTrue);
      expect(lock.allows('/profile/help/chat'), isTrue);
      expect(lock.allows('/profile/help/chat/7'), isTrue);
    });

    test('still receives what is pushed at them', () {
      // These are not navigated to, they arrive. Swallowing one loses the
      // offer rather than merely hiding it.
      expect(lock.allows('/booking-alert'), isTrue);
      expect(lock.allows('/team-request-alert'), isTrue);
    });

    test('is never locked out of signing in', () {
      for (final route in ['/', '/welcome', '/permissions', '/access-blocked']) {
        expect(lock.allows(route), isTrue, reason: route);
      }
    });

    test('a query string does not slip past the rule', () {
      expect(lock.allows('/shop?from=home'), isFalse);
      expect(lock.allows('/booking-detail/41?tab=team'), isTrue);
    });

    test('a path that merely starts with an allowed one is not allowed', () {
      // '/booking-detail/411' must not pass as '/booking-detail/41'.
      expect(lock.allows('/booking-detail/411'), isFalse);
      expect(lock.allows('/bookings-archive'), isFalse);
    });
  });

  group('where the hero belongs', () {
    test('a job short of people opens on the team screen', () {
      final lock = JobLock(
        booking: job(
          readiness: const BookingReadiness(
            requiredWorkers: 4,
            minimumWorkers: 2,
            activeParticipantCount: 1,
            canStartWork: false,
            teamReady: false,
          ),
        ),
      );
      expect(lock.home, '/booking/41/team');
    });

    test('a job that can start opens on the job itself', () {
      final lock = JobLock(
        booking: job(
          readiness: const BookingReadiness(
            requiredWorkers: 4,
            minimumWorkers: 2,
            activeParticipantCount: 2,
            canStartWork: true,
            teamReady: false,
          ),
        ),
      );
      expect(lock.home, '/booking-detail/41');
    });

    test('a helper who cannot invite anybody waits on the booking', () {
      // Being short-handed is the lead's to fix. The team screen would have
      // nothing on it a helper could act on.
      final lock = JobLock(
        booking: job(
          canInviteTeam: false,
          readiness: const BookingReadiness(
            requiredWorkers: 4,
            minimumWorkers: 2,
            activeParticipantCount: 1,
            canStartWork: false,
            teamReady: false,
          ),
        ),
      );
      expect(lock.home, '/booking-detail/41');
    });

    test('nowhere in particular when there is no job', () {
      expect(const JobLock().home, '/bookings');
    });
  });

  group('how many more are needed', () {
    test('counts up to the minimum, not to the full crew', () {
      const alone = BookingReadiness(
        requiredWorkers: 4,
        minimumWorkers: 2,
        activeParticipantCount: 1,
      );
      expect(alone.stillNeeded, 1, reason: 'one more, not three');
    });

    test('is nil once enough are on the job', () {
      const pair = BookingReadiness(
        requiredWorkers: 4,
        minimumWorkers: 2,
        activeParticipantCount: 3,
      );
      expect(pair.stillNeeded, 0, reason: 'never negative');
    });
  });

  group('readiness read from a server that has not shipped the fields', () {
    test('a team job still asks for a second person', () {
      final readiness = BookingReadiness.fromJson({
        'requiredWorkers': 4,
        'activeParticipantCount': 1,
        'teamReady': false,
      });
      expect(readiness.minimumWorkers, 2);
      expect(readiness.canStartWork, isFalse);
    });

    test('a solo job is ready on its own', () {
      final readiness = BookingReadiness.fromJson({
        'requiredWorkers': 1,
        'activeParticipantCount': 1,
        'teamReady': true,
      });
      expect(readiness.minimumWorkers, 1);
      expect(readiness.canStartWork, isTrue);
    });
  });
}
