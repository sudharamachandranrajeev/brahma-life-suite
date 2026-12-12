/// Reads what a job advert says about visa sponsorship, sentence by
/// sentence, and sorts each sentence into one of a few kinds:
///
///  * a refusal ("we cannot offer sponsorship", "unable to accept
///    applicants with Skilled Worker visas");
///  * an offer that holds only if the job qualifies ("sponsorship only if
///    the role meets the criteria");
///  * an offer for people already in the UK ("sponsorship available for UK
///    based candidates only");
///  * a genuine offer ("we are a licensed sponsor and can offer Skilled
///    Worker sponsorship");
///  * the NHS standard line ("applications from job seekers who require
///    current Skilled worker sponsorship ... are welcome"), which appears on
///    nearly every NHS advert and says nothing about whether this job can be
///    sponsored.
///
/// A pure function of the text; no network, no AI.
library;

/// What one sentence says about sponsorship, strongest first: when an
/// advert has several, the first in this order decides.
enum SponsorshipWording {
  refusal('No visa sponsorship'),
  conditional('Sponsorship only if the job qualifies'),
  maybeNot('Sponsorship may not be available'),
  ukBasedOnly('Sponsorship for people already in the UK'),
  offer('Visa sponsorship offered'),
  boilerplate('Standard "sponsorship welcome" line'),
  none('');

  const SponsorshipWording(this.label);
  final String label;

  /// An offer of some kind (genuine, conditional or UK-only).
  bool get offers => this == offer || this == conditional || this == ukBasedOnly;
}

/// One sentence and what it says.
class SponsorshipLine {
  const SponsorshipLine(this.wording, this.quote);
  final SponsorshipWording wording;
  final String quote;

  @override
  String toString() => '${wording.name}: "$quote"';
}

RegExp _re(String pattern) => RegExp(pattern, caseSensitive: false);

const _sw =
    r'(?:visa\s+|work\s+permit\s+|immigration\s+|skilled\s+worker\s+|employment\s+|h-?1b\s+|tier\s*2\s+)?';

final _refusals = [
  _re(
    r'\b(?:no|not\s+(?:be\s+)?(?:able|in\s+a\s+position)\s+to\s+(?:offer|provide|support|consider)|unable\s+to\s+(?:offer|provide|support|consider)'
    r"|cannot\s+(?:offer|provide|support)|can(?:'|’)t\s+(?:offer|provide|support)"
    r'|(?:do|does|will|are|is|would)\s+not\s+(?:be\s+)?(?:offer(?:ing)?|provid(?:e|ing)|support(?:ing)?|consider(?:ing)?)'
    r"|(?:don|doesn|won)(?:'|’)t\s+(?:offer|provide|support))\s+(?:any\s+)?"
    '${_sw}sponsorship',
  ),
  _re(r'\bsponsorship\s+(?:is|will)\s+not\s+(?:be\s+)?(?:available|offered|provided|possible|considered)'),
  _re(r'\bsponsorship\s+(?:is\s+)?unavailable'),
  _re(
    r"\b(?:not|unable\s+to|cannot|can(?:'|’)t|will\s+not|won(?:'|’)t|do\s+not|does\s+not)\s+(?:be\s+able\s+to\s+)?sponsor\b",
  ),
  _re(r'\bnot\s+eligible\s+for\s+(?:visa\s+|skilled\s+worker\s+|tier\s*2\s+)?sponsorship'),
  _re(
    r'\bwithout\s+(?:the\s+need\s+for\s+|requiring\s+|needing\s+|the\s+need\s+of\s+)?(?:current\s+or\s+future\s+|now\s+or\s+in\s+the\s+future\s+|future\s+)?(?:visa\s+|employer\s+|employment\s+)?sponsorship',
  ),
  _re(
    r'\b(?:does|do)\s+not\s+(?:hold|have)\s+an?\s+(?:visa\s+|skilled\s+worker\s+)?sponsor(?:ship)?\s+licen[cs]e',
  ),
  _re(
    r'\b(?:unable|not\s+able)\s+to\s+(?:accept|consider)\s+(?:applications\s+from\s+)?(?:candidates|applicants|anyone|those|people|job\s?seekers|individuals)\s+(?:who|that)\s+(?:require|need|will\s+require)\s+(?:visa\s+|skilled\s+worker\s+)?sponsorship',
  ),
  // "We are unable to accept applicants with Skilled Worker visas."
  _re(
    r"\b(?:unable\s+to|not\s+able\s+to|cannot|can(?:'|’)t|do\s+not|will\s+not)\s+(?:accept|consider|employ|take)\s+(?:applications\s+from\s+)?(?:candidates|applicants|anyone|those|people|individuals|workers)\s+(?:with|holding|on|who\s+(?:hold|have))\s+(?:an?\s+)?(?:current\s+)?(?:skilled\s+worker|tier\s*2|health\s+and\s+care(?:\s+worker)?|sponsored|work)\s+visas?",
  ),
  _re(
    r'\b(?:does|do)\s+not\s+meet\s+the\s+(?:eligibility\s+)?(?:criteria|requirements)\s+for\s+(?:visa\s+|skilled\s+worker\s+)?sponsorship',
  ),
  _re(r'\b(?:visa\s+)?sponsorship\s*(?:available)?\s*[:\-–]\s*no\b'),
  _re(
    r'\bnot\s+(?:open|available)\s+to\s+(?:candidates|applicants)\s+(?:who|that)\s+(?:require|need)\s+(?:visa\s+)?sponsorship',
  ),
  _re(
    r'\b(?:requir|need)\w*\s+(?:visa\s+|skilled\s+worker\s+)?sponsorship\s+(?:will|would|can|cannot)\s*not\s+be\s+(?:considered|accepted)',
  ),
  _re(
    r'\b(?:requir|need)\w*\s+(?:visa\s+|skilled\s+worker\s+)?sponsorship\s+cannot\s+be\s+(?:considered|accepted)',
  ),
  _re(r'\bnot\s+an?\s+(?:licensed|registered|approved)\s+(?:visa\s+)?sponsor'),
];

/// "Those who need sponsorship are welcome / will be considered": the NHS
/// standard line.
final _welcome = _re(
  r'\b(?:require|need|requiring|needing)\s+(?:current\s+)?(?:skilled\s+worker\s+|visa\s+)?sponsorship\b.{0,120}?\b(?:are\s+welcome|welcome\s+to\s+apply|will\s+be\s+considered|are\s+encouraged|can\s+apply)',
);

final _maybeNot = _re(r'\bsponsorship\s+(?:may|might)\s+not\s+be\s+(?:available|offered|possible|provided)');

/// An offer that holds only if the job or the person qualifies.
final _conditional = [
  _re(
    r'\bsponsorship\b.{0,80}?\b(?:only\s+)?(?:if|where|when)\s+(?:you\s+are\s+|the\s+(?:candidate|applicant)\s+is\s+)?eligible',
  ),
  _re(
    r'\bsponsorship\b.{0,80}?\bsubject\s+to\s+(?:meeting\s+)?(?:the\s+)?(?:eligibility|home\s+office|ukvi|visa)\b',
  ),
  _re(
    r'\bsponsorship\b.{0,80}?\b(?:only\s+)?(?:if|where|provided)\s+(?:the\s+)?(?:role|post|position|job|salary|vacancy)\s+(?:meets|qualifies|is\s+eligible)',
  ),
  _re(
    r"\bif\s+(?:the\s+)?(?:role|post|position|job|vacancy)\s+(?:does\s+not|doesn(?:'|’)t)\s+meet\s+(?:the\s+)?(?:eligibility|criteria|requirements)",
  ),
  _re(
    r'\b(?:only|may)\s+be\s+(?:able\s+to\s+)?(?:offer|provide)\w*\s+(?:visa\s+|skilled\s+worker\s+)?sponsorship\s+(?:if|where)',
  ),
];

/// Sponsorship for people already in the UK (an in-country switch only).
final _ukBasedOnly = [
  _re(
    r'\bsponsorship\b.{0,80}?\b(?:UK|United\s+Kingdom)[- ]based\s+(?:candidates|applicants|individuals|people|workers)',
  ),
  _re(
    r'\b(?:UK|United\s+Kingdom)[- ]based\s+(?:candidates|applicants|individuals|people|workers)\b.{0,60}?\bsponsorship',
  ),
  _re(
    r'\bsponsorship\b.{0,80}?\b(?:candidates|applicants|those|people)\s+(?:already\s+)?(?:living\s+|residing\s+|based\s+)?(?:in|within)\s+the\s+(?:UK|United\s+Kingdom)\b',
  ),
  _re(r'\bin[- ]country\s+(?:visa\s+)?(?:sponsorship|switch(?:es)?)\b'),
  _re(
    r'\bsponsorship\b.{0,60}?\b(?:no|not)\s+(?:available\s+)?(?:for\s+)?(?:overseas|international)\s+(?:candidates|applicants|recruitment)',
  ),
];

final _offers = [
  _re(
    r'\b(?:visa\s+)?sponsorship\s+(?:is\s+|may\s+be\s+|can\s+be\s+|will\s+be\s+)?(?:available|offered|provided|considered|possible)\b',
  ),
  _re(
    r'\b(?:we|the\s+trust|the\s+employer|the\s+company|the\s+board|this\s+(?:post|role|position))\s+(?:can|will|are\s+able\s+to|is\s+able\s+to|may|would)\s+(?:offer|provide|consider|support)\s+(?:visa\s+|skilled\s+worker\s+)?sponsorship',
  ),
  _re(r'\b(?:licensed|registered|approved)\s+(?:visa\s+|skilled\s+worker\s+)?sponsor\b'),
  _re(r'\b(?:visa|sponsorship)\s*[:\-–]\s*(?:yes|provided|available)\b'),
  _re(r'\bvisa\s+(?:will\s+be\s+)?(?:provided|arranged)\b'),
  _re(r'\b(?:offer|offers|offering|provide|provides)\s+(?:visa\s+|skilled\s+worker\s+)?sponsorship\b'),
  _re(
    r'\b(?:certificate\s+of\s+sponsorship|CoS)\s+(?:is\s+|will\s+be\s+|can\s+be\s+)?(?:available|offered|provided|issued)\b',
  ),
];

/// What [sentence] says about sponsorship.
SponsorshipWording sponsorshipWordingOf(String sentence) {
  final s = sentence;
  if (!RegExp(r'sponsor|\bvisa|\bCoS\b|in[- ]country', caseSensitive: false).hasMatch(s)) {
    return SponsorshipWording.none;
  }
  if (_conditional.any((r) => r.hasMatch(s))) return SponsorshipWording.conditional;
  if (_ukBasedOnly.any((r) => r.hasMatch(s))) return SponsorshipWording.ukBasedOnly;
  // The NHS line before refusals: "those requiring sponsorship will be
  // considered" is not a refusal.
  if (_welcome.hasMatch(s)) return SponsorshipWording.boilerplate;
  if (_refusals.any((r) => r.hasMatch(s))) return SponsorshipWording.refusal;
  if (_maybeNot.hasMatch(s)) return SponsorshipWording.maybeNot;
  if (_offers.any((r) => r.hasMatch(s))) return SponsorshipWording.offer;
  return SponsorshipWording.none;
}

/// Every sentence in [sentences] that says something about sponsorship.
List<SponsorshipLine> sponsorshipLines(Iterable<String> sentences) => [
  for (final s in sentences)
    if (sponsorshipWordingOf(s) case final w when w != SponsorshipWording.none) SponsorshipLine(w, s),
];

/// The advert's overall answer: the strongest line, or null when it says
/// nothing about sponsorship.
SponsorshipLine? sponsorshipVerdict(Iterable<String> sentences) {
  final lines = sponsorshipLines(sentences);
  if (lines.isEmpty) return null;
  return lines.reduce((a, b) => b.wording.index < a.wording.index ? b : a);
}

/// A plain sentence on what [w] means for someone who needs sponsorship.
String sponsorshipMeaning(SponsorshipWording w) => switch (w) {
  SponsorshipWording.refusal => 'They will not sponsor a visa for this job.',
  SponsorshipWording.conditional =>
    'They may sponsor, but only if the job meets the visa rules: check the occupation code and pay.',
  SponsorshipWording.maybeNot => 'Sponsorship may not be possible: ask before applying.',
  SponsorshipWording.ukBasedOnly =>
    'Sponsorship only for people already living in the UK (a switch from another UK visa).',
  SponsorshipWording.offer => 'A good sign if you need a visa.',
  SponsorshipWording.boilerplate =>
    'The standard NHS line: it does not say this job can be sponsored. Check the band and occupation code.',
  SponsorshipWording.none => '',
};
