// The Coach page with Sachiva's work log: today's entries above the
// check-in, the Sachiva story as a draft, CV lines and milestones that are
// added to the profile only when the user asks. Synthetic data only.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:udyoga/domain/work_log.dart';

import 'app_harness.dart';
import 'seed.dart';

void main() {
  testWidgets('the Coach shows the work log and adds a CV line only when asked', (tester) async {
    final app = AppHarness(tester)..desktop();
    await app.open(seed: seedWorkLog);
    await app.run();
    await app.go('Coach');

    expect(find.text('Logged in Sachiva today'), findsOneWidget);
    expect(find.text('• Filled 2 freed clinic slots from the waiting list'), findsOneWidget);
    expect(find.text('Anything the log leaves out?'), findsOneWidget);
    expect(find.textContaining('From Sachiva'), findsWidgets);
    expect(find.textContaining('1 to answer'), findsOneWidget);
    expect(find.text('From Sachiva through sync, as of 30 Nov 2026.'), findsOneWidget);
    expect(find.text('Filled 42 cancellation slots in 2026'), findsOneWidget);
    expect(find.text('50 cancellation slots filled'), findsOneWidget);

    final before = await tester.runAsync(() => app.book.profile());
    expect(before!.achievements, isEmpty);
    final row = find.ancestor(
      of: find.text('Filled 42 cancellation slots in 2026'),
      matching: find.byType(ListTile),
    );
    await app.tap(find.descendant(of: row, matching: find.byTooltip('Add to my profile')));
    final after = await tester.runAsync(() => app.book.profile());
    expect(after!.achievements, ['Filled 42 cancellation slots in 2026']);
    expect(find.descendant(of: row, matching: find.byTooltip('On your profile')), findsOneWidget);
    await app.close();
  });

  testWidgets('the Sachiva draft asks its questions and counts once checked', (tester) async {
    final app = AppHarness(tester)..desktop();
    await app.open(seed: seedWorkLog);
    await app.run();
    await app.go('Coach');
    await app.tapText('Filled 12 of 16 cancellation slots, so no RTT breaches');
    expect(find.text('Sachiva asks'), findsOneWidget);
    expect(find.text('• What were you asked to do, or what needed to happen?'), findsOneWidget);
    await app.tapText('Save as checked');
    final s = await tester.runAsync(() => app.book.sachivaStories());
    expect(s!.single.confirmed, isTrue);
    expect(find.textContaining('to check in Your stories'), findsNothing);
    await app.close();
  });

  testWidgets('the work log fits a phone', (tester) async {
    final app = AppHarness(tester)..phone();
    await app.open(seed: seedWorkLog);
    await app.run();
    await app.go('Coach');
    await tester.scrollUntilVisible(find.text('Milestones'), 300, scrollable: find.byType(Scrollable).first);
    await app.settle();
    expect(tester.takeException(), isNull);
    await app.close();
  });

  testWidgets('without a work log the Coach explains how to read one', (tester) async {
    final app = AppHarness(tester)..desktop();
    await app.open(seed: seedBook);
    await app.run();
    await app.go('Coach');
    expect(find.textContaining('pick the file sachiva-work-log.json here'), findsOneWidget);
    expect(find.text("Read Sachiva's work log"), findsOneWidget);
    expect(find.text('Logged in Sachiva today'), findsNothing);
    expect(find.text('How was your day?'), findsOneWidget);
    await app.close();
  });
}
