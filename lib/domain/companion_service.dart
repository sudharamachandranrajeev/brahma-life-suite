import 'dart:async';
import 'dart:convert';

import '../db/database.dart';
import 'advisor.dart';
import 'book.dart';
import 'career_file.dart' show CareerFile, unknownKeysLine;
import 'career_file_sync.dart';
import 'companion.dart';
import 'companion_book.dart';
import 'documents.dart';
import 'evidence.dart';
import 'interview_book.dart';
import 'json.dart';
import 'work_log.dart';

/// What a folder scan did.
class ScanReport {
  const ScanReport({
    this.found = 0,
    this.added = 0,
    this.read = 0,
    this.questions = 0,
    this.waiting = 0,
    this.profileFilled = false,
    this.busy = false,
    this.unknownKeys = const [],
  });
  final int found, added, read, questions;

  /// Keys in a career file applied in this scan that Udyoga does not use.
  final List<String> unknownKeys;

  /// Documents on this device, not read yet, that this scan did not send
  /// to the AI: Read now sends them.
  final int waiting;
  final bool profileFilled;

  /// True when the scan did not run because another one was running.
  final bool busy;

  String get summary {
    if (busy) return 'Your folders are already being read';
    final done = [
      '$found documents found',
      if (added > 0) '$added new',
      if (read > 0) '$read read',
      if (profileFilled) 'profile filled in from your CVs',
      if (questions > 0) '$questions questions to confirm',
      if (waiting > 0) '$waiting waiting for Read now',
    ].join(', ');
    return unknownKeys.isEmpty ? done : '$done. ${unknownKeysLine(unknownKeys)}';
  }
}

/// Runs the companion: reads the candidate's documents into the profile,
/// asks what needs confirming, and keeps the daily check-in.
class Companion {
  Companion(this.book, {this.advisor});
  final CareerBook book;

  /// Null when no AI is set up: documents are still found and listed, and
  /// the check-in uses its built-in questions.
  final Advisor? advisor;

  /// The scan running now, on any companion: two scans at once would send
  /// the same documents to the AI twice.
  static Future<void>? _running;

  /// Finds documents in [folders], reads the new ones, fills an empty
  /// profile from the CVs among them, and asks what needs confirming.
  ///
  /// A [quiet] scan (the one at start) leaves the career file to the
  /// routine refresh, and only records what it finds unless this device
  /// has "Read new documents automatically" on ([CareerBook.readNewDocuments]).
  /// Then it sends the AI the documents new or changed in this scan, and
  /// nothing when there are none. It skips when another scan is running
  /// ([ScanReport.busy]); any other scan waits for that one to finish.
  Future<ScanReport> scan(
    List<String> folders, {
    required String today,
    void Function(String)? onProgress,
    bool quiet = false,
  }) async {
    if (_running != null) {
      if (quiet) return const ScanReport(busy: true);
      onProgress?.call('Waiting for the read of your folders that is running to finish…');
      // A scan stuck on a slow network or USB folder must not hold Read now
      // forever.
      final until = DateTime.now().add(const Duration(minutes: 2));
      while (_running != null) {
        final left = until.difference(DateTime.now());
        if (left <= Duration.zero) return const ScanReport(busy: true);
        try {
          await _running!.timeout(left);
        } on TimeoutException {
          return const ScanReport(busy: true);
        }
      }
    }
    final done = Completer<void>();
    _running = done.future;
    try {
      return await _scan(folders, today: today, onProgress: onProgress, quiet: quiet);
    } finally {
      _running = null;
      done.complete();
    }
  }

  Future<ScanReport> _scan(
    List<String> folders, {
    required String today,
    void Function(String)? onProgress,
    required bool quiet,
  }) async {
    onProgress?.call('Looking through your folders…');
    var unknownKeys = const <String>[];
    if (!quiet) {
      try {
        // Named on every read while the file has them, not only when it changed.
        unknownKeys =
            (await runCareerFile(book, folders, today: today))?.unknownKeys ??
            await CareerFile.unknownKeysApplied(book);
      } on Object {
        // A broken settings file must not stop the documents being read; the
        // routine refresh reports it.
      }
    }
    // The quiet scan needs the content of new files only.
    final known = quiet ? await book.documentHashes() : const <String>{};
    final files = await scanFoldersInBackground(folders, known: known);
    final byHash = {for (final f in files) f.hash: f};
    // With "Read new documents automatically" off, the quiet scan records
    // new files by name and hash only: their text is not kept (or synced)
    // until the user taps Read now.
    final autoRead = !quiet || await book.readNewDocuments();
    final added = (await book.recordFound([
      for (final f in byHash.values)
        if (!known.contains(f.hash)) (hash: f.hash, name: f.name, content: autoRead ? f.text : ''),
    ], today: today)).toSet();
    final ai = advisor;
    if (ai == null) return ScanReport(found: byHash.length, added: added.length, unknownKeys: unknownKeys);
    // Unread documents on this device: Read now sends them all.
    final unread = [
      for (final d in await book.documents())
        if (d.use && d.analysed == null && byHash.containsKey(d.hash)) d,
    ];
    if (quiet && (added.isEmpty || !autoRead)) {
      return ScanReport(
        found: byHash.length,
        added: added.length,
        waiting: unread.length,
        unknownKeys: unknownKeys,
      );
    }

    // Read what has not been read yet, and is on this device to read; the
    // quiet scan only what it found new.
    final waiting = [
      for (final d in unread)
        if (!quiet || added.contains(d.id)) d,
    ];
    var read = 0;
    var profile = await book.profile();
    for (final batch in _batches(waiting, byHash)) {
      onProgress?.call('Reading ${read + 1}–${read + batch.length} of ${waiting.length}…');
      final readings = await ai.readDocuments(profile, [for (final d in batch) _source(byHash[d.hash]!)]);
      for (final d in batch) {
        final r = readings.where((r) => r.name == byHash[d.hash]!.name).firstOrNull;
        if (r == null) continue;
        // A file the quiet scan recorded without its text gets it now that
        // the user chose to read it.
        final text = byHash[d.hash]!.text;
        final doc = d.content.isEmpty && text.isNotEmpty
            ? d.copyWith(content: text.length > 60000 ? text.substring(0, 60000) : text)
            : d;
        await book.saveReading(doc, r, today: today);
      }
      read += batch.length;
    }

    // An empty profile is filled from the CVs found (newest few); the quiet
    // scan sends only the new ones (it kept no content for the others).
    var filled = false;
    if (profile.isEmpty) {
      final cvs = [
        for (final d in await book.documents())
          if (d.use && d.kind == 'cv' && byHash.containsKey(d.hash) && (!quiet || added.contains(d.id)))
            byHash[d.hash]!,
      ].take(4).toList();
      if (cvs.isNotEmpty) {
        onProgress?.call('Filling in your profile from ${cvs.length} CVs…');
        final p = await ai.readCv([for (final f in cvs) _source(f)]);
        await book.saveProfile(p);
        filled = true;
      }
    }

    // What needs the candidate to confirm.
    var asked = 0;
    if (read > 0 || filled) {
      onProgress?.call('Checking your profile against your documents…');
      profile = await book.profile();
      final docs = [
        for (final d in await book.documents())
          if (d.use && d.analysed != null) (name: d.name, kind: d.kind, facts: CompanionBook.factsOf(d)),
      ];
      final drafts = await ai.profileQuestions(profile, documents: docs, settled: await book.settled());
      asked = await book.addQuestions(drafts, today: today);
    }
    return ScanReport(
      found: byHash.length,
      added: added.length,
      read: read,
      questions: asked,
      waiting: unread.length - waiting.length,
      profileFilled: filled,
      unknownKeys: unknownKeys,
    );
  }

  /// Writes the candidate's answers into the profile. Returns how many.
  Future<int> applyAnswers() async {
    final ai = advisor;
    final answers = await book.unapplied();
    if (ai == null || answers.isEmpty) return 0;
    final p = await book.profile();
    final revised = await ai.reviseProfile(p, [for (final q in answers) '${q.topic}: ${q.answer}']);
    await book.saveProfile(revised);
    await book.markApplied(answers);
    return answers.length;
  }

  /// Today's check-in, asking the question once per day across devices.
  /// It aims at the saved role profiles' criterion with the least evidence,
  /// or with no role profiles (or all ready) the weakest competency.
  Future<CheckIn> today(String day, {required String at}) async {
    final existing = await book.checkIn(day);
    if (existing != null) return existing;
    final counts = await book.storyCounts();
    final per = {for (final e in counts.entries) e.key: e.value.confirmed + e.value.drafts};
    // What Sachiva logged today is not asked about again: only what it
    // leaves out.
    final logged = loggedOn((await book.currentWorkLog()).log, day);
    final weakest = weakestCompetency(per, day: day, skip: {for (final e in logged) ...e.competencies});
    final criterion = leastEvidencedCriterion(
      roleFrameworks(await book.roleProfileRows()),
      await book.stories(),
      day: day,
    )?.item.title;
    final recent = await book.journal(limit: 7);
    final followUp = recent
        .map((c) => CheckInDigest.fromJson(decodeObject(c.digest)).nextQuestion)
        .firstWhere((q) => q.isNotEmpty, orElse: () => '');
    var question = followUp.isNotEmpty
        ? followUp
        : criterion != null
        ? criterionCheckInQuestion(promptLine(criterion))
        : logged.isNotEmpty
        ? checkInFromLog(logged, per, day: day)
        : checkInQuestions[weakest]!;
    final ai = advisor;
    if (ai != null) {
      try {
        final q = await ai.checkInQuestion(
          await book.profile(),
          weakest: criterion ?? weakest,
          recent: [
            for (final c in recent)
              if (c.entry.isNotEmpty) '${c.day}: ${c.prompt} → ${c.entry}',
          ],
          followUp: followUp,
          logged: [for (final e in logged) e.text],
        );
        if (q.isNotEmpty) question = q;
      } catch (_) {
        // The built-in question is a fine fallback; the check-in must not fail.
      }
    }
    return book.askToday(day, question, at: at);
  }

  /// Saves the answer and, with the AI, files what it adds.
  Future<CheckInDigest?> answer(CheckIn c, String entry, {required String today, required String at}) async {
    await book.answerCheckIn(c, entry, at: at);
    final ai = advisor;
    if (ai == null || entry.trim().isEmpty) return null;
    final d = await ai.digestCheckIn(await book.profile(), question: c.prompt, answer: entry);
    final saved = await book.checkIn(c.day);
    await book.saveDigest(saved ?? c, d, today: today);
    return d;
  }

  static CvSource _source(FoundDocument f) =>
      f.isPdf ? PdfCv(f.bytes, name: f.name) : TextCv(f.text, name: f.name);

  /// Up to four documents and about 8 MB per request.
  static Iterable<List<CareerDocument>> _batches(
    List<CareerDocument> docs,
    Map<String, FoundDocument> files,
  ) sync* {
    var batch = <CareerDocument>[];
    var bytes = 0;
    for (final d in docs) {
      final size = files[d.hash]!.isPdf
          ? files[d.hash]!.bytes.length * 4 ~/ 3
          : utf8.encode(files[d.hash]!.text).length;
      if (batch.isNotEmpty && (batch.length == 4 || bytes + size > 8 * 1024 * 1024)) {
        yield batch;
        batch = [];
        bytes = 0;
      }
      batch.add(d);
      bytes += size;
    }
    if (batch.isNotEmpty) yield batch;
  }
}
