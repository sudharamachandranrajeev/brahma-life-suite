/// Sachiva's work log in Udyoga (Sachiva activity-log plan, step L7).
///
/// Sachiva, the admin app, keeps a log of what the candidate finished at
/// work and shares it two ways, carrying the same message (brahma_core's
/// [WorkLog], version 1):
///
/// - a file, `sachiva-work-log.json`, that the candidate picks once on this
///   device; Udyoga reads it again at start and at each refresh when its
///   content changed;
/// - the synced row `bridge_work_log` ([WorkLog.rowId]), which Sachiva writes
///   and Udyoga only reads.
///
/// The newer of the two wins (by `asOf`, then by when it was written; the
/// synced row on a tie). From it:
///
/// - Sachiva's interview stories land in the story bank, unconfirmed, with
///   source `sachiva`; they count for readiness only once the candidate
///   confirms them. A later import updates a story only while it is still
///   unconfirmed and unchanged; a story removed in Sachiva stays, marked.
/// - Year totals become CV bullet suggestions, and the best milestones are
///   offered too. The candidate copies one or adds it to the profile;
///   nothing is added by itself.
/// - The daily check-in shows what was logged today and asks only about
///   what the log leaves out.
///
/// Nothing here goes on the network: the file is local and the row comes
/// with Udyoga's own sync.
library;

import 'dart:convert';
import 'dart:io';

import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:crypto/crypto.dart' as crypto;
import 'package:drift/drift.dart';

import '../db/database.dart';
import 'book.dart';
import 'companion.dart';
import 'json.dart';
import 'profile.dart';

/// Device-local settings for the file route. They never sync: a path means
/// nothing on another device.
abstract final class WorkLogKeys {
  /// The picked `sachiva-work-log.json` on this device; '' or missing: none.
  static const path = 'udyoga.worklog.path';

  /// The last file read on this device, as JSON: `sha` (SHA-256 of the
  /// bytes last seen), `modified` (the file's time, UTC), `text` (the last
  /// version Udyoga could read) and `seenVersion` (a newer `v` it could not
  /// read, else 0).
  static const file = 'udyoga.worklog.file';

  /// The last synced row Udyoga could read, as JSON: `text` and `updated`.
  /// Used while the row holds a version this Udyoga cannot read.
  static const synced = 'udyoga.worklog.synced';
}

/// The `source` of a story that came from Sachiva.
const sachivaSource = 'sachiva';

/// The story bank id of a Sachiva story: the same on every device, so two
/// devices importing the same story make one row.
String sachivaStoryId(String storyId) => 'sachiva.$storyId';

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

  /// A version this Udyoga cannot read; the last readable one is kept.
  newerVersion,

  /// Not a work log; the last readable one is kept.
  unreadable,
}

/// What an import into the story bank did.
typedef WorkLogImport = ({int added, int updated, int kept, int gone});

/// The import metadata of a story ([Story.imported]).
typedef ImportedStory = ({String sha, bool gone, List<String> questions});

/// Reads [Story.imported]; null for a story that was not imported.
ImportedStory? importedOf(Story s) {
  if (s.imported.isEmpty) return null;
  final j = decodeObject(s.imported);
  return (sha: str(j['sha']), gone: j['gone'] == true, questions: strs(j['questions']));
}

String _sha(List<int> bytes) => crypto.sha256.convert(bytes).toString();

/// A fingerprint of what the candidate can change in a story.
String storyContentSha(
  String title,
  String situation,
  String task,
  String action,
  String result,
  String competencies,
) => _sha(utf8.encode(jsonEncode([title, situation, task, action, result, competencies])));

String _storySha(Story s) =>
    storyContentSha(s.title, s.situation, s.task, s.action, s.result, s.competencies);

String _join(List<WorkLogSentence> sentences) =>
    sentences.map((s) => s.text.trim()).where((t) => t.isNotEmpty).join(' ');

/// A Sachiva story as story-bank fields.
({String title, String situation, String task, String action, String result, String competencies})
storyFields(WorkLogStory s) {
  final action = _join(s.action);
  final title = s.title.trim().isNotEmpty
      ? s.title.trim()
      : (s.action.isEmpty ? 'Story from Sachiva' : s.action.first.text.trim());
  return (
    title: title,
    situation: _join(s.situation),
    task: _join(s.task),
    action: action,
    result: _join(s.result),
    competencies: jsonEncode([
      for (final c in s.competencies)
        if (competencyNames.containsKey(c)) c,
    ]),
  );
}

extension WorkLogLink on CareerBook {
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
    final stored = decodeObject(await db.localSetting(WorkLogKeys.file) ?? '');
    if (str(stored['sha']) == sha) return WorkLogFileRead.unchanged;
    final text = utf8.decode(bytes, allowMalformed: true);
    final log = WorkLog.parse(text);
    if (!log.readable) {
      // Keep the last version Udyoga could read; remember these bytes so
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
    // Keep the last row Udyoga could read, so a newer Sachiva's row does
    // not take the log away; it is used until this Udyoga can read the new one.
    var synced = rowLog;
    var syncedAt = row?.updated ?? '';
    if (row != null && rowLog.readable) {
      final kept = decodeObject(await db.localSetting(WorkLogKeys.synced) ?? '');
      if (str(kept['text']) != row.log || str(kept['updated']) != row.updated) {
        await db.setLocalSetting(WorkLogKeys.synced, jsonEncode({'text': row.log, 'updated': row.updated}));
      }
    } else if (row != null) {
      final kept = decodeObject(await db.localSetting(WorkLogKeys.synced) ?? '');
      final text = str(kept['text']);
      if (text.isNotEmpty) {
        synced = WorkLog.parse(text);
        syncedAt = str(kept['updated']);
      }
    }
    final stored = decodeObject(await db.localSetting(WorkLogKeys.file) ?? '');
    final fileText = str(stored['text']);
    final fromFile = fileText.isEmpty ? const WorkLog() : WorkLog.parse(fileText);
    final unread = [
      if (row != null && rowLog.version > WorkLog.current) rowLog.version,
      intOf(stored['seenVersion']) ?? 0,
    ].fold(0, (a, b) => a > b ? a : b);

    final useSync =
        synced.readable &&
        (!fromFile.readable ||
            _newerOrSame(
              (asOf: synced.asOf, at: syncedAt),
              (asOf: fromFile.asOf, at: str(stored['modified'])),
            ));
    if (useSync) {
      return (log: synced, origin: WorkLogOrigin.sync, updated: syncedAt, unreadVersion: unread);
    }
    if (fromFile.readable) {
      return (
        log: fromFile,
        origin: WorkLogOrigin.file,
        updated: str(stored['modified']),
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

  /// Every story that came from Sachiva, removed ones included.
  Future<List<Story>> sachivaStories() =>
      (db.select(db.careerStories)..where((s) => s.source.equals(sachivaSource))).get();

  /// Brings [log]'s stories into the story bank (see the library notes).
  Future<WorkLogImport> importWorkLogStories(WorkLog log, {required String today}) async {
    if (!log.readable) return (added: 0, updated: 0, kept: 0, gone: 0);
    return db.transaction(() async {
      final have = {for (final s in await sachivaStories()) s.sourceId ?? '': s};
      var added = 0, updated = 0, kept = 0, gone = 0;
      final inLog = <String>{};
      for (final s in log.stories) {
        inLog.add(s.id);
        final f = storyFields(s);
        final sha = storyContentSha(f.title, f.situation, f.task, f.action, f.result, f.competencies);
        final meta = jsonEncode({
          'sha': sha,
          'gone': false,
          'questions': [for (final q in s.questions) q.text],
        });
        final ex = have[s.id];
        if (ex == null) {
          final id = sachivaStoryId(s.id);
          await save(
            db.careerStories,
            CareerStoriesCompanion.insert(
              id: id,
              title: f.title,
              situation: Value(f.situation),
              task: Value(f.task),
              action: Value(f.action),
              result: Value(f.result),
              competencies: Value(f.competencies),
              source: const Value(sachivaSource),
              sourceId: Value(s.id),
              imported: Value(meta),
              // Whatever Sachiva says, the candidate confirms it here.
              confirmed: const Value(false),
              added: today,
            ),
            id,
          );
          added++;
          continue;
        }
        // Removed by the candidate: it stays removed.
        if (ex.deleted) continue;
        final before = importedOf(ex);
        final untouched = !ex.confirmed && before != null && _storySha(ex) == before.sha;
        if (untouched) {
          if (before.sha != sha || before.gone || ex.imported != meta) {
            await save(
              db.careerStories,
              ex.copyWith(
                title: f.title,
                situation: f.situation,
                task: f.task,
                action: f.action,
                result: f.result,
                competencies: f.competencies,
                imported: meta,
              ),
              ex.id,
            );
            if (before.sha != sha) updated++;
          }
          continue;
        }
        // Confirmed or changed by the candidate: their words stay. Only
        // the note of where it came from is brought up to date.
        kept++;
        final keep = jsonEncode({
          'sha': before?.sha ?? '',
          'gone': false,
          'questions': [for (final q in s.questions) q.text],
        });
        if (ex.imported != keep) await save(db.careerStories, ex.copyWith(imported: keep), ex.id);
      }
      for (final ex in have.values) {
        if (ex.deleted || inLog.contains(ex.sourceId)) continue;
        final before = importedOf(ex);
        if (before == null || before.gone) continue;
        await save(
          db.careerStories,
          ex.copyWith(imported: jsonEncode({'sha': before.sha, 'gone': true, 'questions': before.questions})),
          ex.id,
        );
        gone++;
      }
      return (added: added, updated: updated, kept: kept, gone: gone);
    });
  }

  /// Reads the file if it changed and brings the newest log's stories in.
  /// Run at start, at each refresh and when the candidate asks.
  Future<({WorkLogFileRead file, WorkLogNow now, WorkLogImport stories})> refreshWorkLog({
    required String today,
  }) async {
    final file = await readWorkLogFile();
    final now = await currentWorkLog();
    final stories = await importWorkLogStories(now.log, today: today);
    return (file: file, now: now, stories: stories);
  }

  /// Adds [line] to the profile's achievements; false when it is there.
  Future<bool> addAchievement(String line) async {
    final text = line.trim();
    final stored = CandidateProfile.fromJson(await pref<Map<String, Object?>>(PrefKeys.profile, const {}));
    if (text.isEmpty || stored.achievements.any((a) => a.toLowerCase().trim() == text.toLowerCase())) {
      return false;
    }
    await saveProfile(stored.copyWith(achievements: [...stored.achievements, text]));
    return true;
  }
}

// ---- CV bullets and milestones ----

/// A CV line suggested from a year total.
typedef CvBullet = ({String text, String year, String activity, String? unit, double amount});

/// The verb for a kind of work where the entries give none.
const _activityVerbs = {
  'booking': 'book',
  'cancellation_slots': 'fill',
  'chasing': 'chase',
  'procurement': 'order',
};

const _irregular = {
  'be': 'was',
  'buy': 'bought',
  'build': 'built',
  'catch': 'caught',
  'choose': 'chose',
  'deal': 'dealt',
  'do': 'did',
  'draw': 'drew',
  'find': 'found',
  'get': 'got',
  'give': 'gave',
  'have': 'had',
  'hold': 'held',
  'keep': 'kept',
  'lead': 'led',
  'make': 'made',
  'meet': 'met',
  'pay': 'paid',
  'put': 'put',
  'read': 'read',
  'run': 'ran',
  'see': 'saw',
  'send': 'sent',
  'set': 'set',
  'speak': 'spoke',
  'spend': 'spent',
  'take': 'took',
  'teach': 'taught',
  'tell': 'told',
  'think': 'thought',
  'win': 'won',
  'write': 'wrote',
};

/// The past tense of a base verb ("fill" to "filled", "set up" to "set up").
String pastTense(String verb) {
  final words = verb.trim().split(RegExp(r'\s+'));
  final w = words.first.toLowerCase();
  if (w.isEmpty) return '';
  String past;
  if (_irregular[w] case final p?) {
    past = p;
  } else if (w.endsWith('e')) {
    past = '${w}d';
  } else if (RegExp(r'[^aeiou]y$').hasMatch(w)) {
    past = '${w.substring(0, w.length - 1)}ied';
  } else if (w.length <= 4 && RegExp(r'[^aeiou][aeiou][^aeiouwxy]$').hasMatch(w)) {
    past = '$w${w[w.length - 1]}ed';
  } else {
    past = '${w}ed';
  }
  return [past, ...words.skip(1)].join(' ');
}

/// 1234 as "1,234"; 2.5 as "2.5".
String _number(double n) {
  if (n != n.roundToDouble()) return n.toStringAsFixed(1);
  final digits = n.round().abs().toString();
  final out = StringBuffer(n < 0 ? '-' : '');
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) out.write(',');
    out.write(digits[i]);
  }
  return out.toString();
}

/// "colleagues" for 2, "colleague" for 1.
String _unitFor(String unit, double n) {
  if (n != 1 || !unit.endsWith('s') || unit.endsWith('ss')) return unit;
  return unit.substring(0, unit.length - 1);
}

/// CV bullet suggestions from the year totals: "Filled 180 cancellation
/// slots in 2026", newest year first, then the biggest. Totals with no
/// number, percentages, work that did not happen and totals with neither a
/// unit nor an object are left out.
List<CvBullet> cvBullets(WorkLog log, {int limit = 6}) {
  final out = <CvBullet>[];
  for (final c in log.counts) {
    if (c.period != 'year' || c.amount <= 0 || c.counted == 0 || c.unit == '%') continue;
    final verbs = <String, int>{};
    final objects = <String, int>{};
    for (final e in log.entries) {
      if (e.negated || e.quantity == null || !e.day.startsWith(c.key)) continue;
      if (e.activity != c.activity || e.unit != c.unit) continue;
      if (e.verb.isNotEmpty) verbs[e.verb] = (verbs[e.verb] ?? 0) + 1;
      if (e.object.isNotEmpty) objects[e.object] = (objects[e.object] ?? 0) + 1;
    }
    String? most(Map<String, int> m) =>
        m.isEmpty ? null : (m.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).first.key;
    final verb = most(verbs) ?? _activityVerbs[c.activity];
    if (verb == null) continue;
    final did = pastTense(verb);
    final n = _number(c.amount);
    final unit = c.unit;
    final thing = most(objects);
    // "Booked 6" says nothing on a CV: a total needs its unit or object.
    if (unit == null && thing == null) continue;
    final what = switch (unit) {
      '£' => '£$n',
      null => '$n $thing',
      _ => '$n ${_unitFor(unit, c.amount)}',
    };
    out.add((
      text: '${did[0].toUpperCase()}${did.substring(1)} $what in ${c.key}',
      year: c.key,
      activity: c.activity,
      unit: unit,
      amount: c.amount,
    ));
  }
  out.sort((a, b) {
    final y = b.year.compareTo(a.year);
    return y != 0 ? y : b.amount.compareTo(a.amount);
  });
  return out.take(limit).toList();
}

/// The milestones worth putting on a CV, newest first: the highest step
/// reached for each kind of work, the latest best month and month above the
/// usual range, and every competency evidenced. "First time" milestones are
/// left out.
List<WorkLogAchievement> topAchievements(WorkLog log, {int limit = 5}) {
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
    final higher = (a.threshold ?? 0) > (had?.threshold ?? 0);
    final later = had == null || a.day.compareTo(had.day) > 0;
    if (had == null || (a.kind == 'amount' || a.kind == 'times' ? higher : later)) best[key] = a;
  }
  final list = best.values.toList()..sort((a, b) => b.day.compareTo(a.day));
  return list.take(limit).toList();
}

// ---- The daily check-in ----

/// What was logged on [day] that counts as evidence (work that happened).
List<WorkLogEntry> loggedOn(WorkLog log, String day) => [
  for (final e in log.entriesOn(day))
    if (!e.negated) e,
];

/// Today's question when Sachiva already logged the day's work, without
/// the AI: the result of something logged with none, else the competency
/// the day did not show that has the fewest stories.
String checkInFromLog(List<WorkLogEntry> logged, Map<String, int> storiesPer, {required String day}) {
  final open = logged.where((e) => (e.outcome ?? '').trim().isEmpty).toList();
  if (open.isNotEmpty) {
    final e = open.first;
    return 'You logged "${e.text}" in Sachiva today. What difference did it make, and for whom?';
  }
  final shown = {for (final e in logged) ...e.competencies};
  final c = weakestCompetency(storiesPer, day: day, skip: shown);
  return checkInQuestions[c]!;
}
