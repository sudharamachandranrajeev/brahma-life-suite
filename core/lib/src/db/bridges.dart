import 'dart:convert';

import 'package:drift/drift.dart';

// Tables two Brahma apps share, so one learns what the other knows as soon
// as both sync with the same account. Each app declares the ones it uses,
// with exactly these class names, and lists their SQL names in its
// `syncedTables`:
//
//   @DataClassName('StudyPlan')
//   class BridgeStudyPlans extends Table with SyncedRow, StudyPlanColumns {}
//   @DataClassName('StudyProgressRow')
//   class BridgeStudyProgress extends Table with SyncedRow, StudyProgressColumns {}
//   @DataClassName('WorkLogRow')
//   class BridgeWorkLog extends Table with SyncedRow, WorkLogColumns {}
//
// One app writes each table; the other only reads it. A row is the whole
// message, as JSON, so an older app that does not know a field ignores it,
// and an app without the table ignores the rows. With no sync server the
// apps still swap the same content as files.

/// `bridge_study_plans`: a study plan one app (Udyoga) sends to the learning
/// app (Vidya). Re-sending the same plan keeps its id and replaces it.
mixin StudyPlanColumns on Table {
  /// The app that wrote it, as its identity id (`udyoga`).
  TextColumn get source => text()();

  /// The plan, as "vidya-curriculum" JSON (version 1).
  TextColumn get plan => text()();

  /// When it was last sent (UTC, ISO 8601). Tells the reader it changed.
  TextColumn get updated => text()();
}

/// `bridge_study_progress`: what the learning app reports back for a plan.
/// Its id is the plan's id.
mixin StudyProgressColumns on Table {
  /// The `updated` of the plan version added to the learning app; empty
  /// until it is added.
  TextColumn get planUpdated => text().withDefault(const Constant(''))();

  /// [StudyProgress] as JSON.
  TextColumn get progress => text().withDefault(const Constant('{}'))();

  /// When the progress last changed (UTC, ISO 8601).
  TextColumn get updated => text()();
}

/// One finished course, certificate or degree.
typedef FinishedLearning = ({String title, String kind, String provider, String finished});

/// A skill and how well it is held, 0 (not rated) to 5 (expert).
typedef RatedSkill = ({String name, String category, int level});

/// What the learner finished and can do, the content of a progress row.
class StudyProgress {
  const StudyProgress({this.learning = const [], this.skills = const []});

  final List<FinishedLearning> learning;
  final List<RatedSkill> skills;

  /// Reads what any version wrote; a damaged or missing field reads as empty.
  factory StudyProgress.parse(String text) {
    Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException {
      return const StudyProgress();
    }
    if (json is! Map) return const StudyProgress();
    String s(Object? v) => v is String ? v : '';
    List<Map<Object?, Object?>> maps(Object? v) => [if (v is List) ...v.whereType<Map<Object?, Object?>>()];
    return StudyProgress(
      learning: [
        for (final m in maps(json['learning']))
          if (s(m['title']).isNotEmpty)
            (
              title: s(m['title']),
              kind: s(m['kind']),
              provider: s(m['provider']),
              finished: s(m['finished']),
            ),
      ],
      skills: [
        for (final m in maps(json['skills']))
          if (s(m['name']).isNotEmpty)
            (
              name: s(m['name']),
              category: s(m['category']),
              level: m['level'] is int ? m['level']! as int : 0,
            ),
      ],
    );
  }

  /// Stable text for the row: the same progress always gives the same text,
  /// so the writer can skip a write that changes nothing.
  String encode() => jsonEncode({
    'learning': [
      for (final l in learning)
        {'title': l.title, 'kind': l.kind, 'provider': l.provider, 'finished': l.finished},
    ],
    'skills': [
      for (final k in skills) {'name': k.name, 'category': k.category, 'level': k.level},
    ],
  });
}

/// `bridge_work_log`: the work log the admin app (Sachiva) shares with the
/// career app (Udyoga) and the learning app (Vidya). One row, id
/// [WorkLog.rowId]. Sachiva writes it; the others only read it. The same
/// message also travels as a file, `sachiva-work-log.json`.
mixin WorkLogColumns on Table {
  /// The app that wrote it, as its identity id (`sachiva`).
  TextColumn get source => text()();

  /// The log, as work-log JSON (version 1), already pseudonymised and masked.
  TextColumn get log => text()();

  /// When it was last written (UTC, ISO 8601). Tells the reader it changed.
  TextColumn get updated => text()();
}

/// One thing done at work, as Sachiva read it. Numbers may be null.
/// `negated` means the work did not happen, so it is not evidence.
typedef WorkLogEntry = ({
  String id,
  String day,
  String text,
  String activity,
  String verb,
  String object,
  double? quantity,
  double? ofTotal,
  String? unit,
  String? outcome,
  String polarity,
  String? scope,
  String? scopeLevel,
  List<String> competencies,
  List<String> ksf,
  bool negated,
  String? sourceKind,
});

/// A total for one kind of work in a month (`2026-11`) or year (`2026`):
/// `amount` adds up the numbers given, `counted` is how many gave one and
/// `times` how many did not.
typedef WorkLogCount = ({
  String period,
  String key,
  String activity,
  String? unit,
  double amount,
  int counted,
  int times,
});

/// A milestone reached, with the entry that reached it.
typedef WorkLogAchievement = ({
  String id,
  String kind,
  String title,
  String? activity,
  String? unit,
  String? competency,
  String? month,
  double? threshold,
  String day,
  String? entryId,
  String entryText,
});

/// The one current gap: a competency or KSF dimension with no recent
/// evidence. `since` is null when there never was any.
typedef WorkLogGap = ({String id, String? competency, String? ksf, String? since, String text});

/// One sentence of a story, with where it came from (`entry`, `record`,
/// `you` or `ai`). `we` keeps "we": only the user can say what they did.
typedef WorkLogSentence = ({String text, String? entryId, String from, bool we});

/// What a story still needs, asked of the user, never invented.
typedef WorkLogQuestion = ({String id, String part, String? entryId, String text});

/// An interview story draft (situation, task, action, result).
typedef WorkLogStory = ({
  String id,
  String title,
  List<String> entryIds,
  List<WorkLogSentence> situation,
  List<WorkLogSentence> task,
  List<WorkLogSentence> action,
  List<WorkLogSentence> result,
  bool confirmed,
  List<String> competencies,
  List<String> ksf,
  List<WorkLogQuestion> questions,
});

/// The user's NHS band and the one they are aiming for.
typedef WorkLogProfile = ({String myBand, String aimingFor});

/// The content of a work-log row or file, read as far as it can be.
class WorkLog {
  const WorkLog({
    this.version = 0,
    this.source = '',
    this.asOf = '',
    this.from = '',
    this.to = '',
    this.entries = const [],
    this.counts = const [],
    this.achievements = const [],
    this.gap,
    this.stories = const [],
    this.profile,
  });

  /// The id of the one row in `bridge_work_log`.
  static const rowId = 'sachiva.worklog';

  /// The message version this reader understands.
  static const current = 1;

  /// The file name of the file route.
  static const fileName = 'sachiva-work-log.json';

  /// The `v` the message gave, kept even when it could not be read, so the
  /// app can say "update to read this"; 0 when there was none.
  final int version;
  final String source;

  /// The day it was built for (`YYYY-MM-DD`).
  final String asOf;

  /// The window it covers, both ends included.
  final String from;
  final String to;

  /// Oldest first.
  final List<WorkLogEntry> entries;

  /// Months, then years; oldest first.
  final List<WorkLogCount> counts;
  final List<WorkLogAchievement> achievements;
  final WorkLogGap? gap;
  final List<WorkLogStory> stories;
  final WorkLogProfile? profile;

  /// Whether the message was a version this reader understands.
  bool get readable => version == current;

  /// Nothing to show: no entries, totals, milestones, gap or stories.
  bool get isEmpty =>
      entries.isEmpty && counts.isEmpty && achievements.isEmpty && gap == null && stories.isEmpty;

  /// Reads any message; a damaged or missing field reads as empty, unknown
  /// fields are ignored, and a version other than [current] reads as empty
  /// with its [version] kept. Never throws.
  factory WorkLog.parse(String text) {
    Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException {
      return const WorkLog();
    }
    if (json is! Map) return const WorkLog();
    final raw = json['v'];
    final version = raw is int ? raw : (raw is double && raw == raw.roundToDouble() ? raw.toInt() : 0);
    if (version != current) return WorkLog(version: version);

    String s(Object? v) => v is String ? v : '';
    String? ns(Object? v) => v is String ? v : null;
    double? n(Object? v) => v is num && v.isFinite ? v.toDouble() : null;
    int i(Object? v) => v is int ? v : (v is double && v.isFinite ? v.toInt() : 0);
    bool b(Object? v) => v == true;
    List<String> strings(Object? v) => [if (v is List) ...v.whereType<String>()];
    List<Map<Object?, Object?>> maps(Object? v) => [if (v is List) ...v.whereType<Map<Object?, Object?>>()];
    Map<Object?, Object?> map(Object? v) => v is Map<Object?, Object?> ? v : const {};

    List<WorkLogSentence> sentences(Object? v) => [
      for (final m in maps(v))
        if (s(m['text']).isNotEmpty)
          (text: s(m['text']), entryId: ns(m['entryId']), from: s(m['from']), we: b(m['we'])),
    ];

    final window = map(json['window']);
    final gap = map(json['gap']);
    final profile = map(json['profile']);
    return WorkLog(
      version: version,
      source: s(json['source']),
      asOf: s(json['asOf']),
      from: s(window['from']),
      to: s(window['to']),
      entries: [
        for (final m in maps(json['entries']))
          if (s(m['id']).isNotEmpty)
            (
              id: s(m['id']),
              day: s(m['day']),
              text: s(m['text']),
              activity: s(m['activity']),
              verb: s(m['verb']),
              object: s(m['object']),
              quantity: n(m['quantity']),
              ofTotal: n(m['ofTotal']),
              unit: ns(m['unit']),
              outcome: ns(m['outcome']),
              polarity: s(m['polarity']),
              scope: ns(m['scope']),
              scopeLevel: ns(m['scopeLevel']),
              competencies: strings(m['competencies']),
              ksf: strings(m['ksf']),
              negated: b(m['negated']),
              sourceKind: ns(m['sourceKind']),
            ),
      ],
      counts: [
        for (final m in maps(json['counts']))
          if (s(m['key']).isNotEmpty && s(m['activity']).isNotEmpty)
            (
              period: s(m['period']),
              key: s(m['key']),
              activity: s(m['activity']),
              unit: ns(m['unit']),
              amount: n(m['amount']) ?? 0,
              counted: i(m['counted']),
              times: i(m['times']),
            ),
      ],
      achievements: [
        for (final m in maps(json['achievements']))
          if (s(m['id']).isNotEmpty && s(m['title']).isNotEmpty)
            (
              id: s(m['id']),
              kind: s(m['kind']),
              title: s(m['title']),
              activity: ns(m['activity']),
              unit: ns(m['unit']),
              competency: ns(m['competency']),
              month: ns(m['month']),
              threshold: n(m['threshold']),
              day: s(m['day']),
              entryId: ns(m['entryId']),
              entryText: s(m['entryText']),
            ),
      ],
      gap: s(gap['id']).isEmpty || s(gap['text']).isEmpty
          ? null
          : (
              id: s(gap['id']),
              competency: ns(gap['competency']),
              ksf: ns(gap['ksf']),
              since: ns(gap['since']),
              text: s(gap['text']),
            ),
      stories: [
        for (final m in maps(json['stories']))
          if (s(m['id']).isNotEmpty)
            (
              id: s(m['id']),
              title: s(m['title']),
              entryIds: strings(m['entryIds']),
              situation: sentences(m['situation']),
              task: sentences(m['task']),
              action: sentences(m['action']),
              result: sentences(m['result']),
              confirmed: b(m['confirmed']),
              competencies: strings(m['competencies']),
              ksf: strings(m['ksf']),
              questions: [
                for (final q in maps(m['questions']))
                  if (s(q['text']).isNotEmpty)
                    (id: s(q['id']), part: s(q['part']), entryId: ns(q['entryId']), text: s(q['text'])),
              ],
            ),
      ],
      profile: s(profile['myBand']).isEmpty && s(profile['aimingFor']).isEmpty
          ? null
          : (myBand: s(profile['myBand']), aimingFor: s(profile['aimingFor'])),
    );
  }

  /// The entries logged on [day] (`YYYY-MM-DD`), oldest first.
  List<WorkLogEntry> entriesOn(String day) => [
    for (final e in entries)
      if (e.day == day) e,
  ];
}
