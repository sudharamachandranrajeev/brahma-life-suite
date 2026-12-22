import 'dart:math';

import '../dates.dart';

/// Spots text that looks like a password, card number, token or recovery key,
/// so it is never learned, logged or passed on. It would rather refuse
/// something harmless than keep a secret.
bool looksLikeSecret(String input) {
  if (input.isEmpty) return false;
  // One space for any gap, so nothing hides behind a line break or a tab.
  final seen = stripInvisible(input), text = _plain(seen.replaceAll(_gap, ' '));
  return _known.any((re) => re.hasMatch(text)) ||
      _saysPassword(text) ||
      _hasCodeNearby(_plain(seen.replaceAllMapped(_gap, _markBreak))) ||
      _hasCardNumber(text) ||
      _groups.allMatches(text).any((m) => _switches(m[0]!) >= 4) ||
      text.split(_breaks).any(_oddToken) ||
      _hasRecoveryPhrase(text);
}

/// Dates are digits too, but no code and no card.
String _plain(String text) => _withoutLinkedIds(
  text
      .replaceAll(_curly, "'")
      .replaceAllMapped(_itIs, (m) => '${m[1]} is')
      .replaceAllMapped(_isoDate, (m) => isValidIsoDate(m[0]!) ? 'date' : m[0]!)
      .replaceAll(_otherDate, 'date'),
);

/// One space for a gap, but a bar where a number and something else are more
/// than a space apart: the word on the next line says nothing about it.
String _markBreak(Match gap) {
  final s = gap.input, one = gap[0] == ' ' || gap[0] == '\u00a0';
  if (one || gap.start == 0 || gap.end == s.length) return ' ';
  return _isDigit(s.codeUnitAt(gap.start - 1)) == _isDigit(s.codeUnitAt(gap.end)) ? ' ' : ' | ';
}

bool _isDigit(int c) => c >= 48 && c <= 57;

/// [input], or a placeholder when it looks like a secret.
String hideSecret(String input) => looksLikeSecret(input) ? '[hidden: looks like a password or key]' : input;

/// Whether something called [name] is a secret whatever it holds: "PIN",
/// "Password", "API key".
bool nameLooksSecret(String name) => looksLikeSecret('$name: a1b2');

/// Whether [s] is exactly a UUID, as apps use for the ids of their records.
bool isRecordId(String s) => _recordId.hasMatch(s);

/// [s] without the UUIDs in it.
String withoutRecordIds(String s) => s.replaceAll(_uuid, ' ');

/// [s] without characters that nobody sees: zero-width ones, soft hyphens,
/// text-direction marks, tags and variation selectors.
String stripInvisible(String s) => s.replaceAll(_invisible, '');

final _invisible = RegExp(
  '[\u00ad\u034f\u061c\u180e\u200b-\u200f\u202a-\u202e\u2060-\u206f\ufe00-\ufe0f\ufeff'
  '\u{e0000}-\u{e007f}\u{e0100}-\u{e01ef}]',
  unicode: true,
);
final _gap = RegExp('[\\s\u0000-\u001f\u007f-\u009f]+');
final _curly = RegExp('[\u2018\u2019\u02bc]');

/// "The door code's 4829".
final _itIs = RegExp(
  r"\b(pass(?:word|phrase|code|wd)|pwd|codes?|m?pin|otp|puk|key|combination)'s\b",
  caseSensitive: false,
);
final _breaks = RegExp(r'''[\s"'<>(){}\[\],;]+''');

const _uuidShape = '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}';
final _uuid = RegExp('\\b$_uuidShape\\b', caseSensitive: false);
final _recordId = RegExp('^$_uuidShape\$', caseSensitive: false);
final _link = RegExp(r'\b(?:[a-z][a-z0-9+.-]{1,20}://|www\.)\S+', caseSensitive: false);
final _keyInLink = RegExp(
  r'(?:token|key|secret|code|pass\w*|pwd|sig|signature|auth|otp|reset|invite|session)[=/]$',
  caseSensitive: false,
);

/// A link to a record holds its id, which opens nothing by itself; one after
/// "token=" may.
String _withoutLinkedIds(String text) => text.replaceAllMapped(_link, (link) {
  final s = link[0]!;
  return s.replaceAllMapped(_uuid, (m) {
    return _keyInLink.hasMatch(s.substring(max(0, m.start - 30), m.start)) ? m[0]! : 'id';
  });
});

final _known = <RegExp>[
  RegExp(r'-----BEGIN [A-Z ]{0,30}PRIVATE KEY'),
  RegExp(r'\b(?:gh[pousr]_|github_pat_|glpat-|sk-|sk_live_|sk_test_|rk_live_|xox[abprs]-)[A-Za-z0-9._-]{8,}'),
  RegExp(r'\b(?:AIza[0-9A-Za-z_-]{20,}|AKIA[0-9A-Z]{12,}|ya29\.[0-9A-Za-z_-]{10,})'),
  RegExp(r'\beyJ[A-Za-z0-9_-]{8,500}\.[A-Za-z0-9_-]{8,}'),
  RegExp(r'\bBearer\s+[A-Za-z0-9._~+/=-]{8,}', caseSensitive: false),
  // Sign-in details inside an address.
  RegExp(r'://[^\s/@:]{1,100}:[^\s/@]{1,200}@'),
  // The three or four digits on the back of a card.
  RegExp(r'\b(?:cvv2?|cvc2?)\b\W{0,3}(?:(?:is|was) )?\d{3,4}\b', caseSensitive: false),
];

// Passwords and keys.

const _password = r'pass(?:word|phrase|code|wd)|pwd';

/// "Password: x" and "the recovery key is x": whatever follows is the secret.
final _anyValue = RegExp(
  '\\b(?:$_password|passwords(?= ?[:=])|api[ _-]?key|wi-?fi key|access[ _-]?key|private key|client secret|'
  r'(?:recovery|seed|backup|secret)[ _-]?(?:key|code|phrase|words?)|'
  r'(?:one[ -]?time|verification|security|login|authentication|two[ -]factor|2fa)[ _-]?(?:code|word|pin)|'
  r'memorable word|(?:my|your) memorable (?:name|place|date|information)|'
  r'memorable (?:name|place|date|information)(?= ?[:=]))'
  r"(?: ?[:=] ?| (is|was|are)(?: ?[:=] ?| ))([^\s.,;!?]+)",
  caseSensitive: false,
);

/// What says how a password is, or where, instead of what it is.
const _notThePassword = {
  'a', 'about', 'again', 'also', 'always', 'an', 'at', 'being', 'behind', 'below', 'by', 'case', //
  'changed', 'compromised', 'correct', 'different', 'due', 'empty', 'encrypted', 'expired', 'expiring',
  'fine', 'for', 'forgotten', 'from', 'gone', 'good', 'hidden', 'how', 'in', 'incorrect', 'inside',
  'invalid',
  'just',
  'kept',
  'known',
  'length',
  'long',
  'lost',
  'missing',
  'my',
  'needed',
  'never',
  'new',
  'no',
  'not', 'now', 'of', 'ok', 'old', 'on', 'only', 'optional', 'our', 'protected', 'ready', 'required',
  'reset', 'safe', 'same', 'saved', 'secret', 'secure', 'sent', 'set', 'short', 'shown', 'so', 'still',
  'stored', 'strong', 'that', 'the', 'there', 'to', 'too', 'under', 'unknown', 'updated', 'used', 'very',
  'weak', 'what', 'when', 'where', 'why', 'with', 'working', 'written', 'wrong', 'your',
};

/// "My password for Netflix is x": what it is for comes in between.
final _valueAfterUse = RegExp(
  "\\b(?:$_password) (?:for|to|on|at|of|in|from) (?:[\\w'&+.@/-]{1,40} ){0,4}?[\\w'&+.@/-]{1,40}"
  // Not the colon of "at 10:30".
  r"(?: ?(?:=|(?<!\d):|:(?!\d)) ?| (?:is|was|are) )([^\s,;!?]+)",
  caseSensitive: false,
);
const _notThatPassword = {
  'accepted', 'ask', 'available', 'blank', 'blocked', 'checked', 'click', 'complex', 'complicated', //
  'easy', 'great', 'guessed', 'hacked', 'here', 'leaked', 'locked', 'next', 'open', 'pending', 'printed',
  'private', 'recovered', 'rejected', 'see', 'shared', 'similar', 'simple', 'stolen', 'strict', 'tap',
  'unchanged', 'unique', 'use', 'valid', 'visible',
};

/// "Password - swordfish" and nothing after it, but not "password-protected"
/// or "change my password - urgent".
final _afterDash = RegExp(
  '\\b(?:$_password)s? ?[-\u2010-\u2015] ?([^\\s.,;!?]+)[.!]?\$',
  caseSensitive: false,
);
const _afterDashOnly = {
  'urgent', 'urgently', 'important', 'asap', 'please', 'done', 'today', 'based', 'free', 'less', 'only', //
};

bool _passwordAfterDash(String text) {
  // It is at the end, so the end is all there is to look at.
  final m = _afterDash.firstMatch(text.substring(max(0, text.length - 200)));
  if (m == null) return false;
  final word = m[1]!.toLowerCase();
  return !_afterDashOnly.contains(word) && !_notThePassword.contains(word) && !_afterPassword.hasMatch(word);
}

/// A word that mixes letters and digits is taken for the password when one of
/// these is within [_near] words of it, on either side.
final _passwordWord = RegExp('^(?:$_password|passwords|pw)\$', caseSensitive: false);

/// ...except these: "10am", "10:30am", "30days", "Windows11".
final _everydayMix = RegExp(
  r'^(?:\d[\d:.-]*(?:st|nd|rd|th|am|pm|mins?|minutes|hours?|days?|months?|[kmg]b)|'
  r'(?:office|windows|iphone|android|galaxy|page|step|version|v)[\d.]+)$',
  caseSensitive: false,
);

bool _hasMixNearPassword(String text) {
  final words = [for (final w in text.split(' ')) _trim(w)];
  final said = [for (final w in words) _passwordWord.hasMatch(w)];
  if (!said.contains(true)) return false;
  for (var i = 0; i < words.length; i++) {
    final w = words[i];
    if (!_digit.hasMatch(w) || !_anyLetter.hasMatch(w)) continue;
    if (_everydayMix.hasMatch(w) || _address.hasMatch(w)) continue;
    // Right after it, a shorter one is enough.
    if (w.length >= 4 && i > 0 && said[i - 1]) return true;
    if (w.length < 6) continue;
    for (var j = max(0, i - _near); j <= min(words.length - 1, i + _near); j++) {
      if (said[j]) return true;
    }
  }
  return false;
}

/// Names that are also everyday words, so what follows must look like a code.
final _codeValue = RegExp(
  r'\b(?:([a-z]+) )?(secret|pin(?: ?(?:code|number))?|token|otp|pass)'
  r'(?: ?[:=] ?| (?:is|was|are)(?: ?[:=] ?| ))([^\s,;]+)',
  caseSensitive: false,
);
const _harmlessPass = {
  'boarding', 'bus', 'coach', 'day', 'gate', 'guest', 'gym', 'mountain', 'museum', 'parking', //
  'press', 'rail', 'season', 'ski', 'train', 'travel', 'visitor', 'week',
};

/// "my wifi password swordfish", said at the end or before a pause.
final _bareWord = RegExp(
  r"\b(?:(?:my|our|the|his|her|their|your|its) (?:[\w'-]{1,20} ){0,3}|wi-?fi )"
  "(?:$_password) ([^\\s.,;:!?]{4,})(?= ?(?:[.,;:!?]|\$)| (?:and|for|on|at|to|is|works)\\b)",
  caseSensitive: false,
);

/// What people write after "my password" when it is not the password itself.
final _afterPassword = RegExp(
  '^(?:manager|managers|reset|resets|again|and|page|pages|field|protected|protection|every|before|after|'
  'because|expired|expires|changed|changes|change|with|list|policy|rules|settings|screen|length|hint|'
  'file|book|today|tomorrow|yesterday|when|from|needs|need|must|should|works|worked|does|doesn\'t|'
  'didn\'t|isn\'t|wasn\'t|won\'t|that|this|which|prompt|form|generator|vault|once|each|often|until|will|'
  'would|could|email|emails|link|problem|problems|stopped|failed|keeps|there|here|instead|safe|secure|'
  'somewhere|securely|safely|regularly|monthly|yearly|twice|into|over|just|also|then|than|have|please|'
  'request|requests|reminder|dialog|entry|input|store|storage|update|updated|recovery|strength|were|been|'
  'during|while|properly|correctly|wrong|right|aloud|down|soon|later|already|still|twice|first|last|too|'
  'myself|online|office|under|about|months?|weeks?|years?|times?|tonight|weekly|daily|checker|advice|'
  '(?:mon|tues|wednes|thurs|fri|satur|sun)day|policies|reminders|hints|lists|prompts|boxe?s?)\$',
  caseSensitive: false,
);

bool _saysPassword(String text) =>
    _hasMixNearPassword(text) ||
    _passwordAfterDash(text) ||
    _bareWord.allMatches(text).any((m) => !_afterPassword.hasMatch(m[1]!)) ||
    // After "is" it may only say how the password is.
    _anyValue.allMatches(text).any((m) => m[1] == null || !_notThePassword.contains(m[2]!.toLowerCase())) ||
    _valueAfterUse.allMatches(text).any((m) {
      final value = _trim(m[1]!.toLowerCase());
      return value.isNotEmpty && !_notThePassword.contains(value) && !_notThatPassword.contains(value);
    }) ||
    _codeValue.allMatches(text).any((m) {
      final bare = m[2]!.toLowerCase() == 'pass';
      if (bare && _harmlessPass.contains(m[1]?.toLowerCase())) return false;
      return _codeLike(m[3]!, bare ? 6 : 4);
    });

/// Whether [value] is no ordinary word: digits, letters mixed with digits, or
/// a very long run.
bool _codeLike(String value, int least) {
  final s = _trim(value);
  return _fewDigits.hasMatch(s) ||
      (s.length >= least && _digit.hasMatch(s) && _anyLetter.hasMatch(s)) ||
      (s.length >= 20 && _keyShaped.hasMatch(s));
}

/// [s] without what is no letter or digit at its ends. Not with a pattern:
/// on a long run without spaces that would take minutes.
String _trim(String s) {
  bool inWord(int c) => _isDigit(c) || c == 95 || (c | 32) >= 97 && (c | 32) <= 122;
  var start = 0, end = s.length;
  while (start < end && !inWord(s.codeUnitAt(start))) {
    start++;
  }
  while (start < end && !inWord(s.codeUnitAt(end - 1))) {
    end--;
  }
  return s.substring(start, end);
}

final _fewDigits = RegExp(r'^\d{4,8}$'), _anyLetter = RegExp('[A-Za-z]');

// Short codes. A word for a code and a number of four to eight digits in the
// same sentence are refused, whatever stands between them. The only way out
// is a word right next to the number that says what else it is.

/// How far the word can be from the number: anywhere near, or further away in
/// the same sentence.
const _near = 6, _sameSentence = 25;

/// A word, or digits with what groups them: "482913", "482 913", "482-913".
final _piece = RegExp(r"\d+(?:[ -]\d+)*(?!\w)|[\p{L}\p{N}_']+", unicode: true);

/// Words that name a code by themselves. "Code" does too, but not after one
/// of [_publicCodes].
const _codeWords = {
  'pin', 'pins', 'pincode', 'passcode', 'passcodes', 'otp', 'otps', 'totp', '2fa', 'authcode', //
  'securitycode', 'accesscode', 'logincode', 'codeword', 'password', 'passwords', 'passwd', 'pwd',
  'verification', 'authentication', 'authenticator', 'combination', 'puk', 'mpin',
};

/// "Post code", "error code": anyone may know these.
const _publicCodes = {
  'post', 'postal', 'zip', 'area', 'country', 'dialling', 'dialing', 'product', 'error', 'item', //
  'order', 'booking', 'discount', 'promo', 'promotional', 'promotion', 'voucher', 'coupon', 'bar',
  'colour', 'color', 'source', 'dress', 'project', 'course', 'status', 'qr', 'tax', 'morse',
  'highway', 'airport', 'currency', 'language', 'catalogue', 'category', 'stock', 'reason', 'cost',
  'centre', 'center', 'department', 'dept', 'job',
};

/// "Key code" is a product's near one of these, and a door's elsewhere.
const _products = {'product', 'products', 'item', 'items', 'sku', 'part', 'model', 'catalogue', 'stock'};

/// "Use 482913 to ...": with one of these it is a code even when no word
/// says so.
const _told = {'use', 'using', 'enter', 'type', 'with', 'give'};
const _purposes = {
  'login', 'verify', 'verifying', 'authenticate', 'unlock', 'confirm', 'access', 'pay', 'payment', //
  'purchase', 'transfer', 'transaction', 'approve', 'authorise', 'authorize', 'complete', 'activate',
};
const _shares = {'share', 'sharing', 'shared', 'disclose', 'reveal', 'forward', 'tell'};
const _refusals = {"don't", 'dont', 'not', 'never', 'nobody', 'without'};

/// The number right after one of these is an order's, a page's... Things that
/// have codes of their own (an account, a phone, a house) are not here.
const _numbered = {
  'order', 'invoice', 'receipt', 'ref', 'reference', 'booking', 'flight', 'bus', 'train', 'page', //
  'version', 'build', 'ticket', 'item', 'parcel', 'tracking', 'case', 'year', 'tel', 'call', 'issue',
  'bug', 'route', 'model', 'part', 'chapter', 'extension', 'ext', 'rs', 'gbp', 'eur', 'usd', 'inr',
  'over', 'under', 'nearly', 'almost', 'than',
};

/// Right after one of these, 2026 is a year or 1430 a time. The second list
/// is no proof after a word for a code: "I set a PIN of 1984".
const _beforeYear = {'in', 'since', 'of', 'for', 'the', 'by', 'until', 'till', 'before', 'after', 'from'};
const _mayGiveCode = {'of', 'for', 'from'};
const _beforeTime = {'at', 'by', 'until', 'till', 'before', 'after', 'around', 'since'};
final _year = RegExp(r'^(?:19|20)\d\d$'), _time = RegExp(r'^(?:[01]\d|2[0-3])[0-5]\d$');

/// Right before one of these the number counts something.
const _counted = {
  'pounds', 'euros', 'dollars', 'rupees', 'pence', 'cents', 'gbp', 'eur', 'usd', 'inr', 'people', 'steps', //
  'grams', 'g', 'kg', 'mg', 'km', 'm', 'miles', 'metres', 'meters', 'ml', 'litres', 'calories', 'kcal',
  'words', 'pages', 'lines', 'minutes', 'mins', 'min', 'seconds', 'secs', 'hours', 'hrs', 'days', 'weeks',
  'months', 'years', 'points', 'views', 'items', 'copies', 'times', 'photos', 'files', 'bytes', 'mb', 'gb',
  'kb', 'bc', 'ad', 'visitors', 'users', 'seats', 'feet', 'ft', 'percent', 'figures', 'budget',
};

/// Right before one of these it is a time, if it looks like one.
const _timed = {'am', 'pm', 'bus', 'train', 'flight', 'appointment', 'meeting'};

/// What ends such a word: not the "M" of "M&S".
final _wordEnd = RegExp(r'^(?:[ .,;:!?)/]|$)');

/// Clock times, dates and whole phone numbers: digits next to a code, but no
/// code. A word that means nothing takes their place.
final _clock = RegExp(
  r'(?<![\d:.])(?:[01]?\d|2[0-3])(?::[0-5]\d(?::[0-5]\d)?(?: ?[ap]m\b)?|\.[0-5]\d ?[ap]m\b)(?![:\d])',
  caseSensitive: false,
);
final _monthDate = RegExp(
  r'\b(?:\d{1,2}(?:st|nd|rd|th)? )?(?:jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|june?|july?|'
  r'aug(?:ust)?|sept?(?:ember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)\b'
  r'(?: \d{1,2}(?:st|nd|rd|th)?(?![\w-]))?(?:,? (?:19|20)\d\d(?![\w-]| is\b))?',
  caseSensitive: false,
);
final _phoneNumber = RegExp(
  r'\+\d{1,3}(?:[ ()-]{0,2}\d){8,10}(?!\d)|'
  r'(?<![\d+-])(?:0\d{9,10}|\(?0\d{2,4}\)?[ -]\d{3,4}[ -]?\d{3,4}|0\d{4}[ -]\d{5,6})(?!\d)|'
  r'(?<![\d-])(?:\(\d{3}\) ?|\d{3}-)\d{3}-\d{4}(?![\d-])',
);

/// What a card receipt prints, and a pin on a map.
final _receipt = RegExp(r'\bAUTH(?:ORI[SZ]ATION)? CODE ?:? ?\d+'),
    _whose = RegExp(r'\b(?:your|my)\b', caseSensitive: false);
final _pinChecked = RegExp(
  r'\bpin (?:verified|entered|ok)\b(?! ?(?:is|was|:))(?: \d+)?',
  caseSensitive: false,
);
final _mapPin = RegExp(r'\bdrop(?:ped)? (?:a |the )?pin\b', caseSensitive: false);

final _signIn = RegExp(r'\b(?:log|sign)(?:ged|ed|ging|ing)?[ -]?in\b', caseSensitive: false);
final _dashed = RegExp('(?<=\\d) ?[-\u2010-\u2015\u2212] ?(?=\\d)');

/// A short message that says this is about a code, however far away the code
/// itself is.
const _short = 400;
final _aboutACode = [
  RegExp(
    r'\b(?:confirmation|verification|one[ -]?time|security|login|authentication|2fa)[ -]'
    r'(?:code|pin|password|passcode)s?\b',
    caseSensitive: false,
  ),
  RegExp(
    r"\b(?:don't|dont|not|never) (?:share|tell|give|disclose|reveal|forward)\b(?: [\w']+){0,5}? "
    r'(?:codes?|pin|password|passcode)\b',
    caseSensitive: false,
  ),
  RegExp(r'\b(?:use|enter|type) (?:it|this|them)\b.*\blogin\b', caseSensitive: false),
];

bool _hasCodeNearby(String whole) {
  final text = (_whose.hasMatch(whole) ? whole : whole.replaceAll(_receipt, 'receipt'))
      .replaceAll(_clock, 'clock')
      .replaceAll(_monthDate, 'date')
      .replaceAll(_phoneNumber, 'caller')
      .replaceAll(_pinChecked, 'receipt')
      .replaceAll(_mapPin, 'marker')
      .replaceAll(_signIn, 'login')
      .replaceAll(_dashed, '-');
  final about = text.length < _short && _aboutACode.any((re) => re.hasMatch(text));
  final all = _piece.allMatches(text).toList();
  final words = [for (final m in all) m[0]!.toLowerCase()];
  final sentence = <int>[];
  for (var i = 0; i < all.length; i++) {
    final ends = i > 0 && _sentenceEnd.hasMatch(text.substring(all[i - 1].end, all[i].start));
    sentence.add(i == 0 ? 0 : sentence.last + (ends ? 1 : 0));
  }
  final names = [for (var i = 0; i < words.length; i++) _namesCode(words, i)];
  if (_hasMixedCode(text, all, words, names, sentence)) return true;
  for (var i = 0; i < words.length; i++) {
    if (!_onlyDigits.hasMatch(words[i]) ||
        !_numbers(all[i]).any((n) => !_isElse(text, words, names, all, i, n))) {
      continue;
    }
    if (about) return true;
    final told = _isTold(words, i);
    // "Enter 482913 when asked".
    final typed = i > 0 && const {'enter', 'type'}.contains(words[i - 1]);
    if (told && typed && _fiveDigits.hasMatch(words[i])) return true;
    for (var j = max(0, i - _sameSentence); j < min(words.length, i + _sameSentence + 1); j++) {
      if (!names[j] && !(told && _purposes.contains(words[j]))) continue;
      if (sentence[j] == sentence[i] || (j - i).abs() <= _near + 1) return true;
    }
  }
  return false;
}

final _fiveDigits = RegExp(r'\d(?:[ -]?\d){4}');

/// "Your Steam Guard code is K7P2Q": capitals and digits, right after the
/// word for a code or after "is" or a colon, or before "is your code". Not a
/// shop's "use code SAVE20 at checkout": the same sentence must be about
/// shopping, and nothing in the text about signing in.
bool _hasMixedCode(String text, List<Match> all, List<String> words, List<bool> names, List<int> sentence) {
  bool named(int from, int to, int i) {
    for (var j = max(0, from); j < min(to, words.length); j++) {
      if (names[j] && sentence[j] == sentence[i]) return true;
    }
    return false;
  }

  final signsIn = words.any((w) => w == 'login' || _purposes.contains(w) || _signInWords.contains(w));
  for (var i = 0; i < all.length; i++) {
    if (!_capsAndDigits.hasMatch(all[i][0]!)) continue;
    bool shops(int j) => sentence[j] == sentence[i] && _shopWords.contains(words[j]);
    if (!signsIn &&
        i > 1 &&
        words[i - 1] == 'code' &&
        const {'use', 'using'}.contains(words[i - 2]) &&
        _voucher.hasMatch(all[i][0]!) &&
        [for (var j = 0; j < words.length; j++) j].any(shops)) {
      continue;
    }
    if (i > 0) {
      final gap = text.substring(all[i - 1].end, all[i].start);
      final given = const {'is', 'was'}.contains(words[i - 1]) || _givesValue.hasMatch(gap);
      if (named(given ? i - 1 - _near : i - 1, i, i)) return true;
    }
    if (i + 1 < words.length && words[i + 1] == 'is' && named(i + 2, i + 2 + _near, i)) return true;
  }
  return false;
}

final _capsAndDigits = RegExp(r'^(?=[A-Z]*\d)(?=\d*[A-Z])[A-Z\d]{4,10}$');
final _voucher = RegExp(r'^[A-Z]{3,}\d{1,4}$');
const _shopWords = {
  'checkout', 'basket', 'cart', 'till', 'discount', 'off', 'sale', 'voucher', 'coupon', 'promo', 'offer', //
  'shop', 'store', 'delivery', 'save',
};
const _signInWords = {
  'account', 'app', 'minutes', 'mins', 'share', 'device', 'security', 'pin', 'password', 'door', 'gate', //
  'alarm',
  'locker',
  'collect',
  'wifi',
  'identity',
  'verification',
  'authentication',
  'register',
  'registration',
};
final _givesValue = RegExp('^ ?[:=\u2010-\u2015-]');

final _sentenceEnd = RegExp(r'[.!?](?:\W|$)');

/// Whether word [i] says that a code is near.
bool _namesCode(List<String> words, int i) {
  final word = words[i];
  String at(int k) => k >= 0 && k < words.length ? words[k] : '';
  if (_codeWords.contains(word)) return true;
  if (word == 'code' || word == 'codes') {
    if (at(i - 1) == 'key') {
      return !words.sublist(max(0, i - _near), min(words.length, i + _near)).any(_products.contains);
    }
    return !_publicCodes.contains(at(i - 1));
  }
  // "One-time 482913", but not "a one-time payment of 4500".
  if (word == 'onetime' || (word == 'time' && at(i - 1) == 'one')) {
    return _digit.hasMatch(at(i + 1)) || _digit.hasMatch(at(i - 2));
  }
  // "Do not share it with anyone".
  return _shares.contains(word) && [at(i - 1), at(i - 2), at(i - 3)].any(_refusals.contains);
}

/// "To pay ... use 482913", but not "... as the reference", and
/// "482913 to verify your number".
bool _isTold(List<String> words, int i) {
  if (i + 2 < words.length && words[i + 1] == 'to' && _purposes.contains(words[i + 2])) return true;
  final last = i > 1 && words[i - 1] == 'the' ? words[i - 2] : (i > 0 ? words[i - 1] : '');
  return _told.contains(last) &&
      !words.skip(i + 1).take(4).any(const {'reference', 'ref', 'invoice'}.contains);
}

/// The numbers in [m] that are four to eight digits long: all of it together,
/// each group alone ("22 482913", "4829 24") and groups of one size without
/// what stands next to them ("482 913 10").
List<({int start, int end})> _numbers(Match m) {
  final groups = _digits.allMatches(m[0]!).toList();
  final sizes = [for (final g in groups) g.end - g.start], total = sizes.reduce((a, b) => a + b);
  final whole = total >= 4 && total <= 8 && sizes.every((n) => n == sizes[0] || (n >= 2 && n <= 4));
  final found = [if (whole) (start: m.start, end: m.end)];
  for (var i = 0; i < groups.length; i++) {
    var digits = 0;
    for (var j = i; j < groups.length && sizes[j] == sizes[i] && (digits += sizes[j]) <= 8; j++) {
      if (digits < (i == 0 || i == j ? 4 : 6)) continue;
      found.add((start: m.start + groups[i].start, end: m.start + groups[j].end));
    }
  }
  return found;
}

/// Whether number [n] in piece [i] is plainly something else: a price, a
/// measure, a year, an order. Only what touches the number says so, never a
/// word before "is" or a colon.
bool _isElse(
  String text,
  List<String> words,
  List<bool> names,
  List<Match> all,
  int i,
  ({int start, int end}) n,
) {
  final before = text.substring(max(0, n.start - 2), n.start);
  final after = text.substring(n.end, min(text.length, n.end + 4));
  if (_moneyOrPart.hasMatch(before) || _restOfNumber.hasMatch(after)) return true;
  String at(int k) => k >= 0 && k < words.length ? words[k] : '';
  final number = text.substring(n.start, n.end);
  if (n.end == all[i].end) {
    // "Use order 482913 as your code".
    if (const {'is', 'as'}.contains(at(i + 1)) &&
        const {'your', 'my', 'the', 'a', 'an'}.contains(at(i + 2))) {
      return false;
    }
    // One space and then the word, not a new sentence or a new line.
    if (i + 1 < all.length && text.substring(n.end, all[i + 1].start) == ' ') {
      final end = all[i + 1].end;
      if (_wordEnd.hasMatch(text.substring(end, min(text.length, end + 1))) &&
          // "It times out in 5 minutes" counts nothing.
          !(words[i + 1] == 'times' && at(i + 2) == 'out') &&
          (_counted.contains(words[i + 1]) || (_timed.contains(words[i + 1]) && _time.hasMatch(number)))) {
        return true;
      }
    }
  }
  if (i == 0 || n.start != all[i].start) return false;
  final last = at(i - 1), numbered = const {'number', 'no'}.contains(last);
  final gap = text.substring(all[i - 1].end, n.start);
  if (!(gap == ' ' || gap == ' #' || (last == 'no' && gap == '. '))) return false;
  if (_numbered.contains(numbered ? at(i - 2) : last)) return true;
  if (_mayGiveCode.contains(last) && names.sublist(max(0, i - _near), i).contains(true)) return false;
  return (_beforeYear.contains(last) && _year.hasMatch(number)) ||
      (_beforeTime.contains(last) && _time.hasMatch(number));
}

final _onlyDigits = RegExp(r'^\d[\d -]*$'), _digits = RegExp(r'\d+');
final _moneyOrPart = RegExp('[\u00a3\$\u20ac\u20b9+] ?\$|\\d\\.\$');
final _restOfNumber = RegExp('^(?:\\.\\d\\d(?!\\d)| ?%| ?[\u00a3\u20ac\u20b9](?! ?\\d))');

/// Keys shown in groups, like Brahma's own recovery key.
final _groups = RegExp(r'\b(?:[0-9A-Z]{4,8}[ -]){3,}[0-9A-Z]{2,8}\b', caseSensitive: false);

final _digitRun = RegExp(r'\d(?:[ .-]?\d){12,}');

/// A card number in its usual groups, with anything short between them.
const _cardGap = ' ?[-\u2010-\u2015\u2212,/_.\u00b7|] ?';
final _cardGroups = RegExp(
  '(?<!\\d)(?:2[2-7]|[3-6]\\d)\\d\\d$_cardGap(?:\\d{4}$_cardGap\\d{4}$_cardGap\\d{1,7}|\\d{6}$_cardGap\\d{5})(?!\\d)',
);
final _isoDate = RegExp(r'\b(?:19|20)\d\d-\d\d-\d\d\b(?!-?\d)');
final _otherDate = RegExp(r'(?<![\d/.-])[0-3]?\d([/.-])[01]?\d\1(?:19|20)\d\d(?![\d/.-]?\d)');
final _notDigit = RegExp(r'\D');

bool _hasCardNumber(String text) {
  if (_cardGroups.allMatches(text).any((m) => _luhn(m[0]!.replaceAll(_notDigit, '')))) return true;
  for (final m in _digitRun.allMatches(text)) {
    final digits = m[0]!.replaceAll(_notDigit, '');
    for (var start = 0; start + 13 <= digits.length; start++) {
      // Payment cards start with 2 to 6.
      if (!'23456'.contains(digits[start])) continue;
      for (var end = start + 13; end <= min(start + 19, digits.length); end++) {
        if (_luhn(digits.substring(start, end))) return true;
      }
    }
  }
  return false;
}

bool _luhn(String digits) {
  var sum = 0;
  for (var i = 0; i < digits.length; i++) {
    var d = digits.codeUnitAt(digits.length - 1 - i) - 48;
    if (i.isOdd && (d *= 2) > 9) d -= 9;
    sum += d;
  }
  return sum % 10 == 0;
}

final _lower = RegExp('[a-z]'), _upper = RegExp('[A-Z]'), _digit = RegExp('[0-9]');
final _symbol = RegExp(r'[!@#$%^&*?~+=|\\]');
final _keyShaped = RegExp(r'^[A-Za-z0-9_+/=.-]{20,}$');
final _address = RegExp(r'^(?:[a-z]+://|www\.|[^\s@]+@[^\s@]+\.[a-z]+$)', caseSensitive: false);

/// One unbroken run of characters that nobody would write as a word.
bool _oddToken(String token) {
  if (token.length < 8 || _address.hasMatch(token)) return false;
  if (_lower.hasMatch(token) && _upper.hasMatch(token) && _digit.hasMatch(token)) {
    // "Hunter2!x" and "x7Kp2mQ9".
    if (_symbol.hasMatch(token) || _switches(token) >= 3) return true;
  }
  return _keyShaped.hasMatch(token) && _switches(token) >= 4;
}

/// How often a letter sits right next to a digit: often in keys, rarely in
/// words, dates and file names.
int _switches(String s) {
  var n = 0, last = 0;
  for (final c in s.codeUnits) {
    final kind = c >= 48 && c <= 57
        ? 1
        : (c | 32) >= 97 && (c | 32) <= 122
        ? 2
        : 0;
    if (kind != 0 && last != 0 && kind != last) n++;
    last = kind;
  }
  return n;
}

final _listNumber = RegExp(r'\b\d{1,2}[.):=-]?(?=\s)|\b\d{1,2}[.):=-]');
final _phraseGap = RegExp('[\\s,;|/#"\'()\u00b7\u2022\u201c\u201d\u00ab\u00bb-]+');

/// "abandon. ability. able. ...": a full stop after every word.
final _wordStops = RegExp(
  r'(?:\b[a-z]{3,8}["'
  "'"
  r']?\.\s*){11}',
);
final _phraseWord = RegExp(r'^[a-z]{3,8}$');
final _sentenceEnding = RegExp(r'(?:s|ing|ed|ly)$');

/// Everyday words that recovery phrases never use (they are not in the
/// standard word list) and that few sentences of twelve words can avoid.
const _plainWords = {
  'the', 'and', 'for', 'are', 'was', 'were', 'with', 'from', 'but', 'not', 'his', 'her', 'has', 'had', //
  'our', 'your', 'their', 'them', 'been', 'which', 'than', 'some', 'most', 'could', 'would', 'should',
  'these', 'those', 'while', 'many', 'did', 'does', 'she', 'him', 'its', 'went', 'got', 'said', 'may',
  'might', 'being', 'both', 'less', 'out',
};

/// Many of these together are a shopping list. A phrase has one or two.
const _groceries = {
  'apple', 'avocado', 'bacon', 'banana', 'bean', 'beans', 'beef', 'beer', 'biscuit', 'bleach', 'bread', //
  'butter', 'cabbage', 'cake', 'carrot', 'carrots', 'celery', 'cereal', 'cheese', 'cherry', 'chicken',
  'coffee', 'cream', 'cucumber', 'egg', 'eggs', 'fish', 'flour', 'fruit', 'garlic', 'ginger', 'grape',
  'ham', 'honey', 'jam', 'juice', 'ketchup', 'lemon', 'lettuce', 'lentils', 'mango', 'mayo', 'meat',
  'milk', 'mushroom', 'mustard', 'noodle', 'noodles', 'oats', 'oil', 'olive', 'onion', 'onions', 'orange',
  'pasta', 'peanut', 'pear', 'peas', 'pepper', 'pizza', 'potato', 'potatoes', 'rice', 'salad', 'salmon',
  'salt', 'sauce', 'shampoo', 'soap', 'soup', 'spinach', 'sugar', 'tea', 'tissue', 'toast', 'tomato',
  'tomatoes', 'tuna', 'vinegar', 'water', 'wine', 'yeast', 'yoghurt', 'yogurt',
};

/// Twelve or more short words in a row that make no sentence, as wallets
/// and accounts give for recovery.
bool _hasRecoveryPhrase(String text) {
  final recent = <String>[];
  var plain = text.toLowerCase().replaceAll(_listNumber, ' ');
  if (_wordStops.hasMatch(plain)) plain = plain.replaceAll('.', ' ');
  for (final word in plain.split(_phraseGap)) {
    if (word.isEmpty) continue;
    if (!_phraseWord.hasMatch(word) || _plainWords.contains(word)) {
      recent.clear();
      continue;
    }
    recent.add(word);
    if (recent.length > 12) recent.removeAt(0);
    // Lists and sentences are full of plurals and verb endings, and one word
    // over and over is no phrase.
    if (recent.length == 12 &&
        recent.toSet().length >= 8 &&
        recent.where(_sentenceEnding.hasMatch).length <= 3 &&
        recent.where(_groceries.contains).length < 5) {
      return true;
    }
  }
  return false;
}
