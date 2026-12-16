/// "Didn't apply" with reasons (plan B2): one tap marks a job, then the
/// person may say why, from fixed reasons stored as stable codes (so the
/// wording can change) and a note. "Not for me" and "Gave up on the form"
/// ask the same way. Each marking adds a Journal step with the reason codes
/// only, never the note. The reasons stay on the person's devices, synced
/// like other job data, and each one can be edited or deleted.
///
/// Later (not in B2): Udyoga learns the person's patterns from these on the
/// device to improve suggestions.
library;

import 'dart:convert';

import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:drift/drift.dart';

import '../db/database.dart';
import 'activity.dart';
import 'book.dart';
import 'expiry.dart' show ExpiredWhy;
import 'json.dart';
import 'pipeline.dart';
import 'todos.dart';

/// What the person did not do, and how it was marked.
enum SkipKind {
  didntApply('didnt_apply', "Didn't apply"),
  notForMe('not_for_me', 'Not for me'),
  gaveUp('gave_up', 'Gave up on the form');

  const SkipKind(this.code, this.label);
  final String code;
  final String label;

  static SkipKind of(String code) => values.where((k) => k.code == code).firstOrNull ?? didntApply;
}

/// The groups the reasons are shown in, in order.
enum SkipGroup {
  notSeen('Not seen'),
  notNow('Not now'),
  theJob('The job'),
  cantApply("Can't apply"),
  employer('The employer'),
  other('Something else');

  const SkipGroup(this.label);
  final String label;
}

/// One reason: its stored [code] (never changes), its wording and group.
class SkipReason {
  const SkipReason(this.code, this.label, this.group);
  final String code;
  final String label;
  final SkipGroup group;
}

/// The code of "Will apply later", which also sets a reminder.
const applyLaterCode = 'apply_later';

/// The code of "Didn't look at it", which Today's "Mark all" uses.
const notLookedCode = 'not_looked';

/// The code of "Something else"; the note says what.
const otherReasonCode = 'other';

/// Every reason, in the order the sheet shows them.
const skipReasons = [
  SkipReason(notLookedCode, "Didn't look at it", SkipGroup.notSeen),
  SkipReason('saw_too_late', 'Saw it too late (closed)', SkipGroup.notSeen),
  SkipReason('no_time', 'No time', SkipGroup.notNow),
  SkipReason('plans_changed', 'Plans changed', SkipGroup.notNow),
  SkipReason('waiting_other', 'Waiting for something else (offer, visa, course)', SkipGroup.notNow),
  SkipReason(applyLaterCode, 'Will apply later', SkipGroup.notNow),
  SkipReason('not_interested', 'Not interested in this kind of work', SkipGroup.theJob),
  SkipReason('pay_too_low', 'Pay too low', SkipGroup.theJob),
  SkipReason('too_far', 'Too far / commute', SkipGroup.theJob),
  SkipReason('hours_shifts', 'Hours or shift pattern', SkipGroup.theJob),
  SkipReason('contract_type', 'Contract type (temp, bank, part-time)', SkipGroup.theJob),
  SkipReason('too_senior', 'Too senior', SkipGroup.theJob),
  SkipReason('too_junior', 'Too junior', SkipGroup.theJob),
  SkipReason('missing_essential', "Don't meet an essential requirement", SkipGroup.cantApply),
  SkipReason('right_to_work', 'Needs sponsorship / right-to-work issue', SkipGroup.cantApply),
  SkipReason('needs_licence', 'Needs a licence or registration I lack', SkipGroup.cantApply),
  SkipReason('form_too_long', "Application too long or needs documents I don't have", SkipGroup.cantApply),
  SkipReason('bad_reputation', 'Bad reviews / reputation', SkipGroup.employer),
  SkipReason('applied_recently', 'Applied there recently', SkipGroup.employer),
  SkipReason('dont_want_employer', "Don't want to work there", SkipGroup.employer),
  SkipReason(otherReasonCode, 'Something else', SkipGroup.other),
];

/// The reasons "Gave up on the form" offers: the "Can't apply" group.
List<SkipReason> get gaveUpReasons => [
  for (final r in skipReasons)
    if (r.group == SkipGroup.cantApply) r,
];

/// The wording of [code]; a code this version does not know reads as
/// "Another reason" rather than being lost.
String reasonLabel(String code) =>
    skipReasons.where((r) => r.code == code).firstOrNull?.label ?? 'Another reason';

/// The reason codes of a row, in the sheet's order, unknown ones last.
List<String> reasonCodes(SkipRow r) {
  final codes = strs(decodeList(r.reasons)).toSet();
  return [
    for (final s in skipReasons)
      if (codes.contains(s.code)) s.code,
    for (final c in codes)
      if (!skipReasons.any((s) => s.code == c)) c,
  ];
}

/// The day "Will apply later" suggests: two days before the job closes;
/// tomorrow when that day is today or past but the job is still open, or
/// when there is no closing date; today when the job closes today or has
/// closed (the sheet does not offer "Will apply later" for a closed job).
String laterDefault({String? closing, required String today}) {
  final tomorrow = addDays(today, 1);
  if (closing == null || closing.length < 10) return tomorrow;
  final c = closing.substring(0, 10);
  final before = addDays(c, -2);
  if (before.compareTo(today) > 0) return before;
  return c.compareTo(today) > 0 ? tomorrow : today;
}

/// Whether job closing date [closing] is before [today]; a job with no
/// closing date is open.
bool closedBefore(String? closing, String today) =>
    closing != null && closing.length >= 10 && closing.substring(0, 10).compareTo(today) < 0;

/// How many days back Today's "What happened with these?" looks.
const triageDays = 14;

/// The row id of a job's "Didn't apply" or "Not for me".
String decisionId(String jobId) => 'skip.$jobId';

/// Jobs whose closing date passed in the [triageDays] days before [today]
/// (the day [triageDays] back counts, today does not) with nothing done:
/// no application, not dismissed, no reason recorded, and not a duplicate.
/// Jobs with no closing date are left out. Most recently closed first.
List<Job> closedUntouched(
  Iterable<Job> jobs, {
  required Iterable<JobApplication> applications,
  required Iterable<SkipRow> skips,
  required String today,
}) {
  final from = addDays(today, -triageDays);
  final applied = {
    for (final a in applications)
      if (!a.deleted && a.jobId != null) a.jobId!,
  };
  final marked = {
    for (final s in skips)
      if (!s.deleted && s.jobId.isNotEmpty) s.jobId,
  };
  return [
    for (final j in jobs)
      if (!j.deleted &&
          j.closing != null &&
          j.closing!.length >= 10 &&
          j.closing!.substring(0, 10).compareTo(today) < 0 &&
          j.closing!.substring(0, 10).compareTo(from) >= 0 &&
          j.status != 'applied' &&
          j.status != 'dismissed' &&
          j.expiredWhy != ExpiredWhy.duplicate &&
          !applied.contains(j.id) &&
          !marked.contains(j.id))
        j,
  ]..sort((a, b) => b.closing!.compareTo(a.closing!));
}

/// What a marking wrote: the row and its Journal step.
typedef Marked = ({String id, String stepId});

/// The reasons on the candidate's records.
extension SkipBook on CareerBook {
  /// The rows not deleted, of one job or all, newest first.
  Future<List<SkipRow>> skips({String? jobId}) =>
      (db.select(db.careerSkipReasons)
            ..where((s) => s.deleted.not() & (jobId == null ? const Constant(true) : s.jobId.equals(jobId)))
            ..orderBy([(s) => OrderingTerm.desc(s.created)]))
          .get();

  Future<SkipRow?> skip(String id) =>
      (db.select(db.careerSkipReasons)..where((s) => s.id.equals(id) & s.deleted.not())).getSingleOrNull();

  /// "Didn't apply" or "Not for me" on job [j], in one tap: the job leaves
  /// the lists (status dismissed), its row is written (with [reasons] when
  /// known, as from Today's "Mark all") and a Journal step is added.
  /// Marking it again replaces the earlier marking: its reasons go, its
  /// note stays unless [note] is given, and an open to-do it made for
  /// "Will apply later" is dropped. The job is read afresh, so a job applied
  /// for meanwhile (on this or another device) is never dismissed.
  Future<Marked> markJob(
    Job j,
    SkipKind kind, {
    List<String> reasons = const [],
    String? note,
    DateTime? now,
  }) => db.transaction(() async {
    assert(kind != SkipKind.gaveUp, 'Gave up is recorded on an application');
    final at = activityTime(now ?? DateTime.now());
    final id = decisionId(j.id);
    final codes = _clean(reasons);
    final before = await skip(id);
    if (before?.todoId != null) await _dropTodo(before!.todoId!);
    await save(
      db.careerSkipReasons,
      CareerSkipReasonsCompanion.insert(
        id: id,
        jobId: Value(j.id),
        kind: kind.code,
        reasons: Value(jsonEncode(codes)),
        note: Value(note?.trim() ?? before?.note ?? ''),
        laterOn: const Value(null),
        todoId: const Value(null),
        created: at,
        changed: at,
        deleted: const Value(false),
      ),
      id,
    );
    final job = await _job(j.id) ?? j;
    if (!await _appliedFor(job)) await save(db.jobListings, job.copyWith(status: 'dismissed'), job.id);
    final stepId = await addStep(
      ActivityKind.jobMarked,
      '${kind.label}: ${job.title}',
      detail: _stepDetail(codes),
      at: now,
    );
    return (id: id, stepId: stepId);
  });

  /// [markJob] for each of [jobs], with one set of reasons, all or none;
  /// returns what each wrote, by job id.
  Future<Map<String, Marked>> markJobs(
    List<Job> jobs,
    SkipKind kind, {
    List<String> reasons = const [],
    DateTime? now,
  }) => db.transaction(
    () async => {for (final j in jobs) j.id: await markJob(j, kind, reasons: reasons, now: now)},
  );

  /// [editSkip] for each marking in [marked] (from [markJobs]), with one
  /// set of reasons, all or none.
  Future<void> editMarked(
    Iterable<Marked> marked, {
    required List<String> reasons,
    String note = '',
    String? laterOn,
    required String today,
  }) => db.transaction(() async {
    for (final m in marked) {
      await editSkip(m.id, reasons: reasons, note: note, laterOn: laterOn, stepId: m.stepId, today: today);
    }
  });

  Future<Job?> _job(String id) =>
      (db.select(db.jobListings)..where((j) => j.id.equals(id))).getSingleOrNull();

  /// Whether [j] is applied for: its status says so or an application of
  /// it exists.
  Future<bool> _appliedFor(Job j) async =>
      j.status == 'applied' ||
      await (db.select(db.jobApplications)
                ..where((a) => a.jobId.equals(j.id) & a.deleted.not())
                ..limit(1))
              .getSingleOrNull() !=
          null;

  /// Drops to-do [id] if it is still open; one the person ticked, dropped
  /// or deleted is left as it is.
  Future<void> _dropTodo(String id) async {
    final t = await (db.select(db.careerGrowth)..where((g) => g.id.equals(id))).getSingleOrNull();
    if (t != null && !t.deleted && !todoClosed(t)) {
      await save(db.careerGrowth, t.copyWith(status: 'dropped'), t.id);
    }
  }

  /// Changes the reasons and note of row [id]. With "Will apply later" and
  /// [laterOn], a to-do to apply is made for that day (or the open one
  /// moved) when the reason is new or the day changed, and the job stays on
  /// the lists, saved; a to-do the person ticked, dropped or deleted is left
  /// alone. Without it, an open to-do this made is dropped and a "Didn't
  /// apply" or "Not for me" job leaves the lists again. [stepId] is the
  /// Journal step of the marking being completed, whose reason codes are
  /// brought up to date.
  Future<void> editSkip(
    String id, {
    required List<String> reasons,
    String note = '',
    String? laterOn,
    String? stepId,
    required String today,
  }) => db.transaction(() async {
    final r = await skip(id);
    if (r == null) return;
    final codes = _clean(reasons);
    final later = codes.contains(applyLaterCode) && r.kind != SkipKind.gaveUp.code;
    final job = r.jobId.isEmpty ? null : await _job(r.jobId);
    String? todoId = r.todoId;
    String? on = later ? (laterOn ?? r.laterOn ?? laterDefault(closing: job?.closing, today: today)) : null;
    if (later && job != null) {
      // Only a new "Will apply later" or a new day touches the to-do, so
      // changing the note never reopens one the person ticked.
      if (r.laterOn == null || on != r.laterOn) {
        final kept = r.todoId == null
            ? null
            : await (db.select(
                db.careerGrowth,
              )..where((g) => g.id.equals(r.todoId!) & g.deleted.not())).getSingleOrNull();
        // A to-do the person closed or deleted stays so: a new one is made.
        todoId = await saveTodo(
          id: kept == null || todoClosed(kept) ? null : kept.id,
          title: 'Apply: ${job.title}${job.company.isEmpty ? '' : ' at ${job.company}'}',
          notes: [
            'You said you would apply later.',
            if (job.closing != null) 'It closes on ${niceDate(job.closing!)}.',
            if (job.url.isNotEmpty) job.url,
          ].join(' '),
          due: on,
          status: 'planned',
          today: today,
        );
      }
    } else if (r.todoId != null) {
      await _dropTodo(r.todoId!);
      todoId = null;
      on = null;
    }
    await save(
      db.careerSkipReasons,
      r.copyWith(
        reasons: jsonEncode(codes),
        note: note.trim(),
        laterOn: Value(on),
        todoId: Value(todoId),
        changed: activityTime(DateTime.now()),
      ),
      id,
    );
    if (job != null && r.kind != SkipKind.gaveUp.code && !await _appliedFor(job)) {
      final status = later ? 'saved' : 'dismissed';
      if (job.status != status) await save(db.jobListings, job.copyWith(status: status), job.id);
    }
    if (stepId != null) {
      final s = await (db.select(db.careerActivity)..where((a) => a.id.equals(stepId))).getSingleOrNull();
      if (s != null && !s.deleted) {
        await save(db.careerActivity, s.copyWith(detail: _stepDetail(codes)), s.id);
      }
    }
  });

  /// Deletes row [id] (a tombstone, which sync passes on). The job keeps
  /// its status, and a to-do it made stays for the person to tick or delete.
  Future<void> removeSkip(String id) => remove(db.careerSkipReasons, id);

  /// "Restore": the job comes back to the lists, saved, and its "Didn't
  /// apply" or "Not for me" goes.
  Future<void> undoMarking(String jobId) => db.transaction(() async {
    final j = await (db.select(db.jobListings)..where((t) => t.id.equals(jobId))).getSingleOrNull();
    if (j != null && j.status != 'applied') await save(db.jobListings, j.copyWith(status: 'saved'), j.id);
    if (await skip(decisionId(jobId)) != null) await removeSkip(decisionId(jobId));
  });

  /// "Gave up on the form" on application [applicationId], with reasons
  /// from the "Can't apply" group and a note. The application stays as it
  /// is. Returns the row's id.
  Future<String> recordGaveUp(
    String applicationId, {
    List<String> reasons = const [],
    String note = '',
    DateTime? now,
  }) => db.transaction(() async {
    final a = await application(applicationId);
    final at = activityTime(now ?? DateTime.now());
    final id = newId();
    final codes = _clean(reasons);
    await save(
      db.careerSkipReasons,
      CareerSkipReasonsCompanion.insert(
        id: id,
        jobId: Value(a.jobId ?? ''),
        applicationId: Value(applicationId),
        kind: SkipKind.gaveUp.code,
        reasons: Value(jsonEncode(codes)),
        note: Value(note.trim()),
        created: at,
        changed: at,
      ),
      id,
    );
    await addStep(
      ActivityKind.jobMarked,
      '${SkipKind.gaveUp.label}: ${a.title}',
      detail: _stepDetail(codes),
      applicationId: applicationId,
      at: now,
    );
    return id;
  });

  /// "Never looked at", "Never applied" or "Didn't apply" logged on
  /// application [applicationId] ([eventKind], one of [notAppliedKinds]):
  /// the application closes as Withdrawn with that event (its sent date and
  /// follow-up cleared), its job leaves the lists (status dismissed) with a
  /// "Didn't apply" row (the job's own row, so the job page shows it; an
  /// application with no job keeps a row of its own), and a Journal step
  /// with the reason codes only. "Never looked at" gives the reason "Didn't
  /// look at it"; the others start with none ([reasons] adds some).
  Future<Marked> markNotApplied(
    String applicationId,
    String eventKind, {
    List<String> reasons = const [],
    DateTime? now,
  }) => db.transaction(() async {
    assert(notAppliedKinds.contains(eventKind), 'Not a "never applied" kind');
    final a = await application(applicationId);
    final t = now ?? DateTime.now();
    final at = activityTime(t);
    final job = a.jobId == null ? null : await _job(a.jobId!);
    final id = job == null ? 'skip.app.${a.id}' : decisionId(job.id);
    final before = await skip(id);
    // Reasons already given for this job are kept, with the new ones.
    final codes = _clean([
      if (before != null) ...reasonCodes(before).where((c) => c != applyLaterCode),
      if (eventKind == neverLookedKind) notLookedCode,
      ...reasons,
    ]);
    final eventId = 'event.notApplied.${newId()}';
    await moveTo(
      a.id,
      Stage.withdrawn,
      date: at.substring(0, 10),
      at: at.substring(0, 16),
      summary: eventKinds[eventKind]!.$1.split(' – ').first,
      eventId: eventId,
    );
    final e = await (db.select(db.jobEvents)..where((x) => x.id.equals(eventId))).getSingleOrNull();
    if (e != null) await save(db.jobEvents, e.copyWith(kind: eventKind), e.id);
    final moved = await application(a.id);
    await save(
      db.jobApplications,
      moved.copyWith(applied: const Value(null), followUp: const Value(null), followUpNote: ''),
      a.id,
    );
    if (before?.todoId != null) await _dropTodo(before!.todoId!);
    await save(
      db.careerSkipReasons,
      CareerSkipReasonsCompanion.insert(
        id: id,
        jobId: Value(job?.id ?? ''),
        applicationId: Value(job == null ? a.id : null),
        kind: SkipKind.didntApply.code,
        reasons: Value(jsonEncode(codes)),
        note: Value(before?.note ?? ''),
        laterOn: const Value(null),
        todoId: const Value(null),
        created: before?.created ?? at,
        changed: at,
        deleted: const Value(false),
      ),
      id,
    );
    if (job != null && job.status != 'dismissed') {
      await save(db.jobListings, job.copyWith(status: 'dismissed'), job.id);
    }
    final stepId = await addStep(
      ActivityKind.jobMarked,
      '${SkipKind.didntApply.label}: ${a.title}',
      detail: _stepDetail(codes),
      applicationId: a.id,
      at: t,
    );
    return (id: id, stepId: stepId);
  });

  /// Deletes every reason of job [jobId], as the job is deleted.
  Future<void> deleteSkipsOf(String jobId) async {
    for (final s in await skips(jobId: jobId)) {
      await removeSkip(s.id);
    }
  }

  /// Deletes every "Gave up on the form" of application [applicationId],
  /// as the application is deleted.
  Future<void> deleteGaveUpOf(String applicationId) async {
    final rows = await (db.select(
      db.careerSkipReasons,
    )..where((s) => s.applicationId.equals(applicationId) & s.deleted.not())).get();
    for (final s in rows) {
      await removeSkip(s.id);
    }
  }
}

/// [codes] without repeats or blanks.
List<String> _clean(List<String> codes) => [
  for (final c in codes.map((c) => c.trim()).toSet())
    if (c.isNotEmpty) c,
];

/// The Journal step's detail: the reason codes only, never the note.
String _stepDetail(List<String> codes) => codes.isEmpty ? '' : 'Reasons: ${codes.join(', ')}';
