/// Help and tailoring (profile interview plan, Release 2): the same
/// five-part help as the interview's "I can't answer this" on every warning,
/// gap and stuck point in Udyoga (job fit, eligibility, interview practice
/// feedback, form answers, advert criteria); employer styles; mapping a job
/// advert's essential and desirable criteria to the person's own answers and
/// evidence; and weak-spot coaching in the honest feedback format.
///
/// Everything here works on the device without an AI. The help texts come
/// from the built-in library (assets/interview/questions.json), each with
/// its sources and how strong their evidence is. Draft answers are tagged
/// Suggested, and a suggestion never reaches a CV or a form until the person
/// confirms it (see [exportBlock]). Nothing here scores the person.
library;

import 'package:interview_engine/interview_engine.dart' show RoleProfile;

import '../db/database.dart';
import 'activity.dart' show activityTime;
import 'book.dart';
import 'eligibility.dart';
import 'evidence.dart' show keywords;
import 'json.dart';
import 'profile.dart';
import 'profile_interview.dart';
import 'visa_clock.dart';

// ---- Employer styles ----

/// The employer style ids, in the order the screens list them.
const employerStyleIds = ['nhs', 'civil', 'digital', 'private', 'project'];

final _nhsWords = RegExp(
  r'\bNHS\b|\bHSC\b|Health and Social Care|\bTrust\b|Integrated Care Board|\bICB\b|\bhospital',
  caseSensitive: false,
);
final _digitalWords = RegExp(
  r'\bEPR\b|\bEHR\b|\bEpic\b|\bCerner\b|electronic (patient|health) record|\binformatics\b|\bdigital\b'
  r'|clinical systems?',
  caseSensitive: false,
);
final _civilWords = RegExp(
  r'Civil Service|Success Profiles|Ministry of|Department (for|of)\b|Home Office|Cabinet Office|\bHMRC\b|\bDWP\b'
  r'|\bHM [A-Z]',
);

/// The employer style that fits a job: NHS digital and EPR when an NHS or
/// HSC post names a record system or digital work, project and programme
/// support by the title, then NHS trust, Civil Service, or private sector.
/// The person can always pick another.
String guessEmployerStyle({String title = '', String employer = '', String text = ''}) {
  final nhs = _nhsWords.hasMatch('$title $employer') || RegExp(r'\bNHS\b|Agenda for Change').hasMatch(text);
  if (nhs && (_digitalWords.hasMatch(title) || RegExp(r'\bEPR\b|\bEpic\b').hasMatch(text))) return 'digital';
  if (RegExp(r'\b(project|programme|PMO)\b', caseSensitive: false).hasMatch(title)) return 'project';
  if (nhs) return 'nhs';
  if (_civilWords.hasMatch('$title $employer $text')) return 'civil';
  return 'private';
}

/// The style to start the profile interview's help with: from the roles
/// and key words the person is aiming for, never a past employer. NHS
/// trust when nothing there points elsewhere, as for [HelpPoint] with no
/// job.
String styleForTargets(Targets t) {
  final text = [...t.roles, ...t.keywords].join(', ');
  final s = guessEmployerStyle(title: text, text: text);
  final private = RegExp(r'\b(Ltd|plc|private|commercial|retail|sales)\b', caseSensitive: false);
  return s == 'private' && !private.hasMatch(text) ? 'nhs' : s;
}

// ---- The person's own evidence ----

/// One piece of the person's own evidence, with how sure it is. [source]
/// is line (an evidence line), answer (a profile interview answer), story
/// (the story bank) or library (a built-in draft, always Suggested).
typedef OwnEvidence = ({String text, EvidenceTag tag, String source});

/// Interview answers that are the person's own business (time out of
/// work, a change of field, qualifications, and what they have not done
/// yet for a target role): shown to them, never sent to an AI.
const privateQuestionIds = {'past.gaps', 'past.change', 'past.qualifications', 'future.gap'};

/// The person's evidence: kept lines, interview answers and stories. A
/// line not yet confirmed, a suggested answer and a draft story are
/// Suggested, so they can be shown but never used as written evidence.
/// Answers in the Future layer are plans and gaps, not experience, so they
/// are never evidence.
///
/// [forAi] leaves out what is never sent to an AI: the answers in
/// [privateQuestionIds], and each story's situation, which often names
/// other people.
List<OwnEvidence> ownEvidence({
  Iterable<EvidenceLineRow> lines = const [],
  Iterable<InterviewAnswerRow> answers = const [],
  Iterable<Story> stories = const [],
  bool forAi = false,
}) => [
  for (final l in lines)
    if (!l.deleted && l.body.trim().isNotEmpty)
      (
        text: l.body.trim(),
        tag: exportBlock(l) == null ? EvidenceTag.of(l.tag) : EvidenceTag.suggested,
        source: 'line',
      ),
  for (final a in answers)
    if (!a.deleted &&
        a.status == 'answered' &&
        a.answer.trim().isNotEmpty &&
        a.layer != InterviewLayer.future.name &&
        !(forAi && privateQuestionIds.contains(a.questionId)))
      (
        text: [a.answer.trim(), ...followUpAnswers(a)].join(' '),
        tag: EvidenceTag.of(a.tag),
        source: 'answer',
      ),
  for (final s in stories)
    if (!s.deleted)
      (
        text: [
          s.title,
          if (!forAi) s.situation,
          s.task,
          s.action,
          s.result,
        ].map((t) => t.trim()).where((t) => t.isNotEmpty).join(' '),
        tag: s.confirmed ? EvidenceTag.said : EvidenceTag.suggested,
        source: 'story',
      ),
];

/// The words that tie a text to a criterion: its key words, and its
/// acronyms written in capitals (NHS, EPR, IT, GP), which are too short
/// to be key words but say the most.
Set<String> _terms(String text) => {
  ...keywords(text),
  for (final m in RegExp(r'\b[A-Z]{2,5}\b').allMatches(text)) m[0]!.toLowerCase(),
};

/// How many words of [want] are in [text].
int _overlap(Set<String> want, String text) => _terms(text).intersection(want).length;

/// The evidence that may fit [about], best first: the most shared words,
/// then the person's own words before suggestions. With two or more words
/// to go on, two must be shared, so one common word is not a match. A
/// match is a "may fit": the person checks it.
List<OwnEvidence> matchEvidence(String about, List<OwnEvidence> all, {int limit = 3}) {
  final want = _terms(about);
  if (want.isEmpty) return const [];
  final need = want.length >= 2 ? 2 : 1;
  final scored =
      [
        for (final e in all)
          if (_overlap(want, e.text) case final n when n >= need) (e: e, n: n),
      ]..sort((a, b) {
        final c = b.n.compareTo(a.n);
        if (c != 0) return c;
        return (a.e.tag == EvidenceTag.suggested ? 1 : 0).compareTo(b.e.tag == EvidenceTag.suggested ? 1 : 0);
      });
  return [for (final s in scored.take(limit)) s.e];
}

// ---- Help everywhere ----

/// A place the person is stuck: [helpId] names the library's help entry,
/// [asks] is what Udyoga flagged, in its own words ("Major gap: Epic
/// experience"), and [detail] any note that came with it. [jobTitle] and
/// [employer] frame the tailoring and are the only job details the AI is
/// sent; [style] is the employer style to show first ('' to guess it).
class HelpPoint {
  const HelpPoint(
    this.helpId, {
    required this.asks,
    this.detail = '',
    this.jobTitle = '',
    this.employer = '',
    this.style = '',
    this.advert = '',
  });

  final String helpId, asks, detail, jobTitle, employer, style;

  /// The advert's text, only to guess the employer style; never sent.
  final String advert;

  /// The style to show first: [style], else guessed from the job; with no
  /// job at all, NHS trust, the most common employer Udyoga helps with.
  String get guessedStyle => style.isNotEmpty
      ? style
      : '$jobTitle$employer$advert'.trim().isEmpty
      ? 'nhs'
      : guessEmployerStyle(title: jobTitle, employer: employer, text: advert);
}

/// The help entry for an eligibility line, or null when it needs none
/// (sponsorship offered, a standard line, or the person's own exclusion).
String? helpIdForEligibility(EligibilityKind k) => switch (k) {
  EligibilityKind.noSponsorship ||
  EligibilityKind.nationalsOnly ||
  EligibilityKind.rightToWork ||
  EligibilityKind.residence => 'help.eligibility.rights',
  EligibilityKind.clearance ||
  EligibilityKind.language ||
  EligibilityKind.localExperience => 'help.eligibility.condition',
  EligibilityKind.sponsorshipOffered ||
  EligibilityKind.sponsorshipBoilerplate ||
  EligibilityKind.excluded => null,
};

/// The hard rules that apply to a help entry or weak spot. They are not
/// settings: the screens name them so the person knows why Udyoga will not
/// go further.
const helpRules = <String, List<RedLine>>{
  'help.fit.gap': [RedLine.inflatedRole, RedLine.unmetEssential],
  'help.eligibility.rights': [RedLine.rightToWork],
  'help.eligibility.condition': [RedLine.unmetEssential],
  'help.practice.feedback': [RedLine.inventedFigure, RedLine.inflatedRole],
  'help.form.answer': [RedLine.unconfirmedSuggestion, RedLine.inventedFigure],
  'help.advert.criterion': [RedLine.unmetEssential, RedLine.inflatedRole],
  'gap': [RedLine.hiddenGap],
  'careerChange': [RedLine.inflatedRole],
  'noSectorExperience': [RedLine.inflatedRole],
  'overseasQualification': [RedLine.ukEquivalence],
  'thinEvidence': [RedLine.inventedFigure],
  'supportOnly': [RedLine.inflatedRole],
  'bandStep': [RedLine.unmetEssential],
  'manyDirections': [RedLine.noLabels],
  'rightToWork': [RedLine.rightToWork],
  'essentialUnmet': [RedLine.unmetEssential, RedLine.noPrediction],
};

/// Draft answers for [help] about [asks]: the person's own evidence that
/// fits first, with its own tag, then the library's drafts, which are
/// always Suggested and have [brackets] to fill in.
List<OwnEvidence> helpDrafts(LibraryQuestion help, String asks, List<OwnEvidence> own) => [
  ...matchEvidence(asks, own),
  for (final o in help.options) (text: o, tag: EvidenceTag.suggested, source: 'library'),
];

/// The AI's ideas that cross no hard rule against [evidence], the records
/// it was sent: an idea with a figure, a UK equivalence or a right to work
/// that is not in them, or a bigger part than any one record gives, is
/// dropped, never shown.
List<String> checkedIdeas(List<String> ideas, List<String> evidence) {
  final all = evidence.join('\n');
  bool safe(String idea) {
    final crossed = wordingRedLines(all, idea);
    if (crossed.any((r) => r != RedLine.inflatedRole)) return false;
    return crossed.isEmpty || evidence.any((e) => !wordingRedLines(e, idea).contains(RedLine.inflatedRole));
  }

  return [
    for (final i in ideas.map((i) => i.trim()))
      if (i.isNotEmpty && !i.contains(removedMark) && safe(i)) i,
  ];
}

/// What [withoutContacts] puts in place of a contact detail. An AI reply
/// that repeats it is never shown: it would read as a gap in the text.
const removedMark = '[removed]';

final _email = RegExp(r'[\w.+-]+@[\w-]+(\.[\w-]+)+');
final _url = RegExp(r'https?://\S+|www\.\S+', caseSensitive: false);

/// A phone number's shape: it starts with 0 or +, and has 10 or more
/// digits (checked in [_phones]), so year and number ranges such as
/// "2019 - 2020" or "1200 - 1500" are left alone.
final _phone = RegExp(r'(?<![\w.])\+?\(?\d[\d ()-]{8,24}\d');

/// Two plain numbers joined by a dash, such as "120000 - 150000": a range,
/// not a phone number.
final _range = RegExp(r'^\d{1,6}\s*-\s*\d{1,6}$');

const _letter = r'[A-Za-z\u00C0-\uFFFF]';

/// Any run of 10 or more digits (with spaces, brackets or dashes, with or
/// without a leading + or 0) is taken out, unless it is a number range.
String _phones(String t) => t.replaceAllMapped(_phone, (m) {
  final s = m[0]!;
  return RegExp(r'\d').allMatches(s).length >= 10 && !_range.hasMatch(s) ? removedMark : s;
});

/// Name parts that are also everyday words in work answers ("Ward Clerk",
/// "staff bank"): taken out only as part of the full name, never alone, so
/// the text around them stays readable.
const commonNameWords = {
  'bank', 'baker', 'bill', 'black', 'brown', 'care', 'case', 'chase', 'cook', 'dawn', 'day', 'dean', //
  'east', 'faith', 'field', 'grace', 'green', 'hall', 'hill', 'hope', 'house', 'joy', 'king', 'lane', //
  'little', 'long', 'major', 'mark', 'may', 'north', 'nurse', 'page', 'park', 'porter', 'price', 'rose', //
  'south', 'summer', 'west', 'white', 'will', 'winter', 'wood', 'ward', 'young',
};

/// [text] without contact details: e-mail addresses, web addresses, phone
/// numbers, and the [profile]'s own name, e-mail, phone, LinkedIn and
/// website. Each part of the name is taken out too when it has 3 or more
/// letters and is not an everyday word ([commonNameWords]). Used on
/// everything the help sends to an AI.
String withoutContacts(String text, {CandidateProfile? profile}) {
  var t = _phones(text.replaceAll(_email, removedMark).replaceAll(_url, removedMark));
  for (final v in [profile?.name, profile?.email, profile?.phone, profile?.linkedin, profile?.website]) {
    final s = v?.trim() ?? '';
    if (s.length >= 3) t = t.replaceAll(RegExp(RegExp.escape(s), caseSensitive: false), removedMark);
  }
  final parts = [
    for (final part in (profile?.name ?? '').split(RegExp(r'[\s,]+')))
      part.replaceAll(RegExp(r"[^A-Za-z\u00C0-\uFFFF'-]"), ''),
  ].where((p) => p.length >= 2).toList();
  // A name-like neighbour: a title, an initial, another part of the name
  // (or one already taken out).
  final others = [for (final p in parts) RegExp.escape(p), RegExp.escape(removedMark)].join('|');
  final near = '(?:Mr|Mrs|Ms|Miss|Mx|Dr|Prof)\\.?|[A-Z]\\.?|$others';
  for (final p in parts) {
    final word = RegExp.escape(p);
    final cap = p[0].toUpperCase() + p.substring(1);
    if (p.length >= 3 && !commonNameWords.contains(p.toLowerCase())) {
      t = t.replaceAll(RegExp('(?<!$_letter)$word(?!$_letter)', caseSensitive: false), removedMark);
    } else {
      // Everyday words ("Ward Clerk") and two-letter parts: taken out when
      // written with a capital and next to a title, an initial or another
      // part of the name ("Dr Brown", "Ward, J.").
      final c = RegExp.escape(cap);
      t = t.replaceAllMapped(
        RegExp(
          '(?<=(?:^|[^A-Za-z])(?:$near)[\\s,]{1,3})$c(?!$_letter)|(?<!$_letter)$c(?=[\\s,]{1,3}(?:$near)(?!$_letter))',
        ),
        (_) => removedMark,
      );
    }
  }
  return t;
}

// ---- Job-advert mapping ----

/// A criterion from an advert or person specification.
class AdvertCriterion {
  const AdvertCriterion(this.id, this.text, {this.essential = true});
  final String id, text;
  final bool essential;
}

/// The criteria of a saved role profile (read by the AI, then checked by
/// the person, or typed in).
List<AdvertCriterion> criteriaOfRole(RoleProfile p) => [
  for (final c in p.criteria)
    if (c.text.trim().isNotEmpty) AdvertCriterion(c.id, c.text.trim(), essential: c.essential),
];

final _modeHead = RegExp(
  r'^(essential|desirable)(\s+(criteria|requirements|skills|qualifications|experience))?\s*[:\-–]?\s*$',
  caseSensitive: false,
);
final _modeInline = RegExp(r'^(essential|desirable)(\s+criteria)?\s*[:\-–]\s*(.+)$', caseSensitive: false);

/// An (E) or (D) tag, or E or D in a person specification's column with
/// how it is assessed (A, I, T, P) after it, at the end of a line. Only
/// the end is matched, and only on lines of at most [_maxLine] characters,
/// so a long line from an advert cannot make the match slow.
final _tagged = RegExp(
  r'\s*(\(([EeDd]|[Ee]ssential|[Dd]esirable)\)|\s(E|D)(\s+[AITP](\s*[/,&]\s*[AITP]){0,3})?)\s*$',
);
const _maxLine = 300;
final _stopHead = RegExp(
  r'^(about (us|the role|the team|the job)|job (description|purpose|summary|overview)|main (duties|responsibilities)'
  r'|key (duties|responsibilities|tasks)|responsibilities|duties|benefits|how to apply|additional information'
  r'|what we offer|closing date|contact details?|salary|employer details|disclosure and barring'
  r'|documents to download|supporting documents|interview (date|arrangements)|apply (now|online)'
  r'|further information|informal (enquiries|visits))\b',
  caseSensitive: false,
);

/// Headings of an advert's contact block, which end the criteria only when
/// they are the whole line ("Address" alone, not "Address patients' queries").
final _stopLine = RegExp(
  r'^(employer (name|website|address)|name|job title|e-?mail( address)?|telephone( number)?|phone( number)?'
  r'|address|website|dbs( check)?)\s*:?$',
  caseSensitive: false,
);
final _categoryHead = RegExp(
  r'^(qualifications?|experience|skills( and abilities)?|knowledge|personal (qualities|attributes)|other'
  r'( requirements)?|values|education( and training)?|training|abilities|attributes|criteria)'
  r'(\s+and\s+\w+)?\s*:?$',
  caseSensitive: false,
);
final _requirementsHead = RegExp(
  r'^(requirements|person specification|you will (need|have)|what you (will )?need|the ideal candidate'
  r'( will have)?|about you|we are looking for)\b.*:?\s*$',
  caseSensitive: false,
);
final _specHead = RegExp(r'^person specification\b', caseSensitive: false);
final _bullet = RegExp(r'^\s*([-*•·▪●]|\d+[.)])\s+');

/// A line that is only contact details (an address, a number, a link) once
/// they are taken out.
bool _contactOnly(String line) {
  final rest = _phones(line.replaceAll(_email, ' ').replaceAll(_url, ' ')).replaceAll(removedMark, ' ');
  return RegExp('$_letter{2,}').allMatches(rest).length < 2;
}

/// The essential and desirable criteria in an advert's [text], read on
/// this device without an AI: lines under "Essential" and "Desirable"
/// headings, lines starting "Essential:" or "Desirable:", and, inside a
/// person specification, lines tagged (E) or (D), or E and D in its column.
/// With none of those, the bullet points under a heading such as
/// "Requirements" or "You will have" are read as essential. A heading such
/// as "Employer details", "Disclosure and Barring Service Check" or
/// "Documents to download" ends the criteria; lines that are only contact
/// details, and lines over 300 characters, are never criteria. Nothing the
/// advert does not say is added; at most 40 criteria.
List<AdvertCriterion> advertCriteria(String text) {
  final prepared = text
      .replaceAll('\r', '')
      .replaceAll(RegExp('[•·▪●]'), '\n• ')
      .replaceAllMapped(RegExp(r'(?<=\S)[ \t]+(?=(Essential|Desirable)( criteria)?:)'), (_) => '\n');
  final lines = [
    for (final raw in prepared.split('\n'))
      if (raw.length <= _maxLine) raw,
  ];
  final out = <AdvertCriterion>[];
  final seen = <String>{};
  void add(String raw, bool essential) {
    final t = raw.replaceFirst(_bullet, '').trim().replaceAll(RegExp(r'\s+'), ' ');
    if (t.split(' ').length < 2 || t.length > _maxLine || _contactOnly(t)) return;
    if (!seen.add(t.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), ''))) return;
    out.add(AdvertCriterion('a${out.length + 1}', t, essential: essential));
  }

  bool? mode;
  // Inside the person specification: after an Essential or Desirable
  // heading, a heading such as "Qualifications", or "Person specification",
  // until a heading that ends it.
  var inSpec = false;
  for (final raw in lines) {
    final line = raw.replaceFirst(_bullet, '').trim();
    if (line.isEmpty) continue;
    if (_modeHead.firstMatch(line) case final m?) {
      mode = m[1]!.toLowerCase() == 'essential';
      inSpec = true;
      continue;
    }
    if (_modeInline.firstMatch(line) case final m?) {
      mode = m[1]!.toLowerCase() == 'essential';
      inSpec = true;
      add(m[3]!, mode);
      continue;
    }
    if ((_stopHead.hasMatch(line) && line.split(' ').length <= 6) || _stopLine.hasMatch(line)) {
      mode = null;
      inSpec = false;
      continue;
    }
    if (_categoryHead.hasMatch(line) || _specHead.hasMatch(line)) {
      inSpec = true;
      continue;
    }
    if (inSpec) {
      if (_tagged.firstMatch(line) case final m?) {
        final before = line.substring(0, m.start).trim();
        if (before.split(' ').length >= 2) {
          add(before, (m[2] ?? m[3] ?? '').toLowerCase().startsWith('e'));
          continue;
        }
      }
    }
    if (mode != null) add(line, mode);
  }
  if (out.isNotEmpty) return out.take(40).toList();

  // No essential or desirable markers: the bullets under a requirements heading.
  var under = false;
  for (final raw in lines) {
    final line = raw.trim();
    if (line.isEmpty) continue;
    final bare = line.replaceFirst(_bullet, '');
    if ((_stopHead.hasMatch(bare) && bare.split(' ').length <= 6) || _stopLine.hasMatch(bare)) {
      under = false;
      continue;
    }
    if (_requirementsHead.hasMatch(line.replaceFirst(_bullet, '')) && !_bullet.hasMatch(line)) {
      under = true;
      continue;
    }
    if (!_bullet.hasMatch(line)) {
      if (under && line.length < 60 && !line.endsWith('.')) under = false;
      continue;
    }
    if (under) add(line, true);
  }
  return out.take(40).toList();
}

/// How well a criterion is evidenced in writing.
enum CriterionStatus {
  written('Written evidence that may fit: check it'),
  suggestedOnly('Only suggestions so far: confirm or replace them'),
  none('No written evidence yet');

  const CriterionStatus(this.label);
  final String label;
}

/// One criterion and the person's evidence for it. [usable] may go in a
/// statement; [suggested] may not until it is confirmed.
class CriterionMatch {
  const CriterionMatch(this.criterion, {this.usable = const [], this.suggested = const []});
  final AdvertCriterion criterion;
  final List<OwnEvidence> usable, suggested;

  CriterionStatus get status => usable.isNotEmpty
      ? CriterionStatus.written
      : suggested.isNotEmpty
      ? CriterionStatus.suggestedOnly
      : CriterionStatus.none;
}

/// Each criterion with the evidence that fits it, essentials first, then
/// in the advert's order.
List<CriterionMatch> mapAdvert(List<AdvertCriterion> criteria, List<OwnEvidence> own) {
  final usable = [
    for (final e in own)
      if (e.tag != EvidenceTag.suggested) e,
  ];
  final suggested = [
    for (final e in own)
      if (e.tag == EvidenceTag.suggested) e,
  ];
  return [
    for (final essential in const [true, false])
      for (final c in criteria)
        if (c.essential == essential)
          CriterionMatch(
            c,
            usable: matchEvidence(c.text, usable),
            suggested: matchEvidence(c.text, suggested, limit: 2),
          ),
  ];
}

/// The essential criteria with no written evidence.
List<AdvertCriterion> unmetEssentials(List<CriterionMatch> map) => [
  for (final m in map)
    if (m.criterion.essential && m.status != CriterionStatus.written) m.criterion,
];

/// A supporting statement to start from: one heading per criterion, in
/// the order mapped, with the person's own written evidence under it.
/// Where there is none, a STAR prompt in brackets to fill in. Suggestions
/// are never copied in (see [RedLine.unconfirmedSuggestion]).
String statementDraft(List<CriterionMatch> map) => [
  for (final m in map)
    [
      '${m.criterion.text} (${m.criterion.essential ? 'essential' : 'desirable'})',
      if (m.usable.isEmpty)
        '[No written evidence yet. Situation: one sentence. What I did: the steps I took myself. Result: what '
            'changed.]'
      else
        for (final e in m.usable) e.text,
    ].join('\n'),
].join('\n\n');

// ---- Weak spots ----

/// A weak spot found in the person's own records, and what it is about.
typedef WeakSpotFound = ({String id, String about});

const _monthNames = ['jan', 'feb', 'mar', 'apr', 'may', 'jun', 'jul', 'aug', 'sep', 'oct', 'nov', 'dec'];

/// The first and last month (counted from year 0) that a date on a profile
/// covers: "2018" is the whole of 2018; "2018-03", "2018-03-15", "Mar 2018",
/// "March 2018" and "03/2018" are March 2018. Null when it cannot be read.
({int first, int last})? _months(String s) {
  final t = s.trim().toLowerCase();
  ({int first, int last})? month(int year, int m) =>
      m >= 1 && m <= 12 ? (first: year * 12 + m - 1, last: year * 12 + m - 1) : null;
  if (RegExp(r'^(\d{4})$').firstMatch(t) case final m?) {
    final y = int.parse(m[1]!);
    return (first: y * 12, last: y * 12 + 11);
  }
  if (RegExp(r'^(\d{4})-(\d{1,2})(-\d{1,2})?$').firstMatch(t) case final m?) {
    return month(int.parse(m[1]!), int.parse(m[2]!));
  }
  if (RegExp(r'^([a-z]{3,9})\.?,? (\d{4})$').firstMatch(t) case final m?) {
    final i = _monthNames.indexOf(m[1]!.substring(0, 3));
    return i < 0 ? null : month(int.parse(m[2]!), i + 1);
  }
  if (RegExp(r'^(\d{1,2})[/.](\d{4})$').firstMatch(t) case final m?) {
    return month(int.parse(m[2]!), int.parse(m[1]!));
  }
  return null;
}

String _monthName(int i) =>
    '${const ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'][i % 12]} ${i ~/ 12}';

/// Times of six months or more between the jobs on [p] with no job, as
/// "from May 2019 to March 2020" (the first and last whole months without
/// work). A date given only as a year covers the whole year. When any job's
/// dates cannot be read, no gap is named: a job left out would look like
/// time without work.
List<String> employmentGaps(CandidateProfile p, {required String today}) {
  final now = _months(today)?.last;
  if (now == null) return const [];
  final spans = <({int s, int e})>[];
  for (final x in p.experience) {
    final start = _months(x.start), end = x.current ? (first: now, last: now) : _months(x.end);
    if (start == null || end == null) return const [];
    spans.add((s: start.first, e: end.last < start.first ? start.last : end.last));
  }
  spans.sort((a, b) => a.s.compareTo(b.s));
  final out = <String>[];
  int? reach;
  for (final x in spans) {
    if (reach != null && x.s - reach - 1 >= 6) {
      out.add('from ${_monthName(reach + 1)} to ${_monthName(x.s - 1)}');
    }
    reach = reach == null || x.e > reach ? x.e : reach;
  }
  return out;
}

final _none = RegExp(
  r"^(no|none|nope|n/?a|not applicable|never|nothing|i haven'?t|i have not)\b",
  caseSensitive: false,
);

/// A short answer that only says no ("No", "None really", "I haven't."),
/// not "No, but I took a year out".
bool _onlyNo(String answer) {
  final t = answer.trim();
  return t.split(RegExp(r'\s+')).length <= 5 &&
      _none.hasMatch(t) &&
      !RegExp(r'\b(but|except|apart|although|however|though|only)\b', caseSensitive: false).hasMatch(t);
}

final _healthOrPublic = RegExp(
  r'\bNHS\b|\bHSC\b|\bGP\b|\bICB\b|\bHMRC\b|\bDWP\b|health ?care|health (service|board|centre|authority)'
  r'|health and social care|public health|social care|care (home|assistant|worker)|home care|primary care'
  r'|hospital|hospice|clinic\b|clinical|surgery|nursing|pharmac|dental|dentist|medical'
  r'|\btrust\b|\bwards?\b|\bpatients?\b|\bcouncil\b|local authority'
  r'|civil service|government|ministry|department (for|of)\b',
  caseSensitive: false,
);

/// The weak spots Udyoga can see in the person's own records, without an
/// AI: a gap between jobs (or one they told the interview about), a change
/// of field they described, no health or public-sector work yet, two or
/// more story answers with no result, lines that only say "helped", a
/// right to work with an end date, and three or more target roles. Others
/// (an overseas qualification, a band step) the person picks themselves.
List<WeakSpotFound> detectWeakSpots({
  required InterviewLibrary library,
  required CandidateProfile profile,
  Iterable<InterviewAnswerRow> answers = const [],
  Iterable<EvidenceLineRow> lines = const [],
  required String today,
}) {
  final given = [
    for (final a in answers)
      if (!a.deleted && a.status == 'answered' && a.answer.trim().isNotEmpty) a,
  ];
  String? said(String questionId) {
    final a = given.where((a) => a.questionId == questionId).firstOrNull;
    return a == null || _onlyNo(a.answer) ? null : a.answer.trim();
  }

  final gaps = employmentGaps(profile, today: today);
  final stories = [
    for (final a in given)
      if (library.byId(a.questionId)?.isStory ?? false) a,
  ];
  final noResult = stories
      .where((a) => missingParts([a.answer, ...followUpAnswers(a)].join(' '), const ['result']).isNotEmpty)
      .length;
  final kept = [
    for (final l in lines)
      if (!l.deleted && l.strength != LineStrength.fact.name) LineStrength.of(l.strength),
  ];
  final roles = {for (final r in profile.targets.roles) r.toLowerCase().trim()}..remove('');
  final found = <WeakSpotFound>[
    if (gaps.isNotEmpty)
      (id: 'gap', about: 'Between your jobs: ${gaps.join('; ')}.')
    else if (said('past.gaps') != null)
      (id: 'gap', about: 'You told the interview about time out of paid work.'),
    if (said('past.change') != null) (id: 'careerChange', about: 'You told the interview you changed field.'),
    if (profile.experience.isNotEmpty &&
        !profile.experience.any((e) => _healthOrPublic.hasMatch('${e.organisation} ${e.title}')))
      (
        id: 'noSectorExperience',
        about: 'None of the jobs on your profile is in health or the public sector.',
      ),
    if (noResult >= 2)
      (id: 'thinEvidence', about: '$noResult of your answers say what you did but not what came of it.'),
    if (kept.where((s) => s == LineStrength.supported).length >= 2 &&
        !kept.any((s) => s == LineStrength.did || s == LineStrength.led))
      (id: 'supportOnly', about: 'Your kept lines say "helped" or "supported" without your own steps.'),
    if (visaClocks(profile.rights, today: today).isNotEmpty)
      (id: 'rightToWork', about: 'Your right to work on your profile has an end date.'),
    if (roles.length >= 3)
      (id: 'manyDirections', about: 'Your target roles: ${profile.targets.roles.join(', ')}.'),
  ];
  return [
    for (final f in found)
      if (library.weakSpot(f.id) != null) f,
  ];
}

final _hideGap = RegExp(
  r"\b(hid(e|es|ing|den)|cover(s|ed|ing)? up|leav(e|es|ing) (out|off)|left (out|off)|skip(s|ped|ping)?"
  r"|omit(s|ted|ting)?|drop(s|ped|ping)?|(don'?t|not|won'?t|never) (mention|say|show))\b[^.;]{0,30}\bgaps?\b"
  r"|\b(leav(e|es|ing)|left|keep(s|ing)?|kept)\b[^.;]{0,20}\bgaps?\b[^.;]{0,15}\b(out|off)\b"
  r'|\b(stretch(es|ed|ing)?|extend(s|ed|ing)?|chang(e|es|ed|ing)|mov(e|es|ed|ing)|adjust(s|ed|ing)?'
  r'|fudg(e|es|ed|ing)|round(s|ed|ing)?|alter(s|ed|ing)?|tweak(s|ed|ing)?|shift(s|ed|ing)?)\b[^.;]{0,20}\bdates?\b'
  r"|\b(say|says|said|saying|put|puts|putting|claim(s|ed|ing)?|write|writing|show|pretend(ing)?)\b[^.;]{0,15}"
  r'\bstill\b[^.;]{0,40}\buntil\b',
  caseSensitive: false,
);
final _prediction = RegExp(
  r'\b(guarantee[sd]?|certain to (get|be)|definitely (get|be offered|be shortlisted)|bound to (get|be)'
  r'|will (get|be offered) the (job|post|role))\b',
  caseSensitive: false,
);
final _negation = RegExp(
  r"\b(not|never|no(?! doubt)|nothing|nobody|none|cannot|can['’]?t|don['’]?t|doesn['’]?t|didn['’]?t|won['’]?t|isn['’]?t"
  r"|wasn['’]?t|hasn['’]?t|haven['’]?t|wouldn['’]?t|rather than|instead of|without)\b",
  caseSensitive: false,
);

/// Whether the words at [start] in [text] are said in the negative ("I am
/// not a British citizen", "Rather than hide the gap", "Nothing is
/// guaranteed"): a negative word earlier in the same clause.
bool _negatedAt(String text, int start) {
  final clause = text.substring(start > 60 ? start - 60 : 0, start).split(RegExp(r'[.;:!?,]')).last;
  return _negation.hasMatch(clause);
}

/// Whether [text] says what [words] match, and not only in the negative.
bool _affirms(RegExp words, String text) => words.allMatches(text).any((m) => !_negatedAt(text, m.start));

/// The hard rules the person's own view of a weak spot would cross: hiding
/// a gap, or a prediction. Said in the negative ("Rather than hide the gap,
/// I give the real dates") they are kept. Udyoga does not keep such a view,
/// and says which rule applies.
List<RedLine> narrativeRedLines(String view, String evidence) => [
  if (_affirms(_hideGap, view)) RedLine.hiddenGap,
  if (_affirms(_prediction, view)) RedLine.noPrediction,
];

/// What in the person's view their [evidence] (everything they have said,
/// their profile included) does not show yet: a figure, leading, a UK
/// equivalence or a right to work. Kept, as the view is theirs, but worth
/// checking. A claim said in the negative ("My degree has not been compared
/// with a UK degree") is not one.
List<RedLine> narrativeChecks(String view, String evidence) => [
  for (final r in wordingRedLines(evidence, view))
    if (r == RedLine.inventedFigure || r == RedLine.inflatedRole) r,
  if (_affirms(ukEquivalenceWords, view) && !ukEquivalenceWords.hasMatch(evidence)) RedLine.ukEquivalence,
  if (_affirms(rightToWorkWords, view) && !rightToWorkWords.hasMatch(evidence)) RedLine.rightToWork,
];

/// The person's own view of one weak spot.
typedef WeakSpotView = ({String view, String changed});

/// The longest view kept, in characters.
const weakSpotViewMax = 2000;

/// The help's records on the book: the employer style picked (with no job)
/// and the person's own views of their weak spots, one synced pref each, so
/// two devices changing different views never lose one.
extension InterviewHelpBook on CareerBook {
  static const styleKey = 'udyoga.interview.style';

  /// Release 2's first build kept every view in this one pref; it is read
  /// still, and each view moves to its own key when next saved.
  static const oldWeakSpotsKey = 'udyoga.interview.weakSpots';
  static String weakSpotKey(String id) => 'udyoga.interview.weakSpot.$id';

  /// The employer style last picked, or '' to guess it.
  Future<String> interviewStyle() => pref<String>(styleKey, '');

  Future<void> setInterviewStyle(String id) => setPref(styleKey, id);

  /// The views of the weak spots in [ids] (every weak spot in the library).
  Future<Map<String, WeakSpotView>> weakSpotViews(Iterable<String> ids) async {
    WeakSpotView? of(Object? v) => v is Map && str(v['view']).trim().isNotEmpty
        ? (view: str(v['view']), changed: str(v['changed']))
        : null;
    final old = await pref<Map<String, Object?>>(oldWeakSpotsKey, const {});
    final out = <String, WeakSpotView>{};
    for (final id in ids) {
      final v = of(await pref<Map<String, Object?>>(weakSpotKey(id), const {})) ?? of(old[id]);
      if (v != null) out[id] = v;
    }
    return out;
  }

  /// Keeps [view], the person's own way of telling weak spot [id] (at most
  /// [weakSpotViewMax] characters), unless it crosses a hard rule: then
  /// nothing is kept and the rules are returned, so the screen can name
  /// them.
  Future<List<RedLine>> saveWeakSpotView(
    String id,
    String view, {
    required String evidence,
    DateTime? now,
  }) async {
    final crossed = narrativeRedLines(view, evidence);
    if (crossed.isNotEmpty) return crossed;
    final t = view.trim();
    await setPref(weakSpotKey(id), {
      'view': t.length > weakSpotViewMax ? t.substring(0, weakSpotViewMax) : t,
      'changed': activityTime(now ?? DateTime.now()),
    });
    // Moved: the old shared pref no longer holds this view.
    final old = await pref<Map<String, Object?>>(oldWeakSpotsKey, const {});
    if (old.containsKey(id)) await setPref(oldWeakSpotsKey, {...old}..remove(id));
    return const [];
  }
}
