import 'package:brahma_core/brahma_core.dart' show addDays, today;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:udyoga/domain/book.dart';
import 'package:udyoga/domain/eligibility.dart' show addMonths;
import 'package:udyoga/domain/feeds.dart';
import 'package:udyoga/domain/switch_path.dart';
import 'package:udyoga/domain/work_rights.dart';
import 'package:udyoga/ui/job_page.dart';
import 'package:udyoga/ui/switch_path_page.dart';

import 'app_harness.dart';
import 'support.dart';

// Every employer and date here is made up, and relative to today.

void main() {
  final now = today();

  Future<void> seedRights(CareerBook b) async {
    await b.saveProfile(sampleProfile);
    await b.saveWorkRights(
      WorkRights(
        passports: const ['IN'],
        rightToWork: [RightToWork(country: 'GB', status: 'Example partner visa', until: addMonths(now, 10))],
      ),
    );
  }

  testWidgets('a care job page starts a switch plan with the employer and rate', (tester) async {
    final app = AppHarness(tester)..phone();
    late String id;
    await app.open(
      seed: (b) async {
        await seedRights(b);
        id = (await b.importPostings(
          [
            Posting(
              source: 'reed',
              sourceId: 'c1',
              title: 'Care Assistant',
              company: 'Example Lodge Care Home',
              country: 'GB',
              description: 'Guaranteed 37.5 hours a week at £13.50 per hour.',
            ),
          ],
          await b.profile(),
          today: now,
        )).single;
      },
    );
    await app.run(home: JobPage(id));
    await tester.ensureVisible(find.byKey(const ValueKey('job.trackSwitch')));
    await app.settle();
    await app.tap(find.byKey(const ValueKey('job.trackSwitch')));
    expect(find.text('Add a care job'), findsOneWidget);
    await app.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Save')));
    final saved = (await tester.runAsync(app.book.switchPaths))!.single;
    expect(saved.employer, 'Example Lodge Care Home');
    expect(saved.soc, '6135');
    expect(saved.hourlyRate, 13.5);
    expect(tester.takeException(), isNull);
    await app.close();
  });

  testWidgets('the switch page shows dates, checks, the checklist and the settlement note', (tester) async {
    final app = AppHarness(tester)..desktop();
    await app.open(
      seed: (b) async {
        await seedRights(b);
        await b.saveSwitchPath(
          SwitchPath(
            id: 'p1',
            employer: 'Example Lodge Care Home',
            started: addMonths(now, -1),
            weeklyHours: 20,
            hourlyRate: 13.5,
            contract: SwitchContract.guaranteed,
          ),
        );
      },
    );
    await app.run(home: const SwitchPathPage());
    expect(find.text('Care worker switch'), findsOneWidget);
    expect(find.textContaining('Certificate possible from'), findsOneWidget);
    expect(find.textContaining('Apply by'), findsOneWidget);
    expect(find.textContaining('below the £25,000 minimum'), findsOneWidget);
    expect(find.textContaining('Udyoga does not give advice'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('switch.p1.dbs')));
    await app.tap(find.byKey(const ValueKey('switch.p1.dbs')));
    expect((await tester.runAsync(app.book.switchPaths))!.single.done.keys, ['dbs']);
    expect(tester.takeException(), isNull);
    await app.close();
  });

  testWidgets('Today shows a switch whose certificate date is near, and the visa clock names it', (
    tester,
  ) async {
    final app = AppHarness(tester)..desktop();
    await app.open(
      seed: (b) async {
        await seedRights(b);
        await b.saveSwitchPath(
          SwitchPath(
            id: 'p1',
            employer: 'Example Lodge Care Home',
            started: addDays(addMonths(now, -3), 10),
            weeklyHours: 37.5,
            hourlyRate: 14,
            contract: SwitchContract.guaranteed,
          ),
        );
      },
    );
    await app.run();
    expect(find.text('Care worker switch'), findsOneWidget);
    expect(find.textContaining('Certificate possible from'), findsWidgets);
    expect(find.textContaining('Care worker switch with Example Lodge Care Home'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await app.close();
  });
}
