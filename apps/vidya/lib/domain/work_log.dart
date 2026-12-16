/// Sachiva's work log in Vidya (Sachiva activity-log plan, step L8).
///
/// Sachiva, the admin app, keeps a log of what the learner finished at work
/// and shares it two ways, carrying the same message (brahma_core's
/// [WorkLog], version 1):
///
/// - a file, `sachiva-work-log.json`, that the learner picks once on this
///   device (Settings, "Sachiva's work log"); Vidya reads it again when the
///   app opens, comes back to the front or refreshes, and only when its
///   bytes changed (SHA-256);
/// - the synced row `bridge_work_log` ([WorkLog.rowId]), which Sachiva
///   writes and Vidya only reads.
///
/// The newer of the two is used: the later `asOf`, then the later time it
/// was written; on a tie the synced row.
///
/// From it, Vidya only **suggests** ("From your work"):
///
/// - **Gaps**: Sachiva's own gap, and any competency or KSF dimension with
///   no evidence in the last [gapDays] days of entries (work that did not
///   happen never counts), propose topics for an existing course that
///   matches it (through a framework standard with that id, a criterion
///   whose words match, or a course or topic title), else for a new course
///   "From my work".
/// - **Deepen**: the kinds of work done most this year (the top
///   [deepenTop] by year totals) propose deeper topics for a matching
///   course, else for "From my work".
///
/// Each suggestion says why, with the counts or the gap, and waits for a
/// tap: Add, Not now (put off for [snoozeDays] days) or Never. Nothing
/// changes a course by itself. What the learner chose is kept per
/// suggestion id as a synced pref ([suggestionKey]), so a suggestion is
/// never offered twice and a choice holds on every device.
///
/// The topic ideas come from a small bundled catalogue in Vidya's own
/// words (`assets/data/work_topics.json`, see [WorkTopicCatalogue]).
///
/// Entries also count as evidence on the framework self-assessment page
/// (framework.dart), next to Udyoga's stories. Sachiva's milestones are
/// shown read-only; they never become Vidya achievements.
///
/// Nothing here goes on the network: the file is local and the row comes
/// with Vidya's own sync.
library;

import 'dart:convert';
import 'dart:io';

import 'package:brahma_core/brahma_core.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:drift/drift.dart';

import '../db/database.dart';
import 'book.dart';
import 'framework.dart';
import 'readiness.dart' show skillMatches;

/// Device-local settings for the file route. They never sync: a path means
/// nothing on another device.
abstract final class WorkLogKeys {
  /// The picked `sachiva-work-log.json` on this device; '' or missing: none.
  static const path = 'vidya.worklog.path';

  /// The last file read on this device, as JSON: `sha` (SHA-256 of the
  /// bytes last seen), `modified` (the file's time, UTC), `text` (the last
  /// version Vidya could read) and `seenVersion` (a newer `v` it could not
  /// read, else 0).
  static const file = 'vidya.worklog.file';

  /// The last synced row Vidya could read, as JSON: `text` and `updated`.
  /// Used while the row holds a version this Vidya cannot read.
  static const synced = 'vidya.worklog.synced';
}

/// Where the work log in use came from.
enum WorkLogOrigin { none, file, sync }

/// The work log in use, and a newer version neither route could read.
typedef WorkLogNow = ({WorkLog log, WorkLogOrigin origin, String updated, int unreadVersion});

/// What reading the picked file did.
enum WorkLogFileRead {
  /// No file picked on this device.
  none,

  /// The same bytes as last time: not read again.
  unchanged,

  /// Read and kept.
  read,

  /// The picked file is not there (moved, or on another device).
  missing,

  /// A version this Vidya cannot read; the last readable one is kept.
  newerVersion,

  /// Not a work log; the last readable one is kept.
  unreadable,
}

/// A gap is a competency or KSF dimension with no evidence in this many days.
const gapDays = 90;

/// How long "Not now" puts a suggestion off.
const snoozeDays = 30;

/// How many kinds of frequent work are offered deeper topics.
const deepenTop = 3;

/// A kind of work counts as frequent with at least this many entries in the
/// year and a year total (or count) of at least [deepenMinTotal].
const deepenMinEntries = 2, deepenMinTotal = 5;

/// At most this many gap suggestions at once, so the list stays short.
const maxGapSuggestions = 4;

String _sha(List<int> bytes) => crypto.sha256.convert(bytes).toString();

Map<String, Object?> _object(String s) {
  if (s.isEmpty) return const {};
  try {
    final j = jsonDecode(s);
    return j is Map<String, Object?> ? j : const {};
  } on FormatException {
    return const {};
  }
}

String _s(Object? v) => v is String ? v : '';

// ---- the topic catalogue ----

/// One topic idea: a title and the minutes it may take.
typedef CatalogTopic = ({String title, int minutes});

/// What the catalogue knows about one activity type, competency or KSF
/// dimension: its name, words that find a matching course, and topics.
typedef CatalogEntry = ({String title, String did, List<String> keywords, List<CatalogTopic> topics});

/// Vidya's own topic ideas, by Sachiva activity type, by Udyoga competency
/// id and by NHS KSF dimension id (all compared with [normId]).
class WorkTopicCatalogue {
  const WorkTopicCatalogue({
    this.newCourse = defaultNewCourse,
    this.activities = const {},
    this.competencies = const {},
    this.ksf = const {},
  });

  /// The bundled file.
  static const asset = 'assets/data/work_topics.json';

  static const defaultNewCourse = 'From my work';

  /// The title of the course made when no course matches.
  final String newCourse;
  final Map<String, CatalogEntry> activities, competencies, ksf;

  /// Reads the catalogue; anything damaged reads as empty. Never throws.
  factory WorkTopicCatalogue.parse(String text) {
    final j = _object(text);
    Map<String, CatalogEntry> group(Object? v) {
      if (v is! Map) return const {};
      final out = <String, CatalogEntry>{};
      for (final MapEntry(:key, :value) in v.entries) {
        if (key is! String || value is! Map) continue;
        final topics = <CatalogTopic>[
          for (final t in value['topics'] is List ? value['topics'] as List : const [])
            if (t is Map && _s(t['title']).trim().isNotEmpty)
              (
                title: _s(t['title']).trim(),
                minutes: (t['minutes'] is num ? (t['minutes'] as num).round() : 30).clamp(5, 600),
              ),
        ];
        out[normId(key)] = (
          title: _s(value['title']).trim().isEmpty ? key : _s(value['title']).trim(),
          did: _s(value['did']).trim(),
          keywords: [
            for (final k in value['keywords'] is List ? value['keywords'] as List : const [])
              if (k is String && k.trim().isNotEmpty) k.trim(),
          ],
          topics: topics,
        );
      }
      return out;
    }

    final title = _s(j['newCourse']).trim();
    return WorkTopicCatalogue(
      newCourse: title.isEmpty ? defaultNewCourse : title,
      activities: group(j['activities']),
      competencies: group(j['competencies']),
      ksf: group(j['ksf']),
    );
  }

  /// The entry for a tag: `competency` or `ksf` and its id.
  CatalogEntry? tag(String kind, String id) => (kind == 'ksf' ? ksf : competencies)[normId(id)];

  CatalogEntry? activity(String id) => activities[normId(id)];
}

// ---- suggestions ----

enum SuggestionKind { gap, deepen }

/// One "From your work" suggestion. [id] is stable (`gap:competency:<id>`,
/// `gap:ksf:<id>` or `deepen:<activity>`), so a choice on it holds.
/// [courseId] is the existing course it proposes; null proposes a new
/// course called [courseTitle].
class WorkSuggestion {
  const WorkSuggestion({
    required this.id,
    required this.kind,
    required this.title,
    required this.why,
    required this.topics,
    required this.courseId,
    required this.courseTitle,
    this.matchedBy = '',
  });
  final String id;
  final SuggestionKind kind;

  /// What it is about ("Accuracy and attention to detail").
  final String title;

  /// Why, with the counts or the gap.
  final String why;

  /// The topics it adds (only those the course does not have yet).
  final List<CatalogTopic> topics;
  final String? courseId;
  final String courseTitle;

  /// How the course was found ("framework standard", "criterion",
  /// "course title", "topic title"), '' for a new course.
  final String matchedBy;

  bool get newCourse => courseId == null;
}

/// What the learner chose for a suggestion.
enum SuggestionChoice { added, snoozed, never }

typedef SuggestionState = ({SuggestionChoice choice, String day, String until});

/// The synced pref holding the learner's choice on suggestion [id].
String suggestionKey(String id) => 'vidya.worklog.suggestion.$id';

SuggestionState? _state(String value) {
  final j = _object(value);
  final choice = SuggestionChoice.values.where((c) => c.name == j['choice']).firstOrNull;
  if (choice == null) return null;
  return (choice: choice, day: _s(j['day']), until: _s(j['until']));
}

/// Whether a suggestion with this [state] is hidden on [today]: added or
/// never for good, put off until its day.
bool suggestionHidden(SuggestionState? state, String today) => switch (state?.choice) {
  null => false,
  SuggestionChoice.added || SuggestionChoice.never => true,
  SuggestionChoice.snoozed => state!.until.isEmpty || today.compareTo(state.until) < 0,
};

/// "42", "2.5", "1,234".
String countText(double n) {
  if (n != n.roundToDouble()) return n.toStringAsFixed(1);
  final digits = n.round().abs().toString();
  final out = StringBuffer(n < 0 ? '-' : '');
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) out.write(',');
    out.write(digits[i]);
  }
  return out.toString();
}

/// The day the log's "last 90 days" end on: its `asOf`, else [today].
String _refDay(WorkLog log, String today) => isValidIsoDate(log.asOf) ? log.asOf : today;

/// The competency and KSF ids evidenced (by work that happened) on or
/// after [from], in [normId] form.
Set<String> evidencedSince(WorkLog log, String from, {String? until}) => {
  for (final e in log.entries)
    if (!e.negated && e.day.compareTo(from) >= 0 && (until == null || e.day.compareTo(until) <= 0))
      for (final t in [...e.competencies, ...e.ksf]) normId(t),
};

/// A course that may take new topics.
bool _live(Course c) => !c.deleted && c.status != 'done' && c.status != 'dropped';

/// The rows a suggestion looks at to find its course.
typedef CourseIndex = ({
  List<Course> courses,
  List<Topic> topics,
  List<Criterion> criteria,

  /// Each program's framework, by program id.
  Map<String, Framework> frameworks,
});

/// The first live course matching a tag ([kind] `competency` or `ksf`,
/// [id]) or, for [kind] `activity`, a kind of work. In order: a framework
/// standard with that id (its topics, then the topics working towards its
/// criteria); a criterion whose words match the entry's keywords (the
/// topics working towards it); a course title; a topic title.
({Course course, String by})? matchCourse(CourseIndex ix, String kind, String id, CatalogEntry? entry) {
  final live = {
    for (final c in ix.courses)
      if (_live(c)) c.id: c,
  };
  final topics = [
    for (final t in ix.topics)
      if (!t.deleted && live.containsKey(t.courseId)) t,
  ];
  final programOf = {for (final c in live.values) c.id: c.programId};
  List<String> refsOf(Topic t) => [
    for (final r in t.criteria.split(','))
      if (r.trim().isNotEmpty) r.trim(),
  ];

  if (kind != 'activity') {
    for (final MapEntry(key: pid, value: f) in ix.frameworks.entries) {
      for (final s in f.standards) {
        if (normId(s.id) != normId(id)) continue;
        for (final name in s.topics) {
          final k = name.trim().toLowerCase();
          final t = topics
              .where((t) => programOf[t.courseId] == pid && (t.title.toLowerCase() == k || t.id == name))
              .firstOrNull;
          if (t != null) return (course: live[t.courseId]!, by: 'framework standard');
        }
        for (final ref in s.criteria) {
          final t = topics.where((t) => programOf[t.courseId] == pid && refsOf(t).contains(ref)).firstOrNull;
          if (t != null) return (course: live[t.courseId]!, by: 'framework standard');
        }
      }
    }
  }
  final words = [...?entry?.keywords, if (entry != null && kind != 'activity') entry.title];
  if (words.isEmpty) return null;
  bool hit(String text) => words.any((w) => skillMatches(w, text));
  for (final c in ix.criteria) {
    if (c.deleted || !hit(c.body)) continue;
    final t = topics
        .where((t) => programOf[t.courseId] == c.programId && refsOf(t).contains(c.ref))
        .firstOrNull;
    if (t != null) return (course: live[t.courseId]!, by: 'criterion');
  }
  for (final c in live.values) {
    if (hit(c.title)) return (course: c, by: 'course title');
  }
  for (final t in topics) {
    if (hit(t.title)) return (course: live[t.courseId]!, by: 'topic title');
  }
  return null;
}

/// The topics of [topics] that [courseId] does not have yet (by title).
List<CatalogTopic> _newTopics(List<CatalogTopic> topics, String? courseId, List<Topic> all) {
  final have = {
    for (final t in all)
      if (!t.deleted && t.courseId == courseId) t.title.trim().toLowerCase(),
  };
  final seen = <String>{};
  return [
    for (final t in topics)
      if (!have.contains(t.title.toLowerCase()) && seen.add(t.title.toLowerCase())) t,
  ];
}

/// Every suggestion the log gives today, before the learner's choices are
/// applied: gaps first, then frequent work. Pure: reads nothing, writes
/// nothing.
List<WorkSuggestion> workSuggestions(
  WorkLog log,
  WorkTopicCatalogue cat,
  CourseIndex ix, {
  required String today,
}) {
  if (!log.readable || log.isEmpty) return const [];
  final ref = _refDay(log, today);
  final from = addDays(ref, -gapDays);
  final recent = evidencedSince(log, from, until: ref);
  final out = <WorkSuggestion>[];
  final seen = <String>{};
  final fromMine = ix.courses
      .where((c) => _live(c) && c.title.trim().toLowerCase() == cat.newCourse.toLowerCase())
      .firstOrNull;

  WorkSuggestion? make(
    String id,
    SuggestionKind kind,
    String title,
    String why,
    List<CatalogTopic> topics,
    ({Course course, String by})? match,
  ) {
    final course = match?.course ?? fromMine;
    final fresh = _newTopics(topics, course?.id, ix.topics);
    if (fresh.isEmpty) return null;
    return WorkSuggestion(
      id: id,
      kind: kind,
      title: title,
      why: why,
      topics: fresh,
      courseId: course?.id,
      courseTitle: course?.title ?? cat.newCourse,
      matchedBy: match?.by ?? '',
    );
  }

  // Gaps: Sachiva's own first, then tags last seen before the window, then
  // framework standards named by a competency or KSF id with no evidence.
  final gaps = <({String kind, String id, String why})>[];
  if (log.gap case final g?) {
    final (kind, id) = g.competency != null
        ? ('competency', g.competency!)
        : g.ksf != null
        ? ('ksf', g.ksf!)
        : (g.id.startsWith('ksf:') ? 'ksf' : 'competency', g.id.substring(g.id.indexOf(':') + 1));
    if (!recent.contains(normId(id))) {
      final name = cat.tag(kind, id)?.title ?? id;
      gaps.add((
        kind: kind,
        id: id,
        why: g.since == null || !isValidIsoDate(g.since!)
            ? 'Nothing in your work log shows $name yet.'
            : 'Your work log has nothing for $name since ${niceDate(g.since!)}.',
      ));
    }
  }
  final lastSeen = <String, ({String kind, String id, String day})>{};
  for (final e in log.entries) {
    if (e.negated || e.day.compareTo(from) >= 0) continue;
    for (final (kind, ids) in [('competency', e.competencies), ('ksf', e.ksf)]) {
      for (final id in ids) {
        final k = '$kind:${normId(id)}';
        if (recent.contains(normId(id))) continue;
        final had = lastSeen[k];
        if (had == null || e.day.compareTo(had.day) > 0) lastSeen[k] = (kind: kind, id: id, day: e.day);
      }
    }
  }
  for (final l in lastSeen.values.toList()..sort((a, b) => a.day.compareTo(b.day))) {
    final name = cat.tag(l.kind, l.id)?.title ?? l.id;
    gaps.add((
      kind: l.kind,
      id: l.id,
      why: 'You last logged work showing $name on ${niceDate(l.day)}: nothing in the last $gapDays days.',
    ));
  }
  for (final f in ix.frameworks.values) {
    for (final s in f.standards) {
      final kind = cat.competencies.containsKey(normId(s.id))
          ? 'competency'
          : cat.ksf.containsKey(normId(s.id))
          ? 'ksf'
          : null;
      if (kind == null || recent.contains(normId(s.id))) continue;
      gaps.add((
        kind: kind,
        id: s.id,
        why: '${f.name} lists ${s.title}; your work log shows none in the last $gapDays days.',
      ));
    }
  }
  var gapCount = 0;
  for (final g in gaps) {
    if (gapCount >= maxGapSuggestions) break;
    final id = 'gap:${g.kind}:${normId(g.id)}';
    if (!seen.add(id)) continue;
    final entry = cat.tag(g.kind, g.id);
    if (entry == null || entry.topics.isEmpty) continue;
    final s = make(
      id,
      SuggestionKind.gap,
      entry.title,
      g.why,
      entry.topics,
      matchCourse(ix, g.kind, g.id, entry),
    );
    if (s != null) {
      out.add(s);
      gapCount++;
    }
  }

  // Deepen: this year's biggest totals, one suggestion per kind of work.
  final year = ref.substring(0, 4);
  final totals =
      [
        for (final c in log.counts)
          if (c.period == 'year' &&
              c.key == year &&
              c.unit != '%' &&
              c.counted + c.times >= deepenMinEntries &&
              (c.amount > 0 ? c.amount : c.times.toDouble()) >= deepenMinTotal)
            c,
      ]..sort((a, b) {
        final x = a.amount > 0 ? a.amount : a.times.toDouble();
        final y = b.amount > 0 ? b.amount : b.times.toDouble();
        return y.compareTo(x);
      });
  final done = <String>{};
  for (final c in totals) {
    if (done.length >= deepenTop) break;
    if (!done.add(normId(c.activity))) continue;
    final entry = cat.activity(c.activity);
    if (entry == null || entry.topics.isEmpty) continue;
    final id = 'deepen:${normId(c.activity)}';
    if (!seen.add(id)) continue;
    final did = entry.did.isEmpty ? 'logged' : entry.did;
    // "this year" while it is; an older log says which year.
    final when = today.startsWith(year) ? 'this year' : 'in $year';
    final why = c.amount > 0 && c.unit != null
        ? (c.unit == '£'
              ? 'You $did £${countText(c.amount)} $when.'
              : 'You $did ${countText(c.amount)} ${c.unit} $when.')
        : 'You logged ${entry.title.toLowerCase()} ${c.amount > 0 ? countText(c.amount) : c.times} times $when.';
    final s = make(
      id,
      SuggestionKind.deepen,
      entry.title,
      why,
      entry.topics.take(3).toList(),
      matchCourse(ix, 'activity', c.activity, entry),
    );
    if (s != null) out.add(s);
  }
  return out;
}

/// Sachiva's milestones worth showing, newest first: the highest step for
/// each kind of work, the latest best month and month above the usual
/// range, and every competency evidenced together. "First time" ones are
/// left out. Shown read-only; never Vidya achievements.
List<WorkLogAchievement> topMilestones(WorkLog log, {int limit = 5}) {
  final best = <String, WorkLogAchievement>{};
  for (final a in log.achievements) {
    final key = switch (a.kind) {
      'amount' => 'amount:${a.activity}:${a.unit}',
      'times' => 'times:${a.activity}',
      'bestMonth' => 'best:${a.activity}:${a.unit}',
      'aboveLimit' => 'spc:${a.activity}:${a.unit}',
      'allCompetencies' => 'all',
      _ => null,
    };
    if (key == null) continue;
    final had = best[key];
    final step = a.kind == 'amount' || a.kind == 'times';
    if (had == null || (step ? (a.threshold ?? 0) > (had.threshold ?? 0) : a.day.compareTo(had.day) > 0)) {
      best[key] = a;
    }
  }
  return (best.values.toList()..sort((a, b) => b.day.compareTo(a.day))).take(limit).toList();
}

// ---- framework evidence ----

/// The work-log entries that evidence a framework standard: work that
/// happened whose competency or KSF ids name the standard's id (compared
/// with [normId]), newest first. Negated entries never count.
List<WorkLogEntry> workEvidenceFor(FrameworkStandard s, List<WorkLogEntry> entries) {
  final id = normId(s.id);
  return [
    for (final e in entries.reversed)
      if (!e.negated && [...e.competencies, ...e.ksf].any((t) => normId(t) == id)) e,
  ];
}

// ---- reads and writes ----

/// What "Add" did: the course the topics went to and how many were added.
typedef SuggestionAdded = ({String courseId, int topics, bool newCourse});

extension WorkLogLink on LearningBook {
  /// The picked file on this device, or null.
  Future<String?> workLogPath() async {
    final p = await db.localSetting(WorkLogKeys.path) ?? '';
    return p.isEmpty ? null : p;
  }

  /// Picks the file (null forgets it, and what was read from it).
  Future<void> setWorkLogPath(String? path) async {
    await db.setLocalSetting(WorkLogKeys.path, path ?? '');
    await db.setLocalSetting(WorkLogKeys.file, '');
  }

  /// Reads the picked file when its bytes changed since last time.
  Future<WorkLogFileRead> readWorkLogFile() async {
    final path = await workLogPath();
    if (path == null) return WorkLogFileRead.none;
    final file = File(path);
    List<int> bytes;
    DateTime modified;
    try {
      bytes = await file.readAsBytes();
      modified = (await file.lastModified()).toUtc();
    } on FileSystemException {
      return WorkLogFileRead.missing;
    }
    final sha = _sha(bytes);
    final stored = _object(await db.localSetting(WorkLogKeys.file) ?? '');
    if (_s(stored['sha']) == sha) return WorkLogFileRead.unchanged;
    final text = utf8.decode(bytes, allowMalformed: true);
    final log = WorkLog.parse(text);
    if (!log.readable) {
      // Keep the last version Vidya could read; remember these bytes so
      // they are not read again until the file changes.
      await db.setLocalSetting(
        WorkLogKeys.file,
        jsonEncode({...stored, 'sha': sha, 'seenVersion': log.version > WorkLog.current ? log.version : 0}),
      );
      return log.version > WorkLog.current ? WorkLogFileRead.newerVersion : WorkLogFileRead.unreadable;
    }
    await db.setLocalSetting(
      WorkLogKeys.file,
      jsonEncode({'sha': sha, 'modified': modified.toIso8601String(), 'text': text, 'seenVersion': 0}),
    );
    return WorkLogFileRead.read;
  }

  /// The work log in use: the newer of the synced row and the last file
  /// read on this device. "Newer" is the later `asOf`, then the later time
  /// it was written; on a tie the synced row wins.
  Future<WorkLogNow> currentWorkLog() async {
    final row = await (db.select(
      db.bridgeWorkLog,
    )..where((r) => r.id.equals(WorkLog.rowId) & r.deleted.not())).getSingleOrNull();
    final rowLog = row == null ? const WorkLog() : WorkLog.parse(row.log);
    // Keep the last row Vidya could read, so a newer Sachiva's row does not
    // take the log away; it is used until this Vidya can read the new one.
    var synced = rowLog;
    var syncedAt = row?.updated ?? '';
    if (row != null && rowLog.readable) {
      final kept = _object(await db.localSetting(WorkLogKeys.synced) ?? '');
      if (_s(kept['text']) != row.log || _s(kept['updated']) != row.updated) {
        await db.setLocalSetting(WorkLogKeys.synced, jsonEncode({'text': row.log, 'updated': row.updated}));
      }
    } else if (row != null) {
      final kept = _object(await db.localSetting(WorkLogKeys.synced) ?? '');
      final text = _s(kept['text']);
      if (text.isNotEmpty) {
        synced = WorkLog.parse(text);
        syncedAt = _s(kept['updated']);
      }
    }
    final stored = _object(await db.localSetting(WorkLogKeys.file) ?? '');
    final fileText = _s(stored['text']);
    final fromFile = fileText.isEmpty ? const WorkLog() : WorkLog.parse(fileText);
    final seen = stored['seenVersion'];
    final unread = [
      if (row != null && rowLog.version > WorkLog.current) rowLog.version,
      seen is int ? seen : 0,
    ].fold(0, (a, b) => a > b ? a : b);

    final useSync =
        synced.readable &&
        (!fromFile.readable ||
            _newerOrSame(
              (asOf: synced.asOf, at: syncedAt),
              (asOf: fromFile.asOf, at: _s(stored['modified'])),
            ));
    if (useSync) {
      return (log: synced, origin: WorkLogOrigin.sync, updated: syncedAt, unreadVersion: unread);
    }
    if (fromFile.readable) {
      return (
        log: fromFile,
        origin: WorkLogOrigin.file,
        updated: _s(stored['modified']),
        unreadVersion: unread,
      );
    }
    return (log: const WorkLog(), origin: WorkLogOrigin.none, updated: '', unreadVersion: unread);
  }

  static bool _newerOrSame(({String asOf, String at}) a, ({String asOf, String at}) b) {
    final byDay = a.asOf.compareTo(b.asOf);
    if (byDay != 0) return byDay > 0;
    final x = DateTime.tryParse(a.at), y = DateTime.tryParse(b.at);
    if (x == null || y == null) return true;
    return !x.isBefore(y);
  }

  /// Reads the file if it changed, then gives the log in use. Run when the
  /// app opens, comes back to the front, after syncs and when asked.
  Future<({WorkLogFileRead file, WorkLogNow now})> refreshWorkLog() async {
    final file = await readWorkLogFile();
    return (file: file, now: await currentWorkLog());
  }

  /// The courses, topics, criteria and frameworks a suggestion matches on.
  Future<CourseIndex> courseIndex() async {
    final programs = await (db.select(db.learnPrograms)..where((p) => p.deleted.not())).get();
    final frameworks = <String, Framework>{};
    for (final p in programs) {
      if (await framework(p.id) case final f?) frameworks[p.id] = f;
    }
    return (
      courses:
          await (db.select(db.learnCourses)
                ..where((c) => c.deleted.not())
                ..orderBy([(c) => OrderingTerm.asc(c.added), (c) => OrderingTerm.asc(c.id)]))
              .get(),
      topics:
          await (db.select(db.learnTopics)
                ..where((t) => t.deleted.not())
                ..orderBy([(t) => OrderingTerm.asc(t.ord), (t) => OrderingTerm.asc(t.id)]))
              .get(),
      criteria:
          await (db.select(db.learnCriteria)
                ..where((c) => c.deleted.not())
                ..orderBy([(c) => OrderingTerm.asc(c.ord)]))
              .get(),
      frameworks: frameworks,
    );
  }

  /// Every choice the learner made on a suggestion, by suggestion id.
  Future<Map<String, SuggestionState>> suggestionStates() async {
    final prefix = suggestionKey('');
    final rows = await (db.select(db.prefs)..where((p) => p.deleted.not() & p.id.like('$prefix%'))).get();
    final out = <String, SuggestionState>{};
    for (final r in rows) {
      final s = _state(r.value);
      if (s != null) out[r.id.substring(prefix.length)] = s;
    }
    return out;
  }

  /// The suggestions to show on [today]: those the learner has not added,
  /// dismissed or put off.
  Future<List<WorkSuggestion>> openSuggestions(
    WorkLog log,
    WorkTopicCatalogue cat, {
    required String today,
  }) async {
    final states = await suggestionStates();
    return [
      for (final s in workSuggestions(log, cat, await courseIndex(), today: today))
        if (!suggestionHidden(states[s.id], today)) s,
    ];
  }

  Future<void> _choose(String id, SuggestionChoice choice, {required String today, String until = ''}) {
    final key = suggestionKey(id);
    return save(
      db.prefs,
      PrefsCompanion.insert(
        id: key,
        value: jsonEncode({'choice': choice.name, 'day': today, if (until.isNotEmpty) 'until': until}),
        deleted: const Value(false),
      ),
      key,
    );
  }

  /// "Not now": hidden for [snoozeDays] days.
  Future<void> snoozeSuggestion(String id, {required String today}) =>
      _choose(id, SuggestionChoice.snoozed, today: today, until: addDays(today, snoozeDays));

  /// "Never": hidden for good.
  Future<void> neverSuggestion(String id, {required String today}) =>
      _choose(id, SuggestionChoice.never, today: today);

  /// "Add": the suggestion's topics go to [courseId] (the learner's pick),
  /// else to the course it proposed, else to a new course named
  /// [WorkSuggestion.courseTitle] (or the live one of that name). Topics
  /// the course already has are skipped. The suggestion is then done.
  Future<SuggestionAdded> addSuggestion(WorkSuggestion s, {String? courseId, required String today}) =>
      db.transaction(() async {
        var target = courseId ?? s.courseId;
        var made = false;
        if (target == null) {
          final key = s.courseTitle.trim().toLowerCase();
          final have = (await (db.select(db.learnCourses)..where((c) => c.deleted.not())).get())
              .where((c) => _live(c) && c.title.trim().toLowerCase() == key)
              .firstOrNull;
          if (have != null) {
            target = have.id;
          } else {
            target = await addCourse(s.courseTitle, today: today, kind: 'practice');
            made = true;
          }
        }
        final topics = await (db.select(
          db.learnTopics,
        )..where((t) => t.courseId.equals(target!) & t.deleted.not())).get();
        var n = 0;
        for (final t in _newTopics(s.topics, target, topics)) {
          await addTopic(target, t.title, minutes: t.minutes);
          n++;
        }
        await _choose(s.id, SuggestionChoice.added, today: today);
        return (courseId: target, topics: n, newCourse: made);
      });
}
