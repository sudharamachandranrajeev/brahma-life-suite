/// The activity log and case-study journal (plan A2): each step of the job
/// search as one synced row, with an optional 1-5 rating of how it went,
/// a Markdown export, "Log a call", and the queue of problem reports for the
/// developer, which holds technical facts only.
library;

import 'dart:convert';
import 'dart:io' show Directory, File, Platform;

import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:crypto/crypto.dart' as crypto;
import 'package:drift/drift.dart';

import '../db/database.dart';
import 'book.dart';
import 'pipeline.dart';
import 'todos.dart';

/// What a step was, as the journal's filter names it.
enum ActivityKind {
  search('Search'),
  openPage('Opened a page'),
  fill('Filled in a form'),
  submitSeen('Sent, confirmation seen'),
  mailMatched('E-mail matched'),
  followUp('Follow-up'),
  practice('Interview practice'),
  feedback('Feedback'),
  callLogged('Call'),
  updateCheck('Update check'),
  sectionStep('Section step'),
  profileInterview('Profile interview'),
  jobMarked('Not applying'),
  other('Other');

  const ActivityKind(this.label);
  final String label;

  /// The kind stored as [name]; [other] for one this version does not know.
  static ActivityKind of(String name) => values.where((k) => k.name == name).firstOrNull ?? other;
}

/// The local time as the log keeps it: yyyy-MM-ddTHH:mm:ss.
String activityTime(DateTime t) => t.toIso8601String().substring(0, 19);

/// The activity log on the candidate's records.
extension ActivityBook on CareerBook {
  /// Adds a step and returns its id. [id] makes it idempotent (a step for
  /// something that may be recorded twice); [at] defaults to now;
  /// [linkedId] is the step this one follows from.
  Future<String> addStep(
    ActivityKind kind,
    String title, {
    String detail = '',
    String? url,
    String? applicationId,
    DateTime? at,
    String? id,
    String? linkedId,
  }) async {
    final rowId = id ?? newId();
    await save(
      db.careerActivity,
      CareerActivityCompanion.insert(
        id: rowId,
        at: activityTime(at ?? DateTime.now()),
        applicationId: Value(applicationId),
        kind: kind.name,
        title: title.trim(),
        detail: Value(detail.trim()),
        url: Value(url == null || url.trim().isEmpty ? null : url.trim()),
        linkedId: Value(linkedId),
      ),
      rowId,
    );
    return rowId;
  }

  /// Keeps how a step went: [rating] 1 (badly) to 5 (very well), and an
  /// optional note. A step that is gone is left alone.
  Future<void> attachFeedback(String stepId, {required int rating, String note = ''}) async {
    final s = await (db.select(db.careerActivity)..where((a) => a.id.equals(stepId))).getSingleOrNull();
    if (s == null || s.deleted) return;
    await save(
      db.careerActivity,
      s.copyWith(feedbackRating: Value(rating.clamp(1, 5)), feedbackNote: note.trim()),
      s.id,
    );
  }

  /// The steps, newest first: of one application, of one kind, or all.
  Future<List<ActivityStep>> activity({String? applicationId, ActivityKind? kind}) =>
      (db.select(db.careerActivity)
            ..where(
              (a) =>
                  a.deleted.not() &
                  (applicationId == null ? const Constant(true) : a.applicationId.equals(applicationId)) &
                  (kind == null ? const Constant(true) : a.kind.equals(kind.name)),
            )
            ..orderBy([(a) => OrderingTerm.desc(a.at)]))
          .get();

  /// Logs a phone or video call: who, when (local yyyy-MM-ddTHH:mm), what
  /// came of it and the next step. With [addTodo] and a next step, the next
  /// step also becomes a to-do, due [todoDue] (yyyy-MM-dd) when given.
  /// Returns the step's id.
  Future<String> logCall({
    required String who,
    required String when,
    String outcome = '',
    String nextStep = '',
    String? applicationId,
    bool addTodo = false,
    String? todoDue,
    required String today,
  }) async {
    final id = await addStep(
      ActivityKind.callLogged,
      who.trim().isEmpty ? 'Call' : 'Call with ${who.trim()}',
      detail: [
        if (outcome.trim().isNotEmpty) 'Outcome: ${outcome.trim()}',
        if (nextStep.trim().isNotEmpty) 'Next step: ${nextStep.trim()}',
      ].join('\n'),
      applicationId: applicationId,
      at: DateTime.tryParse(when) ?? DateTime.now(),
    );
    if (addTodo && nextStep.trim().isNotEmpty) {
      await saveTodo(
        title: nextStep.trim(),
        notes: who.trim().isEmpty ? 'After a call.' : 'After the call with ${who.trim()}.',
        due: todoDue,
        today: today,
      );
    }
    return id;
  }

  /// "Udyoga didn't work" on application [a]: logged on its timeline with
  /// what went wrong ([problems], codes from [udyogaProblems]) and the
  /// person's [note], and queued as a problem report (kind "applying") with
  /// the site's host name, so it can be fixed. The job title and employer
  /// are kept out of the report.
  Future<void> logUdyogaFailed(
    JobApplication a, {
    required Set<String> problems,
    String note = '',
    required String at,
  }) async {
    final labels = [
      for (final p in udyogaProblems)
        if (problems.contains(p.code)) p.label,
    ];
    final n = note.trim();
    await logEvent(
      a.id,
      udyogaFailedKind,
      at: at,
      summary: [
        [eventKinds[udyogaFailedKind]!.$1, if (labels.isNotEmpty) labels.join('; ')].join(': '),
        if (n.isNotEmpty) n,
      ].join(' — '),
    );
    final host = Uri.tryParse(a.url.trim())?.host ?? '';
    await reportProblem(
      'applying',
      labels.isEmpty ? "Didn't work while applying" : "Didn't work while applying: ${labels.join('; ')}",
      [if (host.isNotEmpty) 'Site: $host', if (n.isNotEmpty) n].join(' · '),
      personal: [a.title, a.company],
      now: DateTime.tryParse(at),
    );
  }

  /// Queues a problem for the developer: [kind] (mail, siteWatch,
  /// pageReader, browser, other), [what] failed in a few words, and the
  /// [error]. Only technical facts are kept: e-mail addresses, links' paths
  /// and queries, file paths, long numbers and every text in [personal]
  /// (names, job titles, employers the caller knows of) are taken out, and
  /// the error is cut to 300 characters. The same problem on the same day
  /// is one report with a count, so an hourly failure does not flood the
  /// queue. Never throws: a report must not break what it reports on.
  Future<void> reportProblem(
    String kind,
    String what,
    Object? error, {
    List<String> personal = const [],
    String? version,
    String? platform,
    DateTime? now,
  }) async {
    try {
      final t = (now ?? DateTime.now()).toUtc();
      final w = stripPersonal(what, personal: personal, limit: 120);
      final raw = switch (error) {
        null => '',
        String s => s,
        UserFacingError(:final message) => message,
        // Other errors can quote what they were working on (a server name,
        // a subject line, a sender), so only their type is kept.
        _ => '${error.runtimeType}',
      };
      final e = stripPersonal(raw, personal: personal);
      final day = t.toIso8601String().substring(0, 10);
      final id =
          'report.$day.${crypto.sha256.convert(utf8.encode('$kind|$w|$e')).toString().substring(0, 16)}';
      final known = await (db.select(
        db.careerProblemReports,
      )..where((r) => r.id.equals(id))).getSingleOrNull();
      await save(
        db.careerProblemReports,
        CareerProblemReportsCompanion.insert(
          id: id,
          at: t.toIso8601String(),
          kind: kind,
          what: w,
          error: Value(e),
          version: Value(version ?? reportVersion),
          platform: Value(platform ?? _platform()),
          times: Value((known == null || known.deleted ? 0 : known.times) + 1),
          deleted: const Value(false),
        ),
        id,
      );
      await writeProblemReports();
    } on Object {
      // Nothing to do: the queue is best effort.
    }
  }

  /// The queued problem reports, newest first.
  Future<List<ProblemReport>> problemReports() =>
      (db.select(db.careerProblemReports)
            ..where((r) => r.deleted.not())
            ..orderBy([(r) => OrderingTerm.desc(r.at)]))
          .get();

  /// Writes the queue to [reportsFileName] in [folder] (by default the one
  /// chosen on this device, [reportsFolderKey]) and returns the file's
  /// path; null when no folder is chosen. The file holds what the queue
  /// holds: technical facts only.
  Future<String?> writeProblemReports({String? folder}) async {
    final dir = (folder ?? await db.localSetting(reportsFolderKey) ?? '').trim();
    if (dir.isEmpty || !await Directory(dir).exists()) return null;
    final file = File('$dir${Platform.pathSeparator}$reportsFileName');
    await file.writeAsString(problemReportsMarkdown(await problemReports()), flush: true);
    return file.path;
  }

  /// Clears the queue once its problems are dealt with (on every device),
  /// and rewrites the file. Returns how many were cleared.
  Future<int> clearProblemReports() async {
    final all = await problemReports();
    for (final r in all) {
      await remove(db.careerProblemReports, r.id);
    }
    await writeProblemReports();
    return all.length;
  }
}

/// Local setting: the folder (such as one a sync tool shares with the
/// developer's computer) the problem reports are written to.
const reportsFolderKey = 'udyoga.reports.folder';

/// The file the problem reports are written to in that folder.
const reportsFileName = 'udyoga-problem-reports.md';

/// The queue as Markdown, one section per report, for the developer to turn
/// into issues: what failed, when, the error, the version and device type.
String problemReportsMarkdown(List<ProblemReport> reports) {
  final b = StringBuffer('# Udyoga problem reports\n\n');
  if (reports.isEmpty) {
    b.write('No open reports.\n');
    return b.toString();
  }
  b.write('${reports.length} open ${reports.length == 1 ? 'report' : 'reports'}, newest first.\n');
  for (final r in reports) {
    b.write('\n## ${r.what}\n\n');
    b.write('- Id: ${r.id}\n- Kind: ${r.kind}\n- Last seen: ${r.at}\n- Times that day: ${r.times}\n');
    if (r.error.isNotEmpty) b.write('- Error: ${r.error}\n');
    if (r.version.isNotEmpty) b.write('- Version: ${r.version}\n');
    if (r.platform.isNotEmpty) b.write('- Device: ${r.platform}\n');
  }
  return b.toString();
}

/// The version problem reports carry; main() sets it at start.
var reportVersion = '';

String _platform() {
  try {
    return Platform.operatingSystem;
  } on Object {
    return '';
  }
}

/// [text] with personal details taken out: e-mail addresses, the path and
/// query of every web link (the site stays), file paths, numbers of six or
/// more digits (phone numbers, references) and each of [personal]; then cut
/// to [limit] characters.
String stripPersonal(String text, {List<String> personal = const [], int limit = 300}) {
  var s = text;
  for (final p in personal.map((p) => p.trim()).where((p) => p.length > 1)) {
    s = s.replaceAll(RegExp(RegExp.escape(p), caseSensitive: false), '[removed]');
  }
  s = s
      .replaceAll(RegExp(r'[\w.+-]+@[\w-]+(\.[\w-]+)+'), '[email]')
      .replaceAll(RegExp(r'\bfile:/+[^\s]*', caseSensitive: false), '[path]')
      .replaceAllMapped(
        RegExp(r'\b(https?)://([^/\s?#]+)[^\s]*', caseSensitive: false),
        (m) => '${m[1]}://${m[2]!.replaceFirst(RegExp(r'^[^@]*@'), '')}',
      )
      .replaceAllMapped(RegExp(r'(?<![\w/.])(www\.[^/\s?#]+)[^\s]*', caseSensitive: false), (m) => m[1]!)
      // File paths, including folders with spaces in their names (a user
      // folder such as "Sam Sample"): every folder up to its slash, then the
      // file name.
      .replaceAll(
        RegExp(
          r'(?:(?<![\w])[A-Za-z]:[\\/](?!/)|\\\\[^\\/\s]+[\\/]|(?<![\w:/])/(?:home|Users|data|storage|mnt|var|tmp)/)'
          r'(?:[^\\/\r\n"<>|]*[\\/])*[^\s"<>|]*',
        ),
        '[path]',
      )
      .replaceAllMapped(
        RegExp(r'\+?\d[\d \-]{4,}\d'),
        (m) => m[0]!.replaceAll(RegExp(r'\D'), '').length >= 6 ? '[number]' : m[0]!,
      )
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return s.length > limit ? '${s.substring(0, limit - 1)}…' : s;
}

/// The journal as Markdown: one section per day, newest first, each step
/// with its time, kind, application (by [applications], id to label),
/// detail, link and rating.
String journalMarkdown(
  List<ActivityStep> steps, {
  Map<String, String> applications = const {},
  String title = 'Udyoga journal',
  String? filter,
}) {
  final b = StringBuffer('# $title\n');
  if (filter != null && filter.isNotEmpty) b.write('\n$filter\n');
  if (steps.isEmpty) {
    b.write('\nNo steps logged yet.\n');
    return b.toString();
  }
  String? day;
  for (final s in steps) {
    final d = s.at.substring(0, 10);
    if (d != day) {
      day = d;
      b.write('\n## $d\n\n');
    }
    final app = s.applicationId == null ? null : applications[s.applicationId];
    b.write(
      '- ${s.at.length >= 16 ? s.at.substring(11, 16) : ''} **${ActivityKind.of(s.kind).label}**: ${s.title}',
    );
    if (app != null && app.isNotEmpty) b.write(' ($app)');
    b.write('\n');
    for (final line in s.detail.split('\n').where((l) => l.trim().isNotEmpty)) {
      b.write('  - ${line.trim()}\n');
    }
    if (s.url != null) b.write('  - Link: ${s.url}\n');
    if (s.feedbackRating != null) {
      b.write('  - How it went: ${s.feedbackRating} of 5');
      b.write(s.feedbackNote.isEmpty ? '\n' : '. ${s.feedbackNote}\n');
    }
  }
  return b.toString();
}
