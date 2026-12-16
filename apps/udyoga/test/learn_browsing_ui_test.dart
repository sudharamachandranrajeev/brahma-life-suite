import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:udyoga/db/database.dart';
import 'package:udyoga/domain/employer_notes.dart';
import 'package:udyoga/domain/employers.dart';
import 'package:udyoga/domain/learn_browsing.dart';
import 'package:udyoga/domain/research_mode.dart';
import 'package:udyoga/ui/company_profile_page.dart';
import 'package:udyoga/ui/learn_ui.dart';
import 'package:udyoga/ui/site_page.dart';

import 'app_harness.dart';
import 'learn_browsing_test.dart' show processText, processUrl;

const employer = 'Example Health Systems';

void main() {
  testWidgets('the progress bar says what it is doing, then what it learned', (tester) async {
    Future<void> show(LearnProgress p) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: LearnStatusBar(p, onTap: () {})),
      ),
    );
    const reading = LearnProgress(stage: LearnStage.reading, url: processUrl, employer: employer);
    await show(reading);
    expect(find.text('Reading this page…'), findsOneWidget);
    expect(find.textContaining('Stay on this page until it says done'), findsOneWidget);
    expect(find.byKey(const ValueKey('learn.progress')), findsOneWidget);
    expect(find.text('See what it learned'), findsNothing);

    await show(reading.copyWith(stage: LearnStage.looking, area: LearnArea.interview));
    expect(
      find.text('Looking for hiring steps, tests, interview format, values, tips, benefits, role facts'),
      findsOneWidget,
    );
    expect(find.textContaining('now: interview format'), findsOneWidget);
    final bar = tester.widget<LinearProgressIndicator>(find.byKey(const ValueKey('learn.progress')));
    expect(bar.value, closeTo(0.5, 0.01));

    await show(
      LearnProgress(
        stage: LearnStage.done,
        url: processUrl,
        employer: employer,
        added: 4,
        coverage: coverageOf(['hiring', 'tests', 'tip', 'role']),
        suggestions: const [
          (
            area: LearnArea.interview,
            link: PageLink('Interview tips', 'https://careers.example.org/interviews'),
          ),
        ],
      ),
    );
    expect(
      find.text('Done: learned 4 new things about Example Health Systems from this page. You can move on.'),
      findsOneWidget,
    );
    expect(find.textContaining('Udyoga knows 4 of 7 things about Example Health Systems'), findsOneWidget);
    expect(find.textContaining('Still missing: interview format, values, benefits'), findsOneWidget);
    expect(find.textContaining('"Interview tips" (interview format)'), findsOneWidget);
    expect(find.byKey(const ValueKey('learn.progress')), findsNothing);
    expect(find.text('See what it learned'), findsOneWidget);

    await show(const LearnProgress(stage: LearnStage.unclear, url: processUrl));
    expect(find.textContaining('can\'t tell which employer'), findsOneWidget);
    expect(find.text('Link to an application'), findsOneWidget);
  });

  testWidgets(
    'the company profile: coverage, the hiring timeline, sayings with sources, jobs and applications',
    (tester) async {
      final h = AppHarness(tester)..desktop();
      await h.open(
        seed: (b) async {
          await b.keepEmployerNotes(
            employer: employer,
            items: learnFromPage(const LearnPage(url: processUrl, text: processText)),
            url: processUrl,
            sourceDate: '2026-11-30',
          );
          await b.keepEmployerNotes(
            employer: employer,
            items: const [NoteDraft(NoteKind.staff, 'Supportive managers and good training.')],
            url: 'https://www.glassdoor.co.uk/Reviews/example',
          );
          await b.db.customStatement(
            "INSERT INTO job_listings (id, title, company, found, status) "
            "VALUES ('j1', 'Data Analyst', 'EXAMPLE HEALTH SYSTEMS', '2026-12-01', 'new')",
          );
          await b.db.customStatement(
            "INSERT INTO job_listings (id, title, company, found, status) "
            "VALUES ('j2', 'Ward Clerk', 'Other Trust', '2026-12-01', 'new')",
          );
          await b.db.customStatement(
            "INSERT INTO job_applications (id, title, company, updated, stage, url) "
            "VALUES ('a1', 'Implementation Specialist', 'Example Health Systems', '2026-12-02', 'interview', "
            "'https://careers.example-health.example/roles/implementation-specialist/')",
          );
          await b.db.customStatement(
            "INSERT INTO job_applications (id, title, company, updated, stage) "
            "VALUES ('a2', 'Trainee Analyst', 'example health systems', '2026-10-02', 'rejected')",
          );
        },
      );
      await h.run(home: const CompanyProfilePage(employer));
      expect(find.textContaining('Udyoga knows 4 of 7 things about Example Health Systems'), findsOneWidget);
      // The routes, in order, with numbered steps.
      expect(find.text('Example Health Systems says: Route 1: Direct application'), findsOneWidget);
      expect(find.text('Face-to-face interview at our Exampletown office'), findsWidgets);
      expect(find.text('Turn up with your Photo ID'), findsOneWidget);
      expect(
        find.text('Example Health Systems says: The whole process takes roughly 5 weeks.'),
        findsOneWidget,
      );
      // Every item says who said it, with its site and date.
      expect(
        find.text(
          'Example Health Systems says: Make sure you include all relevant grades on your application.',
        ),
        findsOneWidget,
      );
      expect(find.text('A staff review says: Supportive managers and good training.'), findsOneWidget);
      expect(find.textContaining('careers.example-health.example · dated 30 Nov 2026'), findsWidgets);
      // Its jobs, matched by name whatever the case, and the person's applications with where each stands.
      expect(find.text('Data Analyst'), findsOneWidget);
      expect(find.text('Ward Clerk'), findsNothing);
      expect(find.textContaining('Interview, since'), findsOneWidget);
      expect(find.textContaining('Outcome: Rejected'), findsOneWidget);

      // Remove takes an item out.
      late List<EmployerNote> before, after;
      await tester.runAsync(() async => before = await h.book.employerNotes(employer: employer));
      final tip = before.firstWhere((n) => n.body.startsWith('Make sure'));
      await h.tap(find.byKey(ValueKey('company.remove.${tip.id}')));
      await tester.runAsync(() async => after = await h.book.employerNotes(employer: employer));
      expect(after.length, before.length - 1);

      // Watch this employer: with the careers site it was learned from, the site its application is on.
      await h.tap(find.byKey(const ValueKey('company.watch')));
      late List<WatchedEmployer> watched;
      await tester.runAsync(() async => watched = await h.book.watchedEmployers());
      expect(watched.single.name, employer);
      expect(watched.single.sources, ['https://careers.example-health.example/']);
      expect(find.byKey(const ValueKey('company.watch')), findsNothing);
      expect(find.textContaining('You watch Example Health Systems'), findsOneWidget);
    },
  );

  testWidgets('Companies lists each employer with notes', (tester) async {
    final h = AppHarness(tester)..desktop();
    await h.open(
      seed: (b) => b.keepEmployerNotes(
        employer: employer,
        items: const [NoteDraft(NoteKind.tip, 'Bring your photo ID.')],
        url: processUrl,
      ),
    );
    await h.run(home: const CompaniesPage());
    expect(find.text(employer), findsOneWidget);
    expect(find.textContaining('Knows 1 of 7 things'), findsOneWidget);
    await h.tapText(employer);
    expect(find.text('What Udyoga knows'), findsOneWidget);
  });

  testWidgets('an employer page opened in Udyoga is learned from, with progress, and items can be removed', (
    tester,
  ) async {
    final h = AppHarness(tester)..desktop();
    await h.open();
    await h.run();
    h.browser
      ..current = (url: processUrl, title: 'Application process', text: processText)
      ..reads[scrollProbeScript] = jsonEncode({'url': processUrl, 'y': 0})
      ..reads[learnPageScript] = jsonEncode({
        'url': processUrl,
        'title': 'Application process | Example Health Systems',
        'text': processText,
        'site': 'Example Health Systems Careers',
        'links': [
          {'t': 'Our values', 'h': 'https://careers.example-health.example/values/'},
        ],
        'loading': false,
      });
    unawaited(openSite(tester.element(find.byType(Scaffold).first), url: processUrl, title: 'Careers'));
    await h.settle();
    // The first look notes where the page is; the next, with the page still, reads it.
    String? headline;
    for (var i = 0; i < 4 && headline?.startsWith('Done') != true; i++) {
      await tester.pump(SitePage.lookEvery);
      await h.settle();
      final f = find.byKey(const ValueKey('learn.headline'));
      headline = f.evaluate().isEmpty ? null : tester.widget<Text>(f).data;
    }
    expect(headline, startsWith('Done: learned '));
    expect(headline, endsWith(' new things about Example Health Systems from this page. You can move on.'));
    expect(find.textContaining('"Our values" (values)'), findsOneWidget);
    // Nothing was clicked, scrolled or opened: only read.
    expect(h.browser.opened, [processUrl]);

    late List<EmployerNote> kept;
    await tester.runAsync(() async => kept = await h.book.employerNotes(employer: employer));
    expect(kept.map((n) => n.kind).toSet(), containsAll(['hiring', 'tests', 'interview', 'tip']));
    expect(kept.every((n) => n.sourceUrl == processUrl), isTrue);
    expect(kept.any((n) => n.body.contains('Jane Example')), isFalse);

    // The bar opens what was learned; Remove takes one out.
    await h.tap(find.byKey(const ValueKey('learn.status')));
    expect(find.text('Learned from this page about Example Health Systems'), findsOneWidget);
    await h.tap(find.byKey(ValueKey('learn.remove.${kept.last.id}')));
    late List<EmployerNote> left;
    await tester.runAsync(() async => left = await h.book.employerNotes(employer: employer));
    expect(left, hasLength(kept.length - 1));
  });

  testWidgets('with the setting off, nothing is read or kept', (tester) async {
    final h = AppHarness(tester)..desktop();
    await h.open(seed: (b) => b.db.setLocalSetting(learnBrowsingKey, 'off'));
    await h.run();
    h.browser
      ..current = (url: processUrl, title: 'Application process', text: processText)
      ..reads[scrollProbeScript] = jsonEncode({'url': processUrl, 'y': 0})
      ..reads[learnPageScript] = jsonEncode({'url': processUrl, 'text': processText});
    unawaited(openSite(tester.element(find.byType(Scaffold).first), url: processUrl, title: 'Careers'));
    await h.settle();
    for (var i = 0; i < 3; i++) {
      await tester.pump(SitePage.lookEvery);
      await h.settle();
    }
    expect(find.byKey(const ValueKey('learn.status')), findsNothing);
    expect(h.browser.scripts, isNot(contains(learnPageScript)));
    late List<EmployerNote> kept;
    await tester.runAsync(() async => kept = await h.book.employerNotes());
    expect(kept, isEmpty);
  });
}
