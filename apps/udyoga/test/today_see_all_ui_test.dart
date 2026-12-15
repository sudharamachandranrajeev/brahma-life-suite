import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:udyoga/db/database.dart';
import 'package:udyoga/domain/preferences.dart';
import 'package:udyoga/domain/todos.dart';
import 'package:udyoga/ui/applications_page.dart';
import 'package:udyoga/ui/preferences_page.dart';
import 'package:udyoga/ui/today_page.dart';
import 'package:udyoga/ui/todos.dart';

import 'app_harness.dart';

void main() {
  testWidgets('Today: "See all 7" opens a page that lists all 7 follow-ups', (tester) async {
    final app = AppHarness(tester)..desktop();
    await app.open(
      seed: (book) async {
        for (var i = 0; i < 7; i++) {
          final id = 'app-$i';
          await book.save(
            book.db.jobApplications,
            JobApplicationsCompanion.insert(
              id: id,
              title: 'Ward Clerk $i',
              company: const Value('Example Trust'),
              updated: '2026-11-01',
              followUp: const Value('2026-11-10'),
              stage: const Value('applied'),
            ),
            id,
          );
        }
      },
    );
    await app.run(home: const TodayPage());

    expect(find.byType(ApplicationTile), findsNWidgets(5));
    expect(find.text('See all 7'), findsOneWidget);
    await app.tapText('See all 7');
    expect(find.text('Follow up today (7)'), findsOneWidget);
    // Today stays under the new page: count the rows on the top one.
    final top = find.byType(Scaffold).last;
    expect(
      find.descendant(of: top, matching: find.byType(ApplicationTile), skipOffstage: false),
      findsNWidgets(7),
    );
    await app.close();
  });

  testWidgets('Preferences: an answer updates the targets, says what changed and moves on', (tester) async {
    final app = AppHarness(tester)..desktop();
    await app.open();
    await app.run(home: const PreferencesPage());

    // The first question is roles; type two.
    expect(find.text(prefQuestions.first.question), findsOneWidget);
    await app.enter('Your answer', 'Ward Clerk; Medical Receptionist');
    await app.tapText('Save answer');
    final p = await tester.runAsync(() => app.book.profile());
    expect(p!.targets.roles, ['Ward Clerk', 'Medical Receptionist']);
    expect(find.byKey(const Key('prefs-changed')), findsOneWidget);
    expect(find.text('Roles: Ward Clerk, Medical Receptionist'), findsWidgets);
    expect(find.text('Search now with these'), findsOneWidget);
    // The next question is up.
    expect(find.text(prefQuestions[1].question), findsOneWidget);
    await app.close();
  });

  testWidgets('Today: the to-do "See all 8" opens a page with all 8 open to-dos', (tester) async {
    final app = AppHarness(tester)..desktop();
    await app.open(
      seed: (b) => b.importTodos([
        for (var i = 0; i < 8; i++) SeedTodo(id: 't$i', title: 'To-do number $i', due: '2026-11-0${i + 1}'),
      ], today: '2026-11-01'),
    );
    await app.run(home: const TodayPage());
    await app.tapText('See all 8');
    expect(find.text('To-do (8)'), findsOneWidget);
    expect(
      find.descendant(of: find.byType(Scaffold).last, matching: find.byType(TodoTile)),
      findsNWidgets(8),
    );
    await app.close();
  });
}
