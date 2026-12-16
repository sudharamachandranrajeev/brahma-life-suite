// "From your work" on screen (activity-log plan L8): the Home card, Add
// into a new course, Never, the page with Sachiva's milestones read-only,
// the Settings card, and work-log evidence on the framework page. Made-up
// data: Sachiva's synthetic fixture arrives as the synced row.

import 'dart:convert';
import 'dart:io';

import 'package:brahma_core/brahma_core.dart' show WorkLog;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vidya/db/database.dart';
import 'package:vidya/domain/book.dart';
import 'package:vidya/domain/curriculum.dart';

import 'app_harness.dart';

final fixture = File('test/fixtures/work-log-v1.json').readAsStringSync();

Future<void> seedLog(LearningBook b) => b.db
    .into(b.db.bridgeWorkLog)
    .insert(
      BridgeWorkLogCompanion.insert(
        id: WorkLog.rowId,
        source: 'sachiva',
        log: fixture,
        updated: '2026-11-30T09:00:00Z',
      ),
    );

void main() {
  testWidgets('Home offers the first suggestion; Add, Never and the page', (tester) async {
    final app = AppHarness(tester)..phone();
    await app.open(seed: seedLog);
    await app.run();
    expect(find.byKey(const Key('worklog-home')), findsOneWidget);
    expect(find.text('Accuracy and attention to detail'), findsOneWidget);
    expect(find.text('Nothing in your work log shows Accuracy and attention to detail yet.'), findsOneWidget);
    // Nothing was added by itself.
    expect(await tester.runAsync(() => app.book.db.select(app.book.db.learnCourses).get()), isEmpty);

    await app.tap(find.byKey(const Key('worklog-add-gap:competency:accuracy')));
    expect(find.text('Add to a course'), findsOneWidget);
    expect(tester.takeException(), isNull, reason: 'the add dialog on a phone');
    await app.tapText('Add');
    final courses = (await tester.runAsync(() => app.book.db.select(app.book.db.learnCourses).get()))!;
    expect(courses.single.title, 'From my work');
    final topics = (await tester.runAsync(() => app.book.db.select(app.book.db.learnTopics).get()))!;
    expect(topics.map((t) => t.title), contains('Checking your own work: a simple routine'));

    // The next one takes its place; Never puts it away for good.
    expect(find.byKey(const Key('worklog-suggestion-deepen:cancellation_slots')), findsOneWidget);
    expect(find.text('You filled 42 cancellation slots this year.'), findsOneWidget);
    await app.tap(find.byKey(const Key('worklog-never-deepen:cancellation_slots')));
    expect(find.byKey(const Key('worklog-suggestion-deepen:cancellation_slots')), findsNothing);
    expect(find.byKey(const Key('worklog-suggestion-deepen:chasing')), findsOneWidget);

    await app.tapText('Open');
    expect(find.text('Suggestions'), findsOneWidget);
    expect(find.byKey(const Key('worklog-milestones')), findsOneWidget);
    expect(find.text('50 cancellation slots filled'), findsOneWidget);
    expect(find.text('First time logged: Booking'), findsNothing);
    expect(tester.takeException(), isNull, reason: 'the page on a phone');
    await app.close();
  });

  testWidgets('Settings: no file yet, the synced log is used', (tester) async {
    final app = AppHarness(tester)..desktop();
    await app.open(seed: seedLog);
    await app.run();
    await app.go('Settings');
    final card = find.byKey(const Key('worklog-settings'));
    await tester.ensureVisible(card);
    await tester.pump();
    expect(find.text('No file picked on this device.'), findsOneWidget);
    expect(find.text('Read from sync · built for 30 Nov 2026 · 12 entries'), findsOneWidget);
    expect(find.byKey(const Key('worklog-pick')), findsOneWidget);
    await app.close();
  });

  testWidgets('the framework page shows work evidence from Sachiva', (tester) async {
    final app = AppHarness(tester)..desktop();
    await app.open(
      seed: (b) async {
        await seedLog(b);
        await b.importCurriculum(
          parseCurriculum(
            jsonEncode({
              'format': 'vidya-curriculum',
              'version': 3,
              'program': {'title': 'Band 4 admin'},
              'framework': {
                'id': 'admin-ksf',
                'name': 'Admin KSF (made up)',
                'status': 'final',
                'standards': [
                  {'id': 'communication', 'title': 'Communicating well'},
                  {'id': 'accuracy', 'title': 'Getting details right'},
                ],
              },
              'courses': [
                {
                  'title': 'Admin basics',
                  'topics': [
                    {'title': 'Letters'},
                  ],
                },
              ],
            }),
          ),
          today: '2026-12-02',
        );
      },
    );
    await app.run();
    await app.go('Learn');
    await app.tapText('Band 4 admin');
    await app.tap(find.byKey(const Key('framework-tile')));
    expect(find.byKey(const Key('framework-work-communication')), findsOneWidget);
    expect(find.textContaining('From Sachiva: 3 entries'), findsOneWidget);
    // No entry shows accuracy: still a gap.
    expect(find.byKey(const Key('framework-gap-accuracy')), findsOneWidget);
    expect(find.byKey(const Key('framework-gap-communication')), findsNothing);
    await app.close();
  });
}
