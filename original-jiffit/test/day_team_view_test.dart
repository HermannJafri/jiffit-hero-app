import 'package:flutter_test/flutter_test.dart';
import 'package:jiffit_hero_app/features/team/providers/day_team_provider.dart';

void main() {
  test('a partner sees their lead as the teammate', () {
    final view = DayTeamView.fromJson({
      'teamDispatchEnabled': true,
      'teamEligible': true,
      'punchedIn': true,
      'role': 'PARTNER',
      'team': {
        'id': 7,
        'lead': {'id': 1, 'name': 'Ravi', 'phone': '9000000001', 'vehicleType': 'BIKE'},
        'partner': {'id': 2, 'name': 'Amit', 'phone': '9000000002'},
      },
      'candidates': [],
    });
    expect(view.hasTeam, isTrue);
    expect(view.isLead, isFalse);
    expect(view.teammate?.displayName, 'Ravi');
    expect(view.teammate?.vehicleType, 'BIKE');
  });

  test('without a team, nearby heroes come with their distance', () {
    final view = DayTeamView.fromJson({
      'teamDispatchEnabled': false,
      'teamEligible': true,
      'punchedIn': true,
      'role': null,
      'team': null,
      'candidates': [
        {'id': 3, 'name': null, 'phone': '9000000003', 'distanceMeters': 420},
      ],
    });
    expect(view.hasTeam, isFalse);
    expect(view.teamDispatchEnabled, isFalse);
    expect(view.candidates.single.displayName, '9000000003');
    expect(view.candidates.single.distanceMeters, 420);
  });
}
