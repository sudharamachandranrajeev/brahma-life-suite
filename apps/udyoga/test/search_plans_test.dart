import 'dart:convert';

import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:flutter_test/flutter_test.dart';
import 'package:udyoga/domain/book.dart';
import 'package:udyoga/domain/career_file.dart';
import 'package:udyoga/domain/profile.dart';
import 'package:udyoga/domain/search_plans.dart';

import 'support.dart';

const today = '2026-12-01';

/// A made-up career file with three plans. No real places or plans.
const _file = {
  'targets': {
    'roles': ['Clinical Informatics Nurse'],
    'places': ['Exampletown'],
    'countries': ['GB'],
    'plans': [
      {
        'id': 'near-home',
        'name': 'Near home',
        'priority': 'immediate',
        'places': ['Exampleton'],
        'commuteMinutes': 60,
        'radiusMiles': 25,
        'commute': [
          {'place': 'Sampleby', 'minutes': 25},
          {'place': 'Farfield', 'minutes': 90},
        ],
        'countries': ['GB'],
        'needsSponsorship': false,
        'flagSponsors': true,
        'roles': 'profile',
        'everyMinutes': 30,
        'note': 'Any suitable job.',
      },
      {
        'id': 'gulf-backup',
        'name': 'Gulf backup',
        'priority': 'backup',
        'places': ['Sandport'],
        'countries': ['AE'],
        'roles': 'profile',
        'everyMinutes': 180,
      },
      {
        'id': 'south-backup',
        'name': 'South backup',
        'places': ['Coastville', 'Hilltown'],
        'countries': ['IN'],
        'roles': ['Health Informatics Lead'],
        'everyMinutes': 180,
      },
    ],
  },
};

void main() {
  late CareerBook book;
  setUp(() async {
    book = CareerBook(await Store.open(memoryDatabase()));
    await book.saveProfile(sampleProfile);
  });

  group('the plan shape', () {
    test('reads every field of a career-file plan', () {
      final p = SearchPlan.fromJson(
        (((_file['targets']! as Map)['plans']! as List).first as Map).cast<String, Object?>(),
        origin: PlanOrigin.file,
      );
      expect(p.id, 'near-home');
      expect(p.immediate, isTrue);
      expect(p.places.single.place, 'Exampleton');
      expect(p.commuteMinutes, 60);
      expect(p.radiusMiles, 25);
      expect(p.commute.map((c) => c.line), ['Sampleby = 25', 'Farfield = 90']);
      expect(p.countries, ['GB']);
      expect(p.needsSponsorship, isFalse);
      expect(p.flagSponsors, isTrue);
      expect(p.roles, isEmpty, reason: '"profile" means the profile\'s own roles');
      expect(p.everyMinutes, 30);
      expect(p.origin, PlanOrigin.file);
      // Round trip.
      final back = SearchPlan.fromJson(p.toJson());
      expect(back.toJson(), p.toJson());
    });

    test('a commute table may be a map of minutes', () {
      final p = SearchPlan.fromJson({
        'id': 'x',
        'commute': {'Sampleby': 20, 'Testford': '35'},
      });
      expect(p.commute.map((c) => c.line), ['Sampleby = 20', 'Testford = 35']);
      expect(CommuteStop.parse('Testford: 35 min')?.minutes, 35);
      expect(CommuteStop.parse('no minutes here'), isNull);
    });

    test('the background never runs a plan more often than every 15 minutes', () {
      const p = SearchPlan(id: 'a', name: 'A', everyMinutes: 5);
      expect(p.every(background: true), const Duration(minutes: 15));
      expect(p.every(), const Duration(minutes: 5));
      const q = SearchPlan(id: 'b', name: 'B', everyMinutes: 1);
      expect(q.every(), const Duration(minutes: foregroundPlanFloor));
    });

    test('a plan is due when it never ran or its time has come; a paused one never', () {
      const p = SearchPlan(id: 'a', name: 'A', everyMinutes: 30);
      final now = DateTime(2026, 12, 1, 12);
      expect(const PlanRun().dueFor(p, now), isTrue);
      expect(PlanRun(ran: now.subtract(const Duration(minutes: 29))).dueFor(p, now), isFalse);
      expect(PlanRun(ran: now.subtract(const Duration(minutes: 30))).dueFor(p, now), isTrue);
      expect(const PlanRun().dueFor(p.copyWith(paused: true), now), isFalse);
    });

    test('immediate plans run first', () {
      final order = inRunOrder(const [
        SearchPlan(id: 'b', name: 'Backup A'),
        SearchPlan(id: 'i', name: 'Zed', priority: PlanPriority.immediate),
        SearchPlan(id: 'c', name: 'Backup B'),
      ]);
      expect(order.map((p) => p.id), ['i', 'b', 'c']);
    });

    test('plans of the same priority keep their order, not the alphabet; unordered ones come last', () {
      final order = inRunOrder(const [
        SearchPlan(id: 'old', name: 'Aardvark (stored before plans had an order)'),
        SearchPlan(id: 'z', name: 'Zed', order: 0),
        SearchPlan(id: 'mine', name: 'Apple', order: userPlanOrder),
        SearchPlan(id: 'a', name: 'Alpha', order: 1),
        SearchPlan(id: 'i', name: 'Yak', priority: PlanPriority.immediate, order: 5),
      ]);
      expect(order.map((p) => p.id), ['i', 'z', 'a', 'mine', 'old']);
      expect(SearchPlan.fromJson(order[1].toJson()).order, 0, reason: 'the order is stored');
    });
  });

  group('commute limit', () {
    final plan = SearchPlan.fromJson(
      (((_file['targets']! as Map)['plans']! as List).first as Map).cast<String, Object?>(),
    );

    test('a town in the table within the limit is kept; one beyond it is not', () {
      expect(plan.withinCommute('Sampleby, Exampleshire'), isTrue);
      expect(plan.withinCommute('Farfield'), isFalse);
      expect(plan.minutesTo('Central Exampleton'), 0);
    });

    test('a town the table does not know falls back to the radius', () {
      expect(plan.withinCommute('Unknownville'), isTrue);
    });

    test('a job found another way belongs to the plan only when it names a place within reach', () {
      expect(plan.covers(country: 'GB', location: 'Sampleby', p: sampleProfile), isTrue);
      expect(plan.covers(country: 'GB', location: 'Farfield', p: sampleProfile), isFalse);
      expect(plan.covers(country: 'GB', location: 'Unknownville', p: sampleProfile), isFalse);
      expect(plan.covers(country: 'AE', location: 'Sampleby', p: sampleProfile), isFalse);
    });

    test('a plan with no places covers its whole country', () {
      const all = SearchPlan(id: 'a', name: 'A', countries: ['IN']);
      expect(all.covers(country: 'IN', location: 'Anywhere', p: sampleProfile), isTrue);
      expect(all.covers(country: 'GB', location: 'Anywhere', p: sampleProfile), isFalse);
    });
  });

  group('the profile a plan searches with', () {
    test('a plan puts its own places and country in place of the profile\'s', () {
      final p = SearchPlan.fromJson({
        'id': 'gulf',
        'places': ['Sandport'],
        'countries': ['AE'],
        'radiusMiles': 30,
      }).profileFor(sampleProfile);
      expect(p.searchCountries, ['AE']);
      expect(p.targets.homeAreas.single.place, 'Sandport');
      expect(p.targets.homeAreas.single.country, 'AE');
      expect(p.targets.homeAreas.single.radiusMiles, 30);
      expect(p.searchTerms, sampleProfile.searchTerms, reason: 'roles "profile" keeps the profile\'s terms');
    });

    test('a plan that lists titles searches for those', () {
      final p = SearchPlan.fromJson({
        'id': 'x',
        'roles': ['Health Informatics Lead'],
      }).profileFor(sampleProfile);
      expect(p.searchTerms, ['Health Informatics Lead']);
    });

    test('the default plan is the profile itself', () {
      expect(identical(SearchPlan.byDefault.profileFor(sampleProfile), sampleProfile), isTrue);
    });
  });

  group('stored plans', () {
    test('with no plans, the old single search is the default plan', () async {
      final plans = await book.searchPlans();
      expect(plans.single.id, defaultPlanId);
      expect(plans.single.everyMinutes, defaultPlanMinutes);
    });

    test('the career file\'s plans replace the default and sync as prefs', () async {
      final r = await CareerFile(book).applyText(jsonEncode(_file), today: today);
      expect(r!.plans, 3);
      final plans = await book.searchPlans();
      expect(plans.map((p) => p.id), ['near-home', 'gulf-backup', 'south-backup']);
      final row = await book.pref<Map<String, Object?>>('udyoga.plan.near-home', const {});
      expect(row['name'], 'Near home');
      expect(book.db.syncedTables, contains('prefs'));
    });

    test('a pause made in the app outlives a re-read of the same file', () async {
      await CareerFile(book).applyText(jsonEncode(_file), today: today);
      final gulf = (await book.searchPlans()).firstWhere((p) => p.id == 'gulf-backup');
      await book.savePlan(gulf.copyWith(paused: true));
      // The same plans in a file that changed elsewhere.
      final again = jsonDecode(jsonEncode(_file)) as Map<String, Object?>;
      (again['targets']! as Map)['salaryFloor'] = 30000;
      await CareerFile(book).applyText(jsonEncode(again), today: today);
      expect((await book.searchPlans()).firstWhere((p) => p.id == 'gulf-backup').paused, isTrue);
    });

    test('a changed file plan is updated; one taken out of the file is removed', () async {
      await CareerFile(book).applyText(jsonEncode(_file), today: today);
      final next = jsonDecode(jsonEncode(_file)) as Map<String, Object?>;
      final plans = (next['targets']! as Map)['plans']! as List;
      (plans.first as Map)['everyMinutes'] = 20;
      plans.removeLast();
      await CareerFile(book).applyText(jsonEncode(next), today: today);
      final now = await book.searchPlans();
      expect(now.map((p) => p.id), ['near-home', 'gulf-backup']);
      expect(now.first.everyMinutes, 20);
    });

    test('a plan added in the app stays when the file has none', () async {
      final mine = book.newPlan('Weekend shifts').copyWith(countries: ['GB']);
      await book.savePlan(mine);
      await CareerFile(book).applyText(
        jsonEncode({
          'targets': {
            'places': ['Exampletown'],
          },
        }),
        today: today,
      );
      expect((await book.searchPlans()).map((p) => p.name), ['Weekend shifts']);
      await book.removePlan(mine.id);
      expect((await book.searchPlans()).single.id, defaultPlanId);
    });

    test('jobs are tagged with each plan once', () async {
      final ids = await book.importPostings([samplePosting()], sampleProfile, today: today);
      expect(await book.tagJobs(ids, 'near-home'), 1);
      expect(await book.tagJobs(ids, 'near-home'), 0);
      await book.tagJobs(ids, 'gulf-backup');
      expect(planIdsOf((await book.job(ids.single)).plans), ['near-home', 'gulf-backup']);
    });

    test('the run record syncs, so another device waits for the next turn', () async {
      final at = DateTime.utc(2026, 12, 1, 9);
      await book.recordPlanRun('near-home', PlanRun(ran: at, tried: at, found: 4, added: 2));
      final r = await book.planRun('near-home');
      expect(r.ran, at);
      expect(r.added, 2);
    });
  });

  test('home areas from the profile are used when a plan has no places', () {
    final p = sampleProfile.copyWith(
      targets: sampleProfile.targets.copyWith(areas: [const HomeArea(place: 'Testford', radiusMiles: 10)]),
    );
    const plan = SearchPlan(id: 'x', name: 'X', countries: ['GB']);
    expect(plan.areasFor(p).single.place, 'Testford');
  });

  test('picked plans search their places together; none picked means every live plan', () {
    const a = SearchPlan(
      id: 'a',
      name: 'Letchworth',
      places: [HomeArea(place: 'Letchworth')],
      radiusMiles: 15,
    );
    const b = SearchPlan(
      id: 'b',
      name: 'Leeds',
      places: [
        HomeArea(place: 'Leeds'),
        HomeArea(place: 'letchworth'),
      ],
    );
    const c = SearchPlan(
      id: 'c',
      name: 'Paused',
      places: [HomeArea(place: 'York')],
      paused: true,
    );
    final all = [a, b, c];
    expect(pickedOf(all, {'b', 'gone'}).map((p) => p.id), ['b']);
    expect(plansToSearch(all, const []).map((p) => p.id), ['a', 'b']);
    expect(plansToSearch(all, [c]).map((p) => p.id), ['c']);
    final areas = areasOfPlans([a, b], sampleProfile);
    expect(areas.map((x) => x.place), ['Letchworth', 'Leeds'], reason: 'each place once');
    expect(areas.first.radiusMiles, 15);
  });
}
