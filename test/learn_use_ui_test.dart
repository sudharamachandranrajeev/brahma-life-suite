import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:udyoga/domain/book.dart';
import 'package:udyoga/domain/employer_notes.dart' show EmployerNotesBook;
import 'package:udyoga/domain/employers.dart';
import 'package:udyoga/domain/learn_browsing.dart';
import 'package:udyoga/ui/applications_page.dart';
import 'package:udyoga/ui/company_profile_page.dart';
import 'package:udyoga/ui/spoken_round_page.dart';

import 'app_harness.dart';
import 'learn_browsing_test.dart' show processText, processUrl, roleText, roleUrl;
import 'learn_use_test.dart' show valuesText, valuesUrl;
import 'spoken_round_ui_test.dart' show FakeEngines;

const employer = 'Example Health Systems';

Future<void> learn(CareerBook b, String who, String url, String text) => b.keepEmployerNotes(
  employer: who,
  items: learnFromPage(LearnPage(url: url, text: text)),
  url: url,
);

Future<void> seed(CareerBook b) async {
  await learn(b, employer, processUrl, processText);
  await learn(b, employer, roleUrl, roleText);
  await learn(b, employer, valuesUrl, valuesText);
  await b.db.customStatement(
    'INSERT INTO job_applications (id, title, company, updated, stage, url) '
    "VALUES ('a1', 'Implementation Specialist', '$employer', '2026-12-02', 'applied', '$roleUrl')",
  );
}

/// No row of the page is wider than the screen.
void expectNoOverflow(WidgetTester tester) => expect(tester.takeException(), isNull);

void main() {
  for (final width in [320.0, 400.0]) {
    testWidgets(
      'at ${width.toInt()} px the profile shows practice questions with sources and starts a round',
      (tester) async {
        tester.view.physicalSize = Size(width, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final h = AppHarness(tester);
        await h.open(seed: seed);
        await h.run(
          home: const CompanyProfilePage(employer),
          overrides: [spokenEnginesProvider.overrideWith((ref) async => FakeEngines())],
        );
        expectNoOverflow(tester);
        expect(find.text('Practise for $employer'), findsOneWidget);
        expect(find.text('Tell us how you show integrity in your work.'), findsOneWidget);
        expect(
          find.textContaining("From Example Health Systems' pages · careers.example-health.example"),
          findsWidgets,
        );
        await h.tap(find.byKey(const ValueKey('company.practise')));
        expect(find.byType(SpokenRoundPage), findsOneWidget);
        late int rounds;
        await tester.runAsync(
          () async => rounds = (await h.book.db.select(h.book.db.careerPractice).get()).length,
        );
        expect(rounds, 1);
      },
    );
  }

  testWidgets(
    'a watched employer: Watching on Companies, Patterns, new jobs on its profile, at phone width',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final h = AppHarness(tester);
      await h.open(
        seed: (b) async {
          await seed(b);
          for (final (name, site) in [('Example Trust', 'example-trust'), ('Sample Care', 'sample-care')]) {
            await learn(b, name, 'https://careers.$site.example/process', '''
How we recruit
1. Apply online
2. Take a logic and reasoning test
3. A face-to-face interview
''');
          }
          await b.saveWatchedEmployer(const WatchedEmployer(id: 'example-health', name: employer));
          await b.db.customStatement(
            'INSERT INTO job_listings (id, title, company, found, status) VALUES '
            "('w1', 'Trainer', 'Example Health Systems', '2026-12-10', 'new'), "
            "('w2', 'Old Role', 'Example Health Systems', '2026-12-01', 'dismissed')",
          );
        },
      );
      await h.run(home: const CompaniesPage());
      expectNoOverflow(tester);
      expect(find.byKey(const ValueKey('companies.watching.examplehealthsystems')), findsOneWidget);
      expect(find.byKey(const ValueKey('companies.watching.exampletrust')), findsNothing);
      expect(find.text('Patterns'), findsOneWidget);
      final logic = find.byKey(const ValueKey('companies.pattern.Tests.Logic and reasoning'));
      expect(find.descendant(of: logic, matching: find.text('3 employers')), findsOneWidget);
      await h.tap(logic);
      expect(find.text('careers.example-trust.example'), findsOneWidget);
      expectNoOverflow(tester);

      await h.tapText(employer);
      expect(find.text('New jobs from your watch'), findsOneWidget);
      expect(find.byKey(const ValueKey('company.watchJob.w1')), findsOneWidget);
      expect(find.byKey(const ValueKey('company.watchJob.w2')), findsNothing);
      // Watched by name only: its careers site can be added, as its application is there.
      await h.tap(find.byKey(const ValueKey('company.watchSite')));
      late List<WatchedEmployer> watched;
      await tester.runAsync(() async => watched = await h.book.watchedEmployers());
      expect(watched.single.sources, ['https://careers.example-health.example/']);
      expect(find.byKey(const ValueKey('company.watchSite')), findsNothing);
      expectNoOverflow(tester);
    },
  );

  testWidgets('an open application shows the employer\'s tips and tests at phone width', (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final h = AppHarness(tester);
    await h.open(seed: seed);
    await h.run(home: const ApplicationPage('a1'));
    expectNoOverflow(tester);
    final tips = find.byKey(const ValueKey('application.tips'));
    await tester.ensureVisible(tips);
    expect(find.text('Tips from $employer'), findsOneWidget);
    expect(
      find.text('$employer says: Make sure you include all relevant grades on your application.'),
      findsOneWidget,
    );
    expect(find.text('$employer says: It uses a logic and reasoning test.'), findsOneWidget);
    expect(find.descendant(of: tips, matching: find.text('careers.example-health.example')), findsWidgets);
  });
}
