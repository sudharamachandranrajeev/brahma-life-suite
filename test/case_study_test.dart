import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:udyoga/db/database.dart';
import 'package:udyoga/domain/activity.dart';
import 'package:udyoga/domain/book.dart';
import 'package:udyoga/domain/case_study.dart';
import 'package:udyoga/domain/search_plans.dart';

import 'support.dart';

void main() {
  late CareerBook book;
  setUp(() async => book = CareerBook(await Store.open(memoryDatabase())));
  tearDown(() => book.db.close());

  Future<CaseFacts> facts() async {
    final db = book.db;
    return caseFacts(
      c: await book.caseStudy(),
      plans: await book.searchPlans(),
      planRun: await book.planRun(casePlanId),
      jobs: await db.select(db.jobListings).get(),
      applications: await db.select(db.jobApplications).get(),
      events: await db.select(db.jobEvents).get(),
      practice: await db.select(db.careerPractice).get(),
      steps: await book.activity(),
    );
  }

  /// Made-up records: some from before the case started (left out), some since.
  Future<void> seed() async {
    final db = book.db;
    Future<void> job(String id, String found, String status) => db
        .into(db.jobListings)
        .insert(
          JobListingsCompanion.insert(id: id, title: 'Ward Clerk', found: found, status: Value(status)),
        );
    await job('old', '2026-11-20', 'saved');
    await job('j1', '2026-12-02', 'saved');
    await job('j2', '2026-12-03', 'saved');
    await job('j3', '2026-12-04', 'applied');
    await job('j4', '2026-12-04', 'new');
    Future<void> app(String id, String stage, String? applied, String updated) => db
        .into(db.jobApplications)
        .insert(
          JobApplicationsCompanion.insert(
            id: id,
            title: 'Ward Clerk',
            stage: Value(stage),
            applied: Value(applied),
            updated: updated,
          ),
        );
    await app('a0', 'rejected', '2026-10-01', '2026-10-20');
    await app('a1', 'interview', '2026-12-03', '2026-12-12');
    await app('a2', 'applied', '2026-12-05', '2026-12-05');
    await app('a3', 'preparing', null, '2026-12-06');
    Future<void> event(String id, String app, String kind, String at) => db
        .into(db.jobEvents)
        .insert(JobEventsCompanion.insert(id: id, applicationId: app, at: at, kind: kind));
    await event('e0', 'a0', 'followup', '2026-10-10');
    await event('e1', 'a1', 'followup', '2026-12-09');
    await event('e2', 'a1', 'reply', '2026-12-10');
    await event('e3', 'a1', 'interview', '2026-12-12');
    await db
        .into(db.careerPractice)
        .insert(
          CareerPracticeCompanion.insert(
            id: 'p1',
            role: 'Ward Clerk',
            mode: 'text',
            started: '2026-12-08T10:00',
            questions: '[]',
          ),
        );
    final rated = await book.addStep(ActivityKind.fill, 'Filled the form', at: DateTime(2026, 12, 5, 9));
    await book.attachFeedback(rated, rating: 4);
    await book.addStep(ActivityKind.updateCheck, 'Morning check', at: DateTime(2026, 12, 14, 8));
    final old = await book.addStep(ActivityKind.fill, 'Before the case', at: DateTime(2026, 11, 5, 9));
    await book.attachFeedback(old, rating: 2);
  }

  test('start sets up the plan; pause and end pause it; resume runs it again', () async {
    await book.startCase(today: '2026-12-01');
    var c = await book.caseStudy();
    expect((c.state, c.started), (CaseState.active, '2026-12-01'));
    var plan = (await book.searchPlans()).singleWhere((p) => p.id == casePlanId);
    expect(plan.places.single.place, 'Letchworth Garden City');
    expect(plan.commuteMinutes, 60);
    expect(plan.paused, isFalse);
    expect(plan.note, contains('train and bus at peak'));

    await book.pauseCase();
    expect((await book.caseStudy()).state, CaseState.paused);
    plan = (await book.searchPlans()).singleWhere((p) => p.id == casePlanId);
    expect(plan.paused, isTrue);

    await book.resumeCase();
    expect((await book.searchPlans()).singleWhere((p) => p.id == casePlanId).paused, isFalse);

    await book.endCase(today: '2026-12-20');
    c = await book.caseStudy();
    expect((c.state, c.started, c.ended), (CaseState.ended, '2026-12-01', '2026-12-20'));
    expect((await book.searchPlans()).singleWhere((p) => p.id == casePlanId).paused, isTrue);
  });

  test('each step\'s status comes from the records since the start', () async {
    await seed();
    expect(caseSteps(await facts()).first.state, CaseStepState.notStarted, reason: 'no plan yet');
    await book.startCase(today: '2026-12-01');

    var steps = {for (final s in caseSteps(await facts())) s.step: s};
    expect(steps[CaseStep.plan]!.state, CaseStepState.underway, reason: 'no peak times in the commute table');
    expect(steps[CaseStep.plan]!.summary, contains('Add peak train and bus times'));
    expect((steps[CaseStep.find]!.count, steps[CaseStep.find]!.state), (3, CaseStepState.underway));
    expect((steps[CaseStep.apply]!.count, steps[CaseStep.apply]!.state), (2, CaseStepState.underway));
    expect(
      steps[CaseStep.apply]!.summary,
      '2 of 3 applications sent, 1 being written, 1 applied, 1 interview',
    );
    expect(steps[CaseStep.followUp]!.count, 1);
    expect(steps[CaseStep.practice]!.count, 1);
    expect(steps[CaseStep.feedback]!.count, 1, reason: 'the rating from before the start is left out');
    expect(steps[CaseStep.checks]!.count, 1);
    expect(steps[CaseStep.checks]!.summary, contains('2026-12-14 at 08:00'));
    expect(steps[CaseStep.placement]!.state, CaseStepState.underway);

    final plan = (await book.searchPlans()).singleWhere((p) => p.id == casePlanId);
    await book.savePlan(plan.copyWith(commute: const [CommuteStop('Exampletown', 35)]));
    await book.db.customStatement("UPDATE job_applications SET stage = 'accepted' WHERE id = 'a1'");
    steps = {for (final s in caseSteps(await facts())) s.step: s};
    expect(steps[CaseStep.plan]!.state, CaseStepState.done);
    expect(steps[CaseStep.placement]!.state, CaseStepState.done);
    expect(nextBestAction(caseSteps(await facts())), contains('save the good fits'));
  });

  test('the morning and evening checks fall due at 08:00 and 18:00', () {
    DateTime t(int d, int h, [int m = 0]) => DateTime(2026, 12, d, h, m);
    expect(caseCheckDue(t(15, 7), null), isTrue, reason: 'never ran');
    expect(caseCheckDue(t(15, 7, 30), t(15, 7)), isFalse, reason: 'no slot passed since');
    expect(caseCheckDue(t(15, 8, 5), t(15, 7)), isTrue);
    expect(caseCheckDue(t(15, 12), t(15, 8, 5)), isFalse);
    expect(caseCheckDue(t(15, 18), t(15, 8, 5)), isTrue);
    expect(caseCheckDue(t(16, 7, 59), t(15, 18)), isFalse);
    expect(caseCheckDue(t(16, 8), t(15, 18)), isTrue);
    expect(nextCheckSlot(t(15, 9)), t(15, 18));
    expect(nextCheckSlot(t(15, 18)), t(16, 8));
    expect(latestCheckSlot(t(15, 7)), t(14, 18));
  });

  test('checks run on a fake clock, only while the case runs, with counts only', () async {
    var now = DateTime(2026, 12, 15, 7);
    var mailRuns = 0, siteRuns = 0;
    final checks = CaseChecks(
      book,
      mail: ({required bool force}) async {
        mailRuns++;
        return 2;
      },
      sites: () async {
        siteRuns++;
        return 3;
      },
      clock: () => now,
    );

    expect(await checks.runIfDue(), isNull, reason: 'not started');
    await book.startCase(today: '2026-12-15');
    final first = await checks.runIfDue();
    expect((first!.mail, first.jobs, first.title), (2, 3, 'Morning check'));
    now = DateTime(2026, 12, 15, 7, 55);
    expect(await checks.runIfDue(), isNull);
    now = DateTime(2026, 12, 15, 18, 1);
    expect((await checks.runIfDue())!.title, 'Evening check');
    expect((mailRuns, siteRuns), (2, 2));

    await book.pauseCase();
    now = DateTime(2026, 12, 16, 8, 30);
    expect(await checks.runIfDue(), isNull, reason: 'paused: nothing extra runs');
    await checks.mailChecked(4);
    expect((mailRuns, siteRuns), (2, 2));

    await book.resumeCase();
    await checks.run(now: true);
    now = DateTime(2026, 12, 16, 8, 45);
    await checks.mailChecked(1);
    await checks.mailChecked(1); // the same hour: one note
    final logged = await book.activity(kind: ActivityKind.updateCheck);
    expect(logged.map((s) => s.title), [
      'Hourly mail check',
      'Checked now for employer updates',
      'Evening check',
      'Morning check',
    ]);
    expect(logged.last.detail, 'Mail: 2 new messages\nJob sites, watched employers and portals: 3 new jobs');
    expect(logged.first.detail, 'Mail: 1 new message');
  });

  test('a failing part is logged and reported, and the slot is not retried', () async {
    var now = DateTime(2026, 12, 15, 9);
    final checks = CaseChecks(
      book,
      mail: ({required bool force}) async => null,
      sites: () async => throw StateError('offline'),
      clock: () => now,
    );
    await book.startCase(today: '2026-12-15');
    await expectLater(checks.runIfDue(), throwsStateError);
    final step = (await book.activity(kind: ActivityKind.updateCheck)).single;
    expect(step.detail, 'Mail: no account to check\nPart of the check failed');
    now = DateTime(2026, 12, 15, 9, 5);
    expect(await checks.runIfDue(), isNull);
  });

  test('the week and the export', () async {
    await seed();
    await book.startCase(today: '2026-12-01');
    final c = await book.caseStudy();
    final status = caseSteps(await facts());
    final week = caseWeek(
      c: c,
      steps: await book.activity(),
      events: await book.db.select(book.db.jobEvents).get(),
      status: status,
      now: DateTime(2026, 12, 15, 12),
    );
    expect((week.steps, week.replies, week.interviews), (1, 1, 1));
    expect(week.next, contains('peak train and bus times'));

    final md = caseStudyMarkdown(
      c: c,
      status: status,
      week: week,
      steps: await book.activity(),
      applications: const {'a1': 'Ward Clerk at Sample Trust'},
    );
    expect(md, startsWith('# Case study: $caseTitle'));
    expect(md, contains('- State: running'));
    expect(md, contains('- **Find and save jobs** (Under way): 3 of 5 jobs saved'));
    expect(md, contains('## The last seven days'));
    expect(md, contains('- Replies: 1'));
    expect(md, contains('## Journal'));
    expect(md, contains('Morning check'));
    expect(md, isNot(contains('Before the case')));
  });
}
