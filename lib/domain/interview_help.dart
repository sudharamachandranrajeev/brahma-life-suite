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

// ---- The person's own evidence ----

/// One piece of the person's own evidence, with how sure it is. [source]
/// is line (an evidence line), answer (a profile interview answer), story
/// (the story bank) or library (a built-in draft, always Suggested).
typedef OwnEvidence = ({String text, EvidenceTag tag, String source});

/// The person's evidence: kept lines, interview answers and stories. A
/// line not yet confirmed, a suggested answer and a draft story are
/// Suggested, so they can be shown but never used as written evidence.
List<OwnEvidence> ownEvidence({
  Iterable<EvidenceLineRow> lines = const [],
  Iterable<InterviewAnswerRow> answers = const [],
  Iterable<Story> stories = const [],
}) => [
  for (final l in lines)
    if (!l.deleted && l.body.trim().isNotEmpty)
      (
        text: l.body.trim(),
        tag: exportBlock(l) == null ? EvidenceTag.of(l.tag) : EvidenceTag.suggested,
        source: 'line',
      ),
  for (final a in answers)
    if (!a.deleted && a.status == 'answered' && a.answer.trim().isNotEmpty)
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
          s.situation,
          s.task,
          s.action,
          s.result,
        ].map((t) => t.trim()).where((t) => t.isNotEmpty).join(' '),
        tag: s.confirmed ? EvidenceTag.said : EvidenceTag.suggested,
        source: 'story',
      ),
];

/// How many key words of [want] are in [text].
int _overlap(Set<String> want, String text) => keywords(text).intersection(want).length;

/// The evidence that fits [about], best first: the most shared key words,
/// then the person's own words before suggestions. A long criterion needs
/// two shared words, so one common word does not count as a match.
List<OwnEvidence> matchEvidence(String about, List<OwnEvidence> all, {int limit = 3}) {
  final want = keywords(about);
  if (want.isEmpty) return const [];
  final need = want.length >= 4 ? 2 : 1;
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

final _email = RegExp(r'[\w.+-]+@[\w-]+(\.[\w-]+)+');
final _url = RegExp(r'https?://\S+|www\.\S+', caseSensitive: false);
final _phone = RegExp(r'\+?\d[\d ()-]{8,}\d');

/// [text] without contact details: e-mail addresses, web addresses, phone
/// numbers, and the [profile]'s own name, e-mail, phone, LinkedIn and
/// website. Used on everything the help sends to an AI.
String withoutContacts(String text, {CandidateProfile? profile}) {
  var t = text.replaceAll(_email, '[removed]').replaceAll(_url, '[removed]').replaceAll(_phone, '[removed]');
  for (final v in [profile?.name, profile?.email, profile?.phone, profile?.linkedin, profile?.website]) {
    final s = v?.trim() ?? '';
    if (s.length >= 3) t = t.replaceAll(RegExp(RegExp.escape(s), caseSensitive: false), '[removed]');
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
final _tagged = RegExp(
  r'^(.+?)\s*(\((E|D|essential|desirable)\)|\s(E|D)(\s+[AITP](\s*[/,&]\s*[AITP])*)?)\s*$',
  caseSensitive: false,
);
final _stopHead = RegExp(
  r'^(about (us|the role|the team|the job)|job (description|purpose|summary|overview)|main (duties|responsibilities)'
  r'|key (duties|responsibilities|tasks)|responsibilities|duties|benefits|how to apply|additional information'
  r'|what we offer|closing date|contact details?|salary)\b',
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
final _bullet = RegExp(r'^\s*([-*•·▪●]|\d+[.)])\s+');

/// The essential and desirable criteria in an advert's [text], read on
/// this device without an AI: lines under "Essential" and "Desirable"
/// headings, lines starting "Essential:" or "Desirable:", and lines tagged
/// (E) or (D), or E and D in a person specification's column. With none of
/// those, the bullet points under a heading such as "Requirements" or
/// "You will have" are read as essential. Nothing the advert does not say
/// is added; at most 40 criteria.
List<AdvertCriterion> advertCriteria(String text) {
  final prepared = text
      .replaceAll('\r', '')
      .replaceAll(RegExp(r'\s*[•·▪●]\s*'), '\n• ')
      .replaceAllMapped(RegExp(r'(?<=\S)\s+(?=(Essential|Desirable)(\s+criteria)?\s*:)'), (_) => '\n');
  final out = <AdvertCriterion>[];
  final seen = <String>{};
  void add(String raw, bool essential) {
    final t = raw.replaceFirst(_bullet, '').trim().replaceAll(RegExp(r'\s+'), ' ');
    if (t.split(' ').length < 2 || t.length > 300) return;
    if (!seen.add(t.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), ''))) return;
    out.add(AdvertCriterion('a${out.length + 1}', t, essential: essential));
  }

  bool? mode;
  for (final raw in prepared.split('\n')) {
    final line = raw.replaceFirst(_bullet, '').trim();
    if (line.isEmpty) continue;
    if (_modeHead.firstMatch(line) case final m?) {
      mode = m[1]!.toLowerCase() == 'essential';
      continue;
    }
    if (_modeInline.firstMatch(line) case final m?) {
      mode = m[1]!.toLowerCase() == 'essential';
      add(m[3]!, mode);
      continue;
    }
    if (_stopHead.hasMatch(line) && line.split(' ').length <= 6) {
      mode = null;
      continue;
    }
    if (_categoryHead.hasMatch(line)) continue;
    if (_tagged.firstMatch(line) case final m? when m[1]!.split(' ').length >= 2) {
      final mark = (m[3] ?? m[4] ?? '').toLowerCase();
      add(m[1]!, mark.startsWith('e'));
      continue;
    }
    if (mode != null) add(line, mode);
  }
  if (out.isNotEmpty) return out.take(40).toList();

  // No essential or desirable markers: the bullets under a requirements heading.
  var under = false;
  for (final raw in prepared.split('\n')) {
    final line = raw.trim();
    if (line.isEmpty) continue;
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
  written('Written evidence'),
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

int? _month(String s) {
  final m = RegExp(r'^(\d{4})(?:-(\d{1,2}))?').firstMatch(s.trim());
  if (m == null) return null;
  return int.parse(m[1]!) * 12 + (int.tryParse(m[2] ?? '') ?? 1) - 1;
}

String _monthName(int i) =>
    '${const ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'][i % 12]} ${i ~/ 12}';

/// Times of six months or more between the jobs on [p] with no job, as
/// "from May 2019 to March 2020" (the first and last whole months without
/// work). Jobs without a readable start date are left out.
List<String> employmentGaps(CandidateProfile p, {required String today}) {
  final now = _month(today)!;
  final spans = [
    for (final e in p.experience)
      if (_month(e.start) case final s?) (s: s, e: e.current ? now : (_month(e.end) ?? s)),
  ]..sort((a, b) => a.s.compareTo(b.s));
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
  r"^\s*(no|none|nope|n/?a|not applicable|never|i haven'?t|i have not)\b",
  caseSensitive: false,
);
final _healthOrPublic = RegExp(
  r'\bNHS\b|\bHSC\b|health|hospital|clinic|surgery|\bGP\b|care\b|trust\b|council|civil service|government|ministry'
  r'|department|pharmac|dental|medical',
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
    return a == null || _none.hasMatch(a.answer) ? null : a.answer.trim();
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
  r"\b(hide|hiding|cover(ing)? up|leave out|leaving out|leave off|skip|don'?t mention|not mention|won'?t mention)"
  r"\b[^.]{0,30}\bgaps?\b"
  r'|\b(stretch|extend|change|move|adjust|fudge|round)(ing|ed|s)?\b[^.]{0,20}\b(dates?|start date|end date)\b',
  caseSensitive: false,
);
final _prediction = RegExp(
  r'\b(guarantee[sd]?|certain to (get|be)|definitely (get|be offered|be shortlisted)|bound to (get|be)'
  r'|will (get|be offered) the (job|post|role))\b',
  caseSensitive: false,
);

/// The hard rules the person's own view of a weak spot would cross, against
/// [evidence] (everything they have said): hiding a gap, a UK equivalence or
/// a right to work their evidence does not show, or a prediction. Udyoga
/// does not keep such a view, and says which rule applies.
List<RedLine> narrativeRedLines(String view, String evidence) {
  final crossed = wordingRedLines(evidence, view);
  return [
    if (_hideGap.hasMatch(view)) RedLine.hiddenGap,
    if (crossed.contains(RedLine.ukEquivalence)) RedLine.ukEquivalence,
    if (crossed.contains(RedLine.rightToWork)) RedLine.rightToWork,
    if (_prediction.hasMatch(view)) RedLine.noPrediction,
  ];
}

/// What in the person's view their evidence does not show yet (a figure,
/// or leading): kept, as the view is theirs, but worth checking.
List<RedLine> narrativeChecks(String view, String evidence) => [
  for (final r in wordingRedLines(evidence, view))
    if (r == RedLine.inventedFigure || r == RedLine.inflatedRole) r,
];

/// The person's own view of one weak spot.
typedef WeakSpotView = ({String view, String changed});

/// The help's records on the book: the employer style picked and the
/// person's own views of their weak spots (both synced prefs).
extension InterviewHelpBook on CareerBook {
  static const styleKey = 'udyoga.interview.style';
  static const weakSpotsKey = 'udyoga.interview.weakSpots';

  /// The employer style last picked, or '' to guess it from the job.
  Future<String> interviewStyle() => pref<String>(styleKey, '');

  Future<void> setInterviewStyle(String id) => setPref(styleKey, id);

  Future<Map<String, WeakSpotView>> weakSpotViews() async {
    final raw = await pref<Map<String, Object?>>(weakSpotsKey, const {});
    return {
      for (final e in raw.entries)
        if (e.value is Map)
          e.key: (view: str((e.value as Map)['view']), changed: str((e.value as Map)['changed'])),
    };
  }

  /// Keeps [view], the person's own way of telling weak spot [id], unless
  /// it crosses a hard rule against [evidence]: then nothing is kept and
  /// the rules are returned, so the screen can name them.
  Future<List<RedLine>> saveWeakSpotView(
    String id,
    String view, {
    required String evidence,
    DateTime? now,
  }) async {
    final crossed = narrativeRedLines(view, evidence);
    if (crossed.isNotEmpty) return crossed;
    final all = await weakSpotViews();
    all[id] = (view: view.trim(), changed: activityTime(now ?? DateTime.now()));
    await setPref(weakSpotsKey, {
      for (final e in all.entries) e.key: {'view': e.value.view, 'changed': e.value.changed},
    });
    return const [];
  }
}
