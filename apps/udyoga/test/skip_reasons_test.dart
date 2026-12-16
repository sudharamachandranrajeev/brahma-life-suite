import 'dart:convert';

import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:udyoga/db/database.dart';
import 'package:udyoga/domain/activity.dart';
import 'package:udyoga/domain/book.dart';
import 'package:udyoga/domain/pipeline.dart';
import 'package:udyoga/domain/skip_reasons.dart';
import 'package:udyoga/domain/todos.dart';
import 'package:udyoga/ui/applications_page.dart' show draftContext;

import 'support.dart';

void main() {
  late CareerBook book;
  setUp(() async => book = CareerBook(await Store.open(memoryDatabase())));
  tearDown(() => book.db.close());

  Future<Job> addJob(String id, {String title = 'Ward Clerk', String? closing, String status = 'new'}) async {
    await book.save(
      book.db.jobListings,
      JobListingsCompanion.insert(
        id: id,
        title: title,
        company: const Value('Sample Trust'),
        location: const Value('Exampletown'),
        url: Value('https://jobs.example/$id'),
        closing: Value(closing),
        status: Value(status),
        found: '2026-12-01',
      ),
      id,
    );
    return book.job(id);
  }

  group('reason codes', () {
    test('every reason has a unique, stable code and its group, in the order shown', () {
      final codes = skipReasons.map((r) => r.code).toList();
      expect(codes.toSet().length, codes.length);
      expect(codes, [
        'not_looked',
        'saw_too_late',
        'no_time',
        'plans_changed',
        'waiting_other',
        'apply_later',
        'not_interested',
        'pay_too_low',
        'too_far',
        'hours_shifts',
        'contract_type',
        'too_senior',
        'too_junior',
        'missing_essential',
        'right_to_work',
        'needs_licence',
        'form_too_long',
        'bad_reputation',
        'applied_recently',
        'dont_want_employer',
        'other',
      ]);
      expect(SkipGroup.values.map((g) => g.label), [
        'Not seen',
        'Not now',
        'The job',
        "Can't apply",
        'The employer',
        'Something else',
      ]);
      expect(gaveUpReasons.map((r) => r.code), [
        'missing_essential',
        'right_to_work',
        'needs_licence',
        'form_too_long',
      ]);
      expect(reasonLabel('too_far'), 'Too far / commute');
      expect(reasonLabel('from_a_newer_version'), 'Another reason');
      expect(SkipKind.of('not_for_me'), SkipKind.notForMe);
    });

    test('Log what happened has the four new kinds, none of which moves the stage', () {
      for (final k in ['viewed', 'shortlisted_self', 'form_started', 'form_abandoned']) {
        expect(eventKinds[k], isNotNull, reason: k);
        expect(eventKinds[k]!.$2, isNull, reason: k);
      }
      expect(eventKinds[gaveUpEventKind]!.$1, 'Gave up on the form');
    });
  });

  group('marking', () {
    test('Didn\'t apply in one tap: job leaves the list, row and Journal step with codes only', () async {
      final j = await addJob('j1');
      final m = await book.markJob(j, SkipKind.didntApply, now: DateTime(2026, 12, 15, 9));
      expect(m.id, decisionId('j1'));
      expect((await book.job('j1')).status, 'dismissed');
      final r = (await book.skips(jobId: 'j1')).single;
      expect((r.kind, r.note), ('didnt_apply', ''));
      expect(reasonCodes(r), isEmpty);
      final step = (await book.activity(kind: ActivityKind.jobMarked)).single;
      expect(step.id, m.stepId);
      expect((step.title, step.detail), ("Didn't apply: Ward Clerk", ''));

      // The reasons come after the tap; the note never reaches the Journal.
      await book.editSkip(
        m.id,
        reasons: ['pay_too_low', 'too_far', 'pay_too_low', ' '],
        note: 'Two buses from Exampletown, private details',
        stepId: m.stepId,
        today: '2026-12-15',
      );
      final edited = (await book.skips(jobId: 'j1')).single;
      expect(reasonCodes(edited), ['pay_too_low', 'too_far']);
      expect(jsonDecode(edited.reasons), ['pay_too_low', 'too_far']);
      expect(edited.note, 'Two buses from Exampletown, private details');
      final after = (await book.activity(kind: ActivityKind.jobMarked)).single;
      expect(after.detail, 'Reasons: pay_too_low, too_far');
      expect(after.detail, isNot(contains('Exampletown')));
      expect(after.title, isNot(contains('Exampletown')));

      // Synced like other job data.
      final queued = await book.db.select(book.db.outbox).get();
      expect(queued.where((o) => o.entity == 'career_skip_reasons').map((o) => o.rowId), contains(m.id));
    });

    test('Not for me with reasons, marked again, edited and removed (a tombstone)', () async {
      final j = await addJob('j2', status: 'saved');
      await book.markJob(j, SkipKind.notForMe, reasons: const ['bad_reputation']);
      expect((await book.job('j2')).status, 'dismissed');
      expect(reasonCodes((await book.skips(jobId: 'j2')).single), ['bad_reputation']);

      // Marking the same job again replaces the earlier marking: one row.
      await book.markJob(await book.job('j2'), SkipKind.didntApply, reasons: const ['no_time']);
      final rows = await book.skips(jobId: 'j2');
      expect(rows.single.kind, 'didnt_apply');
      expect(reasonCodes(rows.single), ['no_time']);
      expect(await book.activity(kind: ActivityKind.jobMarked), hasLength(2));

      await book.removeSkip(rows.single.id);
      expect(await book.skips(jobId: 'j2'), isEmpty);
      expect(
        (await book.job('j2')).status,
        'dismissed',
        reason: 'removing reasons keeps the job where it is',
      );
      final raw = await (book.db.select(
        book.db.careerSkipReasons,
      )..where((s) => s.id.equals(rows.single.id))).getSingle();
      expect(raw.deleted, isTrue, reason: 'a tombstone, so the delete syncs');

      // Marked again after removal: the row comes back to life.
      await book.markJob(await book.job('j2'), SkipKind.notForMe);
      expect((await book.skips(jobId: 'j2')).single.kind, 'not_for_me');
    });

    test('Restore brings the job back, saved, and removes its marking', () async {
      final j = await addJob('j3');
      await book.markJob(j, SkipKind.notForMe, reasons: const ['too_senior']);
      await book.undoMarking('j3');
      expect((await book.job('j3')).status, 'saved');
      expect(await book.skips(jobId: 'j3'), isEmpty);
    });

    test('bulk: one set of reasons on every job, one Journal step each', () async {
      final jobs = [for (var i = 0; i < 3; i++) await addJob('b$i', title: 'Porter $i')];
      final marked = await book.markJobs(jobs, SkipKind.didntApply);
      expect(marked.keys, ['b0', 'b1', 'b2']);
      await book.editMarked(marked.values, reasons: const ['hours_shifts'], today: '2026-12-15');
      for (final j in jobs) {
        expect((await book.job(j.id)).status, 'dismissed');
        expect(reasonCodes((await book.skips(jobId: j.id)).single), ['hours_shifts']);
      }
      final steps = await book.activity(kind: ActivityKind.jobMarked);
      expect(steps, hasLength(3));
      expect(steps.map((s) => s.detail).toSet(), {'Reasons: hours_shifts'});
    });

    test('job delete removes its reasons too', () async {
      final j = await addJob('j4');
      await book.markJob(j, SkipKind.notForMe);
      await book.deleteSkipsOf('j4');
      expect(await book.skips(jobId: 'j4'), isEmpty);
    });

    test('Gave up on the form: Can\'t apply reasons and a note on the application', () async {
      final j = await addJob('j5');
      final appId = await book.applyFor(j, today: '2026-12-10');
      final id = await book.recordGaveUp(
        appId,
        reasons: const ['form_too_long'],
        note: 'Needs a reference from 2019',
        now: DateTime(2026, 12, 12, 14, 30),
      );
      final r = (await book.skips(jobId: 'j5')).single;
      expect((r.id, r.kind, r.applicationId), (id, 'gave_up', appId));
      expect(reasonCodes(r), ['form_too_long']);
      expect(Stage.of((await book.application(appId)).stage), Stage.preparing, reason: 'the stage stays');
      final step = (await book.activity(kind: ActivityKind.jobMarked)).single;
      expect(
        (step.title, step.detail, step.applicationId),
        ('Gave up on the form: Ward Clerk', 'Reasons: form_too_long', appId),
      );
    });
  });

  group('Log what happened for jobs never acted on', () {
    test('the three kinds are offered and none moves the stage by itself', () {
      expect(eventKinds[neverLookedKind]!.$1, 'Never looked at');
      expect(eventKinds[neverAppliedKind]!.$1, 'Never applied');
      expect(eventKinds[didntApplyKind]!.$1, "Didn't apply – pick reasons");
      for (final k in notAppliedKinds) {
        expect(eventKinds[k]!.$2, isNull, reason: k);
        expect(ownEventKinds, contains(k), reason: 'kept out of drafts to the employer');
      }
    });

    test('Never looked at: closes the application, dismisses the job, reason "Didn\'t look at it"', () async {
      final j = await addJob('n1');
      final appId = await book.applyFor(j, today: '2026-12-10');
      final m = await book.markNotApplied(appId, neverLookedKind, now: DateTime(2026, 12, 12, 9));
      final a = await book.application(appId);
      expect((Stage.of(a.stage), a.applied, a.followUp), (Stage.withdrawn, null, null));
      final e = (await book.db.select(book.db.jobEvents).get()).where((e) => e.applicationId == appId).last;
      expect((e.kind, e.summary), (neverLookedKind, 'Never looked at'));
      expect((await book.job('n1')).status, 'dismissed', reason: 'even with an application');
      final r = (await book.skips(jobId: 'n1')).single;
      expect((r.id, r.kind, r.applicationId), (m.id, 'didnt_apply', null));
      expect(reasonCodes(r), [notLookedCode]);
      final step = (await book.activity(kind: ActivityKind.jobMarked)).single;
      expect(
        (step.id, step.title, step.detail, step.applicationId),
        (m.stepId, "Didn't apply: Ward Clerk", 'Reasons: not_looked', appId),
      );
    });

    test('Never applied on a sent application clears the sent date; no reasons yet', () async {
      final j = await addJob('n2');
      final appId = await book.applyFor(j, today: '2026-12-10', sent: true);
      expect((await book.application(appId)).applied, isNotNull);
      await book.markNotApplied(appId, neverAppliedKind);
      final a = await book.application(appId);
      expect((Stage.of(a.stage), a.applied, a.followUp), (Stage.withdrawn, null, null));
      expect(reasonCodes((await book.skips(jobId: 'n2')).single), isEmpty);
      expect((await book.activity(kind: ActivityKind.jobMarked)).single.detail, '');
    });

    test('Didn\'t apply then reasons: codes reach the Journal, the note never does', () async {
      final j = await addJob('n3');
      final appId = await book.applyFor(j, today: '2026-12-10');
      final m = await book.markNotApplied(appId, didntApplyKind);
      await book.editSkip(
        m.id,
        reasons: const ['too_far', 'pay_too_low'],
        note: 'Private note',
        stepId: m.stepId,
        today: '2026-12-12',
      );
      final r = (await book.skips(jobId: 'n3')).single;
      expect(reasonCodes(r), ['pay_too_low', 'too_far']);
      expect(r.note, 'Private note');
      expect((await book.job('n3')).status, 'dismissed');
      final step = (await book.activity(kind: ActivityKind.jobMarked)).single;
      expect(step.detail, 'Reasons: too_far, pay_too_low');
      expect(step.detail, isNot(contains('Private')));
    });

    test('reasons given before are kept, with the first date', () async {
      final j = await addJob('n4');
      final appId = await book.applyFor(j, today: '2026-12-10');
      final m = await book.markJob(j, SkipKind.didntApply);
      await book.editSkip(m.id, reasons: const ['too_far'], today: '2026-12-11');
      final before = (await book.skips(jobId: 'n4')).single;
      await book.markNotApplied(appId, neverLookedKind, now: DateTime(2026, 12, 20, 9));
      final r = (await book.skips(jobId: 'n4')).single;
      expect(reasonCodes(r), containsAll(['too_far', notLookedCode]));
      expect(r.created, before.created);
    });

    test('an application with no job keeps its own row, deleted with the application', () async {
      await book.save(
        book.db.jobApplications,
        JobApplicationsCompanion.insert(id: 'a9', title: 'Porter', updated: '2026-12-01'),
        'a9',
      );
      final m = await book.markNotApplied('a9', neverAppliedKind);
      final r = (await book.skips()).single;
      expect((r.id, m.id, r.jobId, r.applicationId), ('skip.app.a9', 'skip.app.a9', '', 'a9'));
      await book.deleteGaveUpOf('a9');
      expect(await book.skips(), isEmpty);
    });
  });

  group('marking again and stale jobs', () {
    test('marking again drops the open apply-later to-do, clears its day and keeps the note', () async {
      final j = await addJob('r1', closing: '2026-12-25');
      final m = await book.markJob(j, SkipKind.didntApply);
      await book.editSkip(
        m.id,
        reasons: const [applyLaterCode],
        note: 'Ask about parking',
        today: '2026-12-15',
      );
      expect((await book.job('r1')).status, 'saved');

      await book.markJob(await book.job('r1'), SkipKind.notForMe, reasons: const ['too_far']);
      final r = (await book.skips(jobId: 'r1')).single;
      expect((r.kind, r.laterOn, r.todoId, r.note), ('not_for_me', null, null, 'Ask about parking'));
      expect((await book.todos()).single.status, 'dropped');
      expect((await book.job('r1')).status, 'dismissed');

      // A note given with the new marking replaces the old one.
      await book.markJob(await book.job('r1'), SkipKind.notForMe, note: 'Two buses each way');
      expect((await book.skips(jobId: 'r1')).single.note, 'Two buses each way');
    });

    test('marking again leaves a ticked apply-later to-do alone', () async {
      final j = await addJob('r2', closing: '2026-12-25');
      final m = await book.markJob(j, SkipKind.didntApply);
      await book.editSkip(m.id, reasons: const [applyLaterCode], today: '2026-12-15');
      final todo = (await book.todos()).single;
      await book.save(book.db.careerGrowth, todo.copyWith(status: 'done'), todo.id);
      await book.markJob(await book.job('r2'), SkipKind.didntApply);
      expect((await book.todos()).single.status, 'done');
    });

    test('a stale job never dismisses one applied for since', () async {
      final j = await addJob('s1', status: 'saved');
      await book.applyFor(j, today: '2026-12-15');
      await book.markJob(j, SkipKind.didntApply);
      expect((await book.job('s1')).status, 'applied');

      // An application synced in before its job's status: still not dismissed.
      final k = await addJob('s2', status: 'saved');
      await book.applyFor(k, today: '2026-12-15');
      await book.save(book.db.jobListings, (await book.job('s2')).copyWith(status: 'saved'), 's2');
      final m = await book.markJob(await book.job('s2'), SkipKind.notForMe);
      expect((await book.job('s2')).status, 'saved');
      await book.editSkip(m.id, reasons: const ['no_time'], today: '2026-12-15');
      expect((await book.job('s2')).status, 'saved');
    });

    test('editing the note does not reopen a ticked to-do; a new day makes a new one', () async {
      final j = await addJob('e1', closing: '2026-12-25');
      final m = await book.markJob(j, SkipKind.didntApply);
      await book.editSkip(m.id, reasons: const [applyLaterCode], today: '2026-12-15');
      final todo = (await book.todos()).single;
      await book.save(book.db.careerGrowth, todo.copyWith(status: 'done'), todo.id);

      await book.editSkip(
        m.id,
        reasons: const [applyLaterCode],
        note: 'Sent it from the library',
        today: '2026-12-16',
      );
      var all = await book.todos();
      expect(all.single.status, 'done');
      expect(all.single.target, '2026-12-23');
      expect((await book.skips(jobId: 'e1')).single.note, 'Sent it from the library');

      await book.editSkip(m.id, reasons: const [applyLaterCode], laterOn: '2026-12-22', today: '2026-12-16');
      all = await book.todos();
      expect(all, hasLength(2));
      expect(all.where((t) => t.id == todo.id).single.status, 'done', reason: 'the ticked one stays ticked');
      final fresh = all.where((t) => t.id != todo.id).single;
      expect((fresh.status, fresh.target), ('planned', '2026-12-22'));
      expect((await book.skips(jobId: 'e1')).single.todoId, fresh.id);
    });

    test('deleting an application deletes its gave-up reasons', () async {
      final j = await addJob('g1');
      final appId = await book.applyFor(j, today: '2026-12-10');
      await book.recordGaveUp(appId, reasons: const ['right_to_work']);
      await book.recordGaveUp(appId, reasons: const ['form_too_long']);
      expect(await book.skips(jobId: 'g1'), hasLength(2));
      await book.deleteGaveUpOf(appId);
      expect(await book.skips(jobId: 'g1'), isEmpty);
    });

    test("the AI draft to the employer never hears of the person's own steps", () async {
      final j = await addJob('d1');
      final appId = await book.applyFor(j, today: '2026-12-10', sent: true);
      await book.logEvent(appId, 'viewed', at: '2026-12-08T09:00', summary: 'Read it twice');
      await book.logEvent(appId, 'shortlisted_self', at: '2026-12-08T10:00');
      await book.logEvent(appId, 'form_started', at: '2026-12-09T09:00');
      await book.logEvent(appId, gaveUpEventKind, at: '2026-12-09T10:00', summary: 'Gave up on the form');
      await book.logEvent(appId, 'reply', at: '2026-12-12T11:00', summary: 'Invited to call');
      final events = await (book.db.select(
        book.db.jobEvents,
      )..where((e) => e.applicationId.equals(appId))).get();
      final text = draftContext(await book.application(appId), events);
      expect(text, contains('Heard back: Invited to call'));
      for (final word in ['Viewed', 'Read it twice', 'Shortlisted', 'Started the form', 'Gave up']) {
        expect(text, isNot(contains(word)));
      }
    });
  });

  group('Will apply later', () {
    test('the suggested day: two days before closing, else tomorrow, never after closing', () {
      expect(laterDefault(closing: '2026-12-25', today: '2026-12-15'), '2026-12-23');
      expect(laterDefault(closing: '2026-12-18', today: '2026-12-15'), '2026-12-16');
      expect(laterDefault(closing: '2026-12-17', today: '2026-12-15'), '2026-12-16');
      expect(laterDefault(closing: '2026-12-16', today: '2026-12-15'), '2026-12-16');
      expect(laterDefault(closing: '2026-12-15', today: '2026-12-15'), '2026-12-15');
      expect(laterDefault(closing: null, today: '2026-12-15'), '2026-12-16');
      expect(laterDefault(closing: '2026-12-31T23:59', today: '2026-12-15'), '2026-12-29');
    });

    test('makes a to-do for the job, keeps the job saved, and moves or drops it on edit', () async {
      final j = await addJob('l1', closing: '2026-12-25');
      final m = await book.markJob(j, SkipKind.didntApply);
      await book.editSkip(m.id, reasons: const [applyLaterCode], today: '2026-12-15');
      var r = (await book.skips(jobId: 'l1')).single;
      expect(r.laterOn, '2026-12-23');
      expect((await book.job('l1')).status, 'saved', reason: 'the job stays visible');
      var todo = (await book.todos()).single;
      expect(todo.id, r.todoId);
      expect(todo.target, '2026-12-23');
      expect(todo.title, 'Apply: Ward Clerk at Sample Trust');
      expect(todo.why, contains('https://jobs.example/l1'));

      // A day the person picked moves the same to-do.
      await book.editSkip(m.id, reasons: const [applyLaterCode], laterOn: '2026-12-20', today: '2026-12-15');
      r = (await book.skips(jobId: 'l1')).single;
      todo = (await book.todos()).single;
      expect((r.laterOn, todo.id, todo.target), ('2026-12-20', r.todoId, '2026-12-20'));

      // No longer "later": the to-do is dropped and the job leaves the list.
      await book.editSkip(m.id, reasons: const ['plans_changed'], today: '2026-12-16');
      r = (await book.skips(jobId: 'l1')).single;
      expect((r.laterOn, r.todoId), (null, null));
      expect((await book.todos()).single.status, 'dropped');
      expect((await book.job('l1')).status, 'dismissed');
    });

    test('a job with no closing date is reminded tomorrow; a deleted to-do is made again', () async {
      final j = await addJob('l2');
      final m = await book.markJob(j, SkipKind.didntApply);
      await book.editSkip(m.id, reasons: const [applyLaterCode], today: '2026-12-15');
      final first = (await book.skips(jobId: 'l2')).single;
      expect(first.laterOn, '2026-12-16');
      await book.remove(book.db.careerGrowth, first.todoId!);
      await book.editSkip(m.id, reasons: const [applyLaterCode], laterOn: '2026-12-18', today: '2026-12-15');
      final again = (await book.skips(jobId: 'l2')).single;
      expect(again.todoId, isNot(first.todoId));
      expect((await book.todos()).single.target, '2026-12-18');
    });
  });

  group('Today triage', () {
    const today = '2026-12-15';
    JobApplication app(String jobId) => JobApplication(
      id: 'a-$jobId',
      hlc: '',
      jobId: jobId,
      title: 't',
      company: '',
      location: '',
      url: '',
      stage: 'preparing',
      applied: null,
      followUp: null,
      followUpNote: '',
      resumeId: null,
      reference: '',
      notes: '',
      updated: today,
      deleted: false,
    );

    test(
      'closed in the last 14 days with nothing done; the 14th day counts, the 15th and today do not',
      () async {
        final jobs = [
          await addJob('yesterday', closing: '2026-12-14'),
          await addJob('day14', closing: '2026-12-01'),
          await addJob('day15', closing: '2026-11-30'),
          await addJob('today', closing: today),
          await addJob('open', closing: '2026-12-20'),
          await addJob('no-date'),
          await addJob('saved', closing: '2026-12-10', status: 'saved'),
          await addJob('dismissed', closing: '2026-12-10', status: 'dismissed'),
          await addJob('applied', closing: '2026-12-10', status: 'applied'),
          await addJob('has-app', closing: '2026-12-10'),
          await addJob('has-reason', closing: '2026-12-10'),
        ];
        await book.recordGaveUp(await book.applyFor(jobs[9], today: '2026-12-01'));
        final skips = await book.skips();
        final picked = closedUntouched(
          [for (final j in jobs) await book.job(j.id)],
          applications: [app('has-app')],
          skips: [
            ...skips,
            SkipRow(
              id: 'skip.has-reason',
              hlc: '',
              jobId: 'has-reason',
              kind: 'didnt_apply',
              reasons: '[]',
              note: '',
              created: '2026-12-11T09:00:00',
              changed: '2026-12-11T09:00:00',
              deleted: false,
            ),
          ],
          today: today,
        );
        expect(picked.map((j) => j.id), ['yesterday', 'saved', 'day14']);
      },
    );

    test('a deleted reason or application does not count as done; a duplicate is left out', () async {
      final j = await addJob('j', closing: '2026-12-12');
      await book.save(book.db.jobListings, j.copyWith(expiredWhy: 'duplicate'), j.id);
      final dup = await book.job('j');
      final k = await addJob('k', closing: '2026-12-12');
      final gone = SkipRow(
        id: 'skip.k',
        hlc: '',
        jobId: 'k',
        kind: 'didnt_apply',
        reasons: '[]',
        note: '',
        created: '2026-12-13T09:00:00',
        changed: '2026-12-13T09:00:00',
        deleted: true,
      );
      final picked = closedUntouched(
        [dup, k],
        applications: [app('k').copyWith(deleted: true)],
        skips: [gone],
        today: today,
      );
      expect(picked.map((j) => j.id), ['k']);
    });
  });
}
