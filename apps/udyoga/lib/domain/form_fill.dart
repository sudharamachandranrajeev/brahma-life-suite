/// "Fill from my answers" (plan A3): reads the boxes an application form
/// shows, matches each to the person's approved data, and fills only the
/// ones they ticked in the preview. It also tells when a page is the
/// portal's "application received" page.
///
/// Nothing here presses, clicks or submits: [listFieldsScript] only reads
/// labels (never what is typed in a box), and [fillFormScript] only sets
/// the value of text boxes and drop-downs and tells the page they changed.
/// Password boxes, file boxes, tick boxes and buttons are never touched.
/// A test reads this file to keep it so.
library;

import 'dart:convert';

import 'answer_pack.dart';
import 'profile.dart';

/// One box on the form, as [listFieldsScript] reads it.
class FormBox {
  const FormBox({
    required this.selector,
    this.label = '',
    this.name = '',
    this.placeholder = '',
    this.type = 'text',
    this.nearby = '',
    this.maxLength = 0,
    this.required = false,
    this.options = const [],
    this.hasValue = false,
  });

  /// A CSS selector that finds this box again.
  final String selector;
  final String label, name, placeholder;

  /// text | email | tel | number | date | url | textarea | select | file ...
  final String type;

  /// The text around the box: its fieldset's legend or its section.
  final String nearby;

  /// The box's own limit in characters; 0 when it has none.
  final int maxLength;
  final bool required;

  /// A drop-down's choices, as shown.
  final List<String> options;

  /// The box already has something in it (what, Udyoga does not read).
  final bool hasValue;

  bool get isFile => type == 'file';
  bool get isSelect => type == 'select';

  /// A box for a long answer: a text area or a box that takes 300+ characters.
  bool get isLong => type == 'textarea' || maxLength >= 300;

  /// What the box asks, in the form's words: the label, else the text
  /// around it, else its placeholder or name.
  String get question {
    for (final s in [label, placeholder, nearby, _words(name)]) {
      final t = s.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (t.isNotEmpty) return t.length > 400 ? '${t.substring(0, 399)}…' : t;
    }
    return '';
  }

  /// The words the matcher reads first: label, placeholder and name.
  String get own => _plain('$label $placeholder ${_words(name)}');

  /// From what the page's script said. The page is not trusted: every
  /// string is cut to a sane length and lists are capped.
  static FormBox fromJson(Map<String, Object?> j) {
    String s(Object? v, int max) => capText(v is String ? v : '', max);
    final type = s(j['type'], 20).toLowerCase();
    final options = j['options'] is List ? j['options'] as List : const [];
    return FormBox(
      selector: s(j['selector'], maxSelector),
      label: s(j['label'], maxLabel).trim(),
      name: s(j['name'], maxSelector).trim(),
      placeholder: s(j['placeholder'], maxLabel).trim(),
      type: type.isEmpty ? 'text' : type,
      nearby: s(j['nearby'], maxLabel).trim(),
      maxLength: j['maxLength'] is num ? (j['maxLength'] as num).toInt().clamp(0, 1000000) : 0,
      required: j['required'] == true,
      options: [for (final o in options.take(maxOptions)) ?o is String ? capText(o, maxSelector) : null],
      hasValue: j['filled'] == true,
    );
  }
}

/// "applicant_firstName" as "applicant first name".
String _words(String name) => name
    .replaceAllMapped(RegExp(r'([a-z])([A-Z])'), (m) => '${m[1]} ${m[2]}')
    .replaceAll(RegExp(r'[_\-.\[\]]+'), ' ')
    .trim();

/// Lower case, letters and digits only, single spaces.
String _plain(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();

/// Limits on what is kept from a page's script, which the page controls.
const maxBoxes = 150, maxLabel = 500, maxSelector = 200, maxOptions = 80, maxPageUrl = 2000;

/// [text] cut to [max] characters.
String capText(String text, int max) => text.length > max ? text.substring(0, max) : text;

/// [raw] as an http or https address with a host, or '' when it is
/// anything else (javascript:, data:, file:, an intent or a bare word).
/// Addresses that came from a page are checked with this before they are
/// kept, logged or opened.
String safeWebUrl(Object? raw) {
  if (raw is! String || raw.isEmpty || raw.length > maxPageUrl) return '';
  final u = Uri.tryParse(raw.trim());
  if (u == null || !(u.scheme == 'http' || u.scheme == 'https') || u.host.isEmpty) return '';
  return u.toString();
}

/// The origin of a safe web address ("https://jobs.example.com"), or ''.
String originOf(String url) {
  final safe = safeWebUrl(url);
  return safe.isEmpty ? '' : Uri.parse(safe).origin;
}

/// The page's address to keep: the page script's [fromPage] when it is on
/// the same site as the web view's own [native] address (single-page apps
/// change the path without a navigation), else [native]. Without a native
/// address, [fromPage] when it is http or https. '' when neither is safe.
String trustedPageUrl(String? native, String fromPage) {
  final n = safeWebUrl(native);
  final p = safeWebUrl(fromPage);
  if (n.isEmpty) return p;
  return p.isNotEmpty && originOf(p) == originOf(n) ? p : n;
}

/// [raw] decoded from the JSON a page script returned (web views may wrap
/// it in a second string), or null.
Object? pageJson(Object? raw) {
  var v = raw;
  for (var i = 0; i < 2 && v is String; i++) {
    if (v.length > 4000000) return null;
    try {
      v = jsonDecode(v);
    } on FormatException {
      return null;
    }
  }
  return v;
}

/// The page's address, origin, title and visible boxes, from
/// [listFieldsScript]. At most [maxBoxes]; the address is '' unless it is
/// http or https, and the origin is the address's own.
({String url, String origin, String title, List<FormBox> boxes}) decodeBoxes(Object? raw) {
  final v = pageJson(raw);
  if (v is! Map) return (url: '', origin: '', title: '', boxes: const []);
  final list = v['fields'] is List ? v['fields'] as List : const [];
  final url = safeWebUrl(v['url']);
  return (
    url: url,
    origin: originOf(url),
    title: v['title'] is String ? capText((v['title'] as String).trim(), maxLabel) : '',
    boxes: [
      for (final f in list.take(maxBoxes))
        if (f is Map) FormBox.fromJson(f.cast<String, Object?>()),
    ].where((b) => b.selector.isNotEmpty).toList(),
  );
}

/// What a box can be filled with.
enum FillSlot {
  firstName('First name'),
  lastName('Last name'),
  fullName('Full name'),
  email('E-mail'),
  phone('Phone'),
  postcode('Postcode'),
  town('Town or city'),
  address('Address'),
  country('Country'),
  linkedin('LinkedIn profile'),
  website('Website'),
  currentTitle('Current job title'),
  currentEmployer('Current employer'),
  workHistory('Employment history'),
  education('Education and qualifications'),
  skills('Skills'),
  statement('Supporting information'),
  coverLetter('Cover letter'),
  references('References'),
  cvFile('CV (file)'),
  coverLetterFile('Cover letter (file)'),
  answer('Saved answer');

  const FillSlot(this.label);
  final String label;

  bool get isFile => this == cvFile || this == coverLetterFile;
}

/// Which words in a box's label, placeholder or name mean which slot. The
/// first rule that matches wins, so the narrow ones come first ("e-mail
/// address" before "address", "first name" before "name").
final _rules = <(FillSlot, RegExp, RegExp?)>[
  (FillSlot.email, RegExp(r'\be ?mail\b'), null),
  (FillSlot.linkedin, RegExp(r'\blinked ?in\b'), null),
  (FillSlot.firstName, RegExp(r'\b(first|given|fore) ?names?\b|\bforenames?\b|\bfname\b'), null),
  (FillSlot.lastName, RegExp(r'\b(last|family|sur) ?names?\b|\bsurname\b|\blname\b'), null),
  (
    FillSlot.fullName,
    RegExp(r'\b(full )?name\b'),
    RegExp(
      r'\b(employer|company|organi[sz]ation|referee|school|college|university|manager|user|business|middle)\b',
    ),
  ),
  (FillSlot.phone, RegExp(r'\b(phone|telephone|mobile|tel|contact number)\b'), null),
  (FillSlot.postcode, RegExp(r'\b(post ?code|zip|postal code)\b'), null),
  (FillSlot.town, RegExp(r'\b(town|city)\b'), null),
  (FillSlot.address, RegExp(r'\baddress\b'), RegExp(r'\bline ?[2-9]\b')),
  (FillSlot.country, RegExp(r'\bcountry\b'), RegExp(r'\b(birth|nationality|citizenship|passport)\b')),
  (FillSlot.website, RegExp(r'\b(website|portfolio|personal url)\b'), null),
  (
    FillSlot.currentTitle,
    RegExp(r'\b(current|present|most recent) (job )?(title|role|position)\b|\bjob title\b'),
    null,
  ),
  (
    FillSlot.currentEmployer,
    RegExp(r'\b(current|present|most recent) (employer|organi[sz]ation|company)\b'),
    null,
  ),
  (FillSlot.coverLetter, RegExp(r'\bcover(ing)? letter\b'), null),
  (
    FillSlot.statement,
    RegExp(
      r'\bsupporting (information|statement)\b|\bperson(al)? spec(ification)?\b|\bpersonal statement\b'
      r'|\bwhy (do )?you (want|are applying|wish)\b|\bhow you meet\b',
    ),
    null,
  ),
  (FillSlot.workHistory, RegExp(r'\b(employment|work) (history|experience)\b|\bprevious employment\b'), null),
  (FillSlot.education, RegExp(r'\b(education|qualifications?)\b'), null),
  (FillSlot.skills, RegExp(r'\bskills\b'), null),
  (
    FillSlot.references,
    RegExp(r'\breferees?\b|\breferences?\b'),
    RegExp(r'\breference (number|no|code|id)\b|\bjob ref'),
  ),
];

/// The slot [box] asks for, or null when no rule knows it. Its own words
/// (label, placeholder, name) are read first, then the text around it.
FillSlot? slotFor(FormBox box) {
  if (box.isFile) {
    final w = _plain('${box.label} ${box.name} ${box.nearby}');
    return RegExp(r'\bcover(ing)? letter\b').hasMatch(w) ? FillSlot.coverLetterFile : FillSlot.cvFile;
  }
  for (final words in [box.own, _plain(box.nearby)]) {
    if (words.isEmpty) continue;
    for (final (slot, yes, no) in _rules) {
      if (yes.hasMatch(words) && (no == null || !no.hasMatch(words))) {
        // A long answer box that only mentions a topic in passing is a
        // question for the inventory, not a contact field.
        if (box.isLong && slot.index <= FillSlot.currentEmployer.index && words == _plain(box.nearby)) {
          continue;
        }
        return slot;
      }
    }
  }
  return null;
}

/// The person's approved data, by slot, for one application.
class FillData {
  const FillData(this.values, {this.sources = const {}});
  final Map<FillSlot, String> values;

  /// Where each value comes from, said in the preview.
  final Map<FillSlot, String> sources;

  /// From the profile, the answer pack and the CV tailored for this job
  /// ([statement] is its supporting statement or cover letter).
  factory FillData.of(
    CandidateProfile p, {
    String statement = '',
    List<PackSection> pack = const [],
    bool hasCv = false,
    bool hasCoverLetter = false,
  }) {
    final names = p.name.trim().split(RegExp(r'\s+')).where((s) => s.isNotEmpty).toList();
    String section(String starts) => pack.where((s) => s.title.startsWith(starts)).firstOrNull?.text ?? '';
    final postcode =
        RegExp(r'\b[A-Z]{1,2}\d[A-Z\d]? ?\d[A-Z]{2}\b', caseSensitive: false).firstMatch(p.location)?[0] ??
        '';
    final town = p.location
        .split(',')
        .map((s) => s.replaceAll(postcode, '').trim())
        .where((s) => s.isNotEmpty)
        .firstOrNull;
    final current = p.experience.where((e) => e.current).firstOrNull;
    final values = <FillSlot, String>{
      if (names.isNotEmpty) FillSlot.firstName: names.first,
      if (names.length > 1) FillSlot.lastName: names.skip(1).join(' '),
      if (p.name.trim().isNotEmpty) FillSlot.fullName: p.name.trim(),
      if (p.email.isNotEmpty) FillSlot.email: p.email,
      if (p.phone.isNotEmpty) FillSlot.phone: p.phone,
      if (postcode.isNotEmpty) FillSlot.postcode: postcode.toUpperCase(),
      FillSlot.town: ?town,
      if (p.location.isNotEmpty) FillSlot.address: p.location,
      if (p.linkedin.isNotEmpty) FillSlot.linkedin: p.linkedin,
      if (p.website.isNotEmpty) FillSlot.website: p.website,
      if ((current?.title ?? p.currentRole).isNotEmpty)
        FillSlot.currentTitle: current?.title ?? p.currentRole,
      if ((current?.organisation ?? p.currentEmployer).isNotEmpty)
        FillSlot.currentEmployer: current?.organisation ?? p.currentEmployer,
      if (section('Employment history').isNotEmpty) FillSlot.workHistory: section('Employment history'),
      if (section('Education').isNotEmpty) FillSlot.education: section('Education'),
      if (p.skills.isNotEmpty) FillSlot.skills: p.skills.join(', '),
      if (statement.trim().isNotEmpty) FillSlot.statement: statement.trim(),
      if (statement.trim().isNotEmpty) FillSlot.coverLetter: statement.trim(),
      if (section('References').isNotEmpty) FillSlot.references: section('References'),
      if (hasCv) FillSlot.cvFile: 'Your CV for this job',
      if (hasCoverLetter) FillSlot.coverLetterFile: 'Your cover letter for this job',
    };
    return FillData(
      values,
      sources: {
        for (final s in values.keys)
          s: switch (s) {
            FillSlot.statement || FillSlot.coverLetter => 'The CV tailored for this job',
            FillSlot.references => 'Your referees (Contacts)',
            FillSlot.cvFile || FillSlot.coverLetterFile => 'Upload it yourself',
            _ => 'Your profile',
          },
      },
    );
  }
}

/// An approved answer from the question inventory that fits a box.
class SavedAnswer {
  const SavedAnswer({
    required this.answerId,
    required this.questionId,
    required this.text,
    required this.length,
  });
  final String answerId, questionId, text;

  /// short | medium | full
  final String length;
}

/// One row of the preview: a box, what would go in it, and whether it is
/// ticked.
class FillRow {
  FillRow({
    required this.box,
    required this.slot,
    required this.value,
    required this.source,
    this.include = true,
    this.note = '',
    this.answer,
  });

  final FormBox box;
  final FillSlot slot;
  final String value;
  final String source;

  /// Ticked rows are filled; the person can untick any.
  bool include;

  /// Why it is unticked or shortened, said beside the row.
  final String note;

  /// The inventory answer it uses, when it is one.
  final SavedAnswer? answer;

  /// The box's name in the preview and the log.
  String get label => box.question.isEmpty ? slot.label : box.question;
}

/// The preview: rows Udyoga can fill, and the form's questions it has no
/// answer for yet (for the inventory).
class FillPlanRows {
  const FillPlanRows(this.rows, this.unmatched);
  final List<FillRow> rows;
  final List<FormBox> unmatched;
}

/// Words in [text].
int wordCount(String text) => RegExp(r'\S+').allMatches(text).length;

/// Matches each of [boxes] to [data], or for long questions to an approved
/// answer from [answerFor] (the inventory's best wording for the question
/// and its limit). Boxes already filled in are left unticked; values longer
/// than a box are cut to it and said so; file boxes are listed for the
/// person to upload themselves.
FillPlanRows matchBoxes(List<FormBox> boxes, FillData data, {SavedAnswer? Function(FormBox box)? answerFor}) {
  final rows = <FillRow>[];
  final unmatched = <FormBox>[];
  for (final b in boxes) {
    if (const {
      'password',
      'hidden',
      'submit',
      'button',
      'image',
      'reset',
      'checkbox',
      'radio',
    }.contains(b.type)) {
      continue;
    }
    final slot = slotFor(b);
    final value = slot == null ? null : data.values[slot];
    if (slot != null && value != null && value.isNotEmpty) {
      if (slot.isFile) {
        rows.add(
          FillRow(
            box: b,
            slot: slot,
            value: value,
            source: data.sources[slot] ?? '',
            include: false,
            note:
                'Web pages do not let an app choose a file for you. Save the file with the button below, then '
                'press the site\'s own upload button and pick it.',
          ),
        );
        continue;
      }
      rows.add(_row(b, slot, value, data.sources[slot] ?? 'Your profile'));
      continue;
    }
    if (b.isFile) continue;
    final saved = answerFor?.call(b);
    if (saved != null) {
      rows.add(_row(b, FillSlot.answer, saved.text, 'Approved answer (${saved.length})', answer: saved));
      continue;
    }
    if (b.question.isNotEmpty && (b.isLong || wordCount(b.question) >= 3)) unmatched.add(b);
  }
  return FillPlanRows(rows, unmatched);
}

FillRow _row(FormBox b, FillSlot slot, String value, String source, {SavedAnswer? answer}) {
  var v = value;
  var note = '';
  var include = !b.hasValue;
  if (b.hasValue) note = 'This box already has something in it; tick it to replace that.';
  if (b.isSelect) {
    final pick = pickOption(b.options, v);
    if (pick == null) {
      return FillRow(
        box: b,
        slot: slot,
        value: v,
        source: source,
        include: false,
        note: 'None of this list\'s choices matches. Choose it on the page yourself.',
        answer: answer,
      );
    }
    v = pick;
  } else if (b.maxLength > 0 && v.length > b.maxLength) {
    v = v.substring(0, b.maxLength).trimRight();
    note = 'Cut to the box\'s ${b.maxLength} characters. Check the end reads well.';
  }
  final limit = limitOf('${b.label} ${b.nearby}');
  if (limit.words != null && wordCount(v) > limit.words!) {
    include = false;
    note = 'Longer than the ${limit.words} words this question allows. Use a shorter wording.';
  }
  return FillRow(box: b, slot: slot, value: v, source: source, include: include, note: note, answer: answer);
}

/// The choice in [options] that matches [value] (same words, or one holds
/// the other), or null.
String? pickOption(List<String> options, String value) {
  final want = _plain(value);
  if (want.isEmpty) return null;
  for (final o in options) {
    if (_plain(o) == want) return o;
  }
  for (final o in options) {
    final p = _plain(o);
    if (p.length > 2 && (p.contains(want) || want.contains(p))) return o;
  }
  return null;
}

/// A word or character limit the question states ("max 250 words", "up to
/// 1,500 characters", "(500 words maximum)").
({int? words, int? chars}) limitOf(String text) {
  int? words, chars;
  final t = text.toLowerCase();
  for (final m in RegExp(
    r'(?:max(?:imum)?|up to|no more than|not (?:to )?exceed(?:ing)?|limit(?:ed)?(?: of| to)?|within)\s*(?:of\s*)?'
    r'(\d[\d,]*)\s*(words?|characters?|chars?)',
  ).allMatches(t)) {
    final n = int.tryParse(m[1]!.replaceAll(',', ''));
    if (m[2]!.startsWith('w')) {
      words ??= n;
    } else {
      chars ??= n;
    }
  }
  for (final m in RegExp(
    r'(\d[\d,]*)\s*(words?|characters?|chars?)\s*(?:max(?:imum)?|limit|or (?:less|fewer))',
  ).allMatches(t)) {
    final n = int.tryParse(m[1]!.replaceAll(',', ''));
    if (m[2]!.startsWith('w')) {
      words ??= n;
    } else {
      chars ??= n;
    }
  }
  return (words: words, chars: chars);
}

/// The script that lists the visible boxes of the form on the page: for
/// each, a selector to find it again, its label, name, placeholder, type,
/// the text around it, its length limit, whether it is required, a
/// drop-down's choices, and whether it already holds something. It reads
/// only; it never reads what is typed in a box, and it skips password,
/// hidden, tick and button boxes. Boxes a person cannot see are skipped
/// too: off the page, see-through, clipped to nothing, aria-hidden or
/// inside a hidden parent (a page could hide a box to collect data).
/// Boxes inside frames from another site (some portals) cannot be read.
const listFieldsScript = r'''(function () {
  function text(n) { return n ? (n.innerText || n.textContent || '').replace(/\s+/g, ' ').trim() : ''; }
  function hiddenParent(el) { return !!el.closest('[aria-hidden="true"], [hidden], [inert]'); }
  function visible(el) {
    var r = el.getBoundingClientRect(); var s = getComputedStyle(el);
    if (!(r.width > 1 && r.height > 1) || s.visibility !== 'visible' || s.display === 'none') return false;
    if (hiddenParent(el)) return false;
    var de = document.documentElement;
    var left = r.left + window.scrollX, top = r.top + window.scrollY;
    if (left + r.width <= 0 || top + r.height <= 0) return false;
    if (left >= Math.max(de.scrollWidth, de.clientWidth) || top >= Math.max(de.scrollHeight, de.clientHeight)) return false;
    for (var p = el; p && p.nodeType === 1; p = p.parentElement) {
      var ps = getComputedStyle(p);
      if (parseFloat(ps.opacity) === 0 || ps.display === 'none') return false;
      if (ps.clipPath && ps.clipPath.indexOf('inset(50%') === 0) return false;
      if (ps.clip && /rect\(0(px)?,? 0(px)?,? 0(px)?,? 0(px)?\)/.test(ps.clip)) return false;
      if (p !== el && ps.overflow !== 'visible') {
        var pr = p.getBoundingClientRect();
        if (pr.width < 2 || pr.height < 2) return false;
      }
    }
    return true;
  }
  // Some portals copy one box's id or aria-labelledby onto others, so every
  // box would read as "First name". A label shared like that is not used;
  // the label beside the box (in its own group) is read instead.
  function boxes(root) { return root.querySelectorAll('input:not([type=hidden]), textarea, select'); }
  function groupLabel(el) {
    var p = el.parentElement;
    for (var i = 0; i < 3 && p && p !== document.body; i++, p = p.parentElement) {
      if (boxes(p).length > 1) return '';
      var l = p.querySelector('label');
      if (l && !l.contains(el)) return text(l);
    }
    return '';
  }
  function labelOf(el) {
    var unique = el.id && document.querySelectorAll('#' + CSS.escape(el.id)).length === 1;
    if (unique) { var l = document.querySelector('label[for="' + CSS.escape(el.id) + '"]'); if (l) return text(l); }
    var p = el.closest('label'); if (p) return text(p);
    var g = groupLabel(el); if (g) return g;
    var by = el.getAttribute('aria-labelledby');
    if (by && document.querySelectorAll('[aria-labelledby="' + CSS.escape(by) + '"]').length === 1) {
      return by.split(/\s+/).map(function (i) { return text(document.getElementById(i)); }).join(' ').trim();
    }
    return el.getAttribute('aria-label') || el.getAttribute('title') || '';
  }
  function nearby(el) {
    var f = el.closest('fieldset');
    if (f) { var lg = f.querySelector('legend'); if (lg) return text(lg).slice(0, 400); }
    var p = el.parentElement;
    for (var i = 0; i < 3 && p; i++, p = p.parentElement) { var t = text(p); if (t.length > 0 && t.length < 400) return t; }
    return '';
  }
  function selectorOf(el) {
    if (el.id && document.querySelectorAll('#' + CSS.escape(el.id)).length === 1) return '#' + CSS.escape(el.id);
    var tag = el.tagName.toLowerCase();
    if (el.name) {
      var s = tag + '[name="' + el.name.replace(/"/g, '\\"') + '"]';
      if (document.querySelectorAll(s).length === 1) return s;
    }
    var path = []; var e = el;
    while (e && e.nodeType === 1 && e !== document.body) {
      var i = 1, sib = e;
      while ((sib = sib.previousElementSibling)) if (sib.tagName === e.tagName) i++;
      path.unshift(e.tagName.toLowerCase() + ':nth-of-type(' + i + ')');
      e = e.parentElement;
    }
    return 'body > ' + path.join(' > ');
  }
  var skip = ['hidden', 'password', 'submit', 'button', 'image', 'reset', 'checkbox', 'radio'];
  var out = [];
  var els = document.querySelectorAll('input, textarea, select');
  for (var k = 0; k < els.length && out.length < 150; k++) {
    var el = els[k]; var tag = el.tagName.toLowerCase();
    var type = tag === 'input' ? (el.getAttribute('type') || 'text').toLowerCase() : tag;
    if (skip.indexOf(type) >= 0 || el.disabled || el.readOnly) continue;
    if (type === 'file' ? hiddenParent(el) : !visible(el)) continue;
    out.push({
      selector: selectorOf(el), label: labelOf(el).slice(0, 400), name: el.name || el.id || '',
      placeholder: el.getAttribute('placeholder') || '', type: type, nearby: nearby(el),
      maxLength: el.maxLength > 0 ? el.maxLength : 0, required: !!el.required,
      options: tag === 'select' ? Array.prototype.slice.call(el.options, 0, 80).map(function (o) { return text(o); }) : [],
      filled: tag === 'select' ? el.selectedIndex > 0 : el.value !== ''
    });
  }
  return JSON.stringify({url: location.href, origin: location.origin, title: document.title, fields: out});
})()''';

/// The script that puts each value into its box: text boxes and text areas
/// get the value the way typing would set it, drop-downs get the matching
/// choice, and the page is told with "input", "keyup" and "change" events. It
/// refuses password, file, tick and button boxes, and presses nothing, so
/// nothing is sent: the person presses the site's own submit button.
/// When the page is no longer on [origin] (the site the preview was made
/// from), it fills nothing and says so.
String fillFormScript(List<({String selector, String value})> items, {required String origin}) {
  final data = jsonEncode([
    for (final i in items) {'s': i.selector, 'v': i.value},
  ]);
  final expected = jsonEncode(origin);
  return '''(function () {
  if (location.origin !== $expected) return JSON.stringify({pageChanged: true, results: []});
  var items = $data; var out = [];
  for (var k = 0; k < items.length; k++) {
    var it = items[k]; var el = document.querySelector(it.s);
    if (!el) { out.push({s: it.s, ok: false, reason: 'gone'}); continue; }
    var tag = el.tagName.toLowerCase();
    var type = (el.getAttribute('type') || 'text').toLowerCase();
    if (tag === 'select') {
      var idx = -1;
      for (var i = 0; i < el.options.length; i++) {
        var o = el.options[i];
        if ((o.text || '').trim() === it.v || o.value === it.v) { idx = i; break; }
      }
      if (idx < 0) { out.push({s: it.s, ok: false, reason: 'no such choice'}); continue; }
      el.selectedIndex = idx;
    } else if (tag === 'textarea' || (tag === 'input' && ['text', 'email', 'tel', 'url', 'number', 'date', 'search', ''].indexOf(type) >= 0)) {
      var proto = tag === 'textarea' ? HTMLTextAreaElement.prototype : HTMLInputElement.prototype;
      el.focus();
      Object.getOwnPropertyDescriptor(proto, 'value').set.call(el, it.v);
      el.dispatchEvent(new Event('input', {bubbles: true}));
      // Older portals check a box only on a key release (jQuery keyup) and
      // keep their Next button off until then. A plain event with no key in
      // it, so no page can read it as Enter.
      el.dispatchEvent(new Event('keyup', {bubbles: true}));
    } else {
      out.push({s: it.s, ok: false, reason: 'not a text box'}); continue;
    }
    el.dispatchEvent(new Event('change', {bubbles: true}));
    el.blur();
    out.push({s: it.s, ok: true});
  }
  return JSON.stringify({results: out});
})()''';
}

/// Whether [fillFormScript] found the page on another site than the
/// preview's, and so filled nothing.
bool fillPageChanged(Object? raw) {
  final v = pageJson(raw);
  return v is Map && v['pageChanged'] == true;
}

/// The selectors [fillFormScript] reported as filled.
Set<String> filledSelectors(Object? raw) {
  final v = pageJson(raw);
  if (v is! Map || v['results'] is! List) return const {};
  return {
    for (final r in v['results'] as List)
      if (r is Map && r['ok'] == true && r['s'] is String) r['s'] as String,
  };
}

/// What the page reads like when the portal has taken an application.
class SubmissionSeen {
  const SubmissionSeen({required this.phrase, this.reference = ''});

  /// The words that showed it, as found.
  final String phrase;

  /// The reference number the page gave, or ''.
  final String reference;
}

final _received = RegExp(
  r"thank(?:s| you) for (?:your |submitting your )?(?:application|applying)"
  r'|(?:your )?application (?:has been |was |is )?(?:successfully )?(?:submitted|received|sent|complete(?:d)?)\b'
  r'|we(?: have|\x27ve)? (?:now |successfully )?received your application'
  r'|(?:successfully|you have) (?:submitted|applied)',
  caseSensitive: false,
);

final _reference = RegExp(
  r'your (?:application )?(?:reference|ref\.?)(?: number| no\.?| id)?(?: is)?\s*[:#]?\s*'
  r'([A-Z0-9\-/]*\d[A-Z0-9\-/]*)',
  caseSensitive: false,
);

/// Whether [title] and [text] are a confirmation page ("Thank you for your
/// application", "Application submitted", "Your reference number is
/// ABC1234"), or null. Only the start of the page is read, where portals
/// put it.
SubmissionSeen? submissionSeen(String title, String text) {
  final head = '$title\n${text.length > 5000 ? text.substring(0, 5000) : text}';
  final m = _received.firstMatch(head);
  final ref = _reference.firstMatch(head);
  final r = ref != null && ref[1]!.length >= 4 ? ref : null;
  if (m == null && r == null) return null;
  return SubmissionSeen(phrase: (m ?? r)![0]!.trim(), reference: r?[1] ?? '');
}

/// The answers filled through Udyoga, as kept with the application when
/// the portal confirms it: each box's question and what went in.
String filledAnswersText(List<({String label, String value})> filled) =>
    [for (final f in filled) '${f.label}\n${f.value}'].join('\n\n');
