import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:udyoga/db/database.dart';
import 'package:udyoga/domain/activity.dart';
import 'package:udyoga/domain/book.dart';
import 'package:udyoga/domain/pipeline.dart';
import 'package:udyoga/domain/skip_reasons.dart';
import 'package:udyoga/ui/applications_page.dart';
import 'package:udyoga/ui/job_page.dart';
import 'package:udyoga/ui/jobs_page.dart';
import 'package:udyoga/ui/skip_reasons_ui.dart';
import 'package:udyoga/ui/today_page.dart';

import 'app_harness.dart';

/// A made-up job at Sample Trust in Exampletown.
Future<void> _job(
  CareerBook b,
  String id, {
  String title = 'Ward Clerk',
  String? closing,
  String status = 'new',
}) => b.save(
  b.db.jobListings,
  JobListingsCompanion.insert(
    id: id,
    title: title,
    company: const Value('Sample Trust'),
    location: const Value('Exampletown'),
    closing: Value(closing),
    status: Value(status),
    found: today(),
  ),
  id,
);

void main() {
  testWidgets('Didn\'t apply: one tap marks the job; the reason sheet can be skipped', (tester) async {
    final app = AppHarness(tester)..desktop();
    await app.open(seed: (b) => _job(b, 'j1'));
    await app.run(home: const JobPage('j1'));

    await app.tap(find.byKey(const Key('job-didnt-apply')));
    // Marked before any reason is given.
    late Job job;
    late List<SkipRow> rows;
    await tester.runAsync(() async {
      job = await app.book.job('j1');
      rows = await app.book.skips(jobId: 'j1');
    });
    expect(job.status, 'dismissed');
    expect(rows.single.kind, 'didnt_apply');
    expect(find.text("Why didn't you apply?"), findsOneWidget);
    expect(find.textContaining('Udyoga will learn your patterns'), findsOneWidget);
    expect(find.textContaining('Coming later'), findsOneWidget);

    await app.tap(find.byKey(const Key('skip-sheet-skip')));
    expect(find.text("Why didn't you apply?"), findsNothing);
    expect(find.byKey(const Key('job-skip-reasons')), findsOneWidget);
    expect(find.text('No reasons given.'), findsOneWidget);
    expect(find.byKey(const Key('job-restore')), findsOneWidget);
    await app.close();
  });

  testWidgets('the reason sheet keeps codes and a note; Edit and Remove on the job page', (tester) async {
    final app = AppHarness(tester)..desktop();
    await app.open(seed: (b) => _job(b, 'j1'));
    await app.run(home: const JobPage('j1'));

    await app.tap(find.byKey(const Key('job-didnt-apply')));
    await app.tap(find.byKey(const ValueKey('reason-pay_too_low')));
    await app.tap(find.byKey(const ValueKey('reason-other')));
    expect(find.text('What else? (optional)'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('skip-note')), 'Night shifts only, Exampletown');
    await tester.pump();
    await app.tap(find.byKey(const Key('skip-sheet-save')));

    late List<SkipRow> rows;
    late List<ActivityStep> steps;
    await tester.runAsync(() async {
      rows = await app.book.skips(jobId: 'j1');
      steps = await app.book.activity(kind: ActivityKind.jobMarked);
    });
    expect(reasonCodes(rows.single), ['pay_too_low', 'other']);
    expect(rows.single.note, 'Night shifts only, Exampletown');
    expect(steps.single.detail, 'Reasons: pay_too_low, other');
    expect(find.text('Pay too low'), findsOneWidget);
    expect(find.text('Night shifts only, Exampletown'), findsOneWidget);

    // Edit: take one reason off, add another. Edit says Cancel, not Skip.
    await app.tap(find.byKey(ValueKey('skip-edit-${rows.single.id}')));
    expect(find.textContaining('or press Cancel'), findsOneWidget);
    expect(find.textContaining('or press Skip'), findsNothing);
    expect(find.widgetWithText(TextButton, 'Cancel'), findsOneWidget);
    await app.tap(find.byKey(const ValueKey('reason-pay_too_low')));
    await app.tap(find.byKey(const ValueKey('reason-too_far')));
    await app.tap(find.byKey(const Key('skip-sheet-save')));
    await tester.runAsync(() async => rows = await app.book.skips(jobId: 'j1'));
    expect(reasonCodes(rows.single), ['too_far', 'other']);
    expect(find.text('Too far / commute'), findsOneWidget);

    // Remove, after a confirmation.
    await app.tap(find.byKey(ValueKey('skip-remove-${rows.single.id}')));
    await app.tap(find.widgetWithText(FilledButton, 'Remove'));
    await tester.runAsync(() async => rows = await app.book.skips(jobId: 'j1'));
    expect(rows, isEmpty);
    expect(find.byKey(const Key('job-skip-reasons')), findsNothing);
    await app.close();
  });

  testWidgets('Not for me: dismisses in one tap, with or without reasons', (tester) async {
    final app = AppHarness(tester)..desktop();
    await app.open(
      seed: (b) async {
        await _job(b, 'j1');
        await _job(b, 'j2', title: 'Porter', status: 'saved');
      },
    );
    await app.run(home: const JobPage('j1'));
    await app.tap(find.byKey(const Key('job-not-for-me')));
    expect(find.text('Why is it not for you?'), findsOneWidget);
    await app.tap(find.byKey(const Key('skip-sheet-skip')));
    late Job j1;
    late List<SkipRow> r1;
    await tester.runAsync(() async {
      j1 = await app.book.job('j1');
      r1 = await app.book.skips(jobId: 'j1');
    });
    expect(j1.status, 'dismissed');
    expect(r1.single.kind, 'not_for_me');
    expect(reasonCodes(r1.single), isEmpty);
    await app.close();

    final again = AppHarness(tester)..desktop();
    await again.open(
      seed: (b) => _job(b, 'j2', title: 'Porter', status: 'saved'),
    );
    await again.run(home: const JobPage('j2'));
    await again.tap(find.byKey(const Key('job-not-for-me')));
    await again.tap(find.byKey(const ValueKey('reason-bad_reputation')));
    await again.tap(find.byKey(const Key('skip-sheet-save')));
    late Job j2;
    late List<SkipRow> r2;
    await tester.runAsync(() async {
      j2 = await again.book.job('j2');
      r2 = await again.book.skips(jobId: 'j2');
    });
    expect(j2.status, 'dismissed');
    expect(reasonCodes(r2.single), ['bad_reputation']);

    // Restore takes the job back and its marking away.
    await again.tap(find.byKey(const Key('job-restore')));
    await tester.runAsync(() async {
      j2 = await again.book.job('j2');
      r2 = await again.book.skips(jobId: 'j2');
    });
    expect(j2.status, 'saved');
    expect(r2, isEmpty);
    await again.close();
  });

  testWidgets('Will apply later asks a day and keeps the job saved with a to-do', (tester) async {
    final app = AppHarness(tester)..desktop();
    final closes = addDays(today(), 10);
    await app.open(seed: (b) => _job(b, 'j1', closing: closes));
    await app.run(home: const JobPage('j1'));
    await app.tap(find.byKey(const Key('job-didnt-apply')));
    await app.tap(find.byKey(const ValueKey('reason-apply_later')));
    expect(find.byKey(const Key('skip-later-date')), findsOneWidget);
    expect(find.text(niceDate(addDays(closes, -2))), findsOneWidget);
    await app.tap(find.byKey(const Key('skip-sheet-save')));
    late Job job;
    late List<SkipRow> rows;
    late List<GrowthItem> todos;
    await tester.runAsync(() async {
      job = await app.book.job('j1');
      rows = await app.book.skips(jobId: 'j1');
      todos = await app.book.db.select(app.book.db.careerGrowth).get();
    });
    expect(job.status, 'saved');
    expect(rows.single.laterOn, addDays(closes, -2));
    expect(todos.single.id, rows.single.todoId);
    expect(todos.single.title, 'Apply: Ward Clerk at Sample Trust');
    await app.close();
  });

  testWidgets('bulk: select jobs on the Jobs list and mark them Didn\'t apply with one set of reasons', (
    tester,
  ) async {
    final app = AppHarness(tester)..desktop();
    await app.open(
      seed: (b) async {
        for (var i = 0; i < 4; i++) {
          await _job(b, 'b$i', title: 'Porter $i');
        }
      },
    );
    await app.run(home: const JobsPage());
    await app.tap(find.byKey(const Key('jobs-select')));
    await app.tap(find.byKey(const ValueKey('jobs-select-b0')));
    await app.tap(find.byKey(const ValueKey('jobs-select-b2')));
    await app.tap(find.byKey(const ValueKey('jobs-select-b3')));
    expect(find.text('3 jobs selected'), findsOneWidget);
    await app.tap(find.byKey(const Key('jobs-bulk-didnt-apply')));
    expect(
      find.textContaining('Marked 3 jobs Didn\'t apply. The reasons you pick go on all of them.'),
      findsOneWidget,
    );
    await app.tap(find.byKey(const ValueKey('reason-no_time')));
    await app.tap(find.byKey(const Key('skip-sheet-save')));

    late List<SkipRow> rows;
    late List<Job> jobs;
    late List<ActivityStep> steps;
    await tester.runAsync(() async {
      rows = await app.book.skips();
      jobs = await app.book.db.select(app.book.db.jobListings).get();
      steps = await app.book.activity(kind: ActivityKind.jobMarked);
    });
    expect(rows.map((r) => r.jobId).toSet(), {'b0', 'b2', 'b3'});
    expect(rows.map((r) => reasonCodes(r).join(',')).toSet(), {'no_time'});
    expect(
      {for (final j in jobs) j.id: j.status},
      {'b0': 'dismissed', 'b1': 'new', 'b2': 'dismissed', 'b3': 'dismissed'},
    );
    expect(steps, hasLength(3));
    // Back to the plain list, with only the job left.
    expect(find.byType(JobTile), findsOneWidget);
    await app.close();
  });

  testWidgets('Today: "What happened with these 7?" See all lists exactly 7; Mark all hides it', (
    tester,
  ) async {
    final app = AppHarness(tester)..desktop();
    final now = today();
    await app.open(
      seed: (b) async {
        for (var i = 0; i < 7; i++) {
          await _job(b, 't$i', title: 'Clerk $i', closing: addDays(now, -1 - i));
        }
        // Closed too long ago, and still open: not asked about.
        await _job(b, 'old', title: 'Old clerk', closing: addDays(now, -15));
        await _job(b, 'open', title: 'Open clerk', closing: addDays(now, 3));
      },
    );
    await app.run(home: const TodayPage());

    expect(find.text('What happened with these 7?'), findsOneWidget);
    final card = find.byKey(const Key('today-triage'));
    expect(find.descendant(of: card, matching: find.byType(TriageTile)), findsNWidgets(5));
    await app.tap(find.descendant(of: card, matching: find.text('See all 7')));
    expect(find.text('Closed with nothing said (7)'), findsOneWidget);
    expect(
      find.descendant(of: find.byType(Scaffold).last, matching: find.byType(TriageTile), skipOffstage: false),
      findsNWidgets(7),
    );
    // A quick mark on the See all page.
    await app.tap(find.byKey(const ValueKey('triage-didnt-t0')).last);
    await app.tap(find.byKey(const Key('skip-sheet-skip')));
    expect(find.text("Marked: Didn't apply."), findsWidgets);
    await tester.pageBack();
    await app.settle();
    expect(find.text('What happened with these 6?'), findsOneWidget);

    await app.tap(find.byKey(const Key('today-triage-all')));
    expect(find.byKey(const Key('today-triage')), findsNothing);
    late List<SkipRow> rows;
    await tester.runAsync(() async => rows = await app.book.skips());
    expect(rows, hasLength(7));
    expect(rows.where((r) => reasonCodes(r).contains(notLookedCode)), hasLength(6));
    await app.close();
  });

  testWidgets('Today: the last job on the card marked Didn\'t apply still gets its reasons saved', (
    tester,
  ) async {
    final app = AppHarness(tester)..desktop();
    await app.open(seed: (b) => _job(b, 't0', closing: addDays(today(), -2)));
    await app.run(home: const TodayPage());
    expect(find.text('What happened with these 1?'), findsOneWidget);

    await app.tap(find.byKey(const ValueKey('triage-didnt-t0')));
    // The card went with its only row; the sheet is still there.
    expect(find.byKey(const Key('today-triage')), findsNothing);
    expect(find.text("Why didn't you apply?"), findsOneWidget);
    expect(find.byKey(const ValueKey('reason-apply_later')), findsNothing, reason: 'the job has closed');
    await app.tap(find.byKey(const ValueKey('reason-no_time')));
    await tester.enterText(find.byKey(const Key('skip-note')), 'Busy with the move to Exampletown');
    await tester.pump();
    await app.tap(find.byKey(const Key('skip-sheet-save')));
    expect(tester.takeException(), isNull);

    late List<SkipRow> rows;
    late List<ActivityStep> steps;
    await tester.runAsync(() async {
      rows = await app.book.skips(jobId: 't0');
      steps = await app.book.activity(kind: ActivityKind.jobMarked);
    });
    expect(reasonCodes(rows.single), ['no_time']);
    expect(rows.single.note, 'Busy with the move to Exampletown');
    expect(steps.single.detail, 'Reasons: no_time');
    await app.close();
  });

  testWidgets('a second tap while marking does nothing', (tester) async {
    final app = AppHarness(tester)..desktop();
    await app.open(seed: (b) => _job(b, 'j1'));
    await app.run(home: const JobPage('j1'));
    final button = find.byKey(const Key('job-didnt-apply'));
    await tester.ensureVisible(button);
    await tester.pump();
    await tester.tap(button);
    await tester.tap(button);
    await app.settle();
    await app.tap(find.byKey(const Key('skip-sheet-skip')));
    expect(find.text("Why didn't you apply?"), findsNothing, reason: 'one sheet only');
    late List<ActivityStep> steps;
    await tester.runAsync(() async => steps = await app.book.activity(kind: ActivityKind.jobMarked));
    expect(steps, hasLength(1));
    await app.close();
  });

  testWidgets('Today: I applied asks the day, the closing date unless changed', (tester) async {
    final app = AppHarness(tester)..desktop();
    final closed = addDays(today(), -3);
    await app.open(
      seed: (b) async {
        await _job(b, 't0', closing: closed);
        await _job(b, 't1', title: 'Porter', closing: addDays(today(), -4));
      },
    );
    await app.run(home: const TodayPage());
    await app.tap(find.byKey(const ValueKey('triage-applied-t0')));
    expect(find.text('When did you apply?'), findsOneWidget);
    expect(find.text(niceDate(closed)), findsOneWidget);
    await app.tapText('Save');

    late List<JobApplication> apps;
    await tester.runAsync(() async => apps = await app.book.db.select(app.book.db.jobApplications).get());
    expect((apps.single.jobId, apps.single.applied), ('t0', closed));
    expect(find.text('What happened with these 1?'), findsOneWidget);
    expect(find.byKey(const ValueKey('triage-t0')), findsNothing);
    await app.close();
  });

  testWidgets('a triage row applied for meanwhile shows no buttons', (tester) async {
    final app = AppHarness(tester)..desktop();
    late Job job;
    await app.open(
      seed: (b) async {
        await _job(b, 't0', closing: addDays(today(), -3));
        job = await b.job('t0');
      },
    );
    await app.run(
      home: Scaffold(body: SingleChildScrollView(child: TriageTile(job))),
    );
    expect(find.byKey(const ValueKey('triage-didnt-t0')), findsOneWidget);
    await tester.runAsync(() => app.book.applyFor(job, today: today(), sent: true));
    ProviderScope.containerOf(tester.element(find.byType(TriageTile))).read(revisionProvider.notifier).bump();
    await app.settle();
    expect(find.byKey(const ValueKey('triage-didnt-t0')), findsNothing);
    expect(find.text('Marked: Applied.'), findsOneWidget);
    await app.close();
  });

  testWidgets('Log what happened: Viewed, and Gave up on the form with Can\'t apply reasons', (tester) async {
    final app = AppHarness(tester)..desktop();
    late String appId;
    await app.open(
      seed: (b) async {
        await _job(b, 'j1');
        appId = await b.applyFor(await b.job('j1'), today: today());
      },
    );
    await app.run(home: ApplicationPage(appId));

    Future<void> pick(String kind) async {
      await app.tapText('Log what happened');
      await app.tap(find.byType(DropdownButtonFormField<String>));
      await app.tap(find.text(kind).last);
    }

    await pick('Viewed');
    await app.tapText('Save');
    expect(find.text('Viewed'), findsWidgets);

    await pick('Gave up on the form');
    expect(find.byKey(const ValueKey('reason-form_too_long')), findsOneWidget);
    expect(find.byKey(const ValueKey('reason-pay_too_low')), findsNothing, reason: "Can't apply only");
    await app.tap(find.byKey(const ValueKey('reason-form_too_long')));
    await app.enter('Note (optional)', 'Needs a 2019 reference');
    await app.tapText('Save');

    late List<JobEvent> events;
    late List<SkipRow> rows;
    late Stage stage;
    await tester.runAsync(() async {
      events = await app.book.db.select(app.book.db.jobEvents).get();
      rows = await app.book.skips(jobId: 'j1');
      stage = Stage.of((await app.book.application(appId)).stage);
    });
    expect(events.map((e) => e.kind), containsAll(['viewed', 'form_abandoned']));
    expect(
      events.where((e) => e.kind == 'form_abandoned').single.summary,
      "Gave up on the form: Application too long or needs documents I don't have",
    );
    expect(
      (rows.single.kind, rows.single.applicationId, rows.single.note),
      ('gave_up', appId, 'Needs a 2019 reference'),
    );
    expect(reasonCodes(rows.single), ['form_too_long']);
    expect(stage, Stage.preparing);

    // The application page shows why, with Edit and Remove.
    final card = find.byKey(const Key('application-gave-up'));
    expect(card, findsOneWidget);
    expect(find.descendant(of: card, matching: find.text('Needs a 2019 reference')), findsOneWidget);
    await app.tap(find.byKey(ValueKey('skip-edit-${rows.single.id}')));
    expect(find.byKey(const ValueKey('reason-pay_too_low')), findsNothing, reason: "Can't apply only");
    expect(find.byKey(const ValueKey('reason-apply_later')), findsNothing);
    await app.tap(find.byKey(const Key('skip-sheet-skip')));
    await app.tap(find.byKey(ValueKey('skip-remove-${rows.single.id}')));
    await app.tap(find.widgetWithText(FilledButton, 'Remove'));
    await tester.runAsync(() async => rows = await app.book.skips(jobId: 'j1'));
    expect(rows, isEmpty);
    expect(find.byKey(const Key('application-gave-up')), findsNothing);

    // The other two new kinds are offered too.
    await app.tapText('Log what happened');
    await app.tap(find.byType(DropdownButtonFormField<String>));
    expect(find.text('Shortlisted for myself'), findsWidgets);
    expect(find.text('Started the form'), findsWidgets);
    await app.close();
  });

  testWidgets("Log what happened: Udyoga didn't work is logged and kept as a problem report", (tester) async {
    final app = AppHarness(tester)..desktop();
    late String appId;
    await app.open(
      seed: (b) async {
        await _job(b, 'j1');
        appId = await b.applyFor(await b.job('j1'), today: today());
        await b.save(
          b.db.jobApplications,
          (await b.application(appId)).copyWith(url: 'https://vacancies.example.org/Apply?JobId=27'),
          appId,
        );
      },
    );
    await app.run(home: ApplicationPage(appId));
    await app.tapText('Log what happened');
    await app.tap(find.byType(DropdownButtonFormField<String>));
    // Far down the menu: scrolled to.
    await tester.scrollUntilVisible(
      find.text("Udyoga didn't work"),
      80,
      scrollable: find.byType(Scrollable).last,
    );
    await app.tap(find.text("Udyoga didn't work").last);

    // Nothing ticked and nothing said: asks for one.
    await app.tapText('Save');
    expect(find.text('Tick what went wrong, or say what happened'), findsOneWidget);

    await app.tap(find.byKey(const ValueKey('problem-dropdown')));
    await app.tap(find.byKey(const ValueKey('problem-fill_wrong')));
    await app.enter('What happened (optional)', 'Title box at Sample Trust stayed empty');
    await app.tapText('Save');

    late List<JobEvent> events;
    late List<ProblemReport> reports;
    late Stage stage;
    await tester.runAsync(() async {
      events = await app.book.db.select(app.book.db.jobEvents).get();
      reports = await app.book.problemReports();
      stage = Stage.of((await app.book.application(appId)).stage);
    });
    final e = events.where((e) => e.kind == udyogaFailedKind).single;
    expect(
      e.summary,
      "Udyoga didn't work: A drop-down wouldn't open; Fill from my answers put things in the wrong boxes"
      ' — Title box at Sample Trust stayed empty',
    );
    expect(stage, Stage.preparing);
    final r = reports.single;
    expect(r.kind, 'applying');
    expect(
      r.what,
      "Didn't work while applying: A drop-down wouldn't open; Fill from my answers put things in the wrong boxes",
    );
    expect(r.error, 'Site: vacancies.example.org · Title box at [removed] stayed empty');
    expect('${r.what} ${r.error}', isNot(contains('Ward Clerk')));
    await app.close();
  });

  testWidgets('Log what happened: Never looked at, Never applied and Didn\'t apply with reasons', (
    tester,
  ) async {
    final app = AppHarness(tester)..desktop();
    late String a1, a2, a3;
    await app.open(
      seed: (b) async {
        await _job(b, 'j1');
        await _job(b, 'j2', title: 'Porter');
        await _job(b, 'j3', title: 'Receptionist');
        a1 = await b.applyFor(await b.job('j1'), today: today());
        a2 = await b.applyFor(await b.job('j2'), today: today(), sent: true);
        a3 = await b.applyFor(await b.job('j3'), today: today());
      },
    );

    Future<void> pick(String kind) async {
      await app.tapText('Log what happened');
      await app.tap(find.byType(DropdownButtonFormField<String>));
      await app.tap(find.text(kind).last);
      await app.tapText('Save');
    }

    Future<({Stage stage, String job, List<SkipRow> rows, List<ActivityStep> steps})> state(
      String id,
      String job,
    ) async {
      late ({Stage stage, String job, List<SkipRow> rows, List<ActivityStep> steps}) out;
      await tester.runAsync(() async {
        out = (
          stage: Stage.of((await app.book.application(id)).stage),
          job: (await app.book.job(job)).status,
          rows: await app.book.skips(jobId: job),
          steps: await app.book.activity(applicationId: id, kind: ActivityKind.jobMarked),
        );
      });
      return out;
    }

    // Never looked at, on an application still being prepared: no confirm.
    await app.run(home: ApplicationPage(a1));
    await pick('Never looked at');
    expect(find.text('Mark it as never applied?'), findsNothing);
    var s = await state(a1, 'j1');
    expect((s.stage, s.job), (Stage.withdrawn, 'dismissed'));
    expect(reasonCodes(s.rows.single), [notLookedCode]);
    expect(s.steps.single.detail, 'Reasons: not_looked');
    expect(find.byKey(const Key('application-gave-up')), findsOneWidget);
    expect(find.text("Why you didn't apply"), findsOneWidget);

    // Never applied, on one already sent: a confirm says what changes; Cancel keeps it.
    await app.run(home: ApplicationPage(a2));
    await pick('Never applied');
    expect(find.text('Mark it as never applied?'), findsOneWidget);
    expect(find.textContaining('clears the sent date'), findsOneWidget);
    await app.tap(find.widgetWithText(TextButton, 'Cancel').last);
    s = await state(a2, 'j2');
    expect(s.stage, Stage.applied);
    expect(s.rows, isEmpty);
    await pick('Never applied');
    await app.tap(find.widgetWithText(FilledButton, 'Mark it'));
    s = await state(a2, 'j2');
    expect((s.stage, s.job), (Stage.withdrawn, 'dismissed'));
    expect(reasonCodes(s.rows.single), isEmpty);

    // Didn't apply – pick reasons: the reason sheet opens, without Will apply later.
    await app.run(home: ApplicationPage(a3));
    await pick("Didn't apply – pick reasons");
    expect(find.text("Why didn't you apply?"), findsOneWidget);
    expect(find.byKey(const ValueKey('reason-apply_later')), findsNothing);
    await app.tap(find.byKey(const ValueKey('reason-too_far')));
    await app.enter('Note (optional)', 'Only my own note');
    await app.tap(find.byKey(const Key('skip-sheet-save')));
    s = await state(a3, 'j3');
    expect((s.stage, s.job), (Stage.withdrawn, 'dismissed'));
    expect(reasonCodes(s.rows.single), ['too_far']);
    expect(s.rows.single.note, 'Only my own note');
    expect(s.steps.single.detail, 'Reasons: too_far');
    await app.close();
  });
}
