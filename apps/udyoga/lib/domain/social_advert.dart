/// The social advert check (sponsorship plan S5): a care job advert seen on
/// Facebook, Instagram, TikTok, Telegram or WhatsApp, shared or pasted into
/// Udyoga, scored against a rubric of warning and reassuring signs. Each
/// sign shows the words that matched and its source. The verdict is about
/// the advert, never a judgement of a person, and the wording is fair to
/// small genuine employers: many post on Facebook and use WhatsApp.
///
/// Udyoga never fetches social pages: a link is kept as a link only. The
/// register, CQC and Companies House checks use the cached files and, with
/// the person's key, Companies House with only the company's name or
/// number.
library;

import 'dart:convert';

import 'package:brahma_core/brahma_core.dart' show daysBetween, newId;
import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';

import '../db/database.dart';
import 'book.dart';
import 'companies_house.dart';
import 'cqc.dart';
import 'json.dart';
import 'listing_check.dart' show officialSite;
import 'sponsors.dart';

// ---- sources ----

/// A source a sign rests on.
class SignSource {
  const SignSource(this.name, [this.url = '']);
  final String name, url;
}

const _homeOffice = SignSource(
  'GOV.UK: sponsorship costs cannot be passed to the worker',
  'https://www.gov.uk/government/publications/workers-and-temporary-workers-guidance-for-sponsors-part-2-sponsor-a-worker',
);
const _fraud = SignSource(
  'GOV.UK: visa fraud, how to spot it',
  'https://www.gov.uk/government/news/protect-yourself-from-visa-and-immigration-fraud',
);
const _dhsc = SignSource(
  'DHSC code of practice for international recruitment',
  'https://www.gov.uk/government/publications/code-of-practice-for-the-international-recruitment-of-health-and-social-care-personnel',
);
const _eaa = SignSource(
  'Employment agencies may not charge work-seekers for finding work (Employment Agencies Act 1973)',
  'https://www.gov.uk/employment-agencies-and-businesses',
);
const _rules = SignSource(
  'Immigration Rules, Appendix Skilled Worker',
  'https://www.gov.uk/guidance/immigration-rules/immigration-rules-appendix-skilled-worker',
);
const _register = SignSource(
  'Home Office register of licensed sponsors',
  'https://www.gov.uk/government/publications/register-of-licensed-sponsors-workers',
);
const _cqc = SignSource('Care Quality Commission register', 'https://www.cqc.org.uk/search/services');
const _companies = SignSource(
  'Companies House',
  'https://find-and-update.company-information.service.gov.uk/',
);
const _ofcom = SignSource(
  'Ofcom: 070 personal numbers are often misused',
  'https://www.ofcom.org.uk/phones-and-broadband/phone-numbers/review-070-number-range',
);
const _advert = SignSource('The advert text');

// ---- signs ----

enum SignLevel { stop, high, medium, low, positive }

/// One sign found in an advert.
class AdvertSign {
  const AdvertSign({
    required this.id,
    required this.label,
    required this.level,
    this.weight = 0,
    this.evidence = '',
    this.source = _advert,
  });

  /// The rubric id (C1, H4, M2, P1...).
  final String id;
  final String label;
  final SignLevel level;

  /// Points added to the risk score (negative for a reassuring sign); a
  /// stop sign sets the verdict on its own.
  final int weight;

  /// The words that matched, or what a register said.
  final String evidence;
  final SignSource source;

  bool get stop => level == SignLevel.stop;

  Json toJson() => {
    'id': id,
    'label': label,
    'level': level.name,
    'weight': weight,
    'evidence': evidence,
    'source': source.name,
    if (source.url.isNotEmpty) 'url': source.url,
  };

  factory AdvertSign.fromJson(Json j) => AdvertSign(
    id: str(j['id']),
    label: str(j['label']),
    level: SignLevel.values.where((l) => l.name == str(j['level'])).firstOrNull ?? SignLevel.low,
    weight: intOf(j['weight']) ?? 0,
    evidence: str(j['evidence']),
    source: SignSource(str(j['source']), str(j['url'])),
  );
}

// ---- verdicts ----

/// The verdict bands, most serious first.
enum AdvertVerdict {
  doNotPay(
    'Do not pay',
    'Do not pay anything. This advert asks for money for sponsorship.',
    'UK employers must pay sponsorship costs themselves and cannot pass them on, and UK agencies cannot '
        'charge you for finding work.',
  ),
  highRisk(
    'High risk',
    'Several serious warning signs',
    'Do not send money or documents until you have checked the employer yourself, using the contact details '
        'on its CQC listing or its own website.',
  ),
  checkFirst(
    'Check first',
    'Some things to check before you reply',
    'These can have innocent reasons. Small care homes often post on Facebook and use WhatsApp.',
  ),
  couldNotVerify(
    'Could not verify',
    'We could not identify the employer yet',
    'The advert does not name a company, CQC service or address we can check. Ask them for their CQC location '
        'ID or company number: a genuine employer can give it in seconds.',
  ),
  checksOut(
    'Checks out so far',
    'The employer checks out so far',
    'This does not prove the job is real or sponsored. Apply through the employer\'s own website or the phone '
        'number on its CQC listing.',
  );

  const AdvertVerdict(this.band, this.heading, this.body);
  final String band, heading, body;

  static AdvertVerdict? parse(String s) => values.where((v) => v.name == s).firstOrNull;
}

/// Where to turn, with current names and numbers.
class NextStep {
  const NextStep(this.title, this.body, {this.phone = '', this.url = ''});
  final String title, body, phone, url;
}

const reportFraud = NextStep(
  'Report Fraud',
  'Report a scam or a scam attempt (this replaced Action Fraud; England, Wales and Northern Ireland). If you '
      'paid, call your bank now. In Scotland call Police Scotland on 101.',
  phone: '0300 123 2040',
  url: 'https://www.reportfraud.police.uk',
);
const fairWorkAgency = NextStep(
  'Fair Work Agency',
  'An agency or employer charged a fee, takes deductions, keeps your passport or makes you take its housing.',
  phone: '0800 432 0804',
  url: 'https://www.gov.uk/guidance/how-to-report-serious-abuse-or-exploitation-at-work',
);
const modernSlaveryHelpline = NextStep(
  'Modern Slavery and Exploitation Helpline',
  'Free, 24 hours, confidential: forced work, debt you cannot pay off, threats.',
  phone: '08000 121 700',
  url: 'https://www.modernslaveryhelpline.org',
);
const _platform = NextStep(
  'Report the post',
  'Use the post\'s own Report option on the social network. Udyoga never reports anything for you.',
);
const _immigrationCrime = NextStep(
  'Paid for a certificate, or got a fake one?',
  'You can report it as an immigration crime. The report is confidential; if you are worried about your own '
      'status, get independent advice first.',
  url: 'https://www.gov.uk/report-immigration-crime',
);
const _adviser = NextStep(
  'Need immigration advice?',
  'Use an adviser registered with the Immigration Advice Authority, or a solicitor.',
  url: 'https://www.gov.uk/find-an-immigration-adviser',
);

/// What the advert check found.
class AdvertCheck {
  const AdvertCheck({
    required this.signs,
    required this.verdict,
    required this.facts,
    this.employer = '',
    this.checkedOn = '',
  });
  final List<AdvertSign> signs;
  final AdvertVerdict verdict;
  final AdvertFacts facts;

  /// The employer the checks were run on, or ''.
  final String employer;
  final String checkedOn;

  int get score => signs.where((s) => !s.stop).fold(0, (a, s) => a + s.weight);
  List<AdvertSign> get stops => signs.where((s) => s.stop).toList();
  List<AdvertSign> get warnings => signs.where((s) => !s.stop && s.weight > 0).toList();
  List<AdvertSign> get reassuring => signs.where((s) => s.weight < 0).toList();

  /// What the check could not tell.
  List<String> get notChecked => const [
    'Whether the job is real.',
    'The real hours and pay.',
    'Whether this employer sponsors this role.',
  ];

  /// The verdict's body, with the facts it rests on.
  String get summary => switch (verdict) {
    AdvertVerdict.doNotPay => 'It says: "${stops.first.evidence}". ${verdict.body}',
    AdvertVerdict.highRisk =>
      '${warnings.length} checks failed: ${warnings.map((s) => s.label).join('; ')}. ${verdict.body}',
    AdvertVerdict.checkFirst =>
      '${warnings.isEmpty ? 'Nothing serious found, but the employer could not be fully confirmed' : warnings.map((s) => s.label).join('; ')}. ${verdict.body}',
    AdvertVerdict.couldNotVerify => verdict.body,
    AdvertVerdict.checksOut =>
      '${reassuring.firstWhere((s) => s.id == 'P1', orElse: () => reassuring.first).evidence} ${verdict.body}',
  };

  /// The next steps for this verdict.
  List<NextStep> get nextSteps {
    final ids = {for (final s in signs) s.id};
    return [
      if (verdict == AdvertVerdict.doNotPay) _platform,
      if (verdict == AdvertVerdict.doNotPay || verdict == AdvertVerdict.highRisk) reportFraud,
      if (ids.contains('C1')) _immigrationCrime,
      if (ids.intersection(const {'C1', 'C4', 'H1', 'H2', 'H3', 'H12'}).isNotEmpty ||
          verdict == AdvertVerdict.highRisk)
        fairWorkAgency,
      modernSlaveryHelpline,
      if (verdict != AdvertVerdict.doNotPay) _adviser,
    ];
  }

  Json toJson() => {
    'verdict': verdict.name,
    'score': score,
    'employer': employer,
    'checkedOn': checkedOn,
    'signs': [for (final s in signs) s.toJson()],
  };
}

// ---- extraction ----

/// The parts of an advert the checks need.
class AdvertFacts {
  const AdvertFacts({
    this.emails = const [],
    this.phones = const [],
    this.urls = const [],
    this.messaging = const [],
    this.cqcIds = const [],
    this.companyNumbers = const [],
    this.postcodes = const [],
    this.employers = const [],
  });
  final List<String> emails, phones, urls, messaging, cqcIds, companyNumbers, postcodes;

  /// Organisation names found in the text ("... Care Ltd").
  final List<String> employers;
}

final _email = RegExp(r'[\w.+-]+@([\w-]+(?:\.[\w-]+)+)', caseSensitive: false);
final _url = RegExp(
  r'''(?:https?://|www\.|\b(?:wa\.me|t\.me|chat\.whatsapp\.com)/)[^\s<>"')]+''',
  caseSensitive: false,
);
final _phone = RegExp(r'(?:\+|00)\d[\d\s()-]{7,16}\d|\b0\d[\d\s-]{8,12}\d\b');
final _cqcId = RegExp(r'\b1-\d{9,11}\b');
final _companyNo = RegExp(
  r'\b(?:company|registration|reg\.?)\s*(?:number|no\.?|#)?\s*:?\s*((?:SC|NI|OC)?\d{6,8})\b',
  caseSensitive: false,
);
final _postcode = RegExp(r'\b[A-Z]{1,2}\d[A-Z\d]?\s*\d[A-Z]{2}\b');
final _orgName = RegExp(
  r"\b([A-Z][\w&'’-]*(?:\s+(?:[A-Z&][\w&'’-]*|of|and|the)){0,5}\s+"
  r'(?:Ltd|Limited|LLP|CIC|Care Homes?|Homecare|Home Care|Healthcare|Care Services|Care Group|Nursing Homes?|Care Ltd))\b',
);
const _messagingHosts = ['wa.me', 'chat.whatsapp.com', 'whatsapp.com', 't.me', 'telegram.me'];
const _socialHosts = [
  'facebook.com',
  'fb.com',
  'instagram.com',
  'tiktok.com',
  'linkedin.com',
  ..._messagingHosts,
];

String _host(String url) =>
    (Uri.tryParse(url.startsWith('http') ? url : 'https://$url')?.host ?? '').toLowerCase();

bool _hostIs(String host, String rule) => host == rule || host.endsWith('.$rule');

AdvertFacts extractFacts(String text) {
  final urls = {for (final m in _url.allMatches(text)) m[0]!.replaceFirst(RegExp(r'[.,;:!?]+$'), '')}
      .toList();
  return AdvertFacts(
    emails: {for (final m in _email.allMatches(text)) m[0]!.toLowerCase()}.toList(),
    phones: {for (final m in _phone.allMatches(text)) m[0]!.trim()}.toList(),
    urls: urls,
    messaging: [
      for (final u in urls)
        if (_messagingHosts.any((h) => _hostIs(_host(u), h))) u,
      if (RegExp(r'\bwhats\s?app\b', caseSensitive: false).hasMatch(text)) 'WhatsApp',
      if (RegExp(r'\btelegram\b', caseSensitive: false).hasMatch(text)) 'Telegram',
      if (RegExp(
        r'\b(?:dm|inbox) (?:me|us)\b|\bsend (?:me |us )?a dm\b',
        caseSensitive: false,
      ).hasMatch(text))
        'a direct message',
    ],
    cqcIds: {for (final m in _cqcId.allMatches(text)) m[0]!}.toList(),
    companyNumbers: {for (final m in _companyNo.allMatches(text)) m[1]!.toUpperCase()}.toList(),
    postcodes: {for (final m in _postcode.allMatches(text.toUpperCase())) m[0]!}.toList(),
    employers: {
      for (final m in _orgName.allMatches(text))
        m[1]!.replaceFirst(RegExp(r'^(?:At|Join|Contact|For|By|From|With)\s+'), '').trim(),
    }.toList(),
  );
}

/// The platform a link belongs to.
String platformOf(String url) {
  final h = _host(url);
  if (h.isEmpty) return 'other';
  for (final (rule, name) in const [
    ('facebook.com', 'facebook'),
    ('fb.com', 'facebook'),
    ('instagram.com', 'instagram'),
    ('tiktok.com', 'tiktok'),
    ('t.me', 'telegram'),
    ('telegram.me', 'telegram'),
    ('wa.me', 'whatsapp'),
    ('whatsapp.com', 'whatsapp'),
    ('linkedin.com', 'linkedin'),
  ]) {
    if (_hostIs(h, rule)) return name;
  }
  return 'other';
}

/// A hash of the advert's words, the same for a reposted copy.
String advertHash(String text) =>
    sha256.convert(utf8.encode(text.toLowerCase().replaceAll(RegExp(r'[^a-z0-9£]+'), ' ').trim())).toString();

// ---- phone numbers ----

/// UK number types that matter for the check (Ofcom's numbering plan).
enum PhoneKind {
  mobile,
  personal,
  pager,
  premium,
  geographic,
  nonGeographic,
  freephone,
  international,
  unknown,
}

/// The kind of [raw] by its UK number range: 070 personal numbers and 076
/// pagers (07624 is an Isle of Man mobile), 09 and 0871-0873 premium,
/// 080 freephone, 01 and 02 geographic, 03 and other 08 non-geographic.
PhoneKind phoneKind(String raw) {
  var d = raw.replaceAll(RegExp(r'[^\d+]'), '');
  if (d.startsWith('+44')) {
    d = '0${d.substring(3)}';
  } else if (d.startsWith('0044')) {
    d = '0${d.substring(4)}';
  } else if (d.startsWith('+') || d.startsWith('00')) {
    return PhoneKind.international;
  }
  d = d.replaceFirst(RegExp(r'^0\(?0?'), '0');
  if (!d.startsWith('0') || d.length < 10 || d.length > 11) return PhoneKind.unknown;
  if (d.startsWith('070')) return PhoneKind.personal;
  if (d.startsWith('076') && !d.startsWith('07624')) return PhoneKind.pager;
  if (d.startsWith('07')) return PhoneKind.mobile;
  if (d.startsWith('09') || RegExp(r'^087[1-3]').hasMatch(d)) return PhoneKind.premium;
  if (d.startsWith('080')) return PhoneKind.freephone;
  if (d.startsWith('01') || d.startsWith('02')) return PhoneKind.geographic;
  if (d.startsWith('03') || d.startsWith('08')) return PhoneKind.nonGeographic;
  return PhoneKind.unknown;
}

/// Personal email services, not an employer's own domain.
const personalEmailDomains = {
  'gmail.com',
  'googlemail.com',
  'outlook.com',
  'hotmail.com',
  'hotmail.co.uk',
  'live.com',
  'live.co.uk',
  'yahoo.com',
  'yahoo.co.uk',
  'icloud.com',
  'me.com',
  'aol.com',
  'proton.me',
  'protonmail.com',
  'yandex.com',
  'mail.com',
  'gmx.com',
};

// ---- text rules ----

RegExp _r(String p) => RegExp(p, caseSensitive: false);

/// A care worker advert (plurals too); nurses and seniors in nursing are not.
final _careAdvert = _r(
  r'\b(?:care|support)\s+(?:workers?|assistants?)\b|\bhome\s+carers?\b|\bcarers?\b|\bdomiciliary\b|\bcare\s*givers?\b|\bsenior carers?\b',
);

final _sponsorWord = _r(
  r'\b(?:cos|certificates? of sponsorship|sponsor(?:ship|ed|s)?|visas?|work permits?)\b',
);
final _negated = _r(
  r'\b(?:never|not|no|don.?t|do not|won.?t|will not|without)\b[^.!?\n]{0,30}\b(?:charge|fee|fees|pay|payment|cost)|free of charge|no (?:hidden )?fees?',
);

/// A money demand: a fee word, or a pound amount that is not a wage.
final _moneyDemand = _r(
  r'\b(?:fees?|charges?|charged|deposits?|payments?|packages?|invest(?:ment)?|costs?)\b'
  r'|\bpay\s+(?:for|us|upfront|up front|a|the|£)'
  r'|£\s?\d[\d,]*(?:\.\d+)?(?!\s*(?:k\b|per\b|an?\s+(?:hour|year)|/\s*h|p/?h\b|ph\b|hourly|annually|pa\b|p\.a\.|per annum|a\s+week|weekly|-|–|to\b))',
);

/// The sentences of [text] (also split on new lines).
List<String> _sentences(String text) => [
  for (final s in text.split(RegExp(r'(?<=[.!?])\s+|\n+')))
    if (s.trim().isNotEmpty) s.trim(),
];

/// True when [a] and [b] match within [words] words of each other in [s].
bool _near(String s, RegExp a, RegExp b, {int words = 12}) {
  int wordAt(int i) => RegExp(r'\s+').allMatches(s.substring(0, i)).length;
  for (final x in a.allMatches(s)) {
    for (final y in b.allMatches(s)) {
      if ((wordAt(x.start) - wordAt(y.start)).abs() <= words) return true;
    }
  }
  return false;
}

String _clip(String s) => s.length <= 200 ? s : '${s.substring(0, 197)}...';

/// The first sentence matching [re] (and not [unless]), or null.
String? _find(List<String> sentences, RegExp re, {RegExp? unless}) {
  for (final s in sentences) {
    if (re.hasMatch(s) && (unless == null || !unless.hasMatch(s))) return _clip(s);
  }
  return null;
}

/// The sign rules that read only the advert's words.
List<AdvertSign> textSigns(String text, AdvertFacts f, {double? hourFloor, int yearFloor = 25000}) {
  final ss = _sentences(text);
  final out = <AdvertSign>[];
  void add(
    String id,
    String label,
    SignLevel level,
    int weight,
    String? evidence, [
    SignSource source = _advert,
  ]) {
    if (evidence != null) {
      out.add(
        AdvertSign(id: id, label: label, level: level, weight: weight, evidence: evidence, source: source),
      );
    }
  }

  final claimsSponsor = _sponsorWord.hasMatch(text);

  // Stop signs.
  add(
    'C1',
    'Asks you to pay for sponsorship, a certificate or a visa "package"',
    SignLevel.stop,
    0,
    ss.where((s) => !_negated.hasMatch(s) && _near(s, _moneyDemand, _sponsorWord)).map(_clip).firstOrNull,
    _homeOffice,
  );
  add(
    'C2',
    'Offers a job "only for the visa" (payroll only, paper job, no work)',
    SignLevel.stop,
    0,
    _find(ss, _r(r'\bpayroll only\b|\bno work\b|\bpaper job\b|\bjust for (?:the )?visa\b|\bvisa job\b')),
    _fraud,
  );
  add(
    'C3',
    'Guarantees a visa or a certificate',
    SignLevel.stop,
    0,
    _find(
      ss,
      _r(
        r'\bguaranteed? (?:visa|cos|sponsorship|work permit)\b|\b100\s?% visa\b|\b(?:visa|cos|sponsorship|work permit)(?: success)? (?:is )?guaranteed\b',
      ),
    ),
    _fraud,
  );
  add(
    'C4',
    'Asks for payment by gift card, crypto, money transfer or to a personal account',
    SignLevel.stop,
    0,
    _find(
      ss,
      _r(
        r'\bgift cards?\b|\bvouchers?\b|\bcrypto|\bbitcoin\b|\busdt\b|\bwestern union\b|\bmoneygram\b|\bpay today to reserve\b|\bpersonal account\b',
      ),
    ),
    _fraud,
  );
  if (_careAdvert.hasMatch(text)) {
    final abroad = _r(
      r'\bfrom abroad\b|\boverseas (?:applicants|candidates)\b|\boutside (?:the )?uk\b|\bapply from [A-Z]\w+|\brelocation\b',
    );
    add(
      'C5',
      'Offers a new care worker visa to people outside the UK (closed since 22 July 2025)',
      SignLevel.stop,
      0,
      ss
          .where((s) => abroad.hasMatch(s) && (_sponsorWord.hasMatch(s) || claimsSponsor))
          .map(_clip)
          .firstOrNull,
      _rules,
    );
  }

  // High.
  add(
    'H1',
    'A recruitment, placement or "visa assistance" fee',
    SignLevel.high,
    40,
    _find(
      ss,
      _r(
        r'\b(?:recruitment|placement|registration|cv|job support|consultancy|service|processing|admin(?:istration)?|agency) (?:fees?|charges?)\b|\bvisa assistance\b',
      ),
      unless: _negated,
    ),
    _eaa,
  );
  add(
    'H2',
    'Asks you to repay visa or training costs, or deducts them from pay',
    SignLevel.high,
    40,
    ss
        .where(
          (s) => _near(
            s,
            _r(r'\brepay|\bpay back\b|\bbond\b|\bclaw ?back\b|\bdeduct'),
            _r(r'\bvisa|\bsponsor|\bisc\b|\bcos\b|\btraining\b'),
          ),
        )
        .map(_clip)
        .firstOrNull,
    _dhsc,
  );
  add(
    'H3',
    'Housing you must pay for or take to get the job',
    SignLevel.high,
    30,
    ss
        .where(
          (s) => _near(
            s,
            _r(r'\baccommodation\b|\bhousing\b'),
            _r(r'\bdeposit\b|\bmust\b|\bmandatory\b|\bcompulsory\b|\bpackage\b|£'),
          ),
        )
        .map(_clip)
        .firstOrNull,
    _dhsc,
  );
  add(
    'H12',
    'Asks you to pay for a criminal record, police or medical check through a site it picks',
    SignLevel.high,
    30,
    ss
        .where(
          (s) => _near(
            s,
            _r(
              r'\bcriminal record\b|\bicrr\b|\bpolice (?:check|clearance|certificate)\b|\bbackground check\b|\bmedical\b|\btb test\b',
            ),
            _r(r'\bfees?\b|\bpay(?:ment)?\b|£|\bcost\b|\bproof of payment\b'),
          ),
        )
        .map(_clip)
        .firstOrNull,
    _fraud,
  );

  // Medium.
  final otherWays =
      f.urls.any((u) => !_socialHosts.any((h) => _hostIs(_host(u), h))) ||
      f.phones.any((p) => phoneKind(p) == PhoneKind.geographic) ||
      f.emails.any((e) => !personalEmailDomains.contains(e.split('@').last));
  if (f.messaging.isNotEmpty && !otherWays) {
    add(
      'M1',
      'The only contact is a messaging app or a direct message',
      SignLevel.medium,
      20,
      'Contact by ${f.messaging.toSet().join(', ')}; no website, landline or work email.',
    );
  }
  final personal = [
    for (final e in f.emails)
      if (personalEmailDomains.contains(e.split('@').last)) e.split('@').last,
  ];
  if (personal.isNotEmpty) {
    add(
      'M2',
      'A personal email address, not the employer\'s own',
      SignLevel.medium,
      15,
      'Personal email (${personal.toSet().join(', ')}). Small homes sometimes use one: check the contact details on '
          'its CQC listing.',
    );
  }
  final low = _lowPay(ss, hourFloor: hourFloor, yearFloor: yearFloor);
  add(
    'M5',
    'Pay below the care worker minimum, or zero-hours, flexible or bank work, with sponsorship',
    SignLevel.medium,
    20,
    low ??
        (claimsSponsor
            ? _find(ss, _r(r'\bzero.?hours?\b|\bflexible hours\b|\bbank (?:staff|worker|shifts?)\b'))
            : null),
    _rules,
  );
  final odd = [
    for (final p in f.phones)
      if (phoneKind(p) case PhoneKind.personal || PhoneKind.pager || PhoneKind.premium) p,
  ];
  final onlyAbroad = f.phones.isNotEmpty && f.phones.every((p) => phoneKind(p) == PhoneKind.international);
  if (odd.isNotEmpty || onlyAbroad) {
    add(
      'M8',
      'A 070 personal, 076 pager or premium number, or only a number outside the UK',
      SignLevel.medium,
      15,
      odd.isNotEmpty
          ? 'A ${phoneKind(odd.first).name} number (${odd.first.replaceAll(RegExp(r'\d(?=\d{3})'), '•')}).'
          : 'The only phone number is outside the UK.',
      _ofcom,
    );
  }
  add(
    'M9',
    'Pressure to act fast',
    SignLevel.medium,
    15,
    _find(
      ss,
      _r(
        r'\blimited (?:slots|places|spaces)\b|\bonly \d+ (?:cos|slots|places)\b|\bpay today\b|\bexpires? (?:tonight|today)\b|\bact (?:fast|now)\b|\burgent(?:ly)? pay',
      ),
    ),
    _fraud,
  );
  add(
    'M10',
    'An offer without an interview, or "no experience, visa included"',
    SignLevel.medium,
    15,
    _find(
      ss,
      _r(r'\bno interview\b|\bwithout (?:an )?interview\b|\bdirect offer\b|\bno experience needed,? visa\b'),
    ),
    _dhsc,
  );
  add(
    'M11',
    '"CoS ready": fine only for someone already on a Health and Care visa changing sponsor',
    SignLevel.medium,
    15,
    _find(ss, _r(r'\bcos (?:ready|available|immediately|on arrival)\b|\bimmediate cos\b')),
    _rules,
  );

  // Low.
  add(
    'L2',
    'No address, or a vague one',
    SignLevel.low,
    10,
    f.postcodes.isEmpty
        ? (_find(ss, _r(r'\bp\.?o\.? box\b|\buk.?wide\b|\ball over (?:the )?uk\b')) ??
              (claimsSponsor ? 'No UK postcode or address in the advert.' : null))
        : _find(ss, _r(r'\bp\.?o\.? box\b')),
    _dhsc,
  );
  add(
    'L3',
    'English test shortcuts',
    SignLevel.low,
    10,
    _find(
      ss,
      _r(r'\bielts without (?:exam|test)\b|\b(?:b1|b2|english) certificate guaranteed\b|\bno english test\b'),
    ),
    _dhsc,
  );
  if (RegExp(r'\bNHS\b').hasMatch(text) && !f.urls.any(officialSite)) {
    add('L4', 'Names the NHS but links to no NHS site', SignLevel.low, 10, _find(ss, RegExp(r'\bNHS\b')));
  }

  // Reassuring.
  if (claimsSponsor) {
    add(
      'P4',
      'Says it never charges for sponsorship (scammers copy this line too)',
      SignLevel.positive,
      -5,
      _find(
        ss,
        _r(r'\bnever (?:charge|ask for (?:any )?(?:money|payment|fees?))\b|\bno fees?\b|\bfree of charge\b'),
      ),
    );
  }
  return out;
}

/// The first sentence with an hourly or yearly figure below the floors.
String? _lowPay(List<String> ss, {double? hourFloor, int yearFloor = 25000}) {
  final hourly = _r(r'£\s?(\d{1,2}(?:\.\d{1,2})?)\s*(?:per hour|an hour|/\s*h(?:ou)?r|p/?h\b|ph\b|hourly)');
  final yearly = _r(
    r'£\s?(\d{2,3}(?:,\d{3})|\d{2,3}k)\s*(?:per annum|a year|/\s*y(?:ea)?r|pa\b|p\.a\.|annually|per year)?',
  );
  for (final s in ss) {
    for (final m in hourly.allMatches(s)) {
      final v = double.tryParse(m[1]!);
      if (v != null && hourFloor != null && v < hourFloor) return _clip(s);
    }
    if (!_r(r'year|annum|annual|salary|pa\b|p\.a\.').hasMatch(s)) continue;
    for (final m in yearly.allMatches(s)) {
      final raw = m[1]!.toLowerCase();
      final v = raw.endsWith('k')
          ? (int.tryParse(raw.substring(0, raw.length - 1)) ?? 0) * 1000
          : int.tryParse(raw.replaceAll(',', ''));
      if (v != null && v >= 5000 && v < yearFloor) return _clip(s);
    }
  }
  return null;
}

// ---- register, CQC and Companies House ----

/// What the registers said about the advert's employer, gathered by
/// [lookupAdvert].
class AdvertLookups {
  const AdvertLookups({
    this.employer = '',
    this.sponsor,
    this.registerChecked = false,
    this.registerDay = '',
    this.removedOn = '',
    this.cqc,
    this.cqcReady = false,
    this.cqcIdProblem = '',
    this.company,
    this.seenBefore = false,
  });
  final String employer;
  final Sponsor? sponsor;

  /// The register was on this device to check.
  final bool registerChecked;
  final String registerDay;

  /// The day the employer was seen to leave the register, or ''.
  final String removedOn;
  final CqcMatch? cqc;
  final bool cqcReady;

  /// What is wrong with a CQC ID the advert gives, or ''.
  final String cqcIdProblem;
  final CompanyFacts? company;

  /// The same advert is already among the saved social leads.
  final bool seenBefore;
}

/// The sign rules that use the registers.
List<AdvertSign> registerSigns(String text, AdvertFacts f, AdvertLookups l, {required String today}) {
  final out = <AdvertSign>[];
  final claims = _sponsorWord.hasMatch(text);
  final care = _careAdvert.hasMatch(text);
  final s = l.sponsor;
  if (l.employer.isNotEmpty && l.registerChecked && claims && s == null && l.removedOn.isEmpty) {
    out.add(
      AdvertSign(
        id: 'H4',
        label: 'Says it sponsors, but is not on the sponsor register under this name',
        level: SignLevel.high,
        weight: 35,
        evidence:
            '"${l.employer}" was not found on the register${l.registerDay.isEmpty ? '' : ' of ${l.registerDay}'}. '
            'Trading names often differ: search the register yourself before deciding.',
        source: _register,
      ),
    );
  }
  if (s != null && s.bRated) {
    out.add(
      AdvertSign(
        id: 'H5',
        label: 'B-rated sponsor: cannot assign new certificates until A-rated again',
        level: SignLevel.high,
        weight: 30,
        evidence: '${s.name} is B-rated on the register.',
        source: _register,
      ),
    );
  }
  if (l.removedOn.isNotEmpty) {
    out.add(
      AdvertSign(
        id: 'H6',
        label: 'Recently left the sponsor register',
        level: SignLevel.high,
        weight: 35,
        evidence:
            '"${l.employer}" was removed from the register on ${l.removedOn}. This can also mean a surrender or a '
            'new name.',
        source: _register,
      ),
    );
  }
  final c = l.cqc;
  if (care && claims && l.cqcReady && c != null && (!c.found || !c.careActivity)) {
    out.add(
      AdvertSign(
        id: 'H7',
        label: 'Claims to sponsor care workers, but no active CQC registration for care was found',
        level: SignLevel.high,
        weight: 35,
        evidence: c.found
            ? '${c.providerName} is registered with CQC, but not for personal care or a care home.'
            : 'No CQC registration found for "${l.employer}". Outside England other regulators apply (Care '
                  'Inspectorate, CIW, RQIA).',
        source: _cqc,
      ),
    );
  }
  if (l.cqcIdProblem.isNotEmpty) {
    out.add(
      AdvertSign(
        id: 'H8',
        label: 'The CQC ID in the advert does not check out',
        level: SignLevel.high,
        weight: 35,
        evidence: l.cqcIdProblem,
        source: _cqc,
      ),
    );
  }
  final co = l.company;
  if (co != null && !co.active) {
    out.add(
      AdvertSign(
        id: 'H9',
        label: 'The company is not active at Companies House',
        level: SignLevel.high,
        weight: 30,
        evidence: '${co.name.isEmpty ? co.number : co.name}: ${co.status}.',
        source: _companies,
      ),
    );
  }
  if (co != null && co.active && isDayLike(co.created)) {
    final age = daysBetween(co.created, today);
    if (age < 730) {
      out.add(
        AdvertSign(
          id: 'M3',
          label: 'A new company: check that it really runs a care service',
          level: SignLevel.medium,
          weight: age < 365 ? 20 : 10,
          evidence: '${co.name.isEmpty ? co.number : co.name} was set up on ${co.created}.',
          source: _companies,
        ),
      );
    }
  }
  if (c != null && c.found && c.locations.isNotEmpty) {
    if (c.active.isEmpty) {
      out.add(
        AdvertSign(
          id: 'M4',
          label: 'Every CQC location of this provider is dormant',
          level: SignLevel.medium,
          weight: 15,
          evidence: '${c.providerName}: dormant at CQC.',
          source: _cqc,
        ),
      );
    } else if (c.active.every((x) => x.rating.isEmpty)) {
      out.add(
        AdvertSign(
          id: 'M4',
          label: 'Not yet inspected by CQC (common for new services)',
          level: SignLevel.medium,
          weight: 15,
          evidence: '${c.providerName}: not yet rated.',
          source: _cqc,
        ),
      );
    }
  }
  if (l.seenBefore) {
    out.add(
      const AdvertSign(
        id: 'L1',
        label: 'The same advert text was saved before (reposted)',
        level: SignLevel.low,
        weight: 10,
        evidence: 'A saved social lead has the same words.',
      ),
    );
  }
  // Reassuring.
  final good = c != null && c.kind.confirmed && c.careActivity;
  final rated = good && c.active.any((x) => x.rating == 'Good' || x.rating == 'Outstanding');
  if (s != null && !s.bRated && s.skilledWorker && rated) {
    out.add(
      AdvertSign(
        id: 'P1',
        label: 'A-rated sponsor, registered with CQC for care, rated Good or Outstanding',
        level: SignLevel.positive,
        weight: -20,
        evidence:
            '${s.name} is an A-rated licensed sponsor and CQC-registered for care (rated ${c.ratingText}).',
        source: _register,
      ),
    );
  }
  if (c != null && c.found) {
    final sites = {for (final x in c.active) _bareHost(x.website)}..remove('');
    final phones = {for (final x in c.active) _digits(x.phone)}..remove('');
    final emailHosts = {for (final e in f.emails) e.split('@').last};
    final urlHosts = {for (final u in f.urls) _bareHost(u)};
    final phoneMatch = f.phones.any((p) => phones.contains(_digits(p)));
    final siteMatch = sites.any((h) => emailHosts.contains(h) || urlHosts.contains(h));
    if (phoneMatch || siteMatch) {
      out.add(
        AdvertSign(
          id: 'P2',
          label: 'Contact details match the CQC listing',
          level: SignLevel.positive,
          weight: -15,
          evidence: siteMatch
              ? 'The advert uses the website on its CQC listing.'
              : 'The phone matches its CQC listing.',
          source: _cqc,
        ),
      );
    }
    if (urlHosts.any(sites.contains) || f.urls.any(officialSite)) {
      out.add(
        AdvertSign(
          id: 'P3',
          label: 'The job is also on the employer\'s own site',
          level: SignLevel.positive,
          weight: -10,
          evidence: 'A link in the advert goes to the employer\'s own site.',
          source: _cqc,
        ),
      );
    }
  }
  return out;
}

bool isDayLike(String s) => RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(s);
String _digits(String s) {
  final d = s.replaceAll(RegExp(r'\D'), '');
  return d.startsWith('44') ? '0${d.substring(2)}' : d;
}

String _bareHost(String url) => url.trim().isEmpty ? '' : _host(url).replaceFirst(RegExp(r'^www\.'), '');

/// The verdict for [signs] (rubric 1.5, in order).
AdvertVerdict verdictOf(List<AdvertSign> signs, {required bool identified}) {
  if (signs.any((s) => s.stop)) return AdvertVerdict.doNotPay;
  final score = signs.fold(0, (a, s) => a + s.weight);
  final highs = signs.where((s) => s.level == SignLevel.high).length;
  if (score >= 60 || highs >= 2) return AdvertVerdict.highRisk;
  if (score >= 20) return AdvertVerdict.checkFirst;
  if (!identified) return AdvertVerdict.couldNotVerify;
  if (signs.any((s) => s.id == 'P1')) return AdvertVerdict.checksOut;
  return AdvertVerdict.checkFirst;
}

/// Checks [text] with what the registers said ([l]).
AdvertCheck checkAdvert(
  String text, {
  AdvertLookups l = const AdvertLookups(),
  double? hourFloor,
  int yearFloor = 25000,
  required String today,
}) {
  final f = extractFacts(text);
  final signs = [
    ...textSigns(text, f, hourFloor: hourFloor, yearFloor: yearFloor),
    ...registerSigns(text, f, l, today: today),
  ];
  final identified = l.sponsor != null || (l.cqc?.found ?? false) || l.company != null;
  return AdvertCheck(
    signs: signs,
    verdict: verdictOf(signs, identified: identified),
    facts: f,
    employer: l.employer,
    checkedOn: today,
  );
}

/// Gathers the register, CQC and Companies House answers for [employer]
/// (or, when empty, the first organisation named in [text]). Only the
/// company's name or number goes to Companies House.
Future<AdvertLookups> lookupAdvert(
  String text, {
  String employer = '',
  SponsorRegister? register,
  String registerDay = '',
  CqcStore? cqc,
  CompaniesHouse? companiesHouse,
  Map<String, String> removed = const {},
  Set<String> savedHashes = const {},
}) async {
  final f = extractFacts(text);
  var name = employer.trim().isNotEmpty ? employer.trim() : (f.employers.firstOrNull ?? '');
  final sponsor = name.isEmpty ? null : register?.lookup(name);
  final ready = cqc != null && (await cqc.status()).ready;
  CqcMatch? match;
  var idProblem = '';
  if (ready) {
    for (final id in f.cqcIds) {
      final byLocation = await (cqc.db.select(
        cqc.db.cqcLocations,
      )..where((x) => x.locationId.equals(id) | x.providerId.equals(id))).get();
      if (byLocation.isEmpty) {
        idProblem = 'CQC ID $id is not in the CQC file of active services.';
      } else if (name.isNotEmpty && cqcKey(byLocation.first.providerName) != cqcKey(name)) {
        idProblem = 'CQC ID $id belongs to ${byLocation.first.providerName}, not "$name".';
      } else {
        if (name.isEmpty) name = byLocation.first.providerName;
        idProblem = byLocation.every((x) => x.dormant) ? 'CQC ID $id is dormant.' : '';
      }
    }
    if (name.isNotEmpty) {
      final area = await cqc.areaOf([
        ...f.postcodes.map((p) => p.split(' ').first),
        if (sponsor != null) sponsor.town,
      ]);
      match = await matchCqc(cqc, sponsor?.name ?? name, area);
    }
  }
  CompanyFacts? company;
  if (companiesHouse != null && name.isNotEmpty) {
    try {
      final number =
          f.companyNumbers.firstOrNull ?? (match != null && match.kind.confirmed ? match.companiesHouse : '');
      company = number.isNotEmpty
          ? await companiesHouse.company(number)
          : await companiesHouse.find(name, reduce: cqcKey);
    } on Object {
      // Optional: the check says what it could not do.
    }
  }
  return AdvertLookups(
    employer: name,
    sponsor: sponsor,
    registerChecked: register != null,
    registerDay: registerDay,
    removedOn: name.isEmpty ? '' : (removed[sponsorKey(name)] ?? ''),
    cqc: match,
    cqcReady: ready,
    cqcIdProblem: idProblem,
    company: company,
    seenBefore: savedHashes.contains(advertHash(text)),
  );
}

// ---- saved social leads ----

/// Where a saved social lead stands.
const socialLeadStatuses = {
  'new': 'New',
  'checking': 'Checking',
  'contacted': 'Contacted the employer',
  'applied': 'Applied',
  'dismissed': 'Dismissed',
  'reported': 'Reported',
};

/// A saved social advert with its last check.
class SocialLead {
  const SocialLead({
    this.id = '',
    this.platform = 'other',
    this.url = '',
    this.text = '',
    this.imageFile = '',
    this.employer = '',
    this.verdict = '',
    this.evidence = '',
    this.notes = '',
    this.status = 'new',
    this.created = '',
  });
  final String id, platform, url, text, imageFile, employer, verdict, evidence, notes, status, created;

  AdvertVerdict? get verdictBand => AdvertVerdict.parse(verdict);

  /// The signs of the last check.
  List<AdvertSign> get signs => [
    for (final s in objs(decodeObject(evidence)['signs'])) AdvertSign.fromJson(s),
  ];

  /// The day of the last check, or ''.
  String get checkedOn => str(decodeObject(evidence)['checkedOn']);

  /// A helper app's own view, when the lead came through the hand-off.
  Json get helperView => obj(decodeObject(evidence)['helper']);

  factory SocialLead.fromRow(SocialLeadRow r) => SocialLead(
    id: r.id,
    platform: r.platform,
    url: r.url,
    text: r.advertText,
    imageFile: r.imageFile,
    employer: r.employer,
    verdict: r.verdict,
    evidence: r.evidence,
    notes: r.notes,
    status: r.status,
    created: r.created,
  );

  SocialLead copyWith({String? employer, String? verdict, String? evidence, String? notes, String? status}) =>
      SocialLead(
        id: id,
        platform: platform,
        url: url,
        text: text,
        imageFile: imageFile,
        employer: employer ?? this.employer,
        verdict: verdict ?? this.verdict,
        evidence: evidence ?? this.evidence,
        notes: notes ?? this.notes,
        status: status ?? this.status,
        created: created,
      );
}

String _now() => DateTime.now().toUtc().toIso8601String();

extension SocialLeads on CareerBook {
  /// The saved social leads, newest first.
  Future<List<SocialLead>> socialLeads() async => [
    for (final r
        in await (db.select(db.careerSocialLeads)
              ..where((s) => s.deleted.not())
              ..orderBy([(s) => OrderingTerm.desc(s.created)]))
            .get())
      SocialLead.fromRow(r),
  ];

  /// The hashes of the saved adverts.
  Future<Set<String>> socialLeadHashes() async => {
    for (final r in await (db.select(db.careerSocialLeads)..where((s) => s.deleted.not())).get())
      if (r.textHash.isNotEmpty) r.textHash,
  };

  /// Saves [l]. An advert with the same words as a saved one updates that
  /// lead instead of adding another. Returns the lead as saved.
  Future<SocialLead> saveSocialLead(SocialLead l) async {
    // A screenshot not yet read has no words to match on.
    final hash = l.text.trim().isEmpty ? '' : advertHash(l.text);
    final same = l.id.isNotEmpty || hash.isEmpty
        ? null
        : await (db.select(
            db.careerSocialLeads,
          )..where((s) => s.textHash.equals(hash) & s.deleted.not())).getSingleOrNull();
    final id = l.id.isNotEmpty ? l.id : (same?.id ?? newId());
    final now = _now();
    final created = l.created.isNotEmpty ? l.created : (same?.created ?? now);
    await save(
      db.careerSocialLeads,
      CareerSocialLeadsCompanion.insert(
        id: id,
        platform: Value(l.platform),
        url: Value(l.url.isEmpty ? (same?.url ?? '') : l.url),
        advertText: Value(l.text),
        imageFile: Value(l.imageFile.isEmpty ? (same?.imageFile ?? '') : l.imageFile),
        textHash: Value(hash),
        employer: Value(l.employer),
        verdict: Value(l.verdict),
        evidence: Value(l.evidence),
        notes: Value(l.notes.isEmpty ? (same?.notes ?? '') : l.notes),
        status: Value(l.status),
        created: created,
        updated: now,
        deleted: const Value(false),
      ),
      id,
    );
    return SocialLead.fromRow(
      (await (db.select(db.careerSocialLeads)..where((s) => s.id.equals(id))).getSingle()),
    );
  }

  Future<void> removeSocialLead(String id) => remove(db.careerSocialLeads, id);
}

// ---- saved social searches ----

/// A search for adverts on social sites, opened in the person's browser.
class SocialSearch {
  const SocialSearch(this.name, this.query);
  final String name, query;

  /// The search in the person's browser. Udyoga does not read the results.
  String get url => 'https://duckduckgo.com/?q=${Uri.encodeQueryComponent(query)}';

  Json toJson() => {'name': name, 'query': query};
}

/// Synced pref: the saved social searches.
const socialSearchesKey = 'udyoga.social.searches';

/// Suggested searches for [roles] in [places].
List<SocialSearch> suggestedSocialSearches(List<String> roles, List<String> places) {
  final r = (roles.isEmpty ? const ['care assistant', 'support worker', 'carer'] : roles)
      .take(3)
      .map((x) => '"$x"')
      .join(' OR ');
  final p = places.take(3).join(' OR ');
  final where = p.isEmpty ? '' : ' ($p)';
  return [
    SocialSearch('Facebook care adverts', 'site:facebook.com ($r)$where ("sponsorship" OR "skilled worker")'),
    SocialSearch('Instagram care jobs', 'site:instagram.com ($r)$where visa'),
    SocialSearch('LinkedIn care jobs', 'site:linkedin.com/jobs ($r)$where sponsorship'),
  ];
}

extension SocialSearches on CareerBook {
  Future<List<SocialSearch>> socialSearches() async => [
    for (final o in objs(await pref<List<Object?>>(socialSearchesKey, const [])))
      if (str(o['query']).trim().isNotEmpty) SocialSearch(str(o['name']), str(o['query'])),
  ];

  Future<void> setSocialSearches(List<SocialSearch> list) =>
      setPref(socialSearchesKey, [for (final s in list) s.toJson()]);
}
