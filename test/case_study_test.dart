import 'dart:async';

import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:udyoga/app/case_checks.dart';
import 'package:udyoga/app/providers.dart';
import 'package:udyoga/app/session.dart';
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
    await book.addStep(
      ActivityKind.updateCheck,
      'Morning check',
      at: DateTime(2026, 12, 14, 8),
      id: 'case.check.2026-12-14T08',
    );
    // An hourly mail note is neither a check of the case nor a step of the week.
    await book.addStep(
      ActivityKind.updateCheck,
      'Hourly mail check',
      at: DateTime(2026, 12, 14, 9),
      id: 'case.mail.2026-12-14T09',
    );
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
        return const CheckPart.found(2, unchecked: 1);
      },
      sites: () async {
        siteRuns++;
        return const CheckPart.found(3);
      },
      clock: () => now,
    );

    expect(await checks.runIfDue(), isNull, reason: 'not started');
    await book.startCase(today: '2026-12-15');
    // 07:00: the evening check of the day before was missed, so it runs now.
    final first = await checks.runIfDue();
    expect((first!.mail.found, first.sites.found, first.title), (2, 3, 'Evening check'));
    now = DateTime(2026, 12, 15, 7, 55);
    expect(await checks.runIfDue(), isNull);
    now = DateTime(2026, 12, 15, 8, 1);
    expect((await checks.runIfDue())!.title, 'Morning check');
    expect((mailRuns, siteRuns), (2, 2));

    await book.pauseCase();
    now = DateTime(2026, 12, 15, 18, 30);
    expect(await checks.runIfDue(), isNull, reason: 'paused: nothing extra runs');
    expect(await checks.mailChecked(const CheckPart.found(4)), isFalse);
    expect((mailRuns, siteRuns), (2, 2));

    await book.resumeCase();
    await checks.run(now: true);
    now = DateTime(2026, 12, 15, 18, 45);
    expect(await checks.mailChecked(const CheckPart.found(1)), isTrue);
    await checks.mailChecked(const CheckPart.found(1)); // the same hour: one note
    expect(await checks.mailChecked(const CheckPart.notRun('a mail check was already running')), isFalse);
    final logged = await book.activity(kind: ActivityKind.updateCheck);
    expect(logged.map((s) => s.title), [
      'Hourly mail check',
      'Checked now for employer updates',
      'Morning check',
      'Evening check',
    ]);
    expect(logged.map((s) => s.id).skip(2), ['case.check.2026-12-15T08', 'case.check.2026-12-14T18']);
    expect(
      logged.last.detail,
      'Mail: 2 new messages; 1 could not be checked\nJob sites, watched employers and pages: 3 new jobs',
    );
    expect(logged.first.detail, 'Mail: 1 new message');
    // The hourly mail note is not a check of the case.
    expect(logged.where(isCaseCheck), hasLength(3));
  });

  test('a failing part is logged honestly, and the slot is not retried', () async {
    var now = DateTime(2026, 12, 15, 9);
    final checks = CaseChecks(
      book,
      mail: ({required bool force}) async => const CheckPart.notRun('no mail account set up'),
      sites: () async => throw StateError('offline'),
      clock: () => now,
    );
    await book.startCase(today: '2026-12-15');
    final r = await checks.runIfDue();
    expect((r!.logged, r.sites.error), (true, true));
    final step = (await book.activity(kind: ActivityKind.updateCheck)).single;
    expect(
      step.detail,
      'Mail: not run (no mail account set up)\nJob sites, watched employers and pages: the check failed',
    );
    now = DateTime(2026, 12, 15, 9, 5);
    expect(await checks.runIfDue(), isNull);
  });

  test('a slot whose job sites were busy is not kept, and runs on the next try', () async {
    var busy = true;
    var mailRuns = 0;
    final checks = CaseChecks(
      book,
      mail: ({required bool force}) async {
        mailRuns++;
        return const CheckPart.found(0);
      },
      sites: () async =>
          busy ? const CheckPart.notRun('another check was still running') : const CheckPart.found(1),
      clock: () => DateTime(2026, 12, 15, 8, 10),
    );
    await book.startCase(today: '2026-12-15');
    final skipped = await checks.runIfDue();
    expect(skipped!.logged, isFalse);
    expect(mailRuns, 0);
    expect(await checks.lastRun(), isNull);
    expect(await book.activity(kind: ActivityKind.updateCheck), isEmpty);

    busy = false;
    final ran = await checks.runIfDue();
    expect((ran!.logged, ran.sites.found), (true, 1));
    expect(await checks.runIfDue(), isNull);
    expect((await book.activity(kind: ActivityKind.updateCheck)).single.id, 'case.check.2026-12-15T08');
  });

  test('two devices write one check per slot', () async {
    final other = CareerBook(await Store.open(memoryDatabase()));
    addTearDown(other.db.close);
    CaseChecks on(CareerBook b) => CaseChecks(
      b,
      mail: ({required bool force}) async => const CheckPart.found(0),
      sites: () async => const CheckPart.found(0),
      clock: () => DateTime(2026, 12, 15, 18, 20),
    );
    await book.startCase(today: '2026-12-15');
    await on(book).runIfDue();
    // The step reaches the other device by sync: copy it across.
    final step = (await book.activity(kind: ActivityKind.updateCheck)).single;
    await other.db.into(other.db.careerActivity).insert(step);
    await other.setPref(casePrefKey, (await book.caseStudy()).toJson());
    expect(await on(other).runIfDue(), isNull, reason: 'the slot is done on the other device');
    expect(await on(other).lastRun(), isNotNull);
    // Both devices writing the same slot keep one row.
    await on(book).run();
    expect(await book.activity(kind: ActivityKind.updateCheck), hasLength(1));
  });

  test('Check now while a check runs waits for it rather than running twice', () async {
    final session = AppSession(
      KeyVault(MemorySecretStore(), udyogaIdentity),
      await Store.open(memoryDatabase()),
      book,
    );
    final gate = Completer<void>();
    var siteRuns = 0;
    final c = ProviderContainer(
      overrides: [
        ...udyogaOverrides(session, client: quietClient()),
        caseChecksProvider.overrideWithValue(
          CaseChecks(
            book,
            mail: ({required bool force}) async => const CheckPart.found(0),
            sites: () async {
              siteRuns++;
              await gate.future;
              return const CheckPart.found(2);
            },
          ),
        ),
      ],
    );
    addTearDown(c.dispose);
    await book.startCase(today: '2026-12-15');
    final controller = c.read(caseCheckProvider.notifier);
    final first = controller.checkNow();
    await Future<void>.delayed(Duration.zero);
    expect(c.read(caseCheckProvider).running, isTrue);
    final second = controller.checkNow();
    final third = controller.runIfDue();
    gate.complete();
    await Future.wait([first, second, third]);
    expect(siteRuns, 1);
    expect(c.read(caseCheckProvider).status, contains('2 new jobs'));
    expect(await book.activity(kind: ActivityKind.updateCheck), hasLength(1));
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
