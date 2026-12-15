/// The profile interview (profile interview plan, Release 1): one question
/// at a time in layers (Past, then Current), five to a sitting, from the
/// built-in question library (assets/interview/questions.json). Each answer
/// is the person's own words; Udyoga offers up to two short follow-ups
/// when an answer is thin, three wordings (plain, corporate and a CV line)
/// and an evidence ledger where every line says how sure it is: You said,
/// You estimated or Suggested. Everything here works without an AI.
///
/// Red lines (hard rules, not settings): Udyoga never adds a figure, never
/// makes the person's part sound bigger, never implies a UK qualification
/// or right to work they did not state, and never lets a suggestion reach
/// a CV or form before the person confirms it. When it declines a wording
/// it says which rule applied.
library;

import 'dart:convert';

import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:crypto/crypto.dart' as crypto;
import 'package:drift/drift.dart';

import '../db/database.dart';
import 'activity.dart';
import 'book.dart';
import 'companion_book.dart';
import 'json.dart';
import 'profile.dart';
import 'todos.dart';
import 'work_log.dart';

// ---- The question library ----

/// Where a piece of advice comes from.
typedef HelpSource = ({String title, String url});

/// How sure a help entry's advice is (see the library's "about").
enum EvidenceStrength {
  strong('Strong: official guidance and panel accounts agree'),
  moderate('Moderate: official guidance or several recruiter accounts'),
  weak('Weak: advice from coaches, not from panels'),

  /// A question Udyoga asks for its own reasons (two documents disagree),
  /// not advice taken from anyone.
  own("Udyoga's own check, not advice from a source");

  const EvidenceStrength(this.label);
  final String label;

  static EvidenceStrength of(String s) => values.where((v) => v.name == s).firstOrNull ?? weak;
}

/// The interview's layers, in the order they are asked.
enum InterviewLayer {
  past('Past'),
  current('Current'),

  /// Release 3: the two-year picture, the gaps against target roles, routes
  /// not considered and questions for people in those roles. Its answers
  /// are plans and gaps, never evidence of experience (see `ownEvidence`).
  future('Future');

  const InterviewLayer(this.label);
  final String label;

  static InterviewLayer of(String s) => values.where((v) => v.name == s).firstOrNull ?? past;
}

/// How often a question is asked: once per job, once, once a month, once
/// per target role (Release 3), or only as the help for a question merged
/// in from Confirm your profile.
enum QuestionScope { job, once, month, target, merged }

/// One entry of the library: the question and its five-part help.
class LibraryQuestion {
  const LibraryQuestion({
    required this.id,
    required this.layer,
    required this.topic,
    required this.scope,
    required this.kind,
    required this.question,
    this.why = '',
    this.how = '',
    this.where = const [],
    this.options = const [],
    this.checks = const [],
    this.followUps = const {},
    this.tailoring = const {},
    this.evidence = EvidenceStrength.weak,
    this.framework = '',
    this.sources = const [],
  });

  final String id, topic, question, why, how, framework;
  final InterviewLayer layer;
  final QuestionScope scope;

  /// story (an example: follow-ups and strength labels apply) | fact | list.
  final String kind;
  final List<String> where;

  /// "If true for you, pick one": starts the person can pick and edit.
  final List<String> options;

  /// What a thin answer is checked for: action | result | number.
  final List<String> checks;

  /// The follow-up for each check, by check.
  final Map<String, String> followUps;

  /// How to tailor it, by employer style (see [InterviewLibrary.styles]).
  final Map<String, String> tailoring;
  final EvidenceStrength evidence;
  final List<HelpSource> sources;

  bool get isStory => kind == 'story';

  factory LibraryQuestion.fromJson(Json j) => LibraryQuestion(
    id: str(j['id']),
    layer: InterviewLayer.of(str(j['layer'])),
    topic: str(j['topic']),
    scope: QuestionScope.values.where((s) => s.name == str(j['per'])).firstOrNull ?? QuestionScope.once,
    kind: str(j['kind']).isEmpty ? 'story' : str(j['kind']),
    question: str(j['question']),
    why: str(j['why']),
    how: str(j['how']),
    where: strs(j['where']),
    options: strs(j['options']),
    checks: strs(j['checks']),
    followUps: {for (final e in obj(j['followUps']).entries) e.key: str(e.value)},
    tailoring: {for (final e in obj(j['tailoring']).entries) e.key: str(e.value)},
    evidence: EvidenceStrength.of(str(j['evidence'])),
    framework: str(j['framework']),
    sources: [for (final s in objs(j['sources'])) (title: str(s['title']), url: str(s['url']))],
  );

  /// This entry with the person's own edits (Edit this help) on top.
  LibraryQuestion withEdits(HelpEdit? e) => e == null
      ? this
      : LibraryQuestion(
          id: id,
          layer: layer,
          topic: topic,
          scope: scope,
          kind: kind,
          question: question,
          why: e.why ?? why,
          how: e.how ?? how,
          where: e.where ?? where,
          options: options,
          checks: checks,
          followUps: followUps,
          tailoring: tailoring,
          evidence: evidence,
          framework: framework,
          sources: sources,
        );
}

/// The person's own wording of a help entry; null fields keep the library's.
typedef HelpEdit = ({String? why, String? how, List<String>? where});

/// What a strong application looks like for one employer style (Release 2).
class StyleGuide {
  const StyleGuide({
    required this.id,
    this.checklist = const [],
    this.evidence = EvidenceStrength.weak,
    this.framework = '',
    this.sources = const [],
  });

  final String id, framework;
  final List<String> checklist;
  final EvidenceStrength evidence;
  final List<HelpSource> sources;

  factory StyleGuide.fromJson(String id, Json j) => StyleGuide(
    id: id,
    checklist: strs(j['checklist']),
    evidence: EvidenceStrength.of(str(j['evidence'])),
    framework: str(j['framework']),
    sources: [for (final s in objs(j['sources'])) (title: str(s['title']), url: str(s['url']))],
  );
}

/// A weak spot and the honest feedback on it (Release 2): the weak spot in
/// plain words, how a panel is likely to read it, an honest alternative
/// narrative, one action, and why the person can reach the standard.
class WeakSpotGuide {
  const WeakSpotGuide({
    required this.id,
    required this.title,
    required this.spot,
    required this.panel,
    required this.alternative,
    required this.action,
    required this.reach,
    this.evidence = EvidenceStrength.weak,
    this.sources = const [],
  });

  final String id, title, spot, panel, alternative, action, reach;
  final EvidenceStrength evidence;
  final List<HelpSource> sources;

  factory WeakSpotGuide.fromJson(Json j) => WeakSpotGuide(
    id: str(j['id']),
    title: str(j['title']),
    spot: str(j['spot']),
    panel: str(j['panel']),
    alternative: str(j['alternative']),
    action: str(j['action']),
    reach: str(j['reach']),
    evidence: EvidenceStrength.of(str(j['evidence'])),
    sources: [for (final s in objs(j['sources'])) (title: str(s['title']), url: str(s['url']))],
  );
}

/// A typical criterion of a target role family (Release 3). [learn] says
/// whether a course could close it (so Udyoga offers it for Vidya); [build]
/// is one way to build it at work.
class TargetCriterion {
  const TargetCriterion({
    required this.id,
    required this.text,
    this.essential = true,
    this.learn = false,
    this.build = '',
  });

  final String id, text, build;
  final bool essential, learn;

  factory TargetCriterion.fromJson(Json j) => TargetCriterion(
    id: str(j['id']),
    text: str(j['text']),
    essential: j['essential'] != false,
    learn: j['learn'] == true,
    build: str(j['build']),
  );
}

/// A role that leads to a target role, and why.
typedef FeederRoute = ({String role, String why});

/// A family of target roles the Future layer checks the person's evidence
/// against (Release 3): its typical criteria, the roles that lead to it,
/// how strong the evidence behind them is, and the sources. [match] is the
/// pattern of job title words that belong to it.
class TargetFamily {
  const TargetFamily({
    required this.id,
    required this.title,
    this.match = '',
    this.about = '',
    this.criteria = const [],
    this.feeders = const [],
    this.evidence = EvidenceStrength.weak,
    this.sources = const [],
  });

  final String id, title, match, about;
  final List<TargetCriterion> criteria;
  final List<FeederRoute> feeders;
  final EvidenceStrength evidence;
  final List<HelpSource> sources;

  /// Whether the job title [title] belongs to this family.
  bool matches(String title) =>
      match.isNotEmpty && title.trim().isNotEmpty && RegExp(match, caseSensitive: false).hasMatch(title);

  factory TargetFamily.fromJson(Json j) => TargetFamily(
    id: str(j['id']),
    title: str(j['title']),
    match: str(j['match']),
    about: str(j['about']),
    criteria: [for (final c in objs(j['criteria'])) TargetCriterion.fromJson(c)],
    feeders: [for (final f in objs(j['feeders'])) (role: str(f['role']), why: str(f['why']))],
    evidence: EvidenceStrength.of(str(j['evidence'])),
    sources: [for (final s in objs(j['sources'])) (title: str(s['title']), url: str(s['url']))],
  );
}

/// A target role as the interview's queue asks about it: a stable [key]
/// (the answer's subject), its name, and starts to pick from (its criteria).
typedef QueueTarget = ({String key, String label, List<String> starts});

/// The key of built-in target family [id]. Keys have no dots, so they are
/// never taken for a job's key (see [interviewJobs]).
String familyTargetKey(String id) => 'target:family:$id';

/// The key of a target role the person saved (My preferences or a search
/// plan), from its title.
String roleTargetKey(String title) =>
    'target:role:${title.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-|-$'), '')}';

/// The library as loaded from the asset.
class InterviewLibrary {
  const InterviewLibrary({
    required this.questions,
    this.styles = const {},
    this.styleGuides = const {},
    this.help = const [],
    this.weakSpots = const [],
    this.targets = const [],
  });
  final List<LibraryQuestion> questions;

  /// Employer styles for tailoring, id to name ("nhs": "NHS trust").
  final Map<String, String> styles;

  /// What a strong application looks like for each style, by style id.
  final Map<String, StyleGuide> styleGuides;

  /// The five-part help for stuck points elsewhere in Udyoga (job fit,
  /// eligibility, practice feedback, form answers, advert criteria).
  final List<LibraryQuestion> help;

  /// Weak spots and the honest feedback on each.
  final List<WeakSpotGuide> weakSpots;

  /// The target role families the Future layer checks against (Release 3).
  final List<TargetFamily> targets;

  static const assetPath = 'assets/interview/questions.json';

  factory InterviewLibrary.parse(String json) {
    final j = obj(jsonDecode(json));
    return InterviewLibrary(
      questions: [for (final q in objs(j['questions'])) LibraryQuestion.fromJson(q)],
      styles: {for (final e in obj(j['styles']).entries) e.key: str(e.value)},
      styleGuides: {
        for (final e in obj(j['styleGuides']).entries) e.key: StyleGuide.fromJson(e.key, obj(e.value)),
      },
      help: [for (final q in objs(j['help'])) LibraryQuestion.fromJson(q)],
      weakSpots: [for (final w in objs(j['weakSpots'])) WeakSpotGuide.fromJson(w)],
      targets: [for (final t in objs(j['targets'])) TargetFamily.fromJson(t)],
    );
  }

  TargetFamily? target(String id) => targets.where((t) => t.id == id).firstOrNull;

  /// The built-in target families as the queue asks about them.
  List<QueueTarget> get queueTargets => [
    for (final f in targets)
      (key: familyTargetKey(f.id), label: f.title, starts: [for (final c in f.criteria) c.text]),
  ];

  LibraryQuestion? byId(String id) => questions.where((q) => q.id == id).firstOrNull;

  /// The help entry [id] for a stuck point outside the interview.
  LibraryQuestion? helpById(String id) => help.where((q) => q.id == id).firstOrNull;

  WeakSpotGuide? weakSpot(String id) => weakSpots.where((w) => w.id == id).firstOrNull;

  /// The help for a question merged in from Confirm your profile.
  LibraryQuestion? get merged => questions.where((q) => q.scope == QuestionScope.merged).firstOrNull;
}

// ---- Tags, strength and red lines ----

/// How sure an answer or evidence line is.
enum EvidenceTag {
  said('You said'),
  estimated('You estimated'),
  suggested('Suggested');

  const EvidenceTag(this.label);
  final String label;

  static EvidenceTag of(String s) => values.where((v) => v.name == s).firstOrNull ?? suggested;
}

/// How much of the work was the person's own, read from the verbs used.
enum LineStrength {
  led('Led it', 'You say you were in charge. Use "led" or "managed" only if you were.'),
  did('Did it yourself', 'You did this yourself: a solid, honest claim.'),
  supported(
    'Supported others',
    'You helped someone else. That is honest and still counts; say what your part was.',
  ),
  fact('Fact', 'A fact to check against your documents.');

  const LineStrength(this.label, this.tip);
  final String label, tip;

  static LineStrength of(String s) => values.where((v) => v.name == s).firstOrNull ?? did;
}

/// The hard rules. Udyoga names the rule whenever it declines something.
enum RedLine {
  inventedFigure(
    'Never add a figure you did not give',
    'Numbers come only from your own answer, and an estimate is marked as yours.',
  ),
  inflatedRole(
    'Never make your part sound bigger',
    'Words such as "led" or "managed" are used only where you said you did that, and "helped" stays '
        'where you said it.',
  ),
  ukEquivalence(
    'Never imply a UK qualification you do not hold',
    'An overseas qualification keeps its own name; "equivalent" only with a UK ENIC statement that says so.',
  ),
  rightToWork(
    'Never change what you said about your right to work',
    'For visa questions, check GOV.UK or ask a regulated immigration adviser.',
  ),
  unconfirmedSuggestion(
    'A suggestion is not used until you confirm it',
    'Confirm the line is true as written before it goes on your profile, a CV or a form.',
  ),
  hiddenGap(
    'Never hide a gap so your history becomes false',
    'Give the real dates and explain the gap in a sentence or two instead.',
  ),
  noPrediction(
    'No guesses about your chances',
    'Udyoga cannot know what a panel will decide, so it never predicts an offer or a rejection.',
  ),
  noLabels(
    'Never a label on you',
    'Feedback is about an answer or an application, never about you as a person.',
  ),
  unmetEssential(
    'Say plainly when an essential criterion is not met',
    'Udyoga does not stretch an example to fit. Where an essential criterion has no evidence it says so and '
        'points to roles that lead here.',
  );

  const RedLine(this.rule, this.detail);
  final String rule, detail;
}

const _leadWords = [
  'led',
  'managed',
  'manage',
  'managing',
  'headed',
  'directed',
  'oversaw',
  'oversee',
  'supervised',
  'supervise',
  'chaired',
  'spearheaded',
  'owned',
  'in charge of',
  'responsible for managing',
];

const _supportWords = [
  'helped',
  'help',
  'helping',
  'assisted',
  'assist',
  'supported',
  'support',
  'supporting',
  'contributed',
  'shadowed',
  'took part',
  'was part of',
  'involved in',
];

bool _hasWord(String text, String word) =>
    RegExp('\\b${RegExp.escape(word)}\\b', caseSensitive: false).hasMatch(text);

bool _hasAny(String text, List<String> words) => words.any((w) => _hasWord(text, w));

/// "lead" or "leading" used as a noun or adjective ("team lead", "the lead
/// nurse", "a leading provider"): a title or a description, not a claim
/// that the person led something.
final _leadNoun = RegExp(
  r'\b(a|an|the|team|ward|clinical|project|deputy|joint|named|my|our|their|his|her|as)\s+lead(ing)?\b'
  r'|\blead\s+(nurse|for|role|person|contact|officer|practitioner|clinician|administrator|admin|manager)\b',
  caseSensitive: false,
);

/// Whether [text] says the person led or managed something. "lead" counts
/// only as a verb ("I lead the huddle"), not as a title ("team lead").
bool _claimsLead(String text) =>
    _hasAny(text, _leadWords) ||
    RegExp(r'\blead(ing)?\b', caseSensitive: false).hasMatch(text.replaceAll(_leadNoun, ' '));

/// How strong a line's claim is. [kind] fact or list lines are facts.
LineStrength strengthOf(String text, {String kind = 'story'}) {
  if (kind != 'story') return LineStrength.fact;
  if (_claimsLead(text)) return LineStrength.led;
  if (_hasAny(text, _supportWords)) return LineStrength.supported;
  return LineStrength.did;
}

/// The figures in [text], normalised ("1,200", "1200" and "twelve hundred"
/// are the same). Numbers written in words count too; a lone "one" does not
/// ("one of the team" is not a figure).
Set<String> figuresIn(String text) => {
  for (final m in RegExp(r'\d[\d,]*(?:\.\d+)?').allMatches(text))
    m[0]!.replaceAll(',', '').replaceFirst(RegExp(r'\.0+$'), ''),
  ..._wordFigures(text),
};

const _units = {
  'zero': 0,
  'one': 1,
  'two': 2,
  'three': 3,
  'four': 4,
  'five': 5,
  'six': 6,
  'seven': 7,
  'eight': 8,
  'nine': 9,
  'ten': 10,
  'eleven': 11,
  'twelve': 12,
  'thirteen': 13,
  'fourteen': 14,
  'fifteen': 15,
  'sixteen': 16,
  'seventeen': 17,
  'eighteen': 18,
  'nineteen': 19,
  'twenty': 20,
  'thirty': 30,
  'forty': 40,
  'fifty': 50,
  'sixty': 60,
  'seventy': 70,
  'eighty': 80,
  'ninety': 90,
};

const _scales = {'dozen': 12, 'hundred': 100, 'thousand': 1000, 'million': 1000000};

/// Numbers written in words ("twenty-five", "two hundred", "a dozen") as
/// digits. Plurals ("hundreds") are size words, not figures.
List<String> _wordFigures(String text) {
  final words = RegExp(
    '[a-z]+',
    caseSensitive: false,
  ).allMatches(text).map((m) => m[0]!.toLowerCase()).toList();
  final out = <String>[];
  var total = 0, current = 0, parts = 0;
  void flush() {
    if (parts > 0 && !(parts == 1 && total + current == 1)) out.add('${total + current}');
    total = current = parts = 0;
  }

  for (var i = 0; i < words.length; i++) {
    final w = words[i];
    final unit = _units[w], scale = _scales[w];
    if (unit != null) {
      current += unit;
      parts++;
    } else if (scale != null) {
      final base = current == 0 ? 1 : current;
      if (scale >= 1000) {
        total += base * scale;
        current = 0;
      } else {
        current = base * scale;
      }
      parts += 2;
    } else if (w == 'and' &&
        i > 0 &&
        _scales.containsKey(words[i - 1]) &&
        i + 1 < words.length &&
        _units.containsKey(words[i + 1])) {
      // "two hundred and fifty"
      continue;
    } else if (w == 'a' && i + 1 < words.length && _scales.containsKey(words[i + 1])) {
      continue;
    } else {
      flush();
    }
  }
  flush();
  return out;
}

const _sizeWords = ['dozens', 'hundreds', 'thousands', 'millions', 'countless', 'numerous'];

/// The red lines [candidate] (a wording Udyoga or the AI wrote) would cross
/// against [source], the person's own words. Empty when it is safe.
List<RedLine> wordingRedLines(String source, String candidate) {
  final out = <RedLine>[];
  final have = figuresIn(source);
  if (figuresIn(candidate).any((f) => !have.contains(f)) ||
      _sizeWords.any((w) => _hasWord(candidate, w) && !_hasWord(source, w))) {
    out.add(RedLine.inventedFigure);
  }
  // A bigger part than the person gave: leading where they did not say so,
  // or "helped" and "supported" dropped so their part reads as the whole.
  if ((_claimsLead(candidate) && !_claimsLead(source)) ||
      (_hasAny(source, _supportWords) && !_hasAny(candidate, _supportWords))) {
    out.add(RedLine.inflatedRole);
  }
  if (ukEquivalenceWords.hasMatch(candidate) && !ukEquivalenceWords.hasMatch(source)) {
    out.add(RedLine.ukEquivalence);
  }
  if (rightToWorkWords.hasMatch(candidate) && !rightToWorkWords.hasMatch(source)) {
    out.add(RedLine.rightToWork);
  }
  return out;
}

/// Words that compare a qualification with a UK one ("Hons" is how a
/// profile often writes honours).
final ukEquivalenceWords = RegExp(
  r'\bUK[- ]equivalent\b|\bequivalent to a UK\b|\bUK (degree|honours)\b|\bhonours\b|\bhons\b',
  caseSensitive: false,
);

/// Words that describe a right to work in the UK.
final rightToWorkWords = RegExp(
  r'settled status|indefinite leave|no visa restrictions|unrestricted right|British citizen'
  r"|(do not|don't|does not|doesn't|will not|won't|never) (need|require) (visa )?sponsorship"
  r'|no (visa )?sponsorship (is )?(needed|required)|sponsorship (is )?not (needed|required)'
  r'|(full|unlimited|permanent) right to work|eligible to work (in|across) the UK',
  caseSensitive: false,
);

/// Why [line] cannot go on the profile, a CV or a form yet; null when it can.
RedLine? exportBlock(EvidenceLineRow line) =>
    line.deleted || (!line.confirmed || EvidenceTag.of(line.tag) == EvidenceTag.suggested)
    ? RedLine.unconfirmedSuggestion
    : null;

/// The lines that may go on the profile, a CV or a form: confirmed ones only.
List<EvidenceLineRow> exportableLines(Iterable<EvidenceLineRow> lines) => [
  for (final l in lines)
    if (exportBlock(l) == null) l,
];

/// The question a panel is likely to ask about [text] (the defend-it check).
String defendQuestion(String text, LineStrength strength) {
  final n = RegExp(r'\d[\d,]*(?:\.\d+)?').firstMatch(text)?[0];
  if (n != null) return 'How did you arrive at $n? Be ready to say how you counted.';
  return switch (strength) {
    LineStrength.led => 'Who was in the team, and which decisions were yours?',
    LineStrength.supported => 'What was your own part, and who led it?',
    LineStrength.did => 'Tell me about a time this went wrong. What did you do?',
    LineStrength.fact => 'Can you show proof if asked: a certificate, a payslip or a letter?',
  };
}

/// A message asking a colleague to confirm [line] (optional; the person
/// sends it themselves).
String colleagueMessage(String line, {String organisation = ''}) =>
    'Hello, I am updating my CV and want it to be accurate. Could you tell me whether this is a fair '
    'description of my work${organisation.isEmpty ? '' : ' at $organisation'}?\n\n"$line"\n\n'
    'If anything is overstated or missing, please say so. Thank you.';

// ---- Thin answers and follow-ups ----

/// The most follow-ups after one answer (plan: up to 2, each skippable).
const maxFollowUps = 2;

/// Questions to a sitting.
const sittingSize = 5;

const _defaultFollowUps = {
  'action': 'What did you do yourself? Start with "I".',
  'result': 'What changed because of what you did?',
  'number': 'Roughly how many, how often or how much? A low figure you can explain is fine.',
};

const _resultWords = [
  'so',
  'which meant',
  'meaning',
  'result',
  'resulted',
  'saved',
  'reduced',
  'cut',
  'increased',
  'improved',
  'fewer',
  'less',
  'more',
  'quicker',
  'faster',
  'sooner',
  'thanked',
  'praised',
  'feedback',
  'outcome',
  'led to',
  'because of',
  'avoided',
  'prevented',
  'cleared',
  'solved',
  'fixed',
  'resolved',
  'achieved',
  'on time',
  'helped',
];

const _numberWords = [
  'one',
  'two',
  'three',
  'four',
  'five',
  'six',
  'seven',
  'eight',
  'nine',
  'ten',
  'eleven',
  'twelve',
  'fifteen',
  'twenty',
  'thirty',
  'fifty',
  'hundred',
  'thousand',
  'dozen',
  'half',
  'double',
];

/// What [text] lacks of [checks] (action, result, number), in that order.
List<String> missingParts(String text, List<String> checks) {
  final t = text.trim();
  return [
    for (final c in checks)
      if (switch (c) {
        'action' => !RegExp(r"\b[iI]\b|\b[mM]y\b|\bI'(m|ve|d)\b").hasMatch(t),
        'result' => !_hasAny(t, _resultWords),
        'number' => !RegExp(r'\d').hasMatch(t) && !_hasAny(t, _numberWords),
        _ => false,
      })
        c,
  ];
}

/// The built-in follow-ups for [answer] to [q]: at most [maxFollowUps],
/// none for facts and lists.
List<String> followUpsFor(LibraryQuestion q, String answer) => [
  for (final c in missingParts(answer, q.checks).take(maxFollowUps)) q.followUps[c] ?? _defaultFollowUps[c]!,
];

// ---- Wordings ----

/// The three wordings of an answer. [origin] is builtin or ai.
class Wordings {
  const Wordings({this.plain = '', this.corporate = '', this.cv = '', this.origin = 'builtin'});
  final String plain, corporate, cv, origin;

  bool get isEmpty => plain.isEmpty && corporate.isEmpty && cv.isEmpty;

  String of(String version) => switch (version) {
    'corporate' => corporate,
    'cv' => cv,
    _ => plain,
  };

  factory Wordings.fromJson(Json j) => Wordings(
    plain: str(j['plain']),
    corporate: str(j['corporate']),
    cv: str(j['cv']),
    origin: str(j['origin']).isEmpty ? 'builtin' : str(j['origin']),
  );

  Json toJson() => {'plain': plain, 'corporate': corporate, 'cv': cv, 'origin': origin};
}

/// The versions, as the screen names them.
const wordingVersions = {'plain': 'Plain', 'corporate': 'Corporate', 'cv': 'CV line'};

/// Formal words for casual ones, never stronger than what was said.
const _formal = [
  ('sorted out', 'resolved'),
  ('sort out', 'resolve'),
  ('dealt with', 'handled'),
  ('deal with', 'handle'),
  ('a lot of', 'many'),
  ('lots of', 'many'),
  ('loads of', 'many'),
  ('made sure', 'ensured'),
  ('make sure', 'ensure'),
  ('helped out', 'supported'),
  ('help out', 'support'),
  ('got in touch with', 'contacted'),
  ('figured out', 'worked out'),
  ('checked up on', 'checked'),
  ('phoned', 'called'),
  ('rang', 'called'),
  ('kids', 'children'),
  ('boss', 'manager'),
];

String _formalise(String s) {
  var out = s;
  for (final (from, to) in _formal) {
    out = out.replaceAllMapped(
      RegExp('\\b${RegExp.escape(from)}\\b', caseSensitive: false),
      (m) => m[0]![0] == m[0]![0].toUpperCase() ? '${to[0].toUpperCase()}${to.substring(1)}' : to,
    );
  }
  return out;
}

String _tidy(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();

String _sentence(String s) {
  var t = _tidy(s).replaceAllMapped(RegExp(r"(^|\s)i(?=['\s]|$)"), (m) => '${m[1]}I');
  if (t.isEmpty) return t;
  t = '${t[0].toUpperCase()}${t.substring(1)}';
  return RegExp(r'[.!?]$').hasMatch(t) ? t : '$t.';
}

List<String> _sentences(String s) => [
  for (final p in _tidy(s).split(RegExp(r'(?<=[.!?])\s+')))
    if (p.trim().isNotEmpty) p.trim(),
];

/// Udyoga's own three wordings of [answer] and its follow-up answers: only
/// the person's words, rearranged and made formal, never anything added
/// (see [wordingRedLines]). [role] and [organisation] frame the corporate
/// version ("In my role as Ward Clerk at Sample Trust, I ...").
Wordings builtInWordings(
  String answer, {
  List<String> followUps = const [],
  String role = '',
  String organisation = '',
  bool current = false,
}) {
  final parts = [answer, ...followUps].map(_sentence).where((s) => s.isNotEmpty).toList();
  if (parts.isEmpty) return const Wordings();
  final plain = parts.join(' ');
  final formal = _formalise(plain);
  final where = [if (role.isNotEmpty) role, if (organisation.isNotEmpty) 'at $organisation'].join(' ');
  final frame = where.isNotEmpty
      ? 'In my ${current ? 'current ' : ''}role as $where'
      : current
      ? 'In my current role'
      : '';
  final corporate = frame.isEmpty
      ? formal
      : formal.startsWith('I ') || formal.startsWith("I'")
      ? '$frame, $formal'
      : '$frame: $formal';
  // The CV line: the sentence with a figure or a result if there is one.
  final all = _sentences(formal);
  final pick =
      all.where((s) => RegExp(r'\d').hasMatch(s)).firstOrNull ??
      all.where((s) => _hasAny(s, _resultWords)).firstOrNull ??
      all.first;
  var cv = pick
      .replaceFirst(RegExp(r'^I was responsible for\s+', caseSensitive: false), 'Responsible for ')
      .replaceFirst(RegExp(r'^My (job|role) was to\s+', caseSensitive: false), '')
      .replaceFirst(RegExp(r"^I('ve| have)?\s+"), '')
      .replaceFirst(RegExp(r'[.!?]+$'), '');
  if (cv.isNotEmpty) cv = '${cv[0].toUpperCase()}${cv.substring(1)}';
  final words = cv.split(' ');
  if (words.length > 30) cv = words.take(30).join(' ');
  return Wordings(plain: plain, corporate: corporate, cv: cv);
}

/// [ai]'s wordings checked against the person's own words: any that would
/// cross a red line is replaced by Udyoga's own, and the rules it crossed
/// are listed by version so the screen can say why. One that repeats the
/// mark left where a contact detail was taken out ("[removed]") is
/// replaced too, without a rule to name.
({Wordings wordings, Map<String, List<RedLine>> declined}) checkedAiWordings(
  String source,
  Wordings ai,
  Wordings fallback,
) {
  final declined = <String, List<RedLine>>{};
  String keep(String version) {
    final text = ai.of(version).trim();
    if (text.isEmpty || text.contains('[removed]')) return fallback.of(version);
    final crossed = wordingRedLines(source, text);
    if (crossed.isEmpty) return text;
    declined[version] = crossed;
    return fallback.of(version);
  }

  return (
    wordings: Wordings(plain: keep('plain'), corporate: keep('corporate'), cv: keep('cv'), origin: 'ai'),
    declined: declined,
  );
}

// ---- Estimates ----

enum EstimatePeriod {
  day('a day'),
  week('a week'),
  month('a month');

  const EstimatePeriod(this.label);
  final String label;
}

/// Working weeks counted in a year, low on purpose to allow for leave,
/// bank holidays, sickness and training.
const estimateWeeks = 40;

/// A low, defensible yearly figure from what happens in a quiet [period]
/// ([quiet]) and, for a day, how many [daysPerWeek] the person did it.
class Estimate {
  const Estimate(this.quiet, this.period, {this.daysPerWeek = 5});
  final int quiet;
  final EstimatePeriod period;
  final int daysPerWeek;

  int get raw => switch (period) {
    EstimatePeriod.day => quiet * daysPerWeek.clamp(1, 7) * estimateWeeks,
    EstimatePeriod.week => quiet * estimateWeeks,
    EstimatePeriod.month => quiet * 9,
  };

  /// [raw] rounded down to two significant figures.
  int get yearly {
    final r = raw;
    if (r < 100) return r;
    var m = 1;
    while (r ~/ m >= 100) {
      m *= 10;
    }
    return r ~/ m * m;
  }

  /// "about 2,400 a year".
  String get phrase => 'about ${groupDigits(yearly)} a year';

  /// How it was worked out, for the person to explain at interview.
  String get working => [
    switch (period) {
      EstimatePeriod.day =>
        '$quiet on a quiet day × ${daysPerWeek.clamp(1, 7)} days a week × $estimateWeeks weeks',
      EstimatePeriod.week => '$quiet in a quiet week × $estimateWeeks weeks',
      EstimatePeriod.month => '$quiet in a quiet month × 9 months',
    },
    ' = ${groupDigits(raw)}',
    if (yearly != raw) ', rounded down to ${groupDigits(yearly)}',
    '. Udyoga counts $estimateWeeks working weeks a year to allow for leave and holidays. Say "about" and be '
        'ready to explain how you counted.',
  ].join();
}

/// 12000 as "12,000".
String groupDigits(int n) {
  final s = n.abs().toString();
  final b = StringBuffer(n < 0 ? '-' : '');
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}

// ---- The queue ----

/// A job as the interview names it, with a stable key.
typedef InterviewJob = ({String key, String label, Experience job});

String _slug(String s) =>
    s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-|-$'), '');

/// The words of a job title, for a loose match ("Senior Ward Clerk" and
/// "Ward clerk" share "ward" and "clerk").
Set<String> _titleWords(String slug) => slug.split('-').where((w) => w.length > 1).toSet();

bool _sameTitle(String a, String b) {
  if (a == b) return true;
  final x = _titleWords(a), y = _titleWords(b);
  if (x.isEmpty || y.isEmpty) return false;
  // At least half the words of the shorter title.
  return x.intersection(y).length * 2 >= (x.length < y.length ? x.length : y.length);
}

/// The jobs on the profile, each with a key that stays the same when the
/// profile is read again: employer then title ("sample-trust.ward-clerk"),
/// with ".2", ".3" for the same job held twice. Experience entries have no
/// id of their own (the CV is read afresh each time), so a job whose title
/// was edited keeps an old key from [known] (the subjects answers were
/// saved under) when the employer is the same and the titles share their
/// words. Its answers stay reachable.
List<InterviewJob> interviewJobs(CandidateProfile p, {Iterable<String> known = const []}) {
  final entries = [
    for (final e in p.experience)
      if (e.title.isNotEmpty || e.organisation.isNotEmpty) e,
  ];
  final seen = <String, int>{};
  final keys = [
    for (final e in entries)
      () {
        final base = '${_slug(e.organisation)}.${_slug(e.title)}';
        final n = seen[base] = (seen[base] ?? 0) + 1;
        return n == 1 ? base : '$base.$n';
      }(),
  ];
  // Old keys no job now has: an edited title, or a job removed.
  final spare = {...known.where((k) => k.contains('.'))}..removeAll(keys);
  for (var i = 0; i < entries.length; i++) {
    if (known.contains(keys[i])) continue;
    final org = _slug(entries[i].organisation), title = _slug(entries[i].title);
    final match = spare.where((k) {
      final parts = k.split('.');
      return parts.length >= 2 && parts[0] == org && _sameTitle(parts[1], title);
    }).firstOrNull;
    if (match != null) {
      keys[i] = match;
      spare.remove(match);
    }
  }
  return [
    for (var i = 0; i < entries.length; i++)
      (
        key: keys[i],
        label: [entries[i].title, entries[i].organisation].where((s) => s.isNotEmpty).join(', '),
        job: entries[i],
      ),
  ];
}

/// A pick-from start for a question and where it came from.
typedef InterviewOption = ({String text, String source, String link});

/// One question to ask: from the library, or an old Confirm your profile
/// question merged in ([old]).
class InterviewItem {
  const InterviewItem({
    required this.question,
    required this.text,
    this.subject = '',
    this.subjectLabel = '',
    this.job,
    this.old,
    this.prefill = const [],
  });

  /// The library entry (for a merged question, the library's merged help).
  final LibraryQuestion question;

  /// The question as asked, with the job filled in.
  final String text;
  final String subject, subjectLabel;
  final Experience? job;
  final ProfileQuestion? old;

  /// Starts from the person's own documents, CV and work log.
  final List<InterviewOption> prefill;

  String get questionId => old?.id ?? question.id;
  InterviewLayer get layer => question.layer;
  String get topic => old == null ? question.topic : 'confirm';
  String get key => '$questionId|$subject';

  /// The answer row id: the same on every device for the same question.
  String get answerId => interviewAnswerId(questionId, subject);
}

/// The answer row id for [questionId] about [subject].
String interviewAnswerId(String questionId, String subject) =>
    'interview.${crypto.sha256.convert(utf8.encode('$questionId|$subject')).toString().substring(0, 24)}';

/// Every question of the interview in order: old questions from Confirm
/// your profile first (they are merged in; those already answered there
/// count as answered, see [ProfileInterviewBook.mergeOldAnswers]), then the Past layer
/// (each job's questions, then the questions asked once), then the Current
/// layer, then the Future layer (its questions asked once, and one about
/// each of [targets]: the built-in target families when not given), with
/// this [month]'s prompt last, as it comes back every month. [workLog] and
/// the profile's own CV lines, qualifications and certifications give the
/// pick-from starts. [knownSubjects] (the subjects answers were saved
/// under) keep a job's answers when its title is edited (see
/// [interviewJobs]).
List<InterviewItem> interviewQueue(
  InterviewLibrary library, {
  required CandidateProfile profile,
  List<ProfileQuestion> oldQuestions = const [],
  List<WorkLogEntry> workLog = const [],
  List<String> workLogBullets = const [],
  required String month,
  Iterable<String> knownSubjects = const [],
  List<QueueTarget>? targets,
}) {
  final merged = library.merged;
  // The work log newest first; lines that say something did not happen are left out.
  final recent = [...workLog.where((e) => !e.negated)]..sort((a, b) => b.day.compareTo(a.day));
  final jobs = interviewJobs(profile, known: knownSubjects);
  final items = <InterviewItem>[
    if (merged != null)
      for (final q in oldQuestions)
        if ((q.status == 'open' || q.status == 'answered') && !q.deleted)
          InterviewItem(
            question: LibraryQuestion(
              id: merged.id,
              layer: merged.layer,
              topic: merged.topic,
              scope: merged.scope,
              kind: merged.kind,
              question: q.question,
              why: [if (q.why.isNotEmpty) q.why, merged.why].join(' '),
              how: merged.how,
              where: merged.where,
              options: [...decodeList(q.choices).whereType<String>(), ...merged.options],
              tailoring: merged.tailoring,
              evidence: merged.evidence,
              framework: merged.framework,
              sources: merged.sources,
            ),
            text: q.question,
            subjectLabel: q.topic,
            old: q,
          ),
  ];
  for (final layer in InterviewLayer.values) {
    final inLayer = library.questions.where((q) => q.layer == layer).toList();
    for (final j in jobs) {
      for (final q in inLayer.where((q) => q.scope == QuestionScope.job)) {
        items.add(
          InterviewItem(
            question: q,
            text: q.question.replaceAll('{job}', j.label),
            subject: j.key,
            subjectLabel: j.label,
            job: j.job,
            prefill: [
              if (const {'duties', 'wins', 'numbers'}.contains(q.topic))
                for (final h in j.job.highlights) (text: h, source: 'cv', link: 'cv:${j.key}'),
            ],
          ),
        );
      }
    }
    if (jobs.isEmpty) {
      for (final q in inLayer.where((q) => q.scope == QuestionScope.job)) {
        items.add(
          InterviewItem(
            question: q,
            text: q.question.replaceAll('{job}', 'your most recent job'),
            subject: 'recent',
            subjectLabel: 'Your most recent job',
          ),
        );
      }
    }
    for (final q in inLayer.where((q) => q.scope == QuestionScope.once)) {
      items.add(
        InterviewItem(
          question: q,
          text: q.question,
          job: layer == InterviewLayer.current && jobs.isNotEmpty ? jobs.first.job : null,
          prefill: switch (q.topic) {
            'qualifications' => [
              for (final e in profile.education)
                (
                  text: [e.qualification, e.institution, e.year].where((s) => s.isNotEmpty).join(', '),
                  source: 'cv',
                  link: 'cv:education',
                ),
            ],
            'training' => [
              for (final c in profile.certifications) (text: c, source: 'cv', link: 'cv:certifications'),
            ],
            'worklog' => [
              for (final b in workLogBullets) (text: b, source: 'worklog', link: 'worklog:totals'),
              for (final e in recent.take(12)) (text: e.text, source: 'worklog', link: 'worklog:${e.day}'),
            ],
            _ => const <InterviewOption>[],
          },
        ),
      );
    }
    for (final q in inLayer.where((q) => q.scope == QuestionScope.target)) {
      for (final t in targets ?? library.queueTargets) {
        items.add(
          InterviewItem(
            question: q,
            text: q.question.replaceAll('{target}', t.label),
            subject: t.key,
            subjectLabel: t.label,
            prefill: [for (final s in t.starts) (text: s, source: 'target', link: t.key)],
          ),
        );
      }
    }
  }
  // The monthly prompt last: it comes back every month, so it never stands
  // in front of questions not yet asked.
  for (final q in library.questions.where((q) => q.scope == QuestionScope.month)) {
    items.add(
      InterviewItem(
        question: q,
        text: q.question,
        subject: month,
        subjectLabel: month,
        job: jobs.isEmpty ? null : jobs.first.job,
        prefill: [
          for (final e in recent.where((e) => e.day.startsWith(month)).take(8))
            (text: e.text, source: 'worklog', link: 'worklog:${e.day}'),
        ],
      ),
    );
  }
  return items;
}

/// The next [n] questions to ask: never asked first, in order, then those
/// skipped, then those put off for later, so nothing is a dead end.
List<InterviewItem> nextQuestions(
  List<InterviewItem> queue,
  Map<String, InterviewAnswerRow> answers, {
  int n = sittingSize,
  Set<String> exclude = const {},
}) {
  String? status(InterviewItem i) => interviewStatus(i, answers);

  final open = queue.where((i) => !exclude.contains(i.key)).toList();
  return [
    ...open.where((i) => status(i) == null),
    ...open.where((i) => status(i) == 'skipped'),
    ...open.where((i) => status(i) == 'later'),
  ].take(n).toList();
}

/// Where [i] stands: answered, skipped, later, or null when not asked yet.
/// A question merged in from Confirm your profile and answered there counts
/// as answered even before its answer is copied into the interview (see
/// [ProfileInterviewBook.mergeOldAnswers]), so no answer given there is
/// ever asked again, also when it was skipped or put off here first and
/// then answered there (on another device, say).
String? interviewStatus(InterviewItem i, Map<String, InterviewAnswerRow> answers) {
  if (i.old?.status == 'answered') return 'answered';
  final a = answers[i.answerId];
  return a != null && !a.deleted ? a.status : null;
}

/// Answered, put off and total questions in each layer.
Map<InterviewLayer, ({int answered, int later, int total})> layerProgress(
  List<InterviewItem> queue,
  Map<String, InterviewAnswerRow> answers,
) => {
  for (final l in InterviewLayer.values)
    l: (
      answered: queue.where((i) => i.layer == l && interviewStatus(i, answers) == 'answered').length,
      later: queue.where((i) => i.layer == l && interviewStatus(i, answers) == 'later').length,
      total: queue.where((i) => i.layer == l).length,
    ),
};

List<String> followUpAnswers(InterviewAnswerRow a) => [
  for (final f in objs(decodeList(a.followUps)))
    if (str(f['answer']).trim().isNotEmpty) str(f['answer']).trim(),
];

Wordings wordingsOf(InterviewAnswerRow a) => Wordings.fromJson(decodeObject(a.wordings));

// ---- On the book ----

/// The interview's records: answers and evidence lines (both synced), the
/// AI switch and the person's edits to the help (synced prefs).
extension ProfileInterviewBook on CareerBook {
  static const aiKey = 'udyoga.interview.ai';
  static const helpKey = 'udyoga.interview.help';

  Future<List<InterviewAnswerRow>> interviewAnswers() =>
      (db.select(db.careerInterviewAnswers)..where((a) => a.deleted.not())).get();

  Future<InterviewAnswerRow?> interviewAnswer(String id) => (db.select(
    db.careerInterviewAnswers,
  )..where((a) => a.id.equals(id) & a.deleted.not())).getSingleOrNull();

  Future<List<EvidenceLineRow>> evidenceLines() =>
      (db.select(db.careerEvidenceLines)
            ..where((l) => l.deleted.not())
            ..orderBy([(l) => OrderingTerm.desc(l.created)]))
          .get();

  /// Whether the AI, when one is set up, adds follow-ups, wordings and
  /// ideas (on by default; everything works without it).
  Future<bool> interviewAi() => pref<bool>(aiKey, true);

  Future<void> setInterviewAi(bool on) => setPref(aiKey, on);

  /// The person's edits to the help, by question id.
  Future<Map<String, HelpEdit>> helpEdits() async {
    final raw = await pref<Map<String, Object?>>(helpKey, const {});
    return {
      for (final e in raw.entries)
        if (e.value is Map)
          e.key: (
            why: (e.value as Map)['why'] as String?,
            how: (e.value as Map)['how'] as String?,
            where: (e.value as Map)['where'] is List ? strs((e.value as Map)['where']) : null,
          ),
    };
  }

  Future<void> saveHelpEdit(String questionId, HelpEdit edit) async {
    final all = await helpEdits();
    all[questionId] = edit;
    await setPref(helpKey, {
      for (final e in all.entries)
        e.key: {
          if (e.value.why != null) 'why': e.value.why,
          if (e.value.how != null) 'how': e.value.how,
          if (e.value.where != null) 'where': e.value.where,
        },
    });
  }

  /// Saves [text] as the answer to [item], with Udyoga's three wordings.
  /// [tag] is said unless the person used an estimate (estimated) or took
  /// an idea they have not confirmed (suggested). An old Confirm your
  /// profile question is answered there too, so Update profile still
  /// applies it, but a suggestion only once it is confirmed. A "Do it
  /// later" to-do for the question is ticked done. Returns the answer's id.
  Future<String> saveInterviewAnswer(
    InterviewItem item,
    String text, {
    EvidenceTag tag = EvidenceTag.said,
    String source = 'you',
    String sourceLink = '',
    DateTime? now,
  }) async {
    final at = activityTime(now ?? DateTime.now());
    final id = item.answerId;
    final known = await (db.select(
      db.careerInterviewAnswers,
    )..where((a) => a.id.equals(id))).getSingleOrNull();
    final answer = text.trim();
    final wordings = builtInWordings(
      answer,
      role: item.job?.title ?? '',
      organisation: item.job?.organisation ?? '',
      current: item.layer == InterviewLayer.current,
    );
    await save(
      db.careerInterviewAnswers,
      CareerInterviewAnswersCompanion.insert(
        id: id,
        layer: item.layer.name,
        topic: item.topic,
        questionId: item.questionId,
        subject: Value(item.subject),
        subjectLabel: Value(item.subjectLabel),
        answer: Value(answer),
        followUps: const Value('[]'),
        tag: Value(tag.name),
        source: Value(source),
        sourceLink: Value(sourceLink),
        wordings: Value(jsonEncode(wordings.toJson())),
        chosen: const Value(''),
        status: const Value('answered'),
        created: known?.created ?? at,
        changed: at,
        deleted: const Value(false),
      ),
      id,
    );
    // A suggestion the person has not confirmed never reaches Confirm your
    // profile (and so never Update profile or the AI's settled facts):
    // it is written there when they confirm it (see [confirmEvidenceLine]).
    if (tag != EvidenceTag.suggested) await _answerOld(item.questionId, answer, today: at.substring(0, 10));
    await _closeLaterTodo(id, today: at.substring(0, 10));
    return id;
  }

  /// Answers the old Confirm your profile question [questionId], if it is
  /// one and still open or answered differently, so both places agree.
  Future<void> _answerOld(String questionId, String answer, {required String today}) async {
    final old = await (db.select(
      db.careerQuestions,
    )..where((q) => q.id.equals(questionId) & q.deleted.not())).getSingleOrNull();
    if (old == null || old.status == 'dismissed' || old.answer.trim() == answer.trim()) return;
    await answerQuestion(old, answer, today: today);
  }

  /// The to-do that "Do it later" made for answer [answerId]: one per
  /// question, whatever the device.
  static String laterTodoId(String answerId) => '$answerId.todo';

  Future<void> _closeLaterTodo(String answerId, {required String today}) async {
    final todo = await (db.select(
      db.careerGrowth,
    )..where((g) => g.id.equals(laterTodoId(answerId)) & g.deleted.not())).getSingleOrNull();
    if (todo != null && todo.status != 'done') await setTodoDone(todo, true, today: today);
  }

  /// Adds a follow-up and its answer to answer [id], and words it again.
  /// An [estimated] answer (a number the person worked out, not counted)
  /// marks the whole answer You estimated, unless it is still a suggestion.
  Future<void> addInterviewFollowUp(
    String id,
    String ask,
    String answer, {
    InterviewItem? item,
    bool estimated = false,
  }) async {
    final a = await interviewAnswer(id);
    if (a == null) return;
    final list = [
      ...objs(decodeList(a.followUps)),
      {'ask': ask, 'answer': answer.trim(), if (estimated) 'estimated': true},
    ];
    final row = a.copyWith(
      followUps: jsonEncode(list),
      tag: estimated && a.tag != EvidenceTag.suggested.name ? EvidenceTag.estimated.name : a.tag,
      changed: activityTime(DateTime.now()),
    );
    await save(
      db.careerInterviewAnswers,
      row.copyWith(
        wordings: jsonEncode(
          builtInWordings(
            a.answer,
            followUps: followUpAnswers(row),
            role: item?.job?.title ?? '',
            organisation: item?.job?.organisation ?? '',
            current: a.layer == InterviewLayer.current.name,
          ).toJson(),
        ),
      ),
      id,
    );
  }

  /// Keeps the AI's wordings (already checked, see [checkedAiWordings]).
  Future<void> setAiWordings(String id, Wordings w) async {
    final a = await interviewAnswer(id);
    if (a == null) return;
    await save(
      db.careerInterviewAnswers,
      a.copyWith(wordings: jsonEncode(w.toJson()), changed: activityTime(DateTime.now())),
      id,
    );
  }

  /// Keeps [body] (the [version] the person chose, perhaps edited) as an
  /// evidence line of answer [answerId]. A line from the AI, or from an
  /// answer that is itself a suggestion, stays Suggested until the person
  /// confirms it ([confirmed]). Returns the line's id.
  Future<String> keepEvidenceLine(
    String answerId, {
    required String version,
    required String body,
    bool fromAi = false,
    bool confirmed = false,
    String kind = 'story',
    DateTime? now,
  }) async {
    final a = await interviewAnswer(answerId);
    final at = activityTime(now ?? DateTime.now());
    final answerTag = EvidenceTag.of(a?.tag ?? 'suggested');
    final suggested = (fromAi || answerTag == EvidenceTag.suggested) && !confirmed;
    final tag = suggested
        ? EvidenceTag.suggested
        : answerTag == EvidenceTag.suggested
        ? EvidenceTag.said
        : answerTag;
    final id = newId();
    await save(
      db.careerEvidenceLines,
      CareerEvidenceLinesCompanion.insert(
        id: id,
        answerId: answerId,
        body: body.trim(),
        version: Value(version),
        tag: Value(tag.name),
        strength: Value(strengthOf(body, kind: kind).name),
        sourceLink: Value(
          ['answer:$answerId', if ((a?.sourceLink ?? '').isNotEmpty) a!.sourceLink].join(' '),
        ),
        confirmed: Value(!suggested),
        created: at,
        changed: at,
      ),
      id,
    );
    if (a != null) await save(db.careerInterviewAnswers, a.copyWith(chosen: version, changed: at), answerId);
    if (!suggested) await _confirmAnswer(answerId, now: now);
    return id;
  }

  /// The person confirms a suggested line is true as written.
  Future<void> confirmEvidenceLine(String id, {DateTime? now}) async {
    final l = await (db.select(db.careerEvidenceLines)..where((x) => x.id.equals(id))).getSingleOrNull();
    if (l == null || l.deleted) return;
    await save(
      db.careerEvidenceLines,
      l.copyWith(
        confirmed: true,
        tag: l.tag == EvidenceTag.suggested.name ? EvidenceTag.said.name : l.tag,
        changed: activityTime(now ?? DateTime.now()),
      ),
      id,
    );
    await _confirmAnswer(l.answerId, now: now);
  }

  /// A confirmed line confirms the answer it came from: a suggested answer
  /// becomes the person's own, and only now is an old Confirm your profile
  /// question answered with it.
  Future<void> _confirmAnswer(String answerId, {DateTime? now}) async {
    final a = await interviewAnswer(answerId);
    if (a == null) return;
    final at = activityTime(now ?? DateTime.now());
    if (a.tag == EvidenceTag.suggested.name) {
      await save(db.careerInterviewAnswers, a.copyWith(tag: EvidenceTag.said.name, changed: at), answerId);
    }
    if (a.status == 'answered') await _answerOld(a.questionId, a.answer, today: at.substring(0, 10));
  }

  Future<void> deleteEvidenceLine(String id) => remove(db.careerEvidenceLines, id);

  /// Adds line [id] to the profile's achievements, which CVs draw on.
  /// Returns the red line that stops it (a suggestion not yet confirmed),
  /// or null when it was added (or was there already).
  Future<RedLine?> addLineToProfile(String id) async {
    final l = await (db.select(db.careerEvidenceLines)..where((x) => x.id.equals(id))).getSingleOrNull();
    if (l == null) return RedLine.unconfirmedSuggestion;
    final block = exportBlock(l);
    if (block != null) return block;
    await addAchievement(l.body);
    await save(
      db.careerEvidenceLines,
      l.copyWith(used: 'profile', changed: activityTime(DateTime.now())),
      id,
    );
    return null;
  }

  /// Puts [item] off: it comes back after the other questions, and a to-do
  /// due [due] (yyyy-MM-dd) says where to find the answer.
  /// The to-do's id comes from the question's, so putting it off twice, or
  /// on two devices, keeps one to-do; answering the question ticks it done.
  Future<void> interviewLater(InterviewItem item, {required String today, required String due}) async {
    await _setStatus(item, 'later');
    await saveTodo(
      id: laterTodoId(item.answerId),
      status: 'planned',
      title: 'Find the answer: ${item.text}',
      notes: [
        'From the profile interview.',
        if (item.question.where.isNotEmpty) 'Where to look: ${item.question.where.join('; ')}.',
      ].join(' '),
      due: due,
      today: today,
    );
  }

  /// Skips [item] for now: it comes back after the questions not yet asked.
  Future<void> skipInterviewQuestion(InterviewItem item) => _setStatus(item, 'skipped');

  /// "Not relevant" on a question merged in from Confirm your profile: it is
  /// dismissed there, as its own "Not relevant" did, so it leaves the
  /// interview too. Any "Do it later" to-do for it is ticked done.
  Future<void> dismissOldQuestion(InterviewItem item, {required String today}) async {
    final old = item.old;
    if (old == null) return;
    final now = await (db.select(db.careerQuestions)..where((q) => q.id.equals(old.id))).getSingleOrNull();
    if (now == null || now.deleted || now.status == 'dismissed') return;
    await dismissQuestion(now, today: today);
    await _closeLaterTodo(item.answerId, today: today);
  }

  Future<void> _setStatus(InterviewItem item, String status) async {
    final at = activityTime(DateTime.now());
    final id = item.answerId;
    final known = await (db.select(
      db.careerInterviewAnswers,
    )..where((a) => a.id.equals(id))).getSingleOrNull();
    if (known != null && !known.deleted && known.status == 'answered') return;
    await save(
      db.careerInterviewAnswers,
      CareerInterviewAnswersCompanion.insert(
        id: id,
        layer: item.layer.name,
        topic: item.topic,
        questionId: item.questionId,
        subject: Value(item.subject),
        subjectLabel: Value(item.subjectLabel),
        status: Value(status),
        created: known?.created ?? at,
        changed: at,
        deleted: const Value(false),
      ),
      id,
    );
  }

  /// Merges answers already given to Confirm your profile into the
  /// interview, as the person's own words. Each is merged once (its id
  /// comes from the old question's). An answer later changed in Confirm
  /// your profile is changed here too, unless it was since answered again
  /// in the interview. Returns how many were added or changed.
  Future<int> mergeOldAnswers() async {
    final have = {for (final a in await db.select(db.careerInterviewAnswers).get()) a.id: a};
    var added = 0;
    for (final q in await questions(status: 'answered')) {
      final id = interviewAnswerId(q.id, '');
      if (q.answer.trim().isEmpty) continue;
      if (have[id] case final known?) {
        // A row only skipped or put off here holds no answer: the one given
        // there replaces it.
        final open = known.status != 'answered';
        if (!open && (known.deleted || known.source != 'question' || known.answer == q.answer)) continue;
        await save(
          db.careerInterviewAnswers,
          known.copyWith(
            answer: q.answer,
            status: 'answered',
            deleted: false,
            tag: open ? EvidenceTag.said.name : known.tag,
            source: open ? 'question' : known.source,
            sourceLink: open ? 'question:${q.id}' : known.sourceLink,
            wordings: jsonEncode(builtInWordings(q.answer).toJson()),
            changed: activityTime(DateTime.now()),
          ),
          id,
        );
        added++;
        continue;
      }
      final at = '${q.answered ?? q.asked}T00:00:00';
      await save(
        db.careerInterviewAnswers,
        CareerInterviewAnswersCompanion.insert(
          id: id,
          layer: InterviewLayer.past.name,
          topic: 'confirm',
          questionId: q.id,
          subjectLabel: Value(q.topic),
          answer: Value(q.answer),
          tag: Value(EvidenceTag.said.name),
          source: const Value('question'),
          sourceLink: Value('question:${q.id}'),
          wordings: Value(jsonEncode(builtInWordings(q.answer).toJson())),
          status: const Value('answered'),
          created: at,
          changed: at,
        ),
        id,
      );
      added++;
    }
    return added;
  }
}

/// The Journal line for a finished sitting: counts only, never answers.
({String title, String detail}) sittingSummary({
  required int answered,
  required int later,
  required int skipped,
}) => (
  title: 'Profile interview: $answered answered',
  detail: [if (later > 0) '$later for later', if (skipped > 0) '$skipped skipped'].join(', '),
);
