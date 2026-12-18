import 'package:flutter_test/flutter_test.dart';
import 'package:jiffit_hero_app/features/bookings/models/booking_model.dart';
import 'package:jiffit_hero_app/features/team/providers/team_provider.dart';
import 'package:jiffit_hero_app/features/team/team_request_expiry.dart';

void main() {
  test('booking consumes backend role capabilities and worker snapshot', () {
    final booking = BookingModel.fromJson({
      'id': 1, 'bookingNo': 'BK-1', 'customerName': 'Customer',
      'customerPhone': '0000000000', 'serviceAddress': 'Operational address',
      'payableTotal': '100', 'status': 'IN_PROGRESS', 'paymentStatus': 'UNPAID',
      'requiredWorkerCount': 2, 'workerPlanVersion': 1,
      'readiness': {'requiredWorkers': 2, 'activeParticipantCount': 2, 'pendingInviteCount': 0, 'openSlots': 0, 'teamReady': true},
      'capabilities': {'participantRole': 'HELPER', 'isPrimaryHero': false, 'canNavigate': true, 'canUploadAfterPhoto': true, 'canChangeGlobalStatus': false, 'canCompleteBooking': false},
    });
    expect(booking.workerCount, 2);
    expect(booking.readiness.teamReady, isTrue);
    expect(booking.capabilities.participantRole, 'HELPER');
    expect(booking.capabilities.canChangeGlobalStatus, isFalse);
    expect(booking.capabilities.canCompleteBooking, isFalse);
  });

  test('pending invitation model contains minimized preview only', () {
    final request = TeamRequest.fromJson({
      'id': 7, 'status': 'PENDING', 'expiresAt': '2026-07-13T12:00:00Z',
      'createdAt': '2026-07-13T11:59:00Z',
      'preview': {
        'bookingId': 1, 'bookingNo': 'BK-1', 'serviceName': 'Cleaning',
        'mainHeroName': 'Primary', 'requiredRole': 'HELPER',
        'currentParticipantCount': 1, 'requiredWorkerCount': 2,
        'approximateArea': 'Gurugram',
      },
      'inviterHero': {'id': 2, 'name': 'Primary'},
    });
    expect(request.preview.serviceName, 'Cleaning');
    expect(request.preview.approximateArea, 'Gurugram');
    expect(request.inviter?.phone, isEmpty);
  });

  test('countdown expiry only invokes authoritative refetch', () async {
    var refetches = 0;
    await handleTeamRequestCountdownExpiry(refetch: () async => refetches++);
    expect(refetches, 1);
  });
}
