/// The case study (plan A6): one guided job search, "Jobs within 60 minutes
/// of Letchworth Garden City by train and bus at peak", from the search plan
/// to a placement. Each step's status comes from real records (saved jobs,
/// applications by stage, follow-ups, practice rounds, ratings and checks
/// run). Mail is checked every hour while Udyoga runs (the app's own hourly
/// check); the job sites, watched employers and portals twice a day,
/// morning and evening, and whenever the person presses Check now. Each
/// check run is a step in the journal, with counts only. Paused or ended,
/// nothing extra runs.
library;

import 'package:brahma_core/brahma_core.dart' show newId;

import '../db/database.dart';
import 'activity.dart';
import 'book.dart';
import 'json.dart';
import 'pipeline.dart';
import 'profile.dart' show HomeArea;
import 'search_plans.dart';

/// The synced pref holding the case's state.
const casePrefKey = 'udyoga.case.letchworth';

/// Device-only: when this device last ran the morning or evening check.
const caseCheckedKey = 'udyoga.case.checked';

/// The search plan the case sets up.
const casePlanId = 'case-letchworth';
const caseOrigin = 'Letchworth Garden City';
const caseMinutes = 60;
const caseTitle = 'Jobs within 60 minutes of Letchworth Garden City by train and bus at peak';

/// What the search plan cannot express, said in the app and the report.
const casePlanLimits =
    'Search plans keep a place, a longest commute in minutes and a commute table, but not the way of '
    'travelling or the time of day: Udyoga has no journey planner. So "by train and bus at peak" is kept as '
    'the plan\'s note, and the times are yours to add. In the plan\'s commute table, write each town or '
    'station with its peak door-to-door minutes by train and bus (for example "Exampletown = 35"); Udyoga '
    'then leaves out jobs in towns over 60 minutes. Towns not in the table fall back to the miles around '
    'Letchworth Garden City.';

/// The morning and evening checks, as hour and minute.
const caseCheckSlots = [(hour: 8, minute: 0), (hour: 18, minute: 0)];

enum CaseState { notStarted, active, paused, ended }

/// The case's state, as kept in [casePrefKey].
class CaseStudy {
  const CaseStudy({this.state = CaseState.notStarted, this.started, this.ended});
  final CaseState state;

  /// yyyy-MM-dd.
  final String? started, ended;

  bool get active => state == CaseState.active;

  factory CaseStudy.fromJson(Json j) => CaseStudy(
    state: CaseState.values.where((s) => s.name == str(j['state'])).firstOrNull ?? CaseState.notStarted,
    started: str(j['started']).isEmpty ? null : str(j['started']),
    ended: str(j['ended']).isEmpty ? null : str(j['ended']),
  );

  Json toJson() => {'state': state.name, 'started': started, 'ended': ended};
}

/// The search plan for the case: Letchworth Garden City, 60 minutes door to
/// door, in the UK, searched every three hours and announced first.
SearchPlan caseSearchPlan() => const SearchPlan(
  id: casePlanId,
  name: 'Case study: Letchworth Garden City',
  priority: PlanPriority.immediate,
  places: [HomeArea(place: caseOrigin, country: 'GB')],
  commuteMinutes: caseMinutes,
  countries: ['GB'],
  everyMinutes: 180,
  note: 'Within 60 minutes door to door by train and bus at peak times.',
);

/// The case's steps, in order: what each is for and the page that does it.
enum CaseStep {
  plan(
    'Set up the search plan',
    'A plan for jobs within 60 minutes of Letchworth Garden City, searched every three hours.',
    'Everything else starts from the jobs the plan finds.',
    1,
  ),
  find(
    'Find and save jobs',
    'Save the jobs worth applying for from what the plan finds.',
    'A short list of good fits is better than many rushed applications.',
    5,
  ),
  apply(
    'Apply in Udyoga',
    'Open each job site from its application, fill from your answers and press submit yourself.',
    'Applying from Udyoga keeps every page, answer and confirmation in one place.',
    3,
  ),
  followUp(
    'Follow up',
    'Chase each application when Udyoga says it is due.',
    'A polite chase often gets an answer when silence would not.',
    3,
  ),
  practice(
    'Interview practice',
    'Practise a round for the jobs you applied for.',
    'Saying answers aloud before the day makes the real interview calmer.',
    2,
  ),
  feedback(
    'Feedback',
    'Rate how each step went, in the Journal or when Udyoga asks.',
    'Ratings show what works for you, and the case study report uses them.',
    5,
  ),
  checks(
    'Employer update checks',
    'Mail every hour while Udyoga runs; job sites, watched employers and portals morning and evening.',
    'Replies and new jobs are seen on the day they come.',
    14,
  ),
  placement('Placement', 'An offer accepted.', 'The end of the case: the job you wanted.', 1);

  const CaseStep(this.title, this.what, this.why, this.goal);
  final String title, what, why;

  /// How many make the step done (a week of checks is 14).
  final int goal;
}

enum CaseStepState { notStarted, underway, done }

/// One step as the case study page shows it.
typedef CaseStepStatus = ({CaseStep step, CaseStepState state, int count, String summary});

/// The facts the steps are read from, since the case started.
class CaseFacts {
  const CaseFacts({
    this.plan,
    this.planRan = false,
    this.savedJobs = 0,
    this.stages = const {},
    this.sent = 0,
    this.followUps = 0,
    this.practiceRounds = 0,
    this.ratings = 0,
    this.checksRun = 0,
    this.lastCheck,
  });

  /// The case's search plan, null when not set up (or removed).
  final SearchPlan? plan;
  final bool planRan;
  final int savedJobs;

  /// Applications since the start, by stage.
  final Map<Stage, int> stages;

  /// Applications sent since the start.
  final int sent;
  final int followUps, practiceRounds, ratings, checksRun;

  /// Local time of the last check run, yyyy-MM-ddTHH:mm:ss.
  final String? lastCheck;

  int stage(Stage s) => stages[s] ?? 0;
}

/// The facts of the case from the records. Only what happened on or after
/// the case's start counts.
CaseFacts caseFacts({
  required CaseStudy c,
  required List<SearchPlan> plans,
  PlanRun? planRun,
  required List<Job> jobs,
  required List<JobApplication> applications,
  required List<JobEvent> events,
  required List<PracticeSession> practice,
  required List<ActivityStep> steps,
}) {
  final from = c.started ?? '';
  bool since(String? at) => at != null && at.compareTo(from) >= 0;
  final apps = [
    for (final a in applications)
      if (!a.deleted && (since(a.applied) || since(a.updated))) a,
  ];
  final ids = {for (final a in apps) a.id};
  final checks = [
    for (final s in steps)
      if (!s.deleted && isCaseCheck(s) && since(s.at)) s,
  ];
  return CaseFacts(
    plan: plans.where((p) => p.id == casePlanId).firstOrNull,
    planRan: planRun?.ran != null,
    savedJobs: jobs
        .where(
          (j) =>
              !j.deleted &&
              (j.status == 'saved' || j.status == 'applied') &&
              (since(j.found) || planIdsOf(j.plans).contains(casePlanId)),
        )
        .length,
    stages: {
      for (final s in Stage.values)
        if (apps.where((a) => a.stage == s.name).length case final n when n > 0) s: n,
    },
    sent: apps.where((a) => a.applied != null).length,
    followUps: events
        .where((e) => !e.deleted && e.kind == 'followup' && ids.contains(e.applicationId))
        .length,
    practiceRounds: practice.where((p) => !p.deleted && since(p.started)).length,
    ratings: steps.where((s) => !s.deleted && s.feedbackRating != null && since(s.at)).length,
    checksRun: checks.length,
    lastCheck: checks.isEmpty ? null : checks.map((s) => s.at).reduce((a, b) => a.compareTo(b) >= 0 ? a : b),
  );
}

/// Each step's state and a line saying why, from [f].
List<CaseStepStatus> caseSteps(CaseFacts f) {
  CaseStepStatus counted(CaseStep s, int n, String what) => (
    step: s,
    state: n >= s.goal ? CaseStepState.done : (n > 0 ? CaseStepState.underway : CaseStepState.notStarted),
    count: n,
    summary: '$n of ${s.goal} $what',
  );
  final plan = f.plan;
  final towns = plan?.commute.length ?? 0;
  final interviews =
      f.stage(Stage.interview) + f.stage(Stage.waitingList) + f.stage(Stage.offer) + f.stage(Stage.checks);
  return [
    (
      step: CaseStep.plan,
      state: plan == null
          ? CaseStepState.notStarted
          : (towns > 0 && plan.commuteMinutes != null ? CaseStepState.done : CaseStepState.underway),
      count: plan == null ? 0 : 1,
      summary: plan == null
          ? 'Not set up yet.'
          : [
              plan.paused ? 'Plan saved, paused.' : 'Plan saved${f.planRan ? ' and searched' : ''}.',
              towns == 0
                  ? 'Add peak train and bus times to its commute table.'
                  : '$towns ${towns == 1 ? 'town' : 'towns'} in its commute table.',
            ].join(' '),
    ),
    counted(CaseStep.find, f.savedJobs, 'jobs saved'),
    (
      step: CaseStep.apply,
      state: f.sent >= CaseStep.apply.goal
          ? CaseStepState.done
          : (f.sent > 0 || f.stage(Stage.preparing) > 0 ? CaseStepState.underway : CaseStepState.notStarted),
      count: f.sent,
      summary: [
        '${f.sent} of ${CaseStep.apply.goal} applications sent',
        if (f.stage(Stage.preparing) > 0) '${f.stage(Stage.preparing)} being written',
        for (final s in [Stage.applied, Stage.screening, Stage.interview, Stage.offer, Stage.rejected])
          if (f.stage(s) > 0) '${f.stage(s)} ${s.label.toLowerCase()}',
      ].join(', '),
    ),
    counted(CaseStep.followUp, f.followUps, 'follow-ups'),
    counted(CaseStep.practice, f.practiceRounds, 'practice rounds'),
    counted(CaseStep.feedback, f.ratings, 'steps rated'),
    (
      step: CaseStep.checks,
      state: f.checksRun >= CaseStep.checks.goal
          ? CaseStepState.done
          : (f.checksRun > 0 ? CaseStepState.underway : CaseStepState.notStarted),
      count: f.checksRun,
      summary:
          '${f.checksRun} checks run${f.lastCheck == null ? '' : ', the last ${f.lastCheck!.substring(0, 16).replaceFirst('T', ' at ')}'}',
    ),
    (
      step: CaseStep.placement,
      state: f.stage(Stage.accepted) > 0
          ? CaseStepState.done
          : (interviews > 0 ? CaseStepState.underway : CaseStepState.notStarted),
      count: f.stage(Stage.accepted),
      summary: f.stage(Stage.accepted) > 0
          ? 'Offer accepted.'
          : interviews > 0
          ? '$interviews at interview, offer or checks.'
          : 'No interviews yet.',
    ),
  ];
}

/// The next thing to do: the first step not done, as a sentence.
String nextBestAction(List<CaseStepStatus> steps) {
  final s = steps.where((s) => s.state != CaseStepState.done).firstOrNull;
  if (s == null) return 'Every step is done. Export the case study to review it.';
  return switch (s.step) {
    CaseStep.plan => 'Add peak train and bus times to the case study plan\'s commute table.',
    CaseStep.find => 'Look through the plan\'s new jobs and save the good fits.',
    CaseStep.apply => 'Apply for a saved job from its application page.',
    CaseStep.followUp => 'Chase up the applications that are due.',
    CaseStep.practice => 'Practise an interview round for a job you applied for.',
    CaseStep.feedback => 'Rate how your last few steps went in the Journal.',
    CaseStep.checks => 'Press Check now, or leave Udyoga open for the morning and evening checks.',
    CaseStep.placement => 'Keep going: prepare for your next interview.',
  };
}

/// The week to [now]: steps logged, replies and interviews heard of, and
/// the next best action.
typedef CaseWeek = ({int steps, int replies, int interviews, String next});

CaseWeek caseWeek({
  required CaseStudy c,
  required List<ActivityStep> steps,
  required List<JobEvent> events,
  required List<CaseStepStatus> status,
  required DateTime now,
}) {
  final weekAgo = activityTime(now.subtract(const Duration(days: 7)));
  final from = (c.started ?? '').compareTo(weekAgo) > 0 ? c.started! : weekAgo;
  final end = activityTime(now);
  bool inWeek(String at) => at.compareTo(from) >= 0 && at.compareTo(end) <= 0;
  return (
    steps: steps.where((s) => !s.deleted && !s.id.startsWith(caseMailPrefix) && inWeek(s.at)).length,
    replies: events.where((e) => !e.deleted && e.kind == 'reply' && inWeek(e.at)).length,
    interviews: events.where((e) => !e.deleted && e.kind == 'interview' && inWeek(e.at)).length,
    next: nextBestAction(status),
  );
}

/// The case study as Markdown: its state, each step's status, this week and
/// the journal since the start (as the Journal exports it).
String caseStudyMarkdown({
  required CaseStudy c,
  required List<CaseStepStatus> status,
  required CaseWeek week,
  required List<ActivityStep> steps,
  Map<String, String> applications = const {},
}) {
  final b = StringBuffer('# Case study: $caseTitle\n\n');
  b.write(
    '- State: ${switch (c.state) {
      CaseState.active => 'running',
      CaseState.paused => 'paused',
      CaseState.ended => 'ended',
      CaseState.notStarted => 'not started',
    }}\n',
  );
  if (c.started != null) b.write('- Started: ${c.started}\n');
  if (c.ended != null) b.write('- Ended: ${c.ended}\n');
  b.write('\n## Steps\n\n');
  for (final s in status) {
    final mark = switch (s.state) {
      CaseStepState.done => 'Done',
      CaseStepState.underway => 'Under way',
      CaseStepState.notStarted => 'Not started',
    };
    b.write('- **${s.step.title}** ($mark): ${s.summary}\n');
  }
  b.write(
    '\n## The last seven days\n\n- Steps logged: ${week.steps}\n- Replies: ${week.replies}\n'
    '- Interviews: ${week.interviews}\n- Next best action: ${week.next}\n',
  );
  final since = [
    for (final s in steps)
      if (c.started == null || s.at.compareTo(c.started!) >= 0) s,
  ];
  // The journal, one heading level down.
  final journal = journalMarkdown(
    since,
    applications: applications,
    title: 'Journal',
  ).split('\n').map((l) => l.startsWith('#') ? '#$l' : l).join('\n');
  b.write('\n$journal');
  return b.toString();
}

/// The latest morning or evening check time at or before [now].
DateTime latestCheckSlot(DateTime now) {
  for (var day = 0; day < 2; day++) {
    final d = DateTime(now.year, now.month, now.day - day);
    for (final s in caseCheckSlots.reversed) {
      final t = DateTime(d.year, d.month, d.day, s.hour, s.minute);
      if (!t.isAfter(now)) return t;
    }
  }
  return DateTime(now.year, now.month, now.day - 1, caseCheckSlots.last.hour, caseCheckSlots.last.minute);
}

/// The next morning or evening check time after [now].
DateTime nextCheckSlot(DateTime now) {
  for (var day = 0; day < 2; day++) {
    for (final s in caseCheckSlots) {
      final t = DateTime(now.year, now.month, now.day + day, s.hour, s.minute);
      if (t.isAfter(now)) return t;
    }
  }
  return DateTime(now.year, now.month, now.day + 1, caseCheckSlots.first.hour, caseCheckSlots.first.minute);
}

/// True when the morning or evening check is due at [now]: it never ran,
/// or not since the latest check time passed.
bool caseCheckDue(DateTime now, DateTime? last) => last == null || last.isBefore(latestCheckSlot(now));

/// The case study on the candidate's records.
extension CaseBook on CareerBook {
  Future<CaseStudy> caseStudy() async =>
      CaseStudy.fromJson(await pref<Map<String, Object?>>(casePrefKey, const {}));

  Future<void> _setCase(CaseStudy c) => setPref(casePrefKey, c.toJson());

  /// Starts (or restarts) the case: sets up its search plan when there is
  /// none, unpaused, and marks the case running from [today].
  Future<void> startCase({required String today}) async {
    final plan = (await searchPlans()).where((p) => p.id == casePlanId).firstOrNull;
    await savePlan((plan ?? caseSearchPlan()).copyWith(paused: false));
    final c = await caseStudy();
    await _setCase(CaseStudy(state: CaseState.active, started: c.started ?? today));
  }

  /// Pauses the case: its search plan pauses and the morning and evening
  /// checks stop. Mail is still checked hourly, as without the case.
  Future<void> pauseCase() => _pausePlanAnd(CaseState.paused);

  /// Ends the case the same way; the records stay.
  Future<void> endCase({required String today}) => _pausePlanAnd(CaseState.ended, ended: today);

  Future<void> resumeCase() async {
    final plan = (await searchPlans()).where((p) => p.id == casePlanId).firstOrNull;
    if (plan != null) await savePlan(plan.copyWith(paused: false));
    final c = await caseStudy();
    await _setCase(CaseStudy(state: CaseState.active, started: c.started));
  }

  Future<void> _pausePlanAnd(CaseState state, {String? ended}) async {
    final plan = (await searchPlans()).where((p) => p.id == casePlanId).firstOrNull;
    if (plan != null) await savePlan(plan.copyWith(paused: true));
    final c = await caseStudy();
    await _setCase(CaseStudy(state: state, started: c.started, ended: ended));
  }
}

/// Step ids: a morning or evening check is `case.check.<yyyy-MM-ddTHH>`
/// (the check time), so two devices write it once; Check now is
/// `case.check.now.<id>`; the note of an hourly mail check is
/// `case.mail.<yyyy-MM-ddTHH>`.
const caseCheckPrefix = 'case.check.', caseMailPrefix = 'case.mail.';

/// A morning, evening or Check now check of the case (not an hourly mail
/// note), as counted by the Employer update checks step.
bool isCaseCheck(ActivityStep s) =>
    s.kind == ActivityKind.updateCheck.name && s.id.startsWith(caseCheckPrefix);

/// The step id of the morning or evening check due at [at].
String caseSlotId(DateTime at) => '$caseCheckPrefix${activityTime(latestCheckSlot(at)).substring(0, 13)}';

/// One part of a check (mail, or the job sites): what it found and how
/// many sources could not be checked, or why it did not run, or that it
/// failed.
class CheckPart {
  const CheckPart.found(int this.found, {this.unchecked = 0}) : notRun = null, error = false;
  const CheckPart.notRun(String this.notRun) : found = null, unchecked = 0, error = false;
  const CheckPart.failed() : found = null, unchecked = 0, notRun = null, error = true;

  /// New messages or jobs; null when it did not run or failed.
  final int? found;

  /// Accounts or sites that could not be checked.
  final int unchecked;

  /// Why it did not run, such as no mail account or a check already running.
  final String? notRun;
  final bool error;

  /// The line for the journal: counts only.
  String line(String what, String one, String many) {
    if (error) return '$what: the check failed';
    if (notRun != null) return '$what: not run ($notRun)';
    final n = found!;
    return [
      '$what: $n new ${n == 1 ? one : many}',
      if (unchecked > 0) '$unchecked could not be checked',
    ].join('; ');
  }
}

/// What one check run found, its title, and whether it was logged (a
/// morning or evening check whose job sites were busy is not: it is tried
/// again a few minutes later).
typedef CaseCheckResult = ({CheckPart mail, CheckPart sites, String title, bool logged});

/// Runs the case's checks: the morning and evening ones when due, Check
/// now, and the note of each hourly mail check. Each run is logged as an
/// update check with counts only. [mail] checks mail ([force]: now); [sites]
/// checks the job sites, watched employers and watched pages. [clock] is
/// for tests.
class CaseChecks {
  CaseChecks(this.book, {required this.mail, required this.sites, DateTime Function()? clock})
    : clock = clock ?? DateTime.now;
  final CareerBook book;
  final Future<CheckPart> Function({required bool force}) mail;
  final Future<CheckPart> Function() sites;
  final DateTime Function() clock;

  Future<DateTime?> lastRun() async => DateTime.tryParse(await book.db.localSetting(caseCheckedKey) ?? '');

  /// True when the case runs and the morning or evening check is due: not
  /// run on this device since the check time, nor on another (its step has
  /// synced here).
  Future<bool> isDue() async {
    if (!(await book.caseStudy()).active) return false;
    final now = clock();
    if (!caseCheckDue(now, await lastRun())) return false;
    final done = await (book.db.select(
      book.db.careerActivity,
    )..where((s) => s.id.equals(caseSlotId(now)))).getSingleOrNull();
    if (done == null) return true;
    await book.db.setLocalSetting(caseCheckedKey, now.toIso8601String());
    return false;
  }

  /// The morning or evening check, when due.
  Future<CaseCheckResult?> runIfDue() async => await isDue() ? run() : null;

  /// Checks the job sites, then mail. A morning or evening check counts as
  /// done once it really ran (a failure counts: it is not retried until the
  /// next check time). When the job sites could not be checked because
  /// another check held them, nothing is kept and the check is tried again.
  /// Check now always logs what happened.
  Future<CaseCheckResult> run({bool now = false}) async {
    final at = clock();
    final title = now
        ? 'Checked now for employer updates'
        : (latestCheckSlot(at).hour < 12 ? 'Morning check' : 'Evening check');
    Future<CheckPart> safely(Future<CheckPart> Function() part) async {
      try {
        return await part();
      } on Object {
        return const CheckPart.failed();
      }
    }

    final j = await safely(sites);
    if (!now && j.notRun != null) {
      return (mail: const CheckPart.notRun('not checked yet'), sites: j, title: title, logged: false);
    }
    final m = await safely(() => mail(force: true));
    await book.addStep(
      ActivityKind.updateCheck,
      title,
      detail: [
        m.line('Mail', 'message', 'messages'),
        j.line('Job sites, watched employers and pages', 'job', 'jobs'),
      ].join('\n'),
      at: at,
      id: now ? '${caseCheckPrefix}now.${newId()}' : caseSlotId(at),
    );
    if (!now) await book.db.setLocalSetting(caseCheckedKey, at.toIso8601String());
    return (mail: m, sites: j, title: title, logged: true);
  }

  /// Notes an hourly mail check while the case runs, one note per hour at
  /// most; returns whether one was written. A check that did not run (no
  /// account, or one already running) is not noted.
  Future<bool> mailChecked(CheckPart part) async {
    if (part.notRun != null || !(await book.caseStudy()).active) return false;
    final at = clock();
    await book.addStep(
      ActivityKind.updateCheck,
      'Hourly mail check',
      detail: part.line('Mail', 'message', 'messages'),
      at: at,
      id: '$caseMailPrefix${activityTime(at).substring(0, 13)}',
    );
    return true;
  }
}
