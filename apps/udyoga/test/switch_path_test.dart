import 'dart:io';

import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:flutter_test/flutter_test.dart';
import 'package:udyoga/domain/book.dart';
import 'package:udyoga/domain/sponsor_rules.dart';
import 'package:udyoga/domain/switch_path.dart';
import 'package:udyoga/domain/work_rights.dart';

import 'support.dart';

// All dates and employers here are made up.

final rules = SponsorRules.parse(File('assets/rules/uk_sponsor_rules.json').readAsStringSync());

SwitchPath path({
  String? started = '2027-01-10',
  double? hours = 37.5,
  double? rate = 13.50,
  String contract = SwitchContract.guaranteed,
  String soc = '6135',
}) => SwitchPath(
  id: 's1',
  employer: 'Example Care Homes Ltd',
  soc: soc,
  started: started,
  weeklyHours: hours,
  hourlyRate: rate,
  contract: contract,
);

List<SwitchTone> tones(SwitchPlan p) => [for (final c in p.checks) c.tone];

void main() {
  group('dates', () {
    test('the certificate is possible three months after the start', () {
      final p = planSwitch(path(), rules, today: '2026-12-15');
      expect(p.cosFrom, '2027-04-10');
      expect(p.applyBy, '2028-07-21');
      expect(p.applyByWhy, contains('22 Jul 2028'));
      expect(p.latestStart, '2028-04-21');
      expect(p.blocked, isFalse);
    });

    test('a right to work ending sooner sets the last day to apply', () {
      final p = planSwitch(path(), rules, today: '2026-12-15', rightEnds: '2027-09-30');
      expect(p.applyBy, '2027-09-30');
      expect(p.applyByWhy, 'the day your current permission ends');
      expect(p.latestStart, '2027-06-30');
    });

    test('three months ending after the last day to apply blocks the switch', () {
      final p = planSwitch(
        path(started: '2027-08-01'),
        rules,
        today: '2027-07-01',
        rightEnds: '2027-09-30',
      );
      expect(p.blocked, isTrue);
      expect(p.checks.first.text, contains('after the last day to apply'));
    });

    test('a short window to apply is a warning', () {
      final p = planSwitch(
        path(started: '2027-06-20'),
        rules,
        today: '2027-06-01',
        rightEnds: '2027-09-30',
      );
      expect(p.checks.first.tone, SwitchTone.warning);
      expect(p.checks.first.text, contains('only 10 days'));
    });

    test('with no start date, past the latest start is blocked', () {
      final p = planSwitch(path(started: null), rules, today: '2027-07-15', rightEnds: '2027-09-30');
      expect(p.cosFrom, isNull);
      expect(p.checks.first.tone, SwitchTone.blocked);
      expect(
        planSwitch(path(started: null), rules, today: '2027-01-15').checks.first.tone,
        SwitchTone.unknown,
      );
    });

    test('the UK right to work that ends soonest and has not ended', () {
      final rights = WorkRights(
        rightToWork: const [
          RightToWork(country: 'GB', status: 'Old visa', until: '2026-01-01'),
          RightToWork(country: 'GB', status: 'Example visa', until: '2027-09-30'),
          RightToWork(country: 'IE', status: 'Elsewhere', until: '2027-02-01'),
        ],
      );
      expect(ukRightEnds(rights, today: '2026-12-15'), '2027-09-30');
      expect(ukRightEnds(const WorkRights(), today: '2026-12-15'), isNull);
    });
  });

  group('pay and hours', () {
    test('guaranteed hours at a good rate pass every check', () {
      final p = planSwitch(path(rate: 13.50, hours: 37.5), rules, today: '2026-12-15');
      expect(p.allOk, isTrue, reason: '${p.checks}');
      expect(p.yearPay!.round(), 26325);
    });

    test('zero-hours and bank work are blocked', () {
      for (final c in [SwitchContract.zeroHours, SwitchContract.bank]) {
        final p = planSwitch(path(contract: c), rules, today: '2026-12-15');
        expect(p.blocked, isTrue);
        expect(p.checks.firstWhere((x) => x.tone == SwitchTone.blocked).text, contains('guaranteed hours'));
      }
    });

    test('too few hours for £25,000 says how many are needed', () {
      final p = planSwitch(path(rate: 13.50, hours: 30), rules, today: '2026-12-15');
      final pay = p.checks.last;
      expect(pay.tone, SwitchTone.blocked);
      expect(pay.text, contains('£21,060 a year'));
      expect(pay.text, contains('about 36 guaranteed hours'));
    });

    test('only 48 hours a week count', () {
      final p = planSwitch(path(rate: 13.50, hours: 60), rules, today: '2026-12-15');
      expect(p.yearPay, 13.50 * 48 * 52);
    });

    test('the April 2027 rise is dated, and counts once the certificate falls after it', () {
      // The certificate on 10 Apr 2027 is after the rise to £13.21.
      final after = planSwitch(path(rate: 13.00), rules, today: '2026-12-15');
      expect(after.checks.any((c) => c.tone == SwitchTone.blocked && c.text.contains('£13.21')), isTrue);
      // Before a start date, today's floor applies and the rise is a warning.
      final planned = planSwitch(path(started: null, rate: 13.00), rules, today: '2026-12-15');
      expect(
        planned.checks.any((c) => c.tone == SwitchTone.warning && c.text.contains('1 Apr 2027')),
        isTrue,
      );
      expect(planned.checks.any((c) => c.text.contains('meets the £12.82 minimum')), isTrue);
    });

    test('codes other than 6135 and 6136 are blocked', () {
      expect(planSwitch(path(soc: '6131'), rules, today: '2026-12-15').blocked, isTrue);
      expect(planSwitch(path(soc: '6136'), rules, today: '2026-12-15').blocked, isFalse);
    });

    test('missing facts are asked for, not guessed', () {
      final p = planSwitch(path(rate: null, hours: null, contract: ''), rules, today: '2026-12-15');
      expect(p.checks.where((c) => c.tone == SwitchTone.unknown), hasLength(2));
    });
  });

  test('reminders: latest start, certificate and last day to apply', () {
    expect(
      [for (final r in switchReminders(planSwitch(path(), rules, today: '2026-12-15'))) r.date],
      ['2027-04-10', '2028-07-21'],
    );
    expect(
      [for (final r in switchReminders(planSwitch(path(started: null), rules, today: '2026-12-15'))) r.date],
      ['2028-04-21', '2028-07-21'],
    );
  });

  test('due on Today: within 30 days or passed, until the last day to apply', () {
    final plan = planSwitch(path(), rules, today: '2027-03-20', rightEnds: '2027-09-30');
    expect(switchDue(plan, '2027-03-01'), isEmpty);
    expect([for (final r in switchDue(plan, '2027-03-20')) r.date], ['2027-04-10']);
    expect([for (final r in switchDue(plan, '2027-09-15')) r.date], ['2027-04-10', '2027-09-30']);
    expect(switchDue(plan, '2027-10-01'), isEmpty);
  });

  group('the book', () {
    late CareerBook book;
    setUp(() async => book = CareerBook(await Store.open(memoryDatabase())));
    tearDown(() => book.db.close());

    test('saves, ticks the checklist and removes a plan', () async {
      final saved = await book.saveSwitchPath(
        const SwitchPath(
          id: '',
          employer: ' Example Care Homes Ltd ',
          started: '2027-01-10',
          hourlyRate: 13.5,
        ),
      );
      expect(saved.id, isNotEmpty);
      expect(saved.employer, 'Example Care Homes Ltd');
      await book.markSwitchItem(saved.id, 'dbs', '2027-01-20');
      var plans = await book.switchPaths();
      expect(plans.single.done, {'dbs': '2027-01-20'});
      expect(planSwitch(plans.single, rules, today: '2027-01-21').todo.map((i) => i.id), [
        'employer',
        'english',
        'enic',
        'shareCode',
      ]);
      await book.markSwitchItem(saved.id, 'dbs', null);
      plans = await book.switchPaths();
      expect(plans.single.done, isEmpty);
      expect(plans.single.created, saved.created);
      await book.removeSwitchPath(saved.id);
      expect(await book.switchPaths(), isEmpty);
    });
  });

  test('the settlement note points to regulated advice and is not advice', () {
    expect(switchSettlementNote, contains('regulated immigration adviser'));
    expect(switchSettlementNote, contains('does not give advice'));
  });
}
