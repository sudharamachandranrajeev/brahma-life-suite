/// The Future layer (profile interview plan, Release 3): the target roles
/// the person's evidence is checked against, the gap analysis for each,
/// what to do about each gap (dig for hidden evidence, build it at work,
/// learn it in Vidya, or take a route that leads there), the learning gaps
/// the person approves for Vidya, and the progress views (counts only).
///
/// Everything here works on the device without an AI. Nothing here scores
/// the person: it counts answers, lines and criteria with written evidence.
/// Where a role's essential criteria have no written evidence, Udyoga says
/// so plainly and names routes that lead there ([RedLine.unmetEssential]).
/// A learning gap reaches Vidya only once the person has approved it.
library;

import 'dart:convert';

import 'package:crypto/crypto.dart' as crypto;
import 'package:drift/drift.dart' show Value;

import '../db/database.dart';
import 'activity.dart' show activityTime;
import 'book.dart';
import 'interview_help.dart';
import 'job_identity.dart' show normalJobTitle;
import 'json.dart';
import 'profile.dart';
import 'profile_interview.dart';
import 'search_plans.dart';
import 'todos.dart';

// ---- Target roles ----

/// Where a target role came from.
enum TargetOrigin {
  builtIn('Built in'),
  preferences('My preferences'),
  plan('Search plan');

  const TargetOrigin(this.label);
  final String label;
}

/// A role the Future layer checks the person's evidence against. [family]
/// gives its typical criteria (unless an advert's were saved for it) and
/// the routes that lead to it; [fromAdvert] is true when [criteria] come
/// from a role profile the person checked.
class InterviewTarget {
  const InterviewTarget({
    required this.key,
    required this.label,
    required this.origin,
    this.family,
    this.criteria = const [],
    this.fromAdvert = false,
    this.covers = const [],
  });

  final String key, label;
  final TargetOrigin origin;
  final TargetFamily? family;
  final List<AdvertCriterion> criteria;
  final bool fromAdvert;

  /// The person's saved roles that fit this built-in family and have no
  /// advert of their own, so they are checked here rather than twice.
  final List<String> covers;

  InterviewTarget _covering(String role) => InterviewTarget(
    key: key,
    label: label,
    origin: origin,
    family: family,
    criteria: criteria,
    fromAdvert: fromAdvert,
    covers: [...covers, role],
  );

  QueueTarget get queue => (key: key, label: label, starts: [for (final c in criteria) c.text]);

  /// The family's own entry for criterion [c], when it is one of its
  /// typical criteria.
  TargetCriterion? typical(AdvertCriterion c) =>
      fromAdvert ? null : family?.criteria.where((t) => t.id == c.id).firstOrNull;
}

/// An advert's criteria saved for a job title (a role profile).
typedef TitledCriteria = ({String title, List<AdvertCriterion> criteria});

/// The family [title] belongs to. The library lists the broadest family
/// first, so families are checked from the last: "Project coordinator" is
/// project work before it is coordination.
TargetFamily? familyOf(InterviewLibrary library, String title) =>
    library.targets.reversed.where((f) => f.matches(title)).firstOrNull;

/// The target roles: the built-in families first, then the roles saved in
/// My preferences, then those of search plans that are not paused, each
/// once. A saved role with an advert saved for the same title ([adverts])
/// is checked against that advert's criteria. One without an advert that
/// fits a built-in family is checked as part of that family (listed in its
/// [InterviewTarget.covers]), so its gaps are not asked about twice. A
/// role that fits no family and has no advert has no criteria yet.
List<InterviewTarget> interviewTargets(
  InterviewLibrary library, {
  required CandidateProfile profile,
  List<SearchPlan> plans = const [],
  List<TitledCriteria> adverts = const [],
}) {
  List<AdvertCriterion> typical(TargetFamily? f) => [
    for (final c in f?.criteria ?? const <TargetCriterion>[])
      AdvertCriterion(c.id, c.text, essential: c.essential),
  ];
  final out = <InterviewTarget>[
    for (final f in library.targets)
      InterviewTarget(
        key: familyTargetKey(f.id),
        label: f.title,
        origin: TargetOrigin.builtIn,
        family: f,
        criteria: typical(f),
      ),
  ];
  final seen = {for (final t in out) t.key};
  void add(String title, TargetOrigin origin) {
    final t = title.trim();
    if (t.isEmpty || !seen.add(roleTargetKey(t))) return;
    final family = familyOf(library, t);
    final norm = normalJobTitle(t);
    final advert = adverts.where((a) => a.criteria.isNotEmpty && normalJobTitle(a.title) == norm).firstOrNull;
    if (advert == null && family != null) {
      final at = out.indexWhere((x) => x.key == familyTargetKey(family.id));
      out[at] = out[at]._covering(t);
      return;
    }
    out.add(
      InterviewTarget(
        key: roleTargetKey(t),
        label: t,
        origin: origin,
        family: family,
        criteria: advert?.criteria ?? typical(family),
        fromAdvert: advert != null,
      ),
    );
  }

  for (final r in profile.targets.roles) {
    add(r, TargetOrigin.preferences);
  }
  for (final p in plans) {
    if (p.isDefault || p.paused) continue;
    for (final r in p.roles) {
      add(r, TargetOrigin.plan);
    }
  }
  return out;
}

// ---- Gap analysis ----

/// Routes that lead to a role that fits no built-in family. Only the staff
/// bank rests on what recruiters say (panel accounts research); the rest is
/// advice from coaches, and says so.
const genericFeeders = <FeederRoute>[
  (
    role: "The employer's staff bank",
    why:
        'Recruiters on Mumsnet mention the staff bank as a way to get known; one says many people get '
        'permanent jobs from it.',
  ),
  (
    role: 'A role a band below in the same service, or a temporary post',
    why:
        'Advice from coaches, not from panels. Some hiring managers worry a person from a higher band will '
        'soon leave, so say why you want the post.',
  ),
];

/// One target role's criteria, each with the person's written evidence
/// that may fit it. Counts only: never a score on the person.
class TargetGap {
  const TargetGap(this.target, this.map);
  final InterviewTarget target;
  final List<CriterionMatch> map;

  /// Criteria with written evidence that may fit.
  int get shown => map.where((m) => m.status == CriterionStatus.written).length;

  /// Pieces of the person's written evidence that may fit a criterion.
  int get evidence => {
    for (final m in map)
      for (final e in m.usable) e.text,
  }.length;

  /// Criteria without written evidence yet, essentials first.
  List<CriterionMatch> get missing => [
    for (final m in map)
      if (m.status != CriterionStatus.written) m,
  ];

  /// The essential criteria without written evidence.
  List<AdvertCriterion> get unmet => unmetEssentials(map);

  /// Routes that lead here: the family's, else the general ones.
  List<FeederRoute> get routes => target.family?.feeders ?? genericFeeders;
}

/// [t]'s criteria mapped to the person's own evidence (see [mapAdvert]).
TargetGap analyseTarget(InterviewTarget t, List<OwnEvidence> own) => TargetGap(t, mapAdvert(t.criteria, own));

/// The plain statement for a target whose essential criteria have no
/// written evidence Udyoga could match, or null when they all have some.
/// Only an advert's own criteria support saying how it is likely to be
/// scored; typical criteria are only typical.
String? unmetStatement(TargetGap g) {
  final n = g.unmet.length;
  if (n == 0) return null;
  final which = n == 1 ? '1 essential criterion' : '$n essential criteria';
  final them = n == 1 ? 'it' : 'them';
  return g.target.fromAdvert
      ? 'Udyoga found no written evidence that matches $which of the advert you checked for '
            '${g.target.label}. Shortlisters score only what is written, so as things stand an application is '
            'likely to be scored low on $them. Write true evidence for each, build it, or look at a route that '
            'leads here.'
      : 'Against typical criteria for ${g.target.label}, Udyoga found no written evidence that matches $which. '
            'Shortlisters score only what is written, so check a real advert, then write true evidence for each, '
            'build it, or look at a route that leads here.';
}

/// What to do about a gap.
enum GapAction {
  dig('Dig for hidden evidence', 'Look for a true example you have not written down yet.'),
  build('Build it at work', 'Adds a to-do with one way to build this evidence where you are.'),
  learn(
    'Suggest a Vidya course',
    'Adds it to your learning gaps; it goes to Vidya only once you approve it.',
  ),
  route('Look at another route', 'Roles that lead to this one.');

  const GapAction(this.label, this.detail);
  final String label, detail;
}

/// One way to build [c] at work: the family's own tip, else a general one.
String buildTip(InterviewTarget t, AdvertCriterion c) {
  final tip = t.typical(c)?.build ?? '';
  return tip.isNotEmpty
      ? tip
      : 'Ask your manager for a task that uses this, then note what you did and what came of it.';
}

String _hash(String s, [int n = 20]) => crypto.sha256.convert(utf8.encode(s)).toString().substring(0, n);

/// The to-do id for building [c] for [t]: the same on every device, so
/// pressing it twice keeps one to-do.
String buildTodoId(InterviewTarget t, AdvertCriterion c) =>
    'interview.build.${_hash('${t.key}|${c.text.toLowerCase().trim()}')}';

// ---- Learning gaps for Vidya ----

/// Where a learning gap stands: offered by Udyoga or added by the person
/// (suggested), approved for Vidya, or turned down.
enum VidyaGapState { suggested, approved, declined }

/// A learning gap: one criterion of one target role with no written
/// evidence, and a course could close it.
class VidyaGap {
  const VidyaGap({
    required this.key,
    required this.target,
    required this.criterion,
    this.essential = false,
    this.tip = '',
    this.state = VidyaGapState.suggested,
    this.orphan = false,
  });

  final String key, target, criterion, tip;
  final bool essential;
  final VidyaGapState state;

  /// Approved earlier for a gap that is no longer listed: its role was
  /// renamed or removed, or the person now has written evidence for it.
  /// Kept (and sent) until the person unticks it.
  final bool orphan;

  bool get approved => state == VidyaGapState.approved;
}

/// The key of a learning gap: the same on every device.
String vidyaGapKey(String targetKey, String criterion) =>
    _hash('$targetKey|${criterion.toLowerCase().trim()}');

/// The learning gaps to offer: each criterion without written evidence
/// that a course could close (a typical criterion marked so) or that the
/// person added ("Suggest a Vidya course"), with its state from [states].
/// None the person turned down.
List<VidyaGap> vidyaGaps(List<TargetGap> gaps, Map<String, VidyaGapState> states) {
  final out = <VidyaGap>[];
  final seen = <String>{};
  for (final g in gaps) {
    for (final m in g.missing) {
      final key = vidyaGapKey(g.target.key, m.criterion.text);
      final state = states[key];
      final offered = g.target.typical(m.criterion)?.learn ?? false;
      if (state == VidyaGapState.declined || (state == null && !offered) || !seen.add(key)) continue;
      out.add(
        VidyaGap(
          key: key,
          target: g.target.label,
          criterion: m.criterion.text,
          essential: m.criterion.essential,
          tip: buildTip(g.target, m.criterion),
          state: state ?? VidyaGapState.suggested,
        ),
      );
    }
  }
  return out;
}

/// The Vidya plan row id for the learning gaps; sending again replaces it.
const interviewGapsPlanId = 'udyoga.interview.gaps';

String _clip(String s, int max) => s.length > max ? s.substring(0, max) : s;

/// The approved learning gaps as a Vidya study plan ("vidya-curriculum",
/// version 1): a course per target role, a topic per gap. Only approved
/// gaps go in, whatever [gaps] holds. Only the role names and criteria are
/// sent: never an interview answer.
Json interviewGapsVidyaPlan(List<VidyaGap> gaps) {
  final approved = [
    for (final g in gaps)
      if (g.approved) g,
  ];
  final byTarget = <String, List<VidyaGap>>{};
  for (final g in approved) {
    byTarget.putIfAbsent(g.target, () => []).add(g);
  }
  return {
    'format': 'vidya-curriculum',
    'version': 1,
    'part': '1 of 1',
    'program': {
      'title': 'Learning gaps from your profile interview',
      'goal': 'Build the skills your target roles ask for that your evidence does not show yet.',
    },
    'courses': [
      for (final e in byTarget.entries)
        {
          'title': _clip('Gaps for ${e.key}', 200),
          'kind': 'course',
          'startWeek': 0,
          'dueWeek': 8,
          'summary': 'What ${e.key} usually asks for that your evidence does not show yet, essentials first.',
          'topics': [
            for (final g in [...e.value.where((g) => g.essential), ...e.value.where((g) => !g.essential)])
              {
                'title': _clip(g.criterion, 200),
                'minutes': g.essential ? 45 : 30,
                'details': [
                  g.essential ? 'An essential criterion.' : 'A desirable criterion.',
                  if (g.tip.isNotEmpty) 'At work: ${g.tip}',
                ].join(' '),
              },
          ],
        },
    ],
    'skills': const [],
    'cards': const [],
    'notes': [
      {
        'title': 'From Udyoga: learning gaps',
        'body':
            'Sent by Udyoga with only the learning gaps you approved in the profile interview. Once you have '
            'done one, write what you did in Udyoga so it counts as evidence.',
        'tags': ['udyoga', 'interview'],
      },
    ],
  };
}

/// The course and topic titles in a plan sent to Vidya ([plan] as stored).
List<({String course, String topic})> vidyaPlanTopics(String plan) {
  final j = decodeObject(plan);
  return [
    for (final c in (j['courses'] as List?) ?? const [])
      if (c is Map)
        for (final t in (c['topics'] as List?) ?? const [])
          if (t is Map) (course: str(c['title']), topic: str(t['title'])),
  ];
}

/// Whether what is approved in [gaps] differs from [sentPlan], the plan
/// last sent to Vidya (null when none is there).
bool vidyaPlanChanged(List<VidyaGap> gaps, String? sentPlan) {
  final approved = gaps.any((g) => g.approved);
  if (sentPlan == null) return approved;
  return !approved || jsonEncode(interviewGapsVidyaPlan(gaps)) != sentPlan;
}

/// The topics still in Vidya that are no longer approved here.
List<({String course, String topic})> staleVidyaTopics(List<VidyaGap> gaps, String? sentPlan) {
  if (sentPlan == null) return const [];
  final now = vidyaPlanTopics(jsonEncode(interviewGapsVidyaPlan(gaps))).toSet();
  return [
    for (final t in vidyaPlanTopics(sentPlan))
      if (!now.contains(t)) t,
  ];
}

/// The approved learning gaps as plain text, to copy where sync is not set up.
String vidyaGapsText(List<VidyaGap> gaps) {
  final byTarget = <String, List<VidyaGap>>{};
  for (final g in gaps) {
    if (g.approved) byTarget.putIfAbsent(g.target, () => []).add(g);
  }
  return [
    'Learning gaps from my profile interview',
    for (final e in byTarget.entries) ...[
      '',
      e.key,
      for (final g in e.value) '- ${g.criterion} (${g.essential ? 'essential' : 'desirable'})',
    ],
  ].join('\n');
}

// ---- Progress (counts only) ----

/// What one layer holds: answers given, lines kept, and lines ready for a
/// CV or form (said, estimated or confirmed).
typedef LayerStrength = ({int answered, int lines, int ready});

/// Whether [a] is about a target role that is not in [targetKeys] (renamed
/// or removed since).
bool _orphanTarget(InterviewAnswerRow a, Set<String>? targetKeys) =>
    targetKeys != null && a.subject.startsWith('target:') && !targetKeys.contains(a.subject);

/// Profile strength by layer: counts, never a score on the person. With
/// [targetKeys], answers about target roles no longer in the list are not
/// counted (see [orphanTargetAnswers]).
Map<InterviewLayer, LayerStrength> strengthByLayer(
  Iterable<InterviewAnswerRow> answers,
  Iterable<EvidenceLineRow> lines, {
  Set<String>? targetKeys,
}) {
  final given = {
    for (final a in answers)
      if (!a.deleted && a.status == 'answered' && !_orphanTarget(a, targetKeys)) a.id: a,
  };
  final kept = [
    for (final l in lines)
      if (!l.deleted && given.containsKey(l.answerId)) l,
  ];
  return {
    for (final layer in InterviewLayer.values)
      layer: (
        answered: given.values.where((a) => a.layer == layer.name).length,
        lines: kept.where((l) => given[l.answerId]!.layer == layer.name).length,
        ready: kept.where((l) => given[l.answerId]!.layer == layer.name && exportBlock(l) == null).length,
      ),
  };
}

/// Answers about target roles no longer in [targetKeys]: the role was
/// renamed or removed. They are kept and shown, never counted.
List<InterviewAnswerRow> orphanTargetAnswers(
  Iterable<InterviewAnswerRow> answers,
  Set<String> targetKeys,
) => [
  for (final a in answers)
    if (!a.deleted && a.status == 'answered' && a.answer.trim().isNotEmpty && _orphanTarget(a, targetKeys)) a,
];

/// An answer in the person's own words and the line they kept from it.
typedef BeforeAfter = ({
  String answerId,
  String questionId,
  String subjectLabel,
  String before,
  String after,
  EvidenceTag tag,
  bool ready,
});

/// Each kept line beside the answer it came from, newest first. Lines kept
/// word for word are left out: nothing changed.
List<BeforeAfter> beforeAfter(Iterable<InterviewAnswerRow> answers, Iterable<EvidenceLineRow> lines) {
  final byId = {
    for (final a in answers)
      if (!a.deleted) a.id: a,
  };
  final sorted = [
    for (final l in lines)
      if (!l.deleted) l,
  ]..sort((a, b) => b.created.compareTo(a.created));
  return [
    for (final l in sorted)
      if (byId[l.answerId] case final a?)
        if ([a.answer.trim(), ...followUpAnswers(a)].join(' ') case final before
            when before.isNotEmpty && before != l.body.trim())
          (
            answerId: a.id,
            questionId: a.questionId,
            subjectLabel: a.subjectLabel,
            before: before,
            after: l.body.trim(),
            tag: exportBlock(l) == null ? EvidenceTag.of(l.tag) : EvidenceTag.suggested,
            ready: exportBlock(l) == null,
          ),
  ];
}

/// The question an answer was given to, as asked: the library's wording
/// with the job or target filled in; for a question merged in from Confirm
/// your profile, its topic.
String askedQuestion(InterviewLibrary library, String questionId, String subjectLabel) {
  final q = library.byId(questionId);
  if (q == null) return subjectLabel;
  return q.question
      .replaceAll('{job}', subjectLabel.isEmpty ? 'your most recent job' : subjectLabel)
      .replaceAll('{target}', subjectLabel);
}

/// The week's work in the profile interview: answers first given, lines
/// kept, and lines ready for a CV, since [since] (yyyy-MM-dd). An answer
/// edited this week but first given before is not counted again.
typedef WeekSummary = ({int answered, int kept, int ready});

WeekSummary weekSummary(
  Iterable<InterviewAnswerRow> answers,
  Iterable<EvidenceLineRow> lines, {
  required String since,
}) {
  final kept = [
    for (final l in lines)
      if (!l.deleted && l.created.compareTo(since) >= 0) l,
  ];
  return (
    answered: answers
        .where((a) => !a.deleted && a.status == 'answered' && a.created.compareTo(since) >= 0)
        .length,
    kept: kept.length,
    ready: kept.where((l) => exportBlock(l) == null).length,
  );
}

/// The week as one line for Today, or null when nothing happened.
String? weekLine(WeekSummary w) {
  if (w.answered == 0 && w.kept == 0) return null;
  String n(int k, String one, String many) => '$k ${k == 1 ? one : many}';
  return [
    'This week in your profile interview: ${n(w.answered, 'answer', 'answers')}',
    if (w.kept > 0) ', ${n(w.kept, 'line', 'lines')} kept (${w.ready} ready for a CV)',
    '.',
  ].join();
}

// ---- On the book ----

/// The Future layer's records: the state of each learning gap (one synced
/// pref each, so two devices never overwrite each other's), the build
/// to-dos and the plan sent to Vidya.
extension InterviewFutureBook on CareerBook {
  static const vidyaGapPrefix = 'udyoga.interview.vidyaGap.';
  static String vidyaGapPref(String key) => '$vidyaGapPrefix$key';

  /// The states of the learning gaps in [keys] that the person has set.
  Future<Map<String, VidyaGapState>> vidyaGapStates(Iterable<String> keys) async {
    final out = <String, VidyaGapState>{};
    for (final k in keys.toSet()) {
      final v = await pref<Map<String, Object?>>(vidyaGapPref(k), const {});
      final s = VidyaGapState.values.where((x) => x.name == str(v['state'])).firstOrNull;
      if (s != null) out[k] = s;
    }
    return out;
  }

  /// Sets a learning gap's state. The role and criterion are kept with it,
  /// so an approval stays readable if the role is renamed or removed.
  Future<void> setVidyaGapState(
    String key,
    VidyaGapState state, {
    String target = '',
    String criterion = '',
    bool essential = false,
    DateTime? now,
  }) async {
    final old = await pref<Map<String, Object?>>(vidyaGapPref(key), const {});
    await setPref(vidyaGapPref(key), {
      ...old,
      'state': state.name,
      if (target.isNotEmpty) 'target': target,
      if (criterion.isNotEmpty) 'criterion': criterion,
      if (criterion.isNotEmpty) 'essential': essential,
      'changed': activityTime(now ?? DateTime.now()),
    });
  }

  /// Gaps approved earlier whose keys are not in [current]: kept, shown and
  /// sent until the person unticks them.
  Future<List<VidyaGap>> orphanVidyaGaps(Set<String> current) async {
    final rows = await db.select(db.prefs).get();
    return [
      for (final r in rows)
        if (!r.deleted && r.id.startsWith(vidyaGapPrefix))
          if (r.id.substring(vidyaGapPrefix.length) case final key when !current.contains(key))
            if (decodeObject(r.value) case final v
                when str(v['state']) == VidyaGapState.approved.name && str(v['criterion']).isNotEmpty)
              VidyaGap(
                key: key,
                target: str(v['target']),
                criterion: str(v['criterion']),
                essential: v['essential'] == true,
                state: VidyaGapState.approved,
                orphan: true,
              ),
    ];
  }

  /// Adds a to-do to build evidence for [c] at work, due on [due]. Pressing
  /// it again keeps the one to-do as it is; one the person deleted comes
  /// back under the same id, open again. Returns its id.
  Future<String> buildAtWork(
    InterviewTarget t,
    AdvertCriterion c, {
    required String today,
    required String due,
  }) async {
    final id = buildTodoId(t, c);
    final known = await (db.select(db.careerGrowth)..where((g) => g.id.equals(id))).getSingleOrNull();
    if (known != null && !known.deleted) return id;
    final title = 'Build evidence at work: ${c.text}';
    final notes = '${buildTip(t, c)} For ${t.label}, from the profile interview.';
    if (known == null) return saveTodo(id: id, title: title, notes: notes, due: due, today: today);
    await save(
      db.careerGrowth,
      known.copyWith(
        title: title,
        why: notes,
        target: Value(due),
        status: 'planned',
        progress: 0,
        done: const Value(null),
        added: today,
        deleted: false,
      ),
      id,
    );
    return id;
  }

  /// The learning gaps last sent to Vidya: when, and the plan as sent; null
  /// when none is there.
  Future<({String updated, String plan})?> vidyaGapsSent() async {
    final row = await (db.select(
      db.bridgeStudyPlans,
    )..where((p) => p.id.equals(interviewGapsPlanId))).getSingleOrNull();
    return row == null || row.deleted ? null : (updated: row.updated, plan: row.plan);
  }

  /// Sends the approved gaps in [gaps] to Vidya through sync, replacing what
  /// was sent before. Gaps not approved are never sent. With none approved,
  /// a plan sent before is taken back. Returns how many were sent.
  Future<int> sendGapsToVidya(List<VidyaGap> gaps, {required String now}) async {
    final approved = [
      for (final g in gaps)
        if (g.approved) g,
    ];
    if (approved.isEmpty) {
      // Taken back the way sync takes back a plan: emptied and marked deleted.
      final row = await (db.select(
        db.bridgeStudyPlans,
      )..where((p) => p.id.equals(interviewGapsPlanId))).getSingleOrNull();
      if (row != null && !row.deleted) {
        await save(
          db.bridgeStudyPlans,
          row.copyWith(plan: '{}', updated: now, deleted: true),
          interviewGapsPlanId,
        );
      }
      return 0;
    }
    await save(
      db.bridgeStudyPlans,
      BridgeStudyPlansCompanion.insert(
        id: interviewGapsPlanId,
        source: 'udyoga',
        plan: jsonEncode(interviewGapsVidyaPlan(approved)),
        updated: now,
        deleted: const Value(false),
      ),
      interviewGapsPlanId,
    );
    return approved.length;
  }
}
