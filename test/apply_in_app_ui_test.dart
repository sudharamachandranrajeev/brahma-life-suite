import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:udyoga/db/database.dart';
import 'package:udyoga/domain/activity.dart';
import 'package:udyoga/domain/form_fill.dart';
import 'package:udyoga/domain/question_inventory.dart';
import 'package:udyoga/domain/research_mode.dart';
import 'package:udyoga/ui/common.dart';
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
    expect(find.text('Site: jobs.example.org'), findsOneWidget);
    // Not linked to an application: the site cannot be checked, so nothing starts ticked.
    expect(find.textContaining('not linked to one of your applications'), findsOneWidget);
    for (var i = 0; i < 3; i++) {
      expect(tester.widget<CheckboxListTile>(find.byKey(ValueKey('fill.row.$i'))).value, isFalse);
    }
    expect(find.text('Alex Example'), findsOneWidget);
    expect(find.text('Password'), findsNothing);
    expect(find.text('Describe a time you improved patient care'), findsOneWidget);
    // Nothing from the page is kept before Fill is pressed.
    late List<FormQuestion> before;
    await tester.runAsync(() async => before = await h.book.formQuestions());
    expect(before, isEmpty);

    await h.tap(find.byKey(const ValueKey('fill.row.0')));
    await h.tap(find.byKey(const ValueKey('fill.row.2')));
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

  Future<AppHarness> linked(WidgetTester tester, String jobUrl) async {
    final h = AppHarness(tester)..desktop();
    await h.open(
      seed: (b) async {
        await b.saveProfile(sampleProfile);
        await b.db.customStatement(
          'INSERT INTO job_applications (id, title, company, updated, stage, url) '
          "VALUES ('a1', 'Ward Clerk', 'Sample Trust', '2026-12-01', 'preparing', ?)",
          [jobUrl],
        );
      },
    );
    await h.run();
    h.browser
      ..current = (url: url, title: 'Apply | Example Jobs', text: 'Application form')
      ..reads[listFieldsScript] = jsonEncode({
        'url': url,
        'title': 'Apply',
        'fields': [
          {'selector': '#n', 'label': 'Full name', 'type': 'text'},
        ],
      });
    unawaited(
      openSite(
        tester.element(find.byType(Scaffold).first),
        url: url,
        title: 'Example Jobs',
        applicationId: 'a1',
      ),
    );
    await h.settle();
    await h.tap(find.byTooltip('Fill from my answers'));
    await h.settle();
    return h;
  }

  testWidgets("on the application's own site the rows start ticked", (tester) async {
    await linked(tester, 'https://jobs.example.org/job/7');
    expect(find.text('Site: jobs.example.org'), findsOneWidget);
    expect(find.textContaining('but the job you are applying for is on'), findsNothing);
    expect(tester.widget<CheckboxListTile>(find.byKey(const ValueKey('fill.row.0'))).value, isTrue);
  });

  testWidgets('on another site than the job, a warning shows and nothing starts ticked', (tester) async {
    await linked(tester, 'https://careers.sample-trust.example.com/job/7');
    expect(find.text('Site: jobs.example.org'), findsOneWidget);
    expect(
      find.textContaining(
        'This page is on jobs.example.org, but the job you are applying for is on '
        'careers.sample-trust.example.com',
      ),
      findsOneWidget,
    );
    expect(tester.widget<CheckboxListTile>(find.byKey(const ValueKey('fill.row.0'))).value, isFalse);
  });

  testWidgets('if the page moves to another site before Fill, nothing is filled', (tester) async {
    final h = await linked(tester, 'https://jobs.example.org/job/7');
    h.browser.nativeUrl = 'https://elsewhere.example.com/form';
    await h.tap(find.byKey(const ValueKey('fill.go')));
    await h.settle();
    expect(h.browser.boxFills, isEmpty);
    expect(find.textContaining('nothing was filled'), findsOneWidget);
    late List<FormQuestion> questions;
    await tester.runAsync(() async => questions = await h.book.formQuestions());
    expect(questions, isEmpty);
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

  testWidgets('Answers: an answer and a question can be deleted', (tester) async {
    final h = AppHarness(tester)..desktop();
    late FormQuestion q;
    late String answer;
    await h.open(
      seed: (b) async {
        q = await b.noteQuestion(question: 'Why do you want to work for us?', host: 'example.com');
        answer = await b.saveFormAnswer(groupId: q.groupId, length: 'short', body: 'Your values match mine.');
      },
    );
    await h.run();
    await h.go('Answers');
    expect(find.text('Your values match mine.'), findsOneWidget);
    await h.tap(find.byKey(ValueKey('inventory.answer.$answer')));
    await h.tapText('Delete this answer');
    await h.settle();
    expect(find.text('Your values match mine.'), findsNothing);

    await h.tapText('Where it was asked');
    await h.tap(find.byKey(ValueKey('inventory.question.${q.id}')));
    await h.tapText('Delete this question');
    await h.tapText('Delete');
    await h.settle();
    late List<FormQuestion> left;
    await tester.runAsync(() async => left = await h.book.formQuestions());
    expect(left, isEmpty);
  });

  test('only web and e-mail links are opened', () {
    for (final ok in ['https://jobs.example.org/a', 'http://www.example.com/', 'mailto:hr@example.com']) {
      expect(linkAllowed(ok), isTrue, reason: ok);
    }
    for (final bad in [
      'javascript:alert(1)',
      'file:///C:/Windows/notepad.exe',
      'intent://x#Intent;end',
      'ms-settings:privacy',
      'data:text/html,x',
      'https://',
      'mailto:',
      'not a link',
    ]) {
      expect(linkAllowed(bad), isFalse, reason: bad);
    }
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

    // Reading text in pictures is on until turned off.
    expect(tester.widget<SwitchListTile>(find.byKey(const ValueKey('research.pictures'))).value, isTrue);
    expect(find.textContaining('Only the text is kept, never the picture'), findsOneWidget);
    await h.tap(find.byKey(const ValueKey('research.pictures')));
    String? pictures;
    await tester.runAsync(() async => pictures = await h.session.db.localSetting(researchOcrKey));
    expect(pictures, 'off');
    expect(tester.widget<SwitchListTile>(find.byKey(const ValueKey('research.pictures'))).value, isFalse);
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
    // The confirmation page seen again (next looks, another address) is not offered again.
    h.browser.reads[scrollProbeScript] = jsonEncode({'url': '$done?again', 'y': 0});
    h.browser.current = (url: '$done?again', title: 'Application submitted', text: h.browser.current!.text);
    for (var i = 0; i < 4; i++) {
      await tester.pump(SitePage.lookEvery);
      await h.settle();
    }
    expect(find.text('Application sent?'), findsNothing);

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
      expect(await h.book.db.localSetting(applicationPageKey('a1')), '$done?again');
    });
    expect(a.stage, 'applied');
    expect(a.reference, 'SAMPLE-4471');
    expect(seen.single.title, 'Application submitted');
    // The reference found first is kept: a later page never re-sets it.
    expect(seen.single.detail, contains('SAMPLE-4471'));
    expect(kept.single, 'Why us?\nBecause ...');
    expect(left, '');
  });
}
