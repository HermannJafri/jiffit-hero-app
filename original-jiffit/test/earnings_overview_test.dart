import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jiffit_hero_app/core/theme.dart';
import 'package:jiffit_hero_app/features/earnings/providers/earnings_provider.dart';
import 'package:jiffit_hero_app/features/earnings/widgets/earnings_overview.dart';
import 'package:jiffit_hero_app/features/earnings/widgets/earnings_sheets.dart';

/// A month as /hero-earnings returns it.
Map<String, dynamic> month({
  bool commission = false,
  int monthlySalary = 20000,
  bool? salaryAssigned,
  List<Map<String, dynamic>> components = const [],
}) {
  final salary = commission ? 4200 : (monthlySalary * 12.5 / 30).round();
  return {
    'year': 2026,
    'month': 9,
    'totalEarnings': salary + 1250 - 300,
    'ordersCompleted': 14,
    'salary': salary,
    'isCommissionHero': commission,
    'commissionPercentage': commission ? 15 : null,
    'commissionCount': commission ? 9 : 0,
    'commissionBase': commission ? 28000 : 0,
    'subscriptionVisits': commission ? 3 : 0,
    'monthlySalary': commission ? 0 : monthlySalary,
    'perDaySalary': commission ? 0 : monthlySalary / 30,
    'salaryEarned': salary,
    'attendanceAdjustment': commission ? 0 : monthlySalary / 30 * 1.5,
    'fullDays': 11,
    'halfDays': 3,
    'absentDays': 1,
    'lopDays': 1.5,
    'paidDays': 12.5,
    'salaryBaseDays': 30,
    'elapsedSalaryDays': 11,
    'salaryAssigned': ?salaryAssigned,
    'incentives': 1250,
    'incentiveDetails': [
      for (var i = 0; i < 6; i++)
        {
          'id': i + 1,
          'reason': 'Early-arrival bonus — 19 min before time — split 2 ways',
          'amount': 10 + i,
          'type': i.isEven ? 'INCENTIVE_BONUS' : 'REFERRAL_BONUS',
          'date': '2026-09-0${i + 1}T10:30:00.000Z',
        },
    ],
    'penalties': [
      {'id': 1, 'reason': 'Late arrival — 22 min after the scheduled start', 'amount': 100, 'date': '2026-09-03T09:00:00.000Z'},
      {'id': 2, 'reason': 'Cancelled after accepting', 'amount': 200, 'date': '2026-09-05T09:00:00.000Z'},
    ],
    'penaltiesTotal': 300,
    'payrollComponents': components,
    'allowancesTotal': components.where((c) => c['type'] == 'ALLOWANCE').fold<int>(0, (s, c) => s + (c['amount'] as int)),
    'deductionsTotal': components.where((c) => c['type'] == 'DEDUCTION').fold<int>(0, (s, c) => s + (c['amount'] as int)),
  };
}

Future<void> pumpCards(WidgetTester tester, Brightness brightness, EarningsData e) async {
  // A small phone: the width every card has to fit without overflowing.
  tester.view.physicalSize = const Size(360, 780);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: appTheme(brightness),
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              EarningsMonthBar(month: DateTime(2026, 9), onPrev: () {}),
              const SizedBox(height: 16),
              NetEarningsCard(earnings: e, isCurrentMonth: true),
              const SizedBox(height: 16),
              SalaryCard(earnings: e),
              const SizedBox(height: 16),
              IncentivesCard(earnings: e, onOpen: () {}),
              const SizedBox(height: 16),
              PenaltiesCard(earnings: e, onOpen: () {}),
            ],
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('rupees are grouped the Indian way, and a day rate keeps its paise', () {
    expect(formatRupees(120830), '₹1,20,830');
    expect(formatRupees(-300), '−₹300');
    expect(formatRupees(20000 / 30, paise: true), '₹666.67');
    expect(formatRupees(700, paise: true), '₹700');
  });

  test('an older server without salaryAssigned still reports a missing salary', () {
    final json = month(monthlySalary: 0)..remove('salaryAssigned');
    expect(EarningsData.fromJson(json).salaryAssigned, isFalse);
    expect(EarningsData.fromJson(month()..remove('salaryAssigned')).salaryAssigned, isTrue);
  });

  for (final brightness in Brightness.values) {
    group('${brightness.name} theme', () {
      testWidgets('a salaried month lays out without overflow', (tester) async {
        final e = EarningsData.fromJson(month(components: [
          {'id': 1, 'name': 'Fuel allowance', 'type': 'ALLOWANCE', 'amount': 1000},
          {'id': 2, 'name': 'Uniform', 'type': 'DEDUCTION', 'amount': 250},
        ]));
        await pumpCards(tester, brightness, e);
        expect(tester.takeException(), isNull);
        expect(find.text('Net earnings'), findsOneWidget);
        expect(find.text('Day rate'), findsOneWidget);
        expect(find.text('Fuel allowance'), findsOneWidget);
        expect(find.text('Allowances'), findsOneWidget);
        expect(find.text('Deductions'), findsOneWidget);
        // Only the three newest incentives on the card; the rest are in the sheet.
        expect(find.textContaining('Early-arrival bonus'), findsNWidgets(3));
      });

      testWidgets('a day worked on the weekly off shows as its own row', (tester) async {
        final json = month()
          ..['weekOffWorkedDays'] = 1.5
          ..['weekOffPay'] = 1000;
        final e = EarningsData.fromJson(json);
        expect(e.weekOffPay, 1000);
        await pumpCards(tester, brightness, e);
        expect(tester.takeException(), isNull);
        expect(find.text('Week-off work'), findsOneWidget);
        expect(find.text('1.5 days × day rate'), findsOneWidget);
        expect(find.text('+₹1,000'), findsOneWidget);
      });

      testWidgets('no week-off work, no row', (tester) async {
        await pumpCards(tester, brightness, EarningsData.fromJson(month()));
        expect(find.text('Week-off work'), findsNothing);
      });

      testWidgets('a salary nobody entered says so instead of showing a bare ₹0', (tester) async {
        final e = EarningsData.fromJson(month(monthlySalary: 0, salaryAssigned: false));
        await pumpCards(tester, brightness, e);
        expect(tester.takeException(), isNull);
        expect(find.text('Your salary has not been set yet'), findsOneWidget);
        expect(find.text('Day rate'), findsNothing);
      });

      testWidgets('a commission month lays out without overflow', (tester) async {
        final e = EarningsData.fromJson(month(commission: true));
        await pumpCards(tester, brightness, e);
        expect(tester.takeException(), isNull);
        expect(find.text('Commission rate'), findsOneWidget);
        expect(find.text('15%'), findsOneWidget);
      });

      testWidgets('the penalties sheet lists every penalty, newest first', (tester) async {
        final e = EarningsData.fromJson(month());
        tester.view.physicalSize = const Size(360, 780);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            theme: appTheme(brightness),
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => PenaltiesSheet.show(
                    context,
                    penalties: e.penalties,
                    total: e.penaltiesTotal,
                    month: DateTime(2026, 9),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final newest = tester.getTopLeft(find.text('Cancelled after accepting')).dy;
        final older = tester.getTopLeft(find.textContaining('Late arrival')).dy;
        expect(newest, lessThan(older));
      });
    });
  }
}
