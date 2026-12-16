/// Learn while browsing (plan L1) and the company profile (plan L2).
///
/// While the setting is on, each employer or careers page the person opens
/// in Udyoga is read on the device, from what the page has already loaded,
/// and sorted by rules (no AI) into what an applicant needs: how the
/// employer hires, its tests, its interview format, values, tips, benefits
/// and facts about the role. Each item is kept with its page's link and
/// date in the employer notes (see employer_notes.dart).
///
/// Udyoga never clicks, scrolls, navigates or fetches anything here: the
/// script only reads the page. LinkedIn, Facebook and review sites are
/// left to research mode and the employer brief. Lines that name a member
/// of staff (a name with a job title, or a quote from a named person) are
/// never kept.
library;

import 'package:drift/drift.dart';

import '../db/database.dart';
import 'ats.dart' show jobPostingFromLd, ldObjects, ldTypes;
import 'book.dart';
import 'employer_notes.dart';
import 'employers.dart' show normaliseEmployer;
import 'form_fill.dart' show capText, maxLabel, pageJson, safeWebUrl;
import 'json.dart';
import 'mail_match.dart' show isSharedPortal, siteOf;

/// Local setting: 'off' when Udyoga should not learn from employer pages
/// on this device; on otherwise (the default).
const learnBrowsingKey = 'udyoga.learn.browsing';

/// Whether learning is on, from the stored [value] of [learnBrowsingKey].
bool learnBrowsingOn(String? value) => value != 'off';

// ---------------------------------------------------------------------------
// When learning applies.

/// Why a page is one Udyoga learns from.
enum LearnWhy {
  /// The tab belongs to an application, or the page is a saved job.
  linked,

  /// The page is on the same site as a saved job or an application.
  sameSite,

  /// A recruitment system employers share (Trac, Jobtrain, NHS Jobs
  /// adverts, Health Jobs UK): the employer must come from elsewhere.
  recruitmentSystem,

  /// A host with "careers" or "jobs" in its name, usually the employer's own.
  careersSite,
}

/// Recruitment systems many employers advertise on. Learning works there,
/// but the employer's name never comes from the site's own name.
const learnRecruitmentHosts = ['trac.jobs', 'jobtrain.co.uk', 'healthjobsuk.com', 'jobs.nhs.uk'];

/// Job boards that list many employers: never learned from unless the page
/// is linked to an application or a saved job.
const learnJobBoards = [
  'indeed.com',
  'indeed.co.uk',
  'reed.co.uk',
  'totaljobs.com',
  'cv-library.co.uk',
  'monster.com',
  'monster.co.uk',
  'adzuna.co.uk',
  'jobsite.co.uk',
  'findajob.dwp.gov.uk',
  'google.com',
  'jooble.org',
  'simplyhired.co.uk',
  'guardianjobs.co.uk',
  'jobs.ac.uk',
  'careerjet.co.uk',
  'civilservicejobs.service.gov.uk',
  'jobs.hscni.net',
];

/// Path parts of sign-in, account and form pages: nothing is learned there.
const _privatePaths = {
  'apply',
  'application',
  'applications',
  'login',
  'logon',
  'signin',
  'sign-in',
  'register',
  'registration',
  'account',
  'my-account',
  'myaccount',
  'dashboard',
  'profile',
  'checkout',
};

String _bareHost(String url) =>
    (Uri.tryParse(url)?.host ?? '').toLowerCase().replaceFirst(RegExp(r'^www\.'), '');

bool _hostIn(String host, List<String> list) => list.any((h) => host == h || host.endsWith('.$h'));

/// Whether [url] is an NHS Jobs advert (not a search or sign-in page).
bool isNhsJobsAdvert(String url) {
  final u = Uri.tryParse(url);
  if (u == null || !_hostIn(_bareHost(url), ['jobs.nhs.uk'])) return false;
  return u.path.toLowerCase().contains('jobadvert');
}

/// Why Udyoga may learn from [url], or null when it may not: social and
/// review sites, sign-in and form pages, and job boards are skipped. [linked]
/// is true when the tab belongs to an application or the page is a saved
/// job; [knownUrls] are the addresses of saved jobs and applications.
LearnWhy? learnWhy(String url, {bool linked = false, Iterable<String> knownUrls = const []}) {
  final safe = safeWebUrl(url);
  if (safe.isEmpty || isSocialSite(safe) || isReviewSite(safe)) return null;
  final u = Uri.parse(safe);
  if (u.pathSegments.any((s) => _privatePaths.contains(s.toLowerCase()))) return null;
  final host = _bareHost(safe);
  if (linked) return LearnWhy.linked;
  if (_hostIn(host, ['jobs.nhs.uk'])) return isNhsJobsAdvert(safe) ? LearnWhy.recruitmentSystem : null;
  if (_hostIn(host, learnJobBoards)) return null;
  if (_hostIn(host, learnRecruitmentHosts)) return LearnWhy.recruitmentSystem;
  if (!isSharedPortal(host)) {
    final site = siteOf(host);
    for (final k in knownUrls) {
      final h = _bareHost(k);
      if (h.isEmpty || isSharedPortal(h) || _hostIn(h, learnJobBoards) || _hostIn(h, learnRecruitmentHosts)) {
        continue;
      }
      if (siteOf(h) == site) return LearnWhy.sameSite;
    }
  }
  if (RegExp(r'careers|jobs').hasMatch(host)) {
    return isSharedPortal(host) ? LearnWhy.recruitmentSystem : LearnWhy.careersSite;
  }
  return null;
}

/// Whether the site's own name may stand for the employer: not on shared
/// recruitment systems, whose name is theirs, not the employer's.
bool siteNamesEmployer(String url) {
  final host = _bareHost(url);
  return !isSharedPortal(host) && !_hostIn(host, learnRecruitmentHosts) && !_hostIn(host, learnJobBoards);
}

/// Words that do not tell one employer from another ("Ltd", "&").
const _identityNoise = {
  'the',
  'and',
  'ltd',
  'limited',
  'plc',
  'llp',
  'inc',
  'co',
  'company',
  'group',
  'uk',
  'careers',
  'career',
  'jobs',
};

List<String> _identityWords(String name) => [
  for (final w in normaliseEmployer(name).split(' '))
    if (w.isNotEmpty && !_identityNoise.contains(w)) w,
];

/// Whether [a] and [b] may name the same employer, read loosely: the same
/// words once case, punctuation, "&" or "and" and endings such as "Ltd"
/// are set aside, the same letters with the spaces taken out, or one
/// name's words found whole in the other's ("Example Health" in "Example
/// Health Systems"). Used where a wrong match must be refused, so it errs
/// towards a match, and is never narrower than the key notes are kept
/// under: the same [employerKeyOf], or the same letters once spaces are
/// taken out, always resembles, even for a name made only of words such
/// as "The" or "Co".
bool resemblesEmployer(String a, String b) {
  final ka = employerKeyOf(a);
  if (ka.isNotEmpty && ka == employerKeyOf(b)) return true;
  final na = normaliseEmployer(a).replaceAll(' ', '');
  if (na.isNotEmpty && na == normaliseEmployer(b).replaceAll(' ', '')) return true;
  final x = _identityWords(a), y = _identityWords(b);
  if (x.isEmpty || y.isEmpty) return false;
  if (x.join() == y.join()) return true;
  final sx = ' ${x.join(' ')} ', sy = ' ${y.join(' ')} ';
  return sx.contains(sy) || sy.contains(sx);
}

/// Whether the person acted on [j]: saved it or applied for it. A job a
/// feed brought in and nobody touched ('new'), and one dismissed or
/// deleted, is not.
bool actedOn(Job j) => !j.deleted && (j.status == 'saved' || j.status == 'applied');

/// The addresses and employers the person's own records vouch for: their
/// applications (not deleted) and the jobs they acted on ([actedOn]). A
/// listing a feed brought in can never make its site trusted.
List<({String url, String company})> trustAnchors({
  required Iterable<JobApplication> applications,
  required Iterable<Job> jobs,
}) => [
  for (final a in applications)
    if (!a.deleted) (url: a.url, company: a.company),
  for (final j in jobs)
    if (actedOn(j)) (url: j.url, company: j.company),
];

/// The employer a page is about, in this order: the application's or saved
/// job's [company], the employer a job listing the person has not acted on
/// names ([listed]), the employer the page's job markup names ([markup]), a
/// known employer named on the page ([guessed], see guessEmployer), an
/// "Employer:" line on the page ([labelled]), then, on the employer's own
/// site only, the site's name ([siteName]) or its address. '' when unclear.
///
/// What a page (or a feed's listing) says about itself is only trusted to
/// name an employer the person already has ([existing]: applications, saved
/// jobs, notes, watched employers), or one that [resemblesEmployer] it,
/// when the page is [linked] to an application or a job the person acted
/// on, is on a shared recruitment system where the posting names the
/// employer, or is on the same site as one of that employer's applications
/// or acted-on jobs ([known], see [trustAnchors]). Otherwise any careers
/// site could claim to be an employer the person applied to and slip its
/// words into that employer's profile: such a page's notes are filed under
/// a name from its own address instead.
String learnEmployerName({
  required String url,
  String company = '',
  String listed = '',
  String markup = '',
  String guessed = '',
  String labelled = '',
  String siteName = '',
  bool linked = false,
  Iterable<({String url, String company})> known = const [],
  Iterable<String> existing = const [],
}) {
  if (company.trim().isNotEmpty) return capText(company.trim(), maxLabel);
  final trusted = linked || !siteNamesEmployer(url);
  final have = [
    for (final n in [...existing, for (final k in known) k.company])
      if (n.trim().isNotEmpty) n,
  ];
  final site = siteOf(_bareHost(url));
  // Whether the page may use [name]: a new employer, or one of the person's
  // whose own applications or acted-on jobs are on this site.
  bool mayUse(String name) {
    if (trusted) return true;
    if (!have.any((e) => resemblesEmployer(e, name))) return true;
    return known.any(
      (k) =>
          resemblesEmployer(k.company, name) && siteNamesEmployer(k.url) && siteOf(_bareHost(k.url)) == site,
    );
  }

  String? claimed;
  for (final n in [listed, markup, guessed, labelled]) {
    if (n.trim().isNotEmpty) {
      claimed = capText(n.trim(), maxLabel);
      break;
    }
  }
  if (claimed != null && mayUse(claimed)) return claimed;
  if (!siteNamesEmployer(url)) return '';
  if (claimed == null) {
    final own = siteName
        .trim()
        .replaceAll(
          RegExp(r'\s{0,3}[-|–:]?\s{0,3}(careers?|jobs|vacancies|recruitment)$', caseSensitive: false),
          '',
        )
        .trim();
    if (own.length > 1 && mayUse(own)) return capText(own, maxLabel);
  }
  final word = site.split('.').first.replaceAll(RegExp(r'[-_]+'), ' ').trim();
  if (word.length < 2) return '';
  final named = word
      .split(' ')
      .map((w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}')
      .join(' ');
  // An address that reads as one of the person's employers ("tpp.example"
  // for TPP) is kept under the whole address, never merged.
  return mayUse(named) ? named : site;
}

/// The company of a saved job or application ([known]) on the same site as
/// [url], or ''. Never on shared recruitment systems or job boards, where
/// one site serves many employers.
String companyOnSameSite(String url, Iterable<({String url, String company})> known) {
  if (!siteNamesEmployer(url)) return '';
  final site = siteOf(_bareHost(url));
  for (final k in known) {
    final h = _bareHost(k.url);
    if (k.company.trim().isEmpty || h.isEmpty || !siteNamesEmployer(k.url)) continue;
    if (siteOf(h) == site) return k.company.trim();
  }
  return '';
}

/// The value of an "Employer:" or "Employer name" line on [text], or ''.
String employerLabelIn(String text) {
  final lines = text.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).take(400).toList();
  final label = RegExp(
    r'^(?:employer name|hiring organisation|employer|organisation|organization)\s*(?:[:\-–]\s*(.+)|$)',
    caseSensitive: false,
  );
  for (var i = 0; i < lines.length; i++) {
    final m = label.firstMatch(lines[i]);
    if (m == null) continue;
    final rest = (m[1] ?? '').trim();
    if (rest.length > 1 && rest.length <= 80) return rest;
    if (rest.isEmpty && i + 1 < lines.length && lines[i + 1].length <= 80) return lines[i + 1];
  }
  return '';
}

// ---------------------------------------------------------------------------
// Reading the page.

/// Reads the open page for learning: its address, title, the text it
/// shows, its JSON-LD scripts, its site name and its links. Reads only;
/// it presses, scrolls and loads nothing. Returns a JSON string.
const learnPageScript = r'''(function () {
  var ld = [];
  document.querySelectorAll('script[type="application/ld+json"]').forEach(function (s) {
    if (ld.length < 20) ld.push((s.textContent || '').slice(0, 100000));
  });
  var site = document.querySelector('meta[property="og:site_name"]');
  var links = []; var seen = {};
  var as = document.querySelectorAll('a[href]');
  for (var i = 0; i < as.length && links.length < 300; i++) {
    var t = (as[i].innerText || as[i].textContent || '').replace(/\s+/g, ' ').trim();
    var h = as[i].href || '';
    if (t.length < 3 || t.length > 80 || h.indexOf('http') !== 0 || seen[h]) continue;
    seen[h] = 1; links.push({t: t, h: h});
  }
  var text = document.body ? document.body.innerText : '';
  return JSON.stringify({
    url: location.href,
    title: document.title,
    text: text.slice(0, 200000),
    ld: ld,
    site: site ? (site.getAttribute('content') || '') : '',
    links: links,
    loading: document.readyState !== 'complete'
  });
})()''';

/// A link on the page, by its words and address.
class PageLink {
  const PageLink(this.text, this.url);
  final String text, url;
}

/// The page as [learnPageScript] read it. Everything is capped, as the
/// page controls what its script returns.
class LearnPage {
  const LearnPage({
    required this.url,
    this.title = '',
    this.text = '',
    this.ld = const [],
    this.siteName = '',
    this.links = const [],
    this.loading = false,
  });

  final String url, title, text, siteName;
  final List<String> ld;
  final List<PageLink> links;

  /// Still loading: read it again once it has settled.
  final bool loading;

  static const maxText = 200000, maxLd = 20, maxLdChars = 100000, maxLinks = 300;

  static LearnPage? decode(Object? raw) {
    final v = pageJson(raw);
    if (v is! Map) return null;
    final url = safeWebUrl(v['url']);
    if (url.isEmpty) return null;
    final links = <PageLink>[];
    for (final l in (v['links'] is List ? v['links'] as List : const []).take(maxLinks)) {
      if (l is! Map) continue;
      final href = safeWebUrl(l['h']);
      final text = str(l['t']).replaceAll(RegExp(r'\s+'), ' ').trim();
      if (href.isEmpty || text.length < 3) continue;
      links.add(PageLink(capText(text, 80), href));
    }
    return LearnPage(
      url: url,
      title: capText(str(v['title']).trim(), maxLabel),
      text: capText(str(v['text']), maxText),
      ld: [
        for (final s in (v['ld'] is List ? v['ld'] as List : const []).take(maxLd))
          if (s is String) capText(s, maxLdChars),
      ],
      siteName: capText(str(v['site']).trim(), maxLabel),
      links: links,
      loading: v['loading'] == true,
    );
  }

  /// The employer the page's JobPosting markup names, or ''.
  String get markupEmployer {
    for (final j in ldObjects(ld)) {
      if (!ldTypes(j).contains('JobPosting')) continue;
      final org = j['hiringOrganization'];
      final name = org is Map ? str(org['name']) : str(org);
      if (name.trim().isNotEmpty) return name.trim();
    }
    return '';
  }

  /// The page's text with its job markup's description, for the rules.
  String get fullText {
    final described = [
      for (final j in ldObjects(ld))
        if (ldTypes(j).contains('JobPosting')) htmlToText(str(j['description'])),
    ].where((d) => d.isNotEmpty && !text.contains(d.substring(0, d.length.clamp(0, 60))));
    return [text, ...described].join('\n');
  }
}

// ---------------------------------------------------------------------------
// Rules.

/// What the coverage counts: seven things an applicant wants to know.
enum LearnArea {
  hiring('hiring steps', 'How they hire', [NoteKind.hiring]),
  tests('tests', 'Tests and assessments', [NoteKind.tests]),
  interview('interview format', 'Interview format', [NoteKind.interview]),
  ourValues('values', 'Values and words', [NoteKind.value, NoteKind.word]),
  tips('tips', 'Tips for applicants', [NoteKind.tip]),
  benefits('benefits', 'Benefits', [NoteKind.benefit]),
  role('role facts', 'Role facts', [NoteKind.role]);

  const LearnArea(this.label, this.title, this.kinds);

  /// In a sentence ("still missing: interview format").
  final String label;

  /// As a heading.
  final String title;
  final List<NoteKind> kinds;
}

/// Words that start a capital-letter run but are not a person's name.
const _notNames = {
  'the',
  'our',
  'your',
  'this',
  'that',
  'we',
  'you',
  'they',
  'it',
  'a',
  'an',
  'and',
  'or',
  'of',
  'to',
  'interview',
  'interviews',
  'telephone',
  'phone',
  'video',
  'online',
  'stage',
  'step',
  'route',
  'option',
  'health',
  'systems',
  'system',
  'team',
  'teams',
  'office',
  'assessment',
  'assessments',
  'application',
  'applications',
  'process',
  'test',
  'tests',
  'logic',
  'reasoning',
  'apply',
  'careers',
  'career',
  'jobs',
  'job',
  'trust',
  'nhs',
  'hsc',
  'service',
  'services',
  'group',
  'limited',
  'ltd',
  'plc',
  'university',
  'college',
  'council',
  'hospital',
  'care',
  'centre',
  'center',
  'digital',
  'data',
  'clinical',
  'support',
  'implementation',
  'graduate',
  'graduates',
  'meet',
  'about',
  'join',
  'why',
  'how',
  'what',
  'who',
  'face',
  'decision',
  'offer',
  'results',
  'benefits',
  'values',
  'senior',
  'junior',
  'head',
  'lead',
  'chief',
  'manager',
  'director',
  'specialist',
  'officer',
  'hiring',
  'recruitment',
  'people',
  'human',
  'resources',
  'monday',
  'tuesday',
  'wednesday',
  'thursday',
  'friday',
  'saturday',
  'sunday',
  'january',
  'february',
  'march',
  'april',
  'may',
  'june',
  'july',
  'august',
  'september',
  'october',
  'november',
  'december',
};

const _roleNouns =
    r'(?:Head|Director|Manager|Lead|Leader|Chief|Officer|Specialist|Engineer|Developer|Consultant|Recruiter'
    r'|Co-?ordinator|Analyst|Partner|Founder|CEO|CTO|COO|CFO|President|Executive|Adviser|Advisor|Nurse|Matron'
    r'|Doctor|Administrator|Assistant|Associate|Graduate|Trainee|Apprentice|Supervisor|Designer|Scientist'
    r'|Programmer|Tester|Architect|Owner|Representative|Talent|Clerk|Secretary)';

const _nameRun = r"([A-Z][a-z'’-]+(?:\s+[A-Z][a-z'’-]+){1,2})";

final _personSigns = [
  // "Jane Example, Implementation Specialist" or "Jane Example – Head of People".
  RegExp('$_nameRun\\s*(?:,|\\||[-–—]|\\()\\s*(?:[A-Z][A-Za-z&]*\\s+){0,3}(?:of\\s+)?$_roleNouns\\b'),
  // "says Jane Example", "according to Jane Example".
  RegExp('\\b(?:says|said|explains|explained|adds|added|according to|told us|tells us)\\s+$_nameRun'),
  // "Jane Example says".
  RegExp('$_nameRun,?\\s+(?:says|said|explains|explained|adds|added)\\b'),
  // A quote and who said it: "…" – Jane Example.
  RegExp('["“”][^"“”]{3,300}["“”]\\s{0,3}[-–—,]?\\s{0,3}$_nameRun'),
];

/// The longest line [namesAPerson] checks.
const maxPersonCheck = 500;

final _title = RegExp(r'^\s*(?:Dr|Mr|Mrs|Ms|Mx|Miss|Prof)\.?\s+[A-Z][a-z]');

/// Whether [line] names a person: a title (Dr, Mrs), a name with a job
/// title, or a quote or words given to a named person. Such lines are
/// never kept (UK GDPR: staff are not what the profile is about).
///
/// A line over [maxPersonCheck] characters is not checked (the rules would
/// take too long on it) and counts as naming one, so it is never kept.
bool namesAPerson(String line) {
  if (line.length > maxPersonCheck) return true;
  if (_title.hasMatch(line)) return true;
  bool notName(String w) => _notNames.contains(w.toLowerCase().replaceAll(RegExp(r"[’']s$"), ''));
  for (final re in _personSigns) {
    for (final m in re.allMatches(line)) {
      // "Meet Jane Example": the words before the name are dropped first.
      final words = m[1]!.split(RegExp(r'\s+')).skipWhile(notName).toList();
      if (words.length >= 2 && !words.any(notName)) return true;
    }
  }
  return false;
}

List<String> _lines(String text) => [
  for (final l in text.split(RegExp(r'\r?\n')))
    if (l.replaceAll(RegExp(r'\s+'), ' ').trim() case final t when t.isNotEmpty) t,
];

/// The sentences in [text], a numbered step's number taken off.
List<String> _sentencesOf(String text) => [
  for (final line in _lines(text))
    for (final s in line.replaceFirst(_stepNumber, '').split(RegExp(r'(?<=[.!?])\s+(?=[A-Z0-9"“])')))
      if (s.trim().length > 3) s.trim(),
];

final _stepNumber = RegExp(r'^(?:(?:step|stage)\s*)?\d{1,2}\s*[.):\-–]\s+', caseSensitive: false);

String _cut(String s, [int n = 280]) => s.length > n ? '${s.substring(0, n - 1)}…' : s;

RegExp _ci(String p) => RegExp(p, caseSensitive: false);

/// Stages of a hiring process, by what a line names.
final _stages = <String, RegExp>{
  'apply': _ci(r'\b(apply|applying|application|submit|register|cv|online form)\b'),
  'screen': _ci(
    r'\b(shortlist\w*|screen(ing)?|processing|sift\w*|contacted|review(ed)? (your|the) application)\b',
  ),
  'test': _ci(r'\b(tests?|assessments?|exercise|psychometric|aptitude)\b'),
  'interview': _ci(r'\binterview'),
  'decision': _ci(r'\b(decision|offer|outcome|results?)\b'),
  'checks': _ci(r'\b(references?|pre-employment|checks|dbs|onboarding|start date|induction)\b'),
};

Set<String> _stagesIn(String s) => {
  for (final e in _stages.entries)
    if (e.value.hasMatch(s)) e.key,
};

/// The hiring stages [text] names: apply, screen, test, interview,
/// decision and checks, in that order. Lines over 500 characters name none.
/// For patterns across employers and the follow-up reminder (plan L3, L4).
List<String> hiringStagesIn(String text) => text.length > maxPersonCheck
    ? const []
    : [
        for (final k in _stages.keys)
          if (_stagesIn(text).contains(k)) k,
      ];

/// Interview formats, by what Udyoga calls them.
final _formats = <String, RegExp>{
  'Face-to-face': _ci(r'face[- ]to[- ]face|in[- ]person|at (our|the) (office|site)|on[- ]?site'),
  'Video': _ci(r'\bvideo\b|\bteams\b|\bzoom\b|\bonline interview'),
  'Phone': _ci(r'\bphone\b|telephone'),
  'Panel': _ci(r'\bpanel\b'),
  'Competency based': RegExp(r'[Cc]ompetenc(y|ies)|\bSTAR\b'),
  'Values based': _ci(r'values[- ]based'),
  'Strengths based': _ci(r'strengths?[- ]based'),
  'Technical': _ci(r'technical interview|case study'),
};

/// The interview formats [text] describes ("Face-to-face", "Panel",
/// "Competency based"), in a fixed order. For practice and patterns.
List<String> interviewFormatsIn(String text) => [
  for (final e in _formats.entries)
    if (text.length <= 2000 && e.value.hasMatch(text)) e.key,
];

final _step = _ci(r'^(?:(?:step|stage)\s*(\d{1,2})\b\s*[.):\-–]?|(\d{1,2})\s*[.):\-–])\s*(.{2,})$');

({int n, String text})? _stepOf(String line) {
  final m = _step.firstMatch(line);
  if (m == null) return null;
  return (n: int.parse(m[1] ?? m[2]!), text: m[3]!.trim());
}

final _processTitle = _ci(
  r'^(?:.*\broute\s*(?:\d+|one|two|three|[a-c])\b.*|.*\boption\s*\d+\b.*'
  r'|(?:the |our )?(?:application|recruitment|hiring|selection|interview|assessment) process\b.*'
  r'|how (?:to apply|we hire|we recruit|to join)\b.*|(?:the |our )?process\s*:?)$',
);

bool _isProcessTitle(String line) => line.length <= 80 && _processTitle.hasMatch(line);

final _timing = _ci(
  r'\b(?:within|in|after|roughly|about|around|approximately|up to|takes?|usually|typically|normally)\b'
  r'[^.]{0,30}?\b(\d{1,2}|one|two|three|four|five|six|seven|eight|nine|ten|a few|a couple of)\s+'
  r'(?:working\s+|business\s+|calendar\s+)?(days?|weeks?|months?)\b',
);

const _numberWords = {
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
};

/// The wait [text] states, in days ("within 2 weeks" is 14, "within one
/// week" 7), or null when it states none or only a vague one ("a few").
/// For the follow-up reminder from the employer's own timing (plan L3).
int? statedWaitDays(String text) {
  final m = _timing.firstMatch(text);
  if (m == null) return null;
  final n = int.tryParse(m[1]!) ?? _numberWords[m[1]!.toLowerCase()];
  if (n == null) return null;
  final unit = m[2]!.toLowerCase();
  return n *
      (unit.startsWith('week')
          ? 7
          : unit.startsWith('month')
          ? 30
          : 1);
}

/// The hiring process: each numbered list of steps (or, under a heading
/// such as "Application process" or "Route 1", each run of lines that name
/// stages) as one item, its heading first and then "1. …" per step; and
/// sentences that give the process's timing or its routes.
List<NoteDraft> hiringItems(String text) {
  final lines = _lines(text);
  final out = <NoteDraft>[];
  final inBlocks = <String>[];
  var title = '';
  var titleAge = 0;
  var i = 0;
  void block(List<String> steps) {
    // Cut first: the person rules then only ever see a short line.
    final kept = [
      for (final s in steps)
        if (_cut(s, 200) case final c when !namesAPerson(c)) c,
    ];
    if (kept.length < 2) return;
    inBlocks.addAll(steps);
    out.add(
      NoteDraft(
        NoteKind.hiring,
        [if (title.isNotEmpty) title, for (final (k, s) in kept.indexed) '${k + 1}. $s'].join('\n'),
      ),
    );
  }

  while (i < lines.length && out.length < 6) {
    final l = lines[i];
    if (_isProcessTitle(l) && _stepOf(l) == null) {
      title = _cut(l.replaceFirst(RegExp(r'\s*:\s*$'), ''), 80);
      titleAge = 0;
      i++;
      continue;
    }
    final step = _stepOf(l);
    if (step != null && step.n == 1) {
      final steps = [_cut(step.text, 200)];
      var j = i + 1;
      while (j < lines.length && steps.length < 12) {
        final next = _stepOf(lines[j]);
        if (next == null || next.n != steps.length + 1) break;
        steps.add(_cut(next.text, 200));
        j++;
      }
      if (steps.length >= 2 && steps.any((s) => _stagesIn(s).isNotEmpty)) block(steps);
      title = '';
      i = j;
      continue;
    }
    if (title.isNotEmpty && step == null && l.length <= 160 && _stagesIn(l).isNotEmpty) {
      final steps = [l];
      final kinds = {..._stagesIn(l)};
      var j = i + 1;
      while (j < lines.length && steps.length < 10) {
        final x = lines[j];
        if (_isProcessTitle(x) || _stepOf(x) != null || x.length > 160) break;
        if (_stagesIn(x).isNotEmpty) {
          steps.add(x);
          kinds.addAll(_stagesIn(x));
        } else if (j + 1 < lines.length && _stagesIn(lines[j + 1]).isNotEmpty && lines[j + 1].length <= 160) {
          // A line between two stages ("Bring your photo ID") is a step too.
          steps.add(x);
        } else {
          break;
        }
        j++;
      }
      if (steps.length >= 3 && kinds.length >= 3) {
        block(steps);
        title = '';
        i = j;
        continue;
      }
    }
    if (title.isNotEmpty && ++titleAge > 2) title = '';
    i++;
  }
  // Timings and routes said in a sentence, outside the steps.
  var said = 0;
  for (final s in _sentencesOf(text)) {
    if (said >= 4) break;
    if (s.length > 240 || inBlocks.any((b) => b.contains(s) || s.contains(b))) continue;
    final timing = _timing.hasMatch(s) && (_stagesIn(s).isNotEmpty || _ci(r'\bprocess\b').hasMatch(s));
    final routes = _ci(r'\b(two|three|four|\d) (routes|ways to apply|stages|steps)\b').hasMatch(s);
    if ((timing || routes) && !namesAPerson(s)) {
      out.add(NoteDraft(NoteKind.hiring, _cut(s)));
      said++;
    }
  }
  return out;
}

/// The test types employers name, by what Udyoga calls them.
final _testTypes = <String, RegExp>{
  'Logic and reasoning': _ci(
    r'logic(al)?\s*(&|and)\s*reasoning|logical reasoning|abstract reasoning|inductive reasoning|deductive reasoning',
  ),
  'Numerical reasoning': _ci(r'numerical (reasoning|test|assessment)|numeracy test'),
  'Verbal reasoning': _ci(r'verbal (reasoning|test)'),
  'Situational judgement': _ci(r'situational judge?ment'),
  'Psychometric test': _ci(r'psychometric'),
  'Aptitude test': _ci(r'\baptitude'),
  'Language test': _ci(r'(english|language) (test|assessment)|\bielts\b|\boet\b'),
  'Presentation': _ci(r'\bpresentation\b'),
  'In-tray exercise': _ci(r'in[- ]tray'),
  'Assessment centre': _ci(r'assessment (centre|center|day)'),
  'Personality questionnaire': _ci(r'personality (questionnaire|test|assessment)'),
  'Technical or coding test': _ci(r'coding (test|challenge|exercise)|technical (test|assessment|exercise)'),
};

/// The test types [text] names ("Logic and reasoning", "Presentation"), in
/// a fixed order. For study topics (plan L3).
List<String> testTypesIn(String text) => [
  for (final e in _testTypes.entries)
    if (e.value.hasMatch(text)) e.key,
];

final _sampleHeading = _ci(
  r'(questions? (such as|like|include)|example questions|sample questions|practice questions|question types|'
  r'types of questions?)',
);
final _sampleKinds = _ci(
  r'number (sequence|series|puzzle|pattern)|odd one out|word pairs?|analog(y|ies)|next in the (sequence|series)|'
  r'missing (number|letter|word)|is to .{1,20} as ',
);

/// Tests and assessments: lines that name a test type, and the sample
/// question types a page shows ("Sample question: Odd one out…").
List<NoteDraft> testItems(String text) {
  final out = <NoteDraft>[];
  final lines = _lines(text);
  for (final s in _sentencesOf(text)) {
    if (out.length >= 8) break;
    if (s.length <= 240 && testTypesIn(s).isNotEmpty && !namesAPerson(s)) {
      out.add(NoteDraft(NoteKind.tests, _cut(s)));
    }
  }
  final samples = <String>[];
  for (var i = 0; i < lines.length && samples.length < 6; i++) {
    if (lines[i].length > 160) continue;
    if (_sampleHeading.hasMatch(lines[i])) {
      // The questions under it: each asks something or names its type; a
      // plain short line ("Tips") is the next heading.
      for (final l in lines.skip(i + 1).take(6)) {
        if (l.length > 160 || _isProcessTitle(l)) break;
        if (!l.contains('?') && !l.contains(':') && !_sampleKinds.hasMatch(l)) break;
        if (!samples.contains(l)) samples.add(l);
      }
    } else if (_sampleKinds.hasMatch(lines[i]) && !samples.contains(lines[i])) {
      samples.add(lines[i]);
    }
  }
  for (final s in samples.take(6)) {
    if (!namesAPerson(s)) out.add(NoteDraft(NoteKind.tests, 'Sample question: ${_cut(s, 200)}'));
  }
  return out;
}

final _interviewFormat = _ci(
  r'face[- ]to[- ]face|in[- ]person|\bvideo\b|\bphone\b|telephone|\bpanel\b|competenc(y|ies)|values[- ]based|'
  r'strengths?[- ]based|at (our|the|your) (office|university|site)|on[- ]?site|\bremote(ly)?\b|\bonline\b|'
  r'\bteams\b|\bzoom\b|one[- ]to[- ]one|structured interview|technical interview|case study',
);

/// Interview format: sentences about an interview or screening call that
/// say how it is done (face-to-face, video, panel, competency or values
/// based, STAR).
List<NoteDraft> interviewItems(String text) => [
  for (final s in _sentencesOf(text))
    if (s.length <= 240 &&
        _ci(r'\binterview|\bscreen(ing)? call|\bphone screen').hasMatch(s) &&
        (_interviewFormat.hasMatch(s) || RegExp(r'\bSTAR\b').hasMatch(s)) &&
        !namesAPerson(s))
      NoteDraft(NoteKind.interview, _cut(s)),
].take(8).toList();

final _tip = _ci(
  r"\b(make sure|we recommend|we'?d recommend|we suggest|recommended|be sure to|remember to|(do not|don'?t) forget|"
  r'top tip|tips?:|bring (your|a|photo|proof|id|along)|turn up with|arrive (early|on time|\d+ minutes)|'
  r'include (all|your|any|every|details|examples|evidence|relevant)|prepare (for|by|yourself|examples)|'
  r'read the (job|person) (description|specification)|research (us|the company|our))\b',
);

/// Tips for applicants: what the employer asks applicants to do or bring.
List<NoteDraft> tipItems(String text) {
  final out = <NoteDraft>[];
  for (final l in _lines(text)) {
    if (out.length >= 8) break;
    // A numbered step keeps its words, without the number.
    final s = _stepOf(l)?.text ?? l;
    if (s.length <= 240 && _tip.hasMatch(s) && !namesAPerson(s)) out.add(NoteDraft(NoteKind.tip, _cut(s)));
  }
  return out;
}

final _benefitHeading = _ci(
  r"^(our |employee |staff )?(benefits|perks|rewards|what we offer|what you'?ll get|why work (for|with) us|"
  r'benefits (and|&) perks)\s*:?$',
);
final _benefitWords = _ci(
  r'\b(pension|holidays?|annual leave|days? (of )?leave|private (health|medical)|health ?care|bonus|'
  r'share (scheme|options)|cycle to work|gym|flexible working|hybrid working|parental leave|maternity|paternity|'
  r'life (assurance|insurance)|employee assistance|discounts?|free (lunch|meals|parking|fruit)|relocation|'
  r'season ticket|wellbeing (support|programme)|sick pay)\b',
);

/// Benefits: the lines under a "Benefits" heading, and lines that name a
/// benefit (pension, holiday, private health care and the like).
List<NoteDraft> benefitItems(String text) {
  final picked = <String>[];
  final lines = _lines(text);
  for (var i = 0; i < lines.length; i++) {
    if (lines[i].length < 40 && _benefitHeading.hasMatch(lines[i])) {
      for (final l in lines.skip(i + 1).take(10)) {
        if (l.length > 120 || _isProcessTitle(l) || _benefitHeading.hasMatch(l)) break;
        if (l.length > 60 && !_benefitWords.hasMatch(l)) break;
        if (!picked.contains(l)) picked.add(l);
      }
    }
  }
  for (final l in lines) {
    if (l.length <= 200 && _benefitWords.hasMatch(l) && !picked.contains(l)) picked.add(l);
  }
  return [
    for (final l in picked.take(10))
      if (!namesAPerson(l)) NoteDraft(NoteKind.benefit, _cut(l)),
  ];
}

final _roleFact = _ci(
  r'£\s?\d|\bsalary\b|per annum|\bband\s?\d|agenda for change|^location\b|\bbased (in|at)\b|'
  r'\b\d{1,2}(\.\d)?\s*hours\b|full[- ]time|part[- ]time|hours per week|monday to friday|\bshifts?\b|'
  r'\bpermanent\b|fixed[- ]term|\btemporary\b|\bcontract\b|secondment|\btravel\w*\b|'
  r"\b(essential|desirable|required|requirements?|must have|you will need|you'?ll need|we are looking for|"
  r"we'?re looking for|no experience|experience (is )?(required|needed|preferred)|qualifications?|degree|"
  r'skills|keen to learn)\b',
);

/// Role facts: pay (salary, £, band), location, hours, contract, travel
/// and requirements, from the page and its job markup.
List<NoteDraft> roleItems(LearnPage page) {
  final out = <NoteDraft>[];
  for (final j in ldObjects(page.ld)) {
    if (!ldTypes(j).contains('JobPosting')) continue;
    final p = jobPostingFromLd(j, pageUrl: page.url);
    if (p == null) continue;
    final pay = p.salaryMin == null
        ? ''
        : p.salaryMax != null && p.salaryMax != p.salaryMin
        ? '£${_money(p.salaryMin!)} to £${_money(p.salaryMax!)}'
        : '£${_money(p.salaryMin!)}';
    final type = j['employmentType'] is List
        ? (j['employmentType'] as List).map(str).join(', ')
        : str(j['employmentType']);
    out.add(
      NoteDraft(
        NoteKind.role,
        [
          'Job: ${p.title}',
          if (pay.isNotEmpty) 'pay $pay',
          if (p.location.isNotEmpty) 'in ${p.location}',
          if (type.isNotEmpty) type.toLowerCase().replaceAll('_', ' '),
          if (p.closing != null) 'closes ${p.closing}',
        ].join(' · '),
      ),
    );
    if (out.length >= 3) break;
  }
  for (final s in _sentencesOf(page.text)) {
    if (out.length >= 12) break;
    if (s.length <= 240 && _roleFact.hasMatch(s) && !namesAPerson(s)) {
      out.add(NoteDraft(NoteKind.role, _cut(s)));
    }
  }
  return out;
}

String _money(int n) => n.toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');

/// What [area] finds on [page], names dropped and each item once.
List<NoteDraft> learnArea(LearnArea area, LearnPage page) {
  final text = page.fullText;
  final found = switch (area) {
    LearnArea.hiring => hiringItems(text),
    LearnArea.tests => testItems(text),
    LearnArea.interview => interviewItems(text),
    // The employer brief's own rules: values, words, facts and red flags.
    LearnArea.ourValues => briefItemsFromPage(url: page.url, text: text),
    LearnArea.tips => tipItems(text),
    LearnArea.benefits => benefitItems(text),
    LearnArea.role => roleItems(page),
  };
  return tidyItems(found);
}

/// Everything Udyoga learns from [page], area by area.
List<NoteDraft> learnFromPage(LearnPage page) =>
    tidyItems([for (final a in LearnArea.values) ...learnArea(a, page)]);

/// [items] without those that name a person, each kind and wording once.
List<NoteDraft> tidyItems(List<NoteDraft> items) {
  final seen = <String>{};
  return [
    for (final d in items)
      if (!d.body.split('\n').any(namesAPerson) &&
          seen.add('${d.kind.name}|${d.body.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim()}'))
        d,
  ];
}

// ---------------------------------------------------------------------------
// Coverage and suggestions.

/// Which of the seven areas Udyoga knows something about.
class Coverage {
  const Coverage(this.known);

  final Set<LearnArea> known;

  int get count => known.length;
  static int get total => LearnArea.values.length;

  List<LearnArea> get missing => [
    for (final a in LearnArea.values)
      if (!known.contains(a)) a,
  ];

  /// "Udyoga knows 4 of 7 things about Example Health Systems: hiring steps ✓
  /// tests ✓ tips ✓ role facts ✓. Still missing: interview format, values,
  /// benefits."
  String sentence(String employer) {
    final has = [
      for (final a in LearnArea.values)
        if (known.contains(a)) '${a.label} ✓',
    ];
    final head = 'Udyoga knows $count of $total things about $employer';
    final gaps = missing.map((a) => a.label).join(', ');
    if (has.isEmpty) return '$head yet.';
    return missing.isEmpty ? '$head: ${has.join(' ')}.' : '$head: ${has.join(' ')}. Still missing: $gaps.';
  }
}

/// The coverage of notes of these [kinds] (NoteKind names).
Coverage coverageOf(Iterable<String> kinds) {
  final have = kinds.toSet();
  return Coverage({
    for (final a in LearnArea.values)
      if (a.kinds.any((k) => have.contains(k.name))) a,
  });
}

final _gapWords = <LearnArea, RegExp>{
  LearnArea.hiring: _ci(
    r'application process|how to apply|recruitment process|hiring process|our process|selection process|'
    r'what to expect|how we hire|how we recruit',
  ),
  LearnArea.tests: _ci(r'\b(assessments?|tests?|aptitude|psychometric|assessment centre)\b'),
  LearnArea.interview: _ci(r'\binterview'),
  LearnArea.ourValues: _ci(r'\b(our values|values|culture|about us|who we are|our story|mission)\b'),
  LearnArea.tips: _ci(r'\b(tips|advice|faqs?|frequently asked|hints)\b'),
  LearnArea.benefits: _ci(r'\b(benefits|perks|rewards|what we offer|working here|life at|why join)\b'),
  LearnArea.role: _ci(
    r'\b(careers|vacancies|current (jobs|roles|openings)|our roles|job openings|open roles)\b',
  ),
};

/// Links on [page] likely to fill the [coverage]'s gaps, at most one per
/// area and [most] in all: on the same site, not this page. Udyoga only
/// names them; the person decides whether to open one.
List<({LearnArea area, PageLink link})> gapLinks(LearnPage page, Coverage coverage, {int most = 4}) {
  final site = siteOf(_bareHost(page.url));
  String bare(String u) => u.split('#').first.replaceFirst(RegExp(r'/$'), '');
  final here = bare(page.url);
  final out = <({LearnArea area, PageLink link})>[];
  for (final area in coverage.missing) {
    if (out.length >= most) break;
    final re = _gapWords[area]!;
    for (final l in page.links) {
      if (bare(l.url) == here || siteOf(_bareHost(l.url)) != site) continue;
      if (isSocialSite(l.url) || isReviewSite(l.url) || !re.hasMatch(l.text)) continue;
      if (out.any((o) => bare(o.link.url) == bare(l.url))) continue;
      out.add((area: area, link: l));
      break;
    }
  }
  return out;
}

// ---------------------------------------------------------------------------
// Progress.

/// Where learning from a page has got to.
enum LearnStage { reading, looking, done, unclear }

/// What the progress bar on the browser page shows.
class LearnProgress {
  const LearnProgress({
    required this.stage,
    required this.url,
    this.employer = '',
    this.area,
    this.added = 0,
    this.coverage = const Coverage({}),
    this.suggestions = const [],
  });

  final LearnStage stage;
  final String url, employer;

  /// The area being looked for now.
  final LearnArea? area;

  /// New items kept from this page.
  final int added;
  final Coverage coverage;
  final List<({LearnArea area, PageLink link})> suggestions;

  bool get busy => stage == LearnStage.reading || stage == LearnStage.looking;

  /// How far it has got, 0 to 1.
  double get fraction => switch (stage) {
    LearnStage.reading => 0.1,
    LearnStage.looking => 0.2 + 0.7 * ((area?.index ?? 0) + 1) / LearnArea.values.length,
    LearnStage.done || LearnStage.unclear => 1,
  };

  String get headline => switch (stage) {
    LearnStage.reading => 'Reading this page…',
    LearnStage.looking =>
      'Looking for hiring steps, tests, interview format, values, tips, benefits, role facts',
    LearnStage.done =>
      added == 0
          ? 'Done: nothing new about $employer on this page. You can move on.'
          : 'Done: learned $added new ${added == 1 ? 'thing' : 'things'} about $employer from this page. '
                'You can move on.',
    LearnStage.unclear => 'Not learning from this page: Udyoga can\'t tell which employer it is about.',
  };

  /// The line under the headline.
  String get detail => switch (stage) {
    LearnStage.reading =>
      '${employer.isEmpty ? 'Learning' : 'Learning about $employer'}… Stay on this page until it says done.',
    LearnStage.looking =>
      'Learning about $employer… ${(fraction * 100).round()}%, now: ${area?.label ?? ''}. Stay on this page until '
          'it says done.',
    LearnStage.done => coverage.sentence(employer),
    LearnStage.unclear => 'Link this page to an application to learn from it.',
  };

  LearnProgress copyWith({LearnStage? stage, LearnArea? area, int? added, String? employer}) => LearnProgress(
    stage: stage ?? this.stage,
    url: url,
    employer: employer ?? this.employer,
    area: area ?? this.area,
    added: added ?? this.added,
    coverage: coverage,
    suggestions: suggestions,
  );
}

// ---------------------------------------------------------------------------
// The company profile's data.

/// One employer that has notes, for the Companies list.
class CompanySummary {
  const CompanySummary({required this.name, required this.notes, required this.coverage, required this.last});
  final String name;
  final int notes;
  final Coverage coverage;

  /// When Udyoga last read something about it (local time).
  final String last;
}

/// Whether [a] and [b] name the same employer, by the normalised name.
bool sameEmployer(String a, String b) {
  final x = normaliseEmployer(a);
  return x.isNotEmpty && x == normaliseEmployer(b);
}

/// The employer notes for the company profile and the learning progress.
extension LearnBook on CareerBook {
  /// The notes about [employer] kept from [url].
  Future<List<EmployerNote>> employerNotesFrom({required String employer, required String url}) =>
      (db.select(db.careerEmployerNotes)
            ..where(
              (n) =>
                  n.deleted.not() & n.employerKey.equals(employerKeyOf(employer)) & n.sourceUrl.equals(url),
            )
            ..orderBy([(n) => OrderingTerm.asc(n.seen)]))
          .get();

  /// The names of every employer with notes, each spelling once.
  Future<List<String>> notedEmployers() async {
    final t = db.careerEmployerNotes;
    final q = db.selectOnly(t, distinct: true)
      ..addColumns([t.employer])
      ..where(t.deleted.not());
    return [
      for (final r in await q.get())
        if (r.read(t.employer) case final e? when e.trim().isNotEmpty) e,
    ];
  }

  /// What Udyoga knows about [employer].
  Future<Coverage> employerCoverage(String employer) async =>
      coverageOf((await employerNotes(employer: employer)).map((n) => n.kind));

  /// Every employer with notes, most recently read first. Notes with no
  /// employer (a screen research mode could not place) are left out.
  Future<List<CompanySummary>> companies() async {
    final by = <String, List<EmployerNote>>{};
    for (final n in await employerNotes()) {
      if (n.employerKey.isEmpty || n.employer.trim().isEmpty) continue;
      (by[n.employerKey] ??= []).add(n);
    }
    final out = [
      for (final notes in by.values)
        CompanySummary(
          // employerNotes() is newest first: the latest spelling of the name.
          name: notes.first.employer.trim(),
          notes: notes.length,
          coverage: coverageOf(notes.map((n) => n.kind)),
          last: notes.first.seen,
        ),
    ]..sort((a, b) => b.last.compareTo(a.last));
    return out;
  }
}

/// The employer's own careers address among [notes]' sources: the site its
/// notes came from most often, not a shared recruitment system, job board,
/// social or review site. Only hosts on the same site as one of the
/// employer's own saved jobs or applications ([linkedUrls]) count, so a
/// page that merely claimed to be the employer is never watched. '' when
/// there is none. For "Watch this employer".
String careersAddressOf(Iterable<EmployerNote> notes, {required Iterable<String> linkedUrls}) {
  final sites = {
    for (final u in linkedUrls)
      if (safeWebUrl(u) case final s when s.isNotEmpty && siteNamesEmployer(s)) siteOf(_bareHost(s)),
  }..remove('');
  if (sites.isEmpty) return '';
  final counts = <String, int>{};
  for (final n in notes) {
    final url = safeWebUrl(n.sourceUrl);
    if (url.isEmpty || isSocialSite(url) || isReviewSite(url) || !siteNamesEmployer(url)) continue;
    if (!sites.contains(siteOf(_bareHost(url)))) continue;
    final host = Uri.parse(url).host.toLowerCase();
    counts[host] = (counts[host] ?? 0) + 1;
  }
  if (counts.isEmpty) return '';
  final best = counts.entries.reduce((a, b) => b.value > a.value ? b : a).key;
  return 'https://$best/';
}

/// Who an item's words come from, for "… says": the employer itself on its
/// own pages, otherwise the kind of source (a review, an inspection report).
String saidBy(EmployerNote n) {
  final who = n.employer.trim().isEmpty ? 'The employer' : n.employer.trim();
  return switch (sourceKindOf(n.sourceUrl)) {
    'Web page' => '$who says',
    'Reviews' => n.kind == NoteKind.candidate.name ? 'A candidate says' : 'A staff review says',
    'Inspection report' => 'An inspection report says',
    'LinkedIn' => 'A LinkedIn page says',
    'Facebook' => 'A Facebook page says',
    'News' => 'A news page says',
    'Ombudsman' => 'An ombudsman says',
    'Tribunal record' => 'A tribunal record says',
    'Board papers' => 'Board papers say',
    final other => '$other says',
  };
}
