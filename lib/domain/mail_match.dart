/// Confirmation e-mails (plan A3, step log): when a portal or employer
/// writes to say an application was received, the mail is matched to the
/// application by its reference, the job title, the employer and the site
/// it came from. A match is logged on the application with the reasons
/// ("matched because …"), linked to the confirmation page seen in Udyoga's
/// browser when there is one. Each match can be undone.
///
/// A sender's name and the words of a mail can be forged, so a match moves
/// the application to Applied (while it is still being prepared) only on
/// strong signs: a reference of five or more characters with a digit in
/// it, or the reference or job title from an address on the employer's own
/// site or the site applied on (not a job site many employers share).
/// Weaker fits are logged as a suggestion for the person to confirm ("Yes,
/// I applied") or drop ("Not this one"); nothing moves until they do.
///
/// No guessing: a mail that fits two applications equally, names another
/// employer, or fits one only by a weak sign is left alone. The mail itself
/// is never kept; only the sender's site and the reasons go into the step.
library;

import 'dart:convert';

import 'package:brahma_core/brahma_core.dart' show niceDate;
import 'package:crypto/crypto.dart' as crypto;
import 'package:drift/drift.dart';

import '../db/database.dart';
import 'activity.dart';
import 'book.dart';
import 'employer_notes.dart' show employerKeyOf, isSocialSite;
import 'mail.dart';
import 'pipeline.dart';

/// Whether a subject line could be a confirmation, so the mail is worth
/// reading in full. Headers only; most mail fails this.
bool mightConfirm(String subject) =>
    RegExp(r'applica|applying|received|confirm|acknowledg|submitted', caseSensitive: false).hasMatch(subject);

/// The most of a mail's text that is looked at to match it.
const maxMatchChars = 20000;

final _confirmation = RegExp(
  r'thank(s| you) for (your )?(application|applying)'
  r'|(received|receipt of) your application'
  r'|application (has been |was )?(received|submitted|sent|successful(ly)? (sent|submitted))'
  r'|acknowledg(e|ement|ing)( of)? (your )?application'
  r'|(application|submission) confirmation'
  r'|confirm(ation)? (of |that )?(we have received )?your application'
  r'|we have received your application',
  caseSensitive: false,
);

/// An outcome, not a confirmation: these mails are about the next step.
final _outcome = RegExp(
  r'unfortunately|not been (shortlisted|successful|selected)|\bunsuccessful\b|regret to'
  r'|have not been selected|not been taken forward|not (be )?(taking|progressing) your application'
  r'|(decided|unable) not to (progress|proceed|take)|decided not to progress|will not be progressing'
  r'|not to progress your application|no longer being considered'
  r'|invit(e|ation|ing) you to (an |attend (an )?)?(interview|assessment)|interview invitation'
  r'|shortlisted for (an )?interview|offer of employment|conditional offer',
  caseSensitive: false,
);

/// Whether [subject] and the start of [body] say an application was
/// received, and nothing about an outcome.
bool looksLikeConfirmation(String subject, String body) {
  final head = '$subject\n${body.length > 2000 ? body.substring(0, 2000) : body}';
  return _confirmation.hasMatch(head) && !_outcome.hasMatch(head);
}

/// Job sites many employers share: a mail from one of them says nothing
/// about which employer it is for.
const sharedPortals = [
  'jobs.nhs.uk',
  'service.gov.uk',
  'myworkdayjobs.com',
  'indeed.com',
  'indeed.co.uk',
  'indeedemail.com',
  'reed.co.uk',
  'trac.jobs',
];

/// Whether [hostOrEmail] is on a [sharedPortals] site.
bool isSharedPortal(String hostOrEmail) {
  final h = _host(hostOrEmail);
  return sharedPortals.any((p) => h == p || h.endsWith('.$p'));
}

String _host(String hostOrEmail) => (hostOrEmail.contains('@') ? hostOrEmail.split('@').last : hostOrEmail)
    .toLowerCase()
    .trim()
    .replaceFirst(RegExp(r'^www\.'), '');

/// The site an address or host belongs to: jobs.nhs.uk for
/// noreply@jobs.nhs.uk and www.jobs.nhs.uk; example.com for
/// careers.example.com. Each GOV.UK service (x.service.gov.uk, including
/// GOV.UK Notify's notifications.service.gov.uk) is a site of its own.
String siteOf(String hostOrEmail) {
  final h = _host(hostOrEmail);
  final parts = h.split('.').where((p) => p.isNotEmpty).toList();
  if (parts.length <= 2) return parts.join('.');
  if (h.endsWith('.service.gov.uk')) return parts.sublist(parts.length - 4).join('.');
  const second = {'co', 'org', 'nhs', 'gov', 'ac', 'ltd', 'plc', 'net', 'sch', 'police', 'mod'};
  final n = second.contains(parts[parts.length - 2]) ? 3 : 2;
  return parts.sublist(parts.length - n).join('.');
}

String _plain(String s) => ' ${s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim()} ';

/// Whether [plain] (from [_plain]) names [phrase] as whole words.
bool _has(String plain, String phrase) {
  final p = _plain(phrase).trim();
  return p.length >= 3 && plain.contains(' $p ');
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

/// Whether employers [a] and [b] are the same by name.
bool _sameEmployer(String a, String b) {
  final x = {for (final f in _forms(a)) _plain(f).trim()};
  final y = {for (final f in _forms(b)) _plain(f).trim()};
  return x.any((f) => y.any((g) => f == g || f.contains(g) || g.contains(f)));
}

/// Words that make a job title another, longer one ("Senior Ward Clerk",
/// "Ward Clerk Supervisor").
const _before = {
  'senior',
  'junior',
  'lead',
  'chief',
  'principal',
  'head',
  'deputy',
  'assistant',
  'trainee',
  'apprentice',
  'specialist',
  'advanced',
  'associate',
  'graduate',
  'interim',
  'acting',
  'locum',
};
const _after = {
  'manager',
  'supervisor',
  'lead',
  'leader',
  'assistant',
  'apprentice',
  'trainee',
  'coordinator',
};

/// Whether [plain] names [title] at least once on its own, not as part of
/// a longer title.
bool _namesTitleAlone(String plain, String title) {
  final p = _plain(title).trim();
  if (p.length < 3) return false;
  final words = plain.trim().split(' ');
  final t = p.split(' ');
  for (var i = 0; i + t.length <= words.length; i++) {
    var same = true;
    for (var k = 0; k < t.length && same; k++) {
      same = words[i + k] == t[k];
    }
    if (!same) continue;
    final prev = i > 0 ? words[i - 1] : '';
    final next = i + t.length < words.length ? words[i + t.length] : '';
    if (!_before.contains(prev) && !_after.contains(next)) return true;
  }
  return false;
}

/// Whether the receiving mail server says the sender's address passed its
/// DKIM or SPF check for the sender's own site. An extra sign only: many
/// servers do not add the header.
bool senderVerified(MailItem m) {
  final r = m.authResults.toLowerCase();
  final sender = siteOf(m.from);
  if (r.isEmpty || sender.isEmpty) return false;
  final domains = [
    for (final x in RegExp(r'dkim=pass[^;]*?header\.[di]=@?([a-z0-9.-]+)').allMatches(r)) x.group(1)!,
    for (final x in RegExp(r'spf=pass[^;]*?smtp\.mailfrom=(?:[^@\s;]*@)?([a-z0-9.-]+)').allMatches(r))
      x.group(1)!,
  ];
  return domains.any((d) => siteOf(d) == sender);
}

/// A confirmation e-mail matched to an application, and why. [sure] when
/// the signs are strong enough to move the application; otherwise it is a
/// suggestion for the person to confirm.
class MailMatch {
  const MailMatch(this.application, this.because, {this.sure = false});
  final JobApplication application;

  /// The reasons, in plain words, strongest first.
  final List<String> because;
  final bool sure;
}

/// The application in [applications] that [m] confirms, or null when none
/// fits well enough or two fit equally.
///
/// [employerSites] adds, by application id, the sites of the employer's
/// own pages (the job's page, its employer brief); the site of the
/// application's own address counts without it. [knownEmployers] are the
/// employers of all the applications: a mail naming another of them, and
/// not this one, is not matched to this one.
MailMatch? matchConfirmation(
  MailItem m,
  Iterable<JobApplication> applications, {
  Map<String, Set<String>> employerSites = const {},
  Iterable<String> knownEmployers = const [],
}) {
  final body = m.body.length > maxMatchChars ? m.body.substring(0, maxMatchChars) : m.body;
  final text = _plain('${m.subject}\n$body');
  final withName = _plain('${m.fromName}\n${m.subject}\n$body');
  final raw = '${m.subject}\n$body';
  final sender = siteOf(m.from);
  final shared = isSharedPortal(m.from);
  final verified = senderVerified(m);
  final apps = applications.toList();
  final named = [
    for (final k in {...knownEmployers, for (final a in apps) a.company})
      if (k.trim().isNotEmpty && _forms(k).any((f) => _has(withName, f))) k,
  ];
  final found = <({MailMatch match, int score})>[];
  for (final a in apps) {
    final because = <String>[];
    var score = 0;
    final ref = a.reference.trim();
    final quoted =
        ref.length >= 3 &&
        RegExp('(?<![A-Za-z0-9])${RegExp.escape(ref)}(?![A-Za-z0-9])', caseSensitive: false).hasMatch(raw);
    // A short reference, or one without a digit, is too easy to share or
    // guess to count alone.
    final strongRef = quoted && ref.length >= 5 && RegExp(r'\d').hasMatch(ref);
    if (quoted) {
      because.add('it quotes your reference $ref');
      score += strongRef ? 8 : 3;
    }
    var title = _forms(a.title).where((t) => _namesTitleAlone(text, t)).firstOrNull;
    // Another application's longer title ("Senior Ward Clerk") named in the
    // mail is that one's, not this one's.
    if (title != null &&
        apps.any(
          (b) =>
              b.id != a.id &&
              _plain(b.title).length > _plain(title!).length &&
              _plain(b.title).contains(_plain(title).trim()) &&
              _has(text, b.title),
        )) {
      title = null;
    }
    if (title != null) {
      because.add('it names the job, $title');
      score += 3;
    }
    final employer = _forms(a.company).where((c) => _has(withName, c)).firstOrNull;
    if (employer != null) {
      because.add('it names the employer, $employer');
      score += 2;
    }
    // A mail naming another employer, and not this one, is not this one's.
    if (!strongRef && employer == null && named.any((k) => !_sameEmployer(k, a.company))) continue;
    final applied = Uri.tryParse(a.url)?.host ?? '';
    final own = {
      if (applied.isNotEmpty && !isSharedPortal(applied) && !isSocialSite(a.url)) siteOf(applied),
      ...?employerSites[a.id],
    };
    final bySite = !shared && sender.isNotEmpty && own.contains(sender);
    if (bySite) {
      because.add(
        applied.isNotEmpty && siteOf(applied) == sender
            ? 'it came from $sender, the site you applied on'
            : "it came from $sender, the employer's own site",
      );
      score += 2;
    }
    final byPortal = shared && applied.isNotEmpty && siteOf(applied) == sender;
    if (byPortal) {
      because.add('it came from $sender, the job site you applied on (many employers use it)');
      score += 1;
    }
    if (verified && (bySite || byPortal)) {
      because.add("the mail server checked that it really came from $sender");
      score += 1;
    }
    final sure = strongRef || ((quoted || title != null) && bySite);
    // On a shared job site, the employer or the reference must be named.
    final maybe =
        (title != null && employer != null) || (quoted && (employer != null || title != null || byPortal));
    if (sure || maybe) found.add((match: MailMatch(a, because, sure: sure), score: score));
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

/// The start of a suggested match's step title.
const possibleMatchTitle = 'Possible confirmation e-mail';

/// Whether [step] is a suggested match still waiting for the person.
bool isMailSuggestion(ActivityStep step) =>
    step.kind == ActivityKind.mailMatched.name && step.title.startsWith(possibleMatchTitle);

/// Confirmation mails on the candidate's records.
extension MailMatchBook on CareerBook {
  /// Applications that are still open, the ones a confirmation can be for.
  Future<List<JobApplication>> openApplications() => (db.select(
    db.jobApplications,
  )..where((a) => a.deleted.not() & a.stage.isIn(Stage.openStages.map((s) => s.id)))).get();

  /// The sites linked to each open application: its job's page and the
  /// employer brief's own pages (not shared job sites or social sites).
  Future<Map<String, Set<String>>> employerSitesOf(List<JobApplication> apps) async {
    final out = <String, Set<String>>{};
    for (final a in apps) {
      final urls = <String>[
        if (a.jobId != null)
          (await (db.select(db.jobListings)..where((j) => j.id.equals(a.jobId!))).getSingleOrNull())?.url ??
              '',
        if (a.company.trim().isNotEmpty)
          for (final n in await (db.select(
            db.careerEmployerNotes,
          )..where((n) => n.deleted.not() & n.employerKey.equals(employerKeyOf(a.company)))).get())
            n.sourceUrl,
      ];
      out[a.id] = {
        for (final u in urls)
          if (Uri.tryParse(u)?.host case final h? when h.isNotEmpty && !isSharedPortal(h) && !isSocialSite(u))
            siteOf(h),
      };
    }
    return out;
  }

  /// The sites confirmations for open applications are likely to come
  /// from (the sites applied on and the employers' own), so the mail check
  /// reads mail from them first.
  Future<Set<String>> confirmationSites() async {
    final apps = await openApplications();
    return {
      for (final a in apps)
        if (Uri.tryParse(a.url)?.host case final h? when h.isNotEmpty) siteOf(h),
      for (final s in (await employerSitesOf(apps)).values) ...s,
    };
  }

  /// Matches each of [mails] that reads like a confirmation to an open
  /// application and logs it ([recordMailMatch]). A mail that cannot be
  /// read is skipped. Returns one line per new match, for the person to see.
  Future<List<String>> matchConfirmationMails(Iterable<MailItem> mails) async {
    final out = <String>[];
    final known = [
      for (final a in await (db.select(db.jobApplications)..where((a) => a.deleted.not())).get()) a.company,
    ];
    for (final m in mails) {
      try {
        if (!looksLikeConfirmation(m.subject, m.body)) continue;
        final open = await openApplications();
        final match = matchConfirmation(
          m,
          open,
          employerSites: await employerSitesOf(open),
          knownEmployers: known,
        );
        if (match == null) continue;
        final r = await recordMailMatch(m, match);
        if (r == null) continue;
        final a = match.application;
        final job = a.company.isEmpty ? a.title : '${a.title} at ${a.company}';
        out.add(
          match.sure
              ? 'A confirmation e-mail was matched to $job${r.moved ? ' and it moved to Applied' : ''}. '
                    'Its steps say why, with Undo.'
              : 'An e-mail may confirm your application for $job. Check it on the application: Yes, I applied, '
                    'or Not this one.',
        );
      } on Object {
        // One mail that cannot be matched never stops the others.
        continue;
      }
    }
    return out;
  }

  /// Logs [m] as a mailMatched step on the matched application, with the
  /// reasons, linked to the latest confirmation page seen for it. A sure
  /// match moves the application to Applied when it is still being
  /// prepared; a suggestion waits for [confirmMailMatch]. Null when this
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
    final move = match.sure && Stage.of(a.stage).index < Stage.applied.index;
    final sender = siteOf(m.from);
    await addStep(
      ActivityKind.mailMatched,
      match.sure ? 'Confirmation e-mail: ${a.title}' : '$possibleMatchTitle: ${a.title}',
      detail: [
        match.sure
            ? 'Matched because ${match.because.join('; ')}.'
            : 'It may confirm this application because ${match.because.join('; ')}. Check it: Yes, I applied, '
                  'or Not this one.',
        if (sender.isNotEmpty) 'From: $sender',
        if (page != null) 'Confirms the confirmation page you saw on ${niceDate(page.at.substring(0, 10))}.',
        if (move) 'Moved to Applied.',
      ].join('\n'),
      applicationId: a.id,
      at: at,
      id: id,
      linkedId: page?.id,
    );
    if (move) await _moveToApplied(a.id, id, at);
    return (id: id, moved: move);
  });

  Future<void> _moveToApplied(String applicationId, String stepId, DateTime at) => moveTo(
    applicationId,
    Stage.applied,
    date: activityTime(at).substring(0, 10),
    at: activityTime(at).substring(0, 16),
    summary: 'Confirmation e-mail received',
    eventId: mailMatchEventId(stepId),
  );

  /// "Yes, I applied" on a suggested match [stepId]: it becomes a match,
  /// and the application moves to Applied when it is still being prepared.
  /// Returns whether it moved.
  Future<bool> confirmMailMatch(String stepId) => db.transaction(() async {
    final s = await (db.select(db.careerActivity)..where((x) => x.id.equals(stepId))).getSingleOrNull();
    if (s == null || s.deleted || !isMailSuggestion(s) || s.applicationId == null) return false;
    final a = await application(s.applicationId!);
    final move = Stage.of(a.stage).index < Stage.applied.index;
    final lines = s.detail.split('\n');
    final why = lines.first
        .replaceFirst('It may confirm this application because ', 'You confirmed it. It matched because ')
        .replaceFirst(RegExp(r' Check it: .*$'), '');
    await save(
      db.careerActivity,
      s.copyWith(
        title: s.title.replaceFirst(possibleMatchTitle, 'Confirmation e-mail'),
        detail: [why, ...lines.skip(1), if (move) 'Moved to Applied.'].join('\n'),
      ),
      s.id,
    );
    if (move) await _moveToApplied(a.id, s.id, DateTime.now());
    return move;
  });

  /// Undoes match [stepId] ("Not this one" on a suggestion): the step goes
  /// (and stays gone: the same mail is not matched again). An application
  /// it moved to Applied goes back to Preparing, and its Applied event
  /// goes, unless it has moved on since; then both stay. Returns whether
  /// the stage went back.
  Future<bool> undoMailMatch(String stepId) => db.transaction(() async {
    final s = await (db.select(db.careerActivity)..where((x) => x.id.equals(stepId))).getSingleOrNull();
    if (s == null || s.deleted) return false;
    var back = false;
    final e = await (db.select(
      db.jobEvents,
    )..where((x) => x.id.equals(mailMatchEventId(stepId)) & x.deleted.not())).getSingleOrNull();
    if (e != null && s.applicationId != null) {
      final a = await application(s.applicationId!);
      if (Stage.of(a.stage) == Stage.applied) {
        await remove(db.jobEvents, e.id);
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
