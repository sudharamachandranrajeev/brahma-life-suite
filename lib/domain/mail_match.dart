/// Confirmation e-mails (plan A3, step log): when a portal or employer
/// writes to say an application was received, the mail is matched to the
/// application by its reference, the job title, the employer and the site
/// it came from. A match is logged on the application with the reasons
/// ("matched because …"), linked to the confirmation page seen in Udyoga's
/// browser when there is one, and moves the application to Applied only
/// while it is still being prepared. Each match can be undone.
///
/// No guessing: a mail that fits two applications equally, or fits one only
/// by a weak sign, is left alone. The mail itself is never kept; only the
/// sender's address, the subject and the reasons go into the step.
library;

import 'dart:convert';

import 'package:brahma_core/brahma_core.dart' show niceDate;
import 'package:crypto/crypto.dart' as crypto;
import 'package:drift/drift.dart';

import '../db/database.dart';
import 'activity.dart';
import 'book.dart';
import 'mail.dart';
import 'pipeline.dart';

/// Whether a subject line could be a confirmation, so the mail is worth
/// reading in full. Headers only; most mail fails this.
bool mightConfirm(String subject) => RegExp(
  r'applica|applying|thank|received|confirm|acknowledg|submitted',
  caseSensitive: false,
).hasMatch(subject);

final _confirmation = RegExp(
  r'thank(s| you) for (your )?(application|applying)'
  r'|(received|receipt of) your application'
  r'|application (has been |was )?(received|submitted|sent|successful(ly)? (sent|submitted))'
  r'|acknowledg(e|ement|ing)( of)? (your )?application'
  r'|(application|submission) confirmation'
  r'|confirm(ation)? (of |that )?(we have received )?your application'
  r'|we have received your',
  caseSensitive: false,
);

/// An outcome, not a confirmation: these mails are about the next step.
final _outcome = RegExp(
  r'unfortunately|not been (shortlisted|successful)|\bunsuccessful\b|regret to'
  r'|invit(e|ation|ing) you to (an |attend )?(interview|assessment)|interview invitation'
  r'|shortlisted for (an )?interview|offer of employment|conditional offer',
  caseSensitive: false,
);

/// Whether [subject] and the start of [body] say an application was
/// received, and nothing about an outcome.
bool looksLikeConfirmation(String subject, String body) {
  final head = '$subject\n${body.length > 2000 ? body.substring(0, 2000) : body}';
  return _confirmation.hasMatch(head) && !_outcome.hasMatch(head);
}

/// The site an address or host belongs to: jobs.nhs.uk for
/// noreply@jobs.nhs.uk and www.jobs.nhs.uk; example.com for
/// careers.example.com.
String siteOf(String hostOrEmail) {
  final h = (hostOrEmail.contains('@') ? hostOrEmail.split('@').last : hostOrEmail)
      .toLowerCase()
      .trim()
      .replaceFirst(RegExp(r'^www\.'), '');
  final parts = h.split('.').where((p) => p.isNotEmpty).toList();
  if (parts.length <= 2) return parts.join('.');
  const second = {'co', 'org', 'nhs', 'gov', 'ac', 'ltd', 'plc', 'net', 'sch', 'police', 'mod'};
  final n = second.contains(parts[parts.length - 2]) ? 3 : 2;
  return parts.sublist(parts.length - n).join('.');
}

String _plain(String s) => ' ${s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim()} ';

/// Whether [text] names [phrase] as whole words.
bool _names(String text, String phrase) {
  final p = _plain(phrase).trim();
  return p.length >= 3 && _plain(text).contains(' $p ');
}

/// The ways a job title or employer may be written: whole, and without a
/// part after a dash or bracket, or a common ending ("NHS Trust", "Ltd").
List<String> _forms(String name) {
  final whole = name.trim();
  final short = whole.split(RegExp(r'\s[-–(|]\s?|\(')).first.trim();
  final bare = whole
      .replaceAll(
        RegExp(
          r'\b(nhs foundation trust|nhs trust|health and social care trust|trust|limited|ltd|plc|llp)\.?$',
          caseSensitive: false,
        ),
        '',
      )
      .trim();
  return {whole, short, bare}.where((s) => s.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').length >= 4).toList();
}

/// A confirmation e-mail matched to an application, and why.
class MailMatch {
  const MailMatch(this.application, this.because);
  final JobApplication application;

  /// The reasons, in plain words, strongest first.
  final List<String> because;
}

/// The application in [applications] that [m] confirms, or null when none
/// fits well enough or two fit equally. A match needs the application's
/// reference, or its job title together with the employer or the site it
/// was applied on.
MailMatch? matchConfirmation(MailItem m, Iterable<JobApplication> applications) {
  final text = '${m.subject}\n${m.body}';
  final from = '${m.fromName} ${m.from}';
  final sender = siteOf(m.from);
  final found = <({MailMatch match, int score})>[];
  for (final a in applications) {
    final because = <String>[];
    var score = 0;
    final ref = a.reference.trim();
    final byRef =
        ref.length >= 3 &&
        RegExp('(?<![A-Za-z0-9])${RegExp.escape(ref)}(?![A-Za-z0-9])', caseSensitive: false).hasMatch(text);
    if (byRef) {
      because.add('it quotes your reference $ref');
      score += 4;
    }
    final title = _forms(a.title).where((t) => _names(text, t)).firstOrNull;
    if (title != null) {
      because.add('it names the job, $title');
      score += 2;
    }
    final employer = _forms(a.company).where((c) => _names('$from\n$text', c)).firstOrNull;
    if (employer != null) {
      because.add('it names the employer, $employer');
      score += 1;
    }
    final site = Uri.tryParse(a.url)?.host ?? '';
    final bySite = site.isNotEmpty && sender.isNotEmpty && siteOf(site) == sender;
    if (bySite) {
      because.add('it came from $sender, the site you applied on');
      score += 1;
    }
    if (byRef || (title != null && (employer != null || bySite))) {
      found.add((match: MailMatch(a, because), score: score));
    }
  }
  if (found.isEmpty) return null;
  found.sort((x, y) => y.score.compareTo(x.score));
  // Two applications that fit as well as each other: no guessing.
  if (found.length > 1 && found[1].score == found.first.score) return null;
  return found.first.match;
}

/// The step id of a matched mail: one per mail, so a mail seen again (or on
/// another device) is matched once, and a match that was undone stays undone.
String mailMatchId(MailItem m) {
  final key = m.messageId.isNotEmpty ? m.messageId : '${m.from}|${m.date?.toIso8601String()}|${m.subject}';
  return 'mail.match.${crypto.sha256.convert(utf8.encode(key)).toString().substring(0, 16)}';
}

/// The application event a match wrote when it moved the application.
String mailMatchEventId(String stepId) => 'event.$stepId';

/// Confirmation mails on the candidate's records.
extension MailMatchBook on CareerBook {
  /// Applications that are still open, the ones a confirmation can be for.
  Future<List<JobApplication>> openApplications() => (db.select(
    db.jobApplications,
  )..where((a) => a.deleted.not() & a.stage.isIn(Stage.openStages.map((s) => s.id)))).get();

  /// Matches each of [mails] that reads like a confirmation to an open
  /// application and logs it ([recordMailMatch]). Returns one line per new
  /// match, for the person to see.
  Future<List<String>> matchConfirmationMails(Iterable<MailItem> mails) async {
    final out = <String>[];
    for (final m in mails) {
      if (!looksLikeConfirmation(m.subject, m.body)) continue;
      final match = matchConfirmation(m, await openApplications());
      if (match == null) continue;
      final r = await recordMailMatch(m, match);
      if (r == null) continue;
      final a = match.application;
      out.add(
        'A confirmation e-mail was matched to ${a.company.isEmpty ? a.title : '${a.title} at ${a.company}'}'
        '${r.moved ? ' and it moved to Applied' : ''}. Its steps say why, with Undo.',
      );
    }
    return out;
  }

  /// Logs [m] as a mailMatched step on the matched application, with the
  /// reasons, linked to the latest confirmation page seen for it; moves the
  /// application to Applied when it is still being prepared. Null when this
  /// mail was matched before (or the match was undone).
  Future<({String id, bool moved})?> recordMailMatch(MailItem m, MailMatch match) => db.transaction(() async {
    final id = mailMatchId(m);
    final known = await (db.select(db.careerActivity)..where((s) => s.id.equals(id))).getSingleOrNull();
    if (known != null) return null;
    final a = await application(match.application.id);
    final page =
        await (db.select(db.careerActivity)
              ..where(
                (s) =>
                    s.deleted.not() &
                    s.applicationId.equals(a.id) &
                    s.kind.equals(ActivityKind.submitSeen.name),
              )
              ..orderBy([(s) => OrderingTerm.desc(s.at)])
              ..limit(1))
            .getSingleOrNull();
    final at = (m.date ?? DateTime.now()).toLocal();
    final move = Stage.of(a.stage).index < Stage.applied.index;
    await addStep(
      ActivityKind.mailMatched,
      'Confirmation e-mail: ${a.title}',
      detail: [
        'Matched because ${match.because.join('; ')}.',
        if (m.from.isNotEmpty) 'From: ${m.from}',
        if (m.subject.isNotEmpty) 'Subject: ${m.subject}',
        if (page != null) 'Confirms the confirmation page you saw on ${niceDate(page.at.substring(0, 10))}.',
        if (move) 'Moved to Applied.',
      ].join('\n'),
      applicationId: a.id,
      at: at,
      id: id,
      linkedId: page?.id,
    );
    if (move) {
      await moveTo(
        a.id,
        Stage.applied,
        date: activityTime(at).substring(0, 10),
        at: activityTime(at).substring(0, 16),
        summary: 'Confirmation e-mail received',
        eventId: mailMatchEventId(id),
      );
    }
    return (id: id, moved: move);
  });

  /// Undoes match [stepId]: the step goes (and stays gone: the same mail is
  /// not matched again), and an application it moved to Applied goes back
  /// to Preparing, unless it has moved on since. Returns whether the stage
  /// went back.
  Future<bool> undoMailMatch(String stepId) => db.transaction(() async {
    final s = await (db.select(db.careerActivity)..where((x) => x.id.equals(stepId))).getSingleOrNull();
    if (s == null || s.deleted) return false;
    var back = false;
    final e = await (db.select(
      db.jobEvents,
    )..where((x) => x.id.equals(mailMatchEventId(stepId)) & x.deleted.not())).getSingleOrNull();
    if (e != null && s.applicationId != null) {
      final a = await application(s.applicationId!);
      await remove(db.jobEvents, e.id);
      if (Stage.of(a.stage) == Stage.applied) {
        await moveTo(
          a.id,
          Stage.preparing,
          date: activityTime(DateTime.now()).substring(0, 10),
          summary: 'Undid the e-mail match: back to Preparing',
        );
        final now = await application(a.id);
        await save(db.jobApplications, now.copyWith(applied: const Value(null)), a.id);
        back = true;
      }
    }
    await remove(db.careerActivity, stepId);
    return back;
  });
}
