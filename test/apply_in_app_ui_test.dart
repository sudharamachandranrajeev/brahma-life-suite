import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:udyoga/db/database.dart';
import 'package:udyoga/domain/activity.dart';
import 'package:udyoga/domain/form_fill.dart';
import 'package:udyoga/domain/question_inventory.dart';
import 'package:udyoga/domain/research_mode.dart';
import 'package:udyoga/ui/form_fill_ui.dart';
import 'package:udyoga/ui/research_ui.dart';
import 'package:udyoga/ui/site_page.dart';

import 'app_harness.dart';
import 'support.dart';

void main() {
  const url = 'https://jobs.example.org/apply/7';

  testWidgets('Fill from my answers fills only the ticked boxes and never presses submit', (tester) async {
    final h = AppHarness(tester)..desktop();
    await h.open(seed: (b) => b.saveProfile(sampleProfile));
    await h.run();
    h.browser
      ..current = (url: url, title: 'Apply | Example Jobs', text: 'Application form')
      ..reads[listFieldsScript] = jsonEncode({
        'url': url,
        'title': 'Apply',
        'fields': [
          {'selector': '#n', 'label': 'Full name', 'type': 'text'},
          {'selector': '#e', 'label': 'Current employer', 'type': 'text'},
          {'selector': '#t', 'label': 'Current job title', 'type': 'text'},
          {'selector': '#p', 'label': 'Password', 'type': 'password'},
          {'selector': '#q', 'label': 'Describe a time you improved patient care', 'type': 'textarea'},
        ],
      });
    unawaited(openSite(tester.element(find.byType(Scaffold).first), url: url, title: 'Example Jobs'));
    await h.settle();
    await h.tap(find.byTooltip('Fill from my answers'));
    await h.settle();
    expect(find.text('Check before filling'), findsOneWidget);
    expect(find.text('Alex Example'), findsOneWidget);
    expect(find.text('Password'), findsNothing);
    expect(find.text('Describe a time you improved patient care'), findsOneWidget);

    await h.tap(find.byKey(const ValueKey('fill.row.1')));
    await h.tap(find.byKey(const ValueKey('fill.go')));
    await h.settle();
    expect(h.browser.boxFills.single.map((f) => (f.selector, f.value)), [
      ('#n', 'Alex Example'),
      ('#t', 'Staff Nurse'),
    ]);
    expect(find.textContaining('Udyoga never submits'), findsOneWidget);

    late List<ActivityStep> steps;
    late List<FormQuestion> questions;
    await tester.runAsync(() async {
      steps = await h.book.activity(kind: ActivityKind.fill);
      questions = await h.book.formQuestions();
    });
    expect(steps.single.title, 'Filled 2 boxes from my answers');
    // Labels only: what went into the boxes is not logged.
    expect(steps.single.detail, 'Full name\nCurrent job title');
    expect(steps.single.detail, isNot(contains('Alex')));
    expect(questions.single.question, 'Describe a time you improved patient care');
  });

  testWidgets('Answers: a question is drafted, approved and becomes the master', (tester) async {
    final h = AppHarness(tester)..desktop();
    late FormQuestion q;
    await h.open(
      seed: (b) async => q = await b.noteQuestion(
        question: 'Why do you want to work for us? (max 100 words)',
        host: 'example.com',
      ),
    );
    await h.run();
    await h.go('Answers');
    expect(find.text('Why do you want to work for us? (max 100 words)'), findsOneWidget);
    expect(find.text('Needs an answer'), findsOneWidget);
    await h.tap(find.byKey(ValueKey('inventory.draft.${q.groupId}')));
    expect(find.textContaining('What it asks:'), findsOneWidget);
    expect(find.text('Suggested'), findsWidgets);
    await tester.enterText(find.byKey(const ValueKey('draft.text')), 'Your values match mine.');
    await h.tap(find.byKey(const ValueKey('draft.approve')));
    await h.settle();

    late List<QuestionGroup> groups;
    await tester.runAsync(() async => groups = await h.book.questionGroups());
    final a = groups.single.answers.single;
    expect((a.body, a.status, a.master), ('Your values match mine.', 'approved', true));
    expect(find.text('Answered'), findsOneWidget);
    expect(find.text('Master'), findsOneWidget);
  });

  testWidgets('research mode stays off until the warning is accepted', (tester) async {
    final h = AppHarness(tester)..desktop();
    await h.open();
    await h.run(
      home: const Scaffold(body: SingleChildScrollView(child: ResearchModeCard())),
    );
    Future<String?> stored() async {
      String? v;
      await tester.runAsync(() async => v = await h.session.db.localSetting(researchModeKey));
      return v;
    }

    expect(tester.widget<SwitchListTile>(find.byKey(const ValueKey('research.switch'))).value, isFalse);
    await h.tap(find.byKey(const ValueKey('research.switch')));
    expect(find.text('Turn on research mode?'), findsOneWidget);
    expect(find.textContaining('the account at risk is yours'), findsOneWidget);
    await h.tapText('Cancel');
    expect(await stored(), isNull);

    await h.tap(find.byKey(const ValueKey('research.switch')));
    await h.tap(find.byKey(const ValueKey('research.accept')));
    expect(await stored(), 'on');
    expect(tester.widget<SwitchListTile>(find.byKey(const ValueKey('research.switch'))).value, isTrue);

    // Turning it off needs no warning.
    await h.tap(find.byKey(const ValueKey('research.switch')));
    expect(find.text('Turn on research mode?'), findsNothing);
    expect(await stored(), 'off');
  });

  testWidgets('tabs: more pages open beside the first, up to the cap, and close to free them', (
    tester,
  ) async {
    final h = AppHarness(tester)..desktop();
    await h.open();
    await h.run();
    unawaited(openSite(tester.element(find.byType(Scaffold).first), url: url, title: 'Example Jobs'));
    await h.settle();
    for (var i = 2; i <= maxTabs + 1; i++) {
      await h.tap(find.byKey(const ValueKey('tabs.new')));
      await tester.enterText(find.byKey(const ValueKey('tabs.address')), 'jobs.example.org/$i');
      await h.tapText('Open');
    }
    expect(h.browser.opened, hasLength(maxTabs));
    expect(find.textContaining('$maxTabs pages are open'), findsOneWidget);
    expect(find.byKey(ValueKey('tabs.tab.${maxTabs - 1}')), findsOneWidget);
    await h.tap(
      find.descendant(
        of: find.byKey(const ValueKey('tabs.tab.1')),
        matching: find.byTooltip('Close this page'),
      ),
    );
    expect(h.browser.closed, 1);
    expect(find.byKey(ValueKey('tabs.tab.${maxTabs - 1}')), findsNothing);
  });

  testWidgets('a confirmation page is noted, the filled answers kept, and Applied offered', (tester) async {
    final h = AppHarness(tester)..desktop();
    await h.open(
      seed: (b) async {
        await b.db.customStatement(
          "INSERT INTO job_applications (id, title, company, updated, stage) "
          "VALUES ('a1', 'Ward Clerk', 'Sample Trust', '2026-12-01', 'preparing')",
        );
        await b.db.setLocalSetting(
          filledAnswersKey('a1'),
          jsonEncode([
            {'label': 'Why us?', 'value': 'Because ...'},
          ]),
        );
      },
    );
    await h.run();
    const done = 'https://jobs.example.org/apply/7/done';
    h.browser
      ..current = (
        url: done,
        title: 'Application submitted',
        text: 'Thank you for your application. Your reference number is SAMPLE-4471.',
      )
      ..reads[scrollProbeScript] = jsonEncode({'url': done, 'y': 0});
    unawaited(
      openSite(
        tester.element(find.byType(Scaffold).first),
        url: url,
        title: 'Example Jobs',
        applicationId: 'a1',
      ),
    );
    await h.settle();
    await tester.pump(SitePage.lookEvery);
    await h.settle();
    expect(find.text('Application sent?'), findsOneWidget);
    await h.tapText('Move to Applied');

    late JobApplication a;
    late List<ActivityStep> seen;
    late List<String> kept;
    String? left;
    await tester.runAsync(() async {
      a = await h.book.application('a1');
      seen = await h.book.activity(kind: ActivityKind.submitSeen);
      kept = [
        for (final r in await h.book.db.select(h.book.db.jobArchive).get())
          if (r.kind == 'submitted') r.content,
      ];
      left = await h.book.db.localSetting(filledAnswersKey('a1'));
      // The application's last page is kept for next time.
      expect(await h.book.db.localSetting(applicationPageKey('a1')), done);
    });
    expect(a.stage, 'applied');
    expect(a.reference, 'SAMPLE-4471');
    expect(seen.single.title, 'Application submitted');
    expect(seen.single.detail, contains('SAMPLE-4471'));
    expect(kept.single, 'Why us?\nBecause ...');
    expect(left, '');
  });
}
