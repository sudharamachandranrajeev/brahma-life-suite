import 'dart:convert';

import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:udyoga/domain/book.dart';
import 'package:udyoga/domain/feeds.dart';
import 'package:udyoga/domain/profile.dart';
import 'package:udyoga/domain/search_plans.dart';
import 'package:udyoga/ui/jobs_page.dart';

import 'app_harness.dart';
import 'support.dart';

/// Two plans, each with one job of its own.
Future<void> _seed(CareerBook book) async {
  await book.saveProfile(sampleProfile);
  await book.savePlan(
    const SearchPlan(
      id: 'near',
      name: 'Near home',
      priority: PlanPriority.immediate,
      places: [HomeArea(place: 'Exampleton')],
      countries: ['GB'],
      everyMinutes: 30,
    ),
  );
  await book.savePlan(
    const SearchPlan(id: 'away', name: 'Further afield', countries: ['IE'], everyMinutes: 360),
  );
  final today = isoDate(DateTime.now());
  final near = await book.importPostings(
    [samplePosting(id: 'n1', title: 'Ward Clerk', company: 'Example Trust')],
    sampleProfile,
    today: today,
    plan: 'near',
  );
  await book.importPostings(
    [samplePosting(id: 'a1', title: 'Medical Secretary', company: 'Sample Clinic')],
    sampleProfile,
    today: today,
    plan: 'away',
  );
  expect(near, hasLength(1));
}

void main() {
  testWidgets('the Jobs page lists the plans, filters by one, and adds and pauses plans', (tester) async {
    final app = AppHarness(tester)..desktop();
    await app.open(seed: _seed);
    await app.run();
    await app.go('Jobs');
    expect(find.byKey(const ValueKey('plan.near')), findsOneWidget);
    expect(find.byKey(const ValueKey('plan.near.new')), findsOneWidget);
    expect(find.text('Ward Clerk'), findsOneWidget);
    expect(find.text('Medical Secretary'), findsOneWidget);

    await app.tap(find.byKey(const ValueKey('plan.near')));
    expect(find.text('Ward Clerk'), findsOneWidget);
    expect(find.text('Medical Secretary'), findsNothing);
    expect(find.text('Search this plan now'), findsOneWidget);
    expect(find.textContaining('Searches use its places: Exampleton.'), findsOneWidget);

    // Search job sites links go to the picked plan's place, not the profile's.
    await app.tap(find.byIcon(Icons.travel_explore));
    expect(find.textContaining('Plan: Near home.'), findsOneWidget);
    expect(find.text('Exampleton'), findsWidgets);
    await tester.tapAt(const Offset(10, 10));
    await app.settle();

    // A second plan adds its jobs; the pick is kept on this device.
    await app.tap(find.byKey(const ValueKey('plan.away')));
    expect(find.text('Ward Clerk'), findsOneWidget);
    expect(find.text('Medical Secretary'), findsOneWidget);
    expect(find.text('Search 2 plans now'), findsOneWidget);
    final kept = await tester.runAsync(() => app.book.db.localSetting(LocalKeys.pickedPlans));
    expect(jsonDecode(kept!), unorderedEquals(['near', 'away']));

    await app.tap(find.byKey(const ValueKey('plan.near')));
    expect(find.text('Ward Clerk'), findsNothing);
    await app.tap(find.byKey(const Key('plan-all')));
    expect(find.text('Ward Clerk'), findsOneWidget);
    expect(find.text('Medical Secretary'), findsOneWidget);
    expect(find.text('Search all now'), findsOneWidget);

    // Add a plan, with a commute table.
    await app.tap(find.byKey(const Key('plans-add')));
    await app.enter('Name', 'Coast');
    await app.enter('Countries', 'GB');
    await app.enter('Commute table', 'Sampleby = 25\nFarfield = 70');
    await app.enter('Longest commute (minutes, door to door)', '60');
    await app.tapText('Save');
    final plans = (await tester.runAsync(app.book.searchPlans))!;
    final coast = plans.singleWhere((p) => p.name == 'Coast');
    expect(coast.commute.map((c) => c.minutes), [25, 70]);
    expect(coast.commuteMinutes, 60);
    expect(coast.origin, PlanOrigin.user);

    // A bad commute line is caught.
    await app.tap(find.byKey(const Key('plans-add')));
    await app.enter('Name', 'Broken');
    await app.enter('Commute table', 'Sampleby twenty');
    await app.tapText('Save');
    expect(find.text('Write each commute line as "Town = 25".'), findsOneWidget);
    await app.tapText('Cancel');

    // Pause from the menu.
    await app.tap(
      find.descendant(of: find.byKey(const ValueKey('plan.away')), matching: find.byIcon(Icons.more_vert)),
    );
    await app.tap(find.byKey(const ValueKey('plan-menu.pause')));
    final away = (await tester.runAsync(app.book.searchPlans))!.singleWhere((p) => p.id == 'away');
    expect(away.paused, isTrue);
    expect(tester.takeException(), isNull);
    await app.close();
  });

  test('a plan needing sponsorship keeps UK jobs at listed sponsors and all jobs elsewhere', () async {
    final book = CareerBook(await Store.open(memoryDatabase()));
    const plan = SearchPlan(id: 'v', name: 'Visa', needsSponsorship: true);
    Posting at(String id, String company, String country) => Posting(
      source: 'demo',
      sourceId: id,
      title: 'Ward Clerk',
      company: company,
      location: 'Exampletown',
      country: country,
    );
    await book.importPostings(
      [at('1', 'Listed Co', 'GB'), at('2', 'Unlisted Co', 'GB'), at('3', 'Anywhere Co', 'AE')],
      sampleProfile,
      today: '2026-12-01',
      plan: 'v',
    );
    await book.importPostings([at('4', 'Other Listed Co', 'GB')], sampleProfile, today: '2026-12-01');
    final jobs = await book.db.select(book.db.jobListings).get();
    final kept = onPlan(jobs, [
      plan,
    ], (e) => e.contains('Listed Co') && !e.contains('Unlisted') ? true : null);
    expect(kept.map((j) => j.company), unorderedEquals(['Listed Co', 'Anywhere Co']));
    expect(onPlan(jobs, const [], null), hasLength(4));
  });
}
