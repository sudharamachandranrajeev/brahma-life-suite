/// Custom sections (plan A5): lists the person keeps for an application or
/// on their own, such as pre-employment checks or assessment centre tasks.
/// Each item is a note, a date, a choice, a file kept on the device or a
/// checklist, and may have a due date. Udyoga proposes a section from a task
/// list on a page (no AI needed); the person edits and saves it. Filling or
/// ticking an item adds a step to the journal with the item's title only,
/// never what was filled in.
library;

import 'dart:convert';

import 'package:brahma_core/brahma_core.dart' show newId;
import 'package:drift/drift.dart';

import '../db/database.dart';
import 'activity.dart';
import 'book.dart';
import 'json.dart';

/// What an item holds, with what it is for, why it matters and what to do
/// next, in plain words for the editor.
enum SectionItemKind {
  text(
    'Note',
    'A short note or answer, such as a reference number or what someone told you.',
    'Writing it down here keeps it with the application, so you do not have to search your e-mail later.',
    'Tap it and type.',
  ),
  date(
    'Date',
    'A date to remember, such as an appointment or a start date.',
    'Dates are easy to miss. Udyoga shows the item on Today when it is due.',
    'Tap it and pick the date.',
  ),
  choice(
    'Choice',
    'One answer from a short list, such as in person or online.',
    'A fixed list keeps the answer clear and quick to change.',
    'Tap it and pick an answer.',
  ),
  file(
    'File',
    'A document you need, such as a certificate or proof of identity.',
    'Keeping track of which file you used saves time when the employer asks again. The file stays where it is '
        'on this device; Udyoga keeps only its name and a fingerprint, so it can tell if the file changes.',
    'Press Choose a file.',
  ),
  checklist(
    'Checklist',
    'Several small steps that make up one task, such as getting two references.',
    'Ticking each step shows what is left at a glance.',
    'Tick each step as you finish it.',
  );

  const SectionItemKind(this.label, this.whatFor, this.why, this.next);
  final String label, whatFor, why, next;

  /// The kind stored as [name]; [text] for one this version does not know.
  static SectionItemKind of(String name) => values.where((k) => k.name == name).firstOrNull ?? text;
}

/// One step of a checklist item.
class ChecklistEntry {
  const ChecklistEntry(this.title, {this.done = false});
  final String title;
  final bool done;

  factory ChecklistEntry.fromJson(Json j) => ChecklistEntry(str(j['title']), done: j['done'] == true);
  Json toJson() => {'title': title, 'done': done};

  static List<ChecklistEntry> listOf(String column) => [
    for (final o in objs(decodeList(column)))
      if (str(o['title']).isNotEmpty) ChecklistEntry.fromJson(o),
  ];

  static String encode(List<ChecklistEntry> list) => jsonEncode([for (final e in list) e.toJson()]);
}

/// A file item's value: the file's name, its SHA-256 and size. The file
/// itself stays on the device, as with the documents Udyoga reads.
class SectionFile {
  const SectionFile({required this.name, required this.hash, this.size = 0});
  final String name, hash;
  final int size;

  static SectionFile? of(String value) {
    if (value.trim().isEmpty) return null;
    final j = decodeObject(value);
    return str(j['name']).isEmpty
        ? null
        : SectionFile(name: str(j['name']), hash: str(j['hash']), size: intOf(j['size']) ?? 0);
  }

  String encode() => jsonEncode({'name': name, 'hash': hash, 'size': size});
}

/// An item before it is saved: in a proposal, a template or the AI's draft.
class ItemDraft {
  const ItemDraft(
    this.title, {
    this.kind = SectionItemKind.text,
    this.help = '',
    this.options = const [],
    this.checklist = const [],
    this.due,
    this.done = false,
    this.suggested = false,
  });
  final String title, help;
  final SectionItemKind kind;
  final List<String> options;
  final List<ChecklistEntry> checklist;

  /// yyyy-MM-dd or null.
  final String? due;
  final bool done;

  /// Drafted by the AI and not confirmed yet.
  final bool suggested;

  ItemDraft copyWith({
    String? title,
    SectionItemKind? kind,
    String? help,
    List<String>? options,
    List<ChecklistEntry>? checklist,
    String? due,
    bool clearDue = false,
    bool? done,
    bool? suggested,
  }) => ItemDraft(
    title ?? this.title,
    kind: kind ?? this.kind,
    help: help ?? this.help,
    options: options ?? this.options,
    checklist: checklist ?? this.checklist,
    due: clearDue ? null : due ?? this.due,
    done: done ?? this.done,
    suggested: suggested ?? this.suggested,
  );
}

/// A section before it is saved.
class SectionDraft {
  const SectionDraft({required this.title, this.items = const [], this.origin = 'you', this.sourceUrl});
  final String title;
  final List<ItemDraft> items;

  /// you | page | ai | template
  final String origin;
  final String? sourceUrl;

  SectionDraft copyWith({String? title, List<ItemDraft>? items, String? origin}) => SectionDraft(
    title: title ?? this.title,
    items: items ?? this.items,
    origin: origin ?? this.origin,
    sourceUrl: sourceUrl,
  );
}

/// A template Udyoga ships with: a name, why it helps and its items.
class SectionTemplate {
  const SectionTemplate({required this.id, required this.name, required this.why, required this.items});
  final String id, name, why;
  final List<ItemDraft> items;

  SectionDraft get draft => SectionDraft(title: name, items: items, origin: 'template');
}

/// The templates every person has, written for UK job seekers.
const builtInTemplates = [
  SectionTemplate(
    id: 'builtin.pre-employment',
    name: 'Pre-employment checks',
    why:
        'Most UK employers finish these checks before your first day, and the start date waits for the '
        'slowest one. Keeping them in one place shows what is still outstanding.',
    items: [
      ItemDraft(
        'Proof of identity',
        kind: SectionItemKind.file,
        help:
            'Usually a passport or a photo driving licence. The employer checks it before you start. Keep '
            'track of the copy you sent here.',
      ),
      ItemDraft(
        'Right to work share code',
        help:
            'If you are not a British or Irish citizen, get a share code on GOV.UK ("Prove your right to '
            'work to an employer") and give it to the employer. A share code lasts 90 days.',
      ),
      ItemDraft(
        'DBS check',
        kind: SectionItemKind.checklist,
        help:
            'A criminal record check, needed for many jobs with children or with adults who need care. The '
            'employer tells you which level and how to apply.',
        checklist: [
          ChecklistEntry('Application form filled in'),
          ChecklistEntry('Identity documents shown'),
          ChecklistEntry('Certificate received'),
        ],
      ),
      ItemDraft(
        'References',
        kind: SectionItemKind.checklist,
        help:
            'Most employers ask two people who know your work. Tell your referees to expect a request, so '
            'they answer quickly.',
        checklist: [
          ChecklistEntry('Referee details given'),
          ChecklistEntry('First reference received'),
          ChecklistEntry('Second reference received'),
        ],
      ),
      ItemDraft(
        'Occupational health',
        kind: SectionItemKind.date,
        help:
            'A health questionnaire, and sometimes an appointment, to check any support you need at work. '
            'Note the appointment date here.',
      ),
      ItemDraft(
        'Qualifications',
        kind: SectionItemKind.file,
        help: 'Certificates the job asks for. Employers often ask to see the originals.',
      ),
    ],
  ),
  SectionTemplate(
    id: 'builtin.assessment-centre',
    name: 'Assessment centre tasks',
    why:
        'An assessment centre is a set of exercises, often on one day. Listing them helps you prepare for '
        'each one and arrive with everything you need.',
    items: [
      ItemDraft(
        'Date and time',
        kind: SectionItemKind.date,
        help: 'When it is. Check the travel time and plan to arrive early.',
      ),
      ItemDraft(
        'Format',
        kind: SectionItemKind.choice,
        help: 'Where it happens. Online days need a quiet room and a tested camera.',
        options: ['In person', 'Online', 'Some of each'],
      ),
      ItemDraft(
        'What to bring',
        kind: SectionItemKind.checklist,
        help: 'The invitation usually says. Pack it the night before.',
        checklist: [
          ChecklistEntry('Photo ID'),
          ChecklistEntry('The invitation'),
          ChecklistEntry('Certificates, if asked'),
        ],
      ),
      ItemDraft(
        'Exercises',
        kind: SectionItemKind.checklist,
        help: 'Tick off each exercise as you prepare for it. Remove the ones the invitation does not list.',
        checklist: [
          ChecklistEntry('Group exercise'),
          ChecklistEntry('Written or in-tray exercise'),
          ChecklistEntry('Presentation'),
          ChecklistEntry('Interview'),
        ],
      ),
      ItemDraft(
        'Presentation topic',
        help: 'The topic and time limit, if there is a presentation. Practise it aloud with a timer.',
      ),
      ItemDraft(
        'Examples to use',
        help:
            'Two or three examples from your work that show what the job asks for: the situation, what you '
            'did and how it ended.',
      ),
    ],
  ),
];

// ---- proposing a section from a page ----

/// Headings that start a task list on a page or in an e-mail.
final _heading = RegExp(
  r'^(?:#+\s*)?((?:pre[- ]?employment|employment) checks?|next steps?|documents? (?:required|needed|to bring|'
  r"you(?:'ll| will)? need)|what (?:you|we) (?:will )?need(?: from you)?|tasks? to (?:complete|do)|things to do|"
  r'to[- ]do(?: list)?|check ?list|before you start|before your first day|what happens next|your tasks|'
  r'assessment (?:centre|center|day)(?: tasks| exercises)?|actions? required|outstanding (?:items|tasks|actions)|'
  r'please (?:provide|complete|bring)(?: the following)?)\b[^\n]{0,60}$',
  caseSensitive: false,
);

/// A list item: a number, a bullet or a tick box, then the text.
final _item = RegExp(r'^(?:(\d{1,2})[.)]\s+|[-*•·▪◦‣–—]\s+|\[\s*([xX✓✔ ]?)\s*\]\s*|([☐☑☒□■✓✔])\s*)(.+)$');

/// A task list proposed from [text] (a page's text, or text the person
/// pasted), or null when there is none. Items come from lists under a
/// heading such as "Pre-employment checks", "Next steps" or "Documents
/// required" (a list's lines need no bullets there, as pages lose them when
/// read), from tick-box lines anywhere and, failing those, from any
/// numbered or bulleted list of two or more lines. Dates in an item become
/// its due date; [today] (yyyy-MM-dd) places a date with no year.
SectionDraft? proposeSection(String text, {String pageTitle = '', String? url, required String today}) {
  // A task list sits near the top; very long pages are read up to 500 KB.
  if (text.length > maxProposalChars) text = text.substring(0, maxProposalChars);
  final lines = text.replaceAll('\r', '').split('\n').map((l) => l.trim()).toList();
  // Whether the next line with text after each line is a list item, in one
  // pass from the end.
  final markedNext = List<bool>.filled(lines.length, false);
  for (var i = lines.length - 2, next = false; i >= 0; i--) {
    if (lines[i + 1].isNotEmpty) next = _item.hasMatch(lines[i + 1]);
    markedNext[i] = next;
  }
  final blocks = <({String heading, List<String> items})>[];
  final ticks = <String>[];
  final loose = <List<String>>[];
  var run = <String>[];
  ({String heading, List<String> items})? block;
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    if (line.isEmpty) {
      // Pages put a blank line between paragraphs and none between list
      // items: a blank line ends a list unless a marked item follows.
      if (block != null && block.items.isNotEmpty && !markedNext[i]) block = null;
      continue;
    }
    // A heading on its own line, or ending a sentence: "Thank you for coming. Next steps:".
    final tail = line.endsWith(':') && line.contains('. ')
        ? line.substring(line.lastIndexOf('. ') + 2)
        : line;
    final h = tail.length <= 90 && !_item.hasMatch(line) ? _heading.firstMatch(tail) : null;
    if (h != null && !_isSentence(tail)) {
      block = (heading: _cleanHeading(tail), items: <String>[]);
      blocks.add(block);
      if (run.length >= 2) loose.add(run);
      run = [];
      continue;
    }
    final m = _item.firstMatch(line);
    if (m != null) {
      final body = m[4]!.trim();
      final tick = m[2] != null || m[3] != null;
      if (block != null) {
        block.items.add(line);
      } else if (tick) {
        ticks.add(line);
      } else {
        run.add(body);
      }
      continue;
    }
    if (run.length >= 2) loose.add(run);
    run = [];
    if (block != null) {
      // An intro line ("We need the following:") or a long paragraph before
      // the list starts is skipped; a long one after it ends the list.
      if (line.endsWith(':') || line.length > 160) {
        if (block.items.isNotEmpty && line.length > 160) block = null;
        continue;
      }
      if (block.items.length < 20) block.items.add(line);
    }
  }
  if (run.length >= 2) loose.add(run);

  final raw = <String>[
    for (final b in blocks) ...b.items,
    ...ticks,
    if (blocks.every((b) => b.items.isEmpty) && ticks.isEmpty) ...loose.expand((r) => r),
  ];
  final items = <ItemDraft>[];
  final seen = <String>{};
  for (final r in raw) {
    final d = _itemFrom(r, today: today);
    if (d == null || !seen.add(d.title.toLowerCase())) continue;
    items.add(d);
    if (items.length >= 30) break;
  }
  if (items.isEmpty) return null;
  final heading = blocks.where((b) => b.items.isNotEmpty).firstOrNull?.heading;
  final fromTitle = pageTitle.split(RegExp(r'\s[|–-]\s')).first.trim();
  return SectionDraft(
    title: heading ?? (fromTitle.isNotEmpty ? fromTitle : 'Tasks from this page'),
    items: items,
    origin: 'page',
    sourceUrl: url,
  );
}

/// The most of a page's text [proposeSection] reads.
const maxProposalChars = 500 * 1024;

/// A full sentence rather than a heading ("Next steps will be sent soon.").
bool _isSentence(String line) => line.endsWith('.') && line.split(' ').length > 4;

String _cleanHeading(String line) {
  final s = line.replaceFirst(RegExp(r'^#+\s*'), '').replaceFirst(RegExp(r'[:.\s]+$'), '').trim();
  return s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
}

ItemDraft? _itemFrom(String line, {required String today}) {
  final m = _item.firstMatch(line);
  var body = (m == null ? line : m[4]!).trim();
  final done = m != null && (RegExp(r'[xX✓✔]').hasMatch(m[2] ?? '') || RegExp(r'[☑✓✔]').hasMatch(m[3] ?? ''));
  body = body.replaceFirst(RegExp(r'[;,]$'), '').trim();
  if (body.length < 3 || !RegExp('[A-Za-z]').hasMatch(body)) return null;
  final due = findDate(body, today: today);
  var title = body;
  var help = '';
  if (title.length > 140) {
    help = title;
    title = '${title.substring(0, 139).trimRight()}…';
  }
  final choice = _choiceIn(body);
  final list = choice == null ? _listIn(body) : null;
  final kind = choice != null
      ? SectionItemKind.choice
      : list != null
      ? SectionItemKind.checklist
      : _fileWords.hasMatch(body)
      ? SectionItemKind.file
      : due != null || _dateWords.hasMatch(body)
      ? SectionItemKind.date
      : SectionItemKind.text;
  return ItemDraft(
    title,
    kind: kind,
    help: help,
    options: choice ?? const [],
    checklist: [for (final t in list ?? const <String>[]) ChecklistEntry(t)],
    due: due,
    done: done,
  );
}

final _fileWords = RegExp(
  r'\b(upload|attach|scan|copy of|copies of|certificates?|proof of|passport|driving licen[cs]e|payslip|p45|'
  r'documents?)\b',
  caseSensitive: false,
);

final _dateWords = RegExp(
  r'\b(start date|date of|available from|book (?:a|an|your)|appointment|attend)\b',
  caseSensitive: false,
);

/// "Choose your shift: days / nights / weekends" gives its options.
List<String>? _choiceIn(String s) {
  final m = RegExp(
    r'\b(?:choose|select|pick|preferred|preference)\b[^:]*:\s*(.+)$',
    caseSensitive: false,
  ).firstMatch(s);
  if (m == null) return null;
  final parts = m[1]!
      .split(RegExp(r'\s*(?:/|,|\bor\b)\s*', caseSensitive: false))
      .map((p) => p.trim().replaceFirst(RegExp(r'\.$'), ''))
      .where((p) => p.isNotEmpty)
      .toList();
  return parts.length >= 2 && parts.length <= 8 ? parts : null;
}

/// "Bring: passport, proof of address and bank details" gives its steps.
List<String>? _listIn(String s) {
  final i = s.indexOf(':');
  if (i < 2 || i > 60) return null;
  final parts = s
      .substring(i + 1)
      .split(RegExp(r'\s*(?:,|;|\band\b)\s*'))
      .map((p) => p.trim().replaceFirst(RegExp(r'\.$'), ''))
      .where((p) => p.isNotEmpty)
      .toList();
  return parts.length >= 3 && parts.length <= 12 ? parts : null;
}

const _months = {
  'jan': 1,
  'feb': 2,
  'mar': 3,
  'apr': 4,
  'may': 5,
  'jun': 6,
  'jul': 7,
  'aug': 8,
  'sep': 9,
  'oct': 10,
  'nov': 11,
  'dec': 12,
};

/// The first date in [s] as yyyy-MM-dd: 2027-01-12, 12/01/2027 (day
/// first, as in the UK), 12 January 2027 or 12 Jan. A date without a year
/// is this year, or next year when it is more than a month gone; null when
/// there is none.
String? findDate(String s, {required String today}) {
  String? valid(int y, int m, int d) {
    if (y < 100) y += 2000;
    final t = DateTime.utc(y, m, d);
    if (t.year != y || t.month != m || t.day != d) return null;
    return t.toIso8601String().substring(0, 10);
  }

  final iso = RegExp(r'\b(\d{4})-(\d{2})-(\d{2})\b').firstMatch(s);
  if (iso != null) return valid(int.parse(iso[1]!), int.parse(iso[2]!), int.parse(iso[3]!));
  final uk = RegExp(r'\b(\d{1,2})[/.](\d{1,2})[/.](\d{4}|\d{2})\b').firstMatch(s);
  if (uk != null) return valid(int.parse(uk[3]!), int.parse(uk[2]!), int.parse(uk[1]!));
  final words = RegExp(
    r'\b(\d{1,2})(?:st|nd|rd|th)?\s+(jan|feb|mar|apr|may|jun|jul|aug|sep|sept|oct|nov|dec)[a-z]*\.?(?:,?\s+(\d{4}))?\b',
    caseSensitive: false,
  ).firstMatch(s);
  if (words == null) return null;
  final month = _months[words[2]!.toLowerCase().substring(0, 3)]!;
  final day = int.parse(words[1]!);
  if (words[3] != null) return valid(int.parse(words[3]!), month, day);
  final now = DateTime.parse(today);
  final thisYear = valid(now.year, month, day);
  if (thisYear == null) return null;
  return DateTime.parse(thisYear).isBefore(now.subtract(const Duration(days: 31)))
      ? valid(now.year + 1, month, day)
      : thisYear;
}

/// The AI's improved draft, read from its answer: each item suggested.
List<ItemDraft> aiItems(Json data) => [
  for (final o in objs(data['items']))
    if (str(o['title']).trim().isNotEmpty)
      ItemDraft(
        str(o['title']).trim(),
        kind: SectionItemKind.of(str(o['kind'])),
        help: str(o['help']).trim(),
        options: strs(o['options']),
        checklist: [for (final t in strs(o['steps'])) ChecklistEntry(t)],
        due: RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(str(o['due'])) ? str(o['due']) : null,
        suggested: true,
      ),
];

/// A section item that is due, with its section.
typedef DueSectionItem = ({SectionItemRow item, SectionRow section});

/// The items not done that are due by [horizon] (yyyy-MM-dd), soonest first,
/// of the sections in use (not templates). With [applications] (the ids of
/// the applications there are), a section of an application that is gone
/// is left out.
List<DueSectionItem> sectionItemsDue(
  List<SectionRow> sections,
  List<SectionItemRow> items,
  String horizon, {
  Set<String>? applications,
}) {
  final byId = {
    for (final s in sections)
      if (!s.template &&
          !s.deleted &&
          (applications == null || s.applicationId == null || applications.contains(s.applicationId)))
        s.id: s,
  };
  return [
    for (final i in items)
      if (!i.deleted &&
          !i.done &&
          i.due != null &&
          i.due!.compareTo(horizon) <= 0 &&
          byId[i.sectionId] != null)
        (item: i, section: byId[i.sectionId]!),
  ]..sort((a, b) => a.item.due!.compareTo(b.item.due!));
}

/// A web page's address without its query or fragment (which can hold
/// sign-in tokens or personal details), or null for anything but http(s).
String? pageAddress(String? url) {
  final u = Uri.tryParse(url?.trim() ?? '');
  if (u == null || (u.scheme != 'http' && u.scheme != 'https') || u.host.isEmpty) return null;
  return '${u.origin}${u.path}';
}

/// Custom sections on the candidate's records.
extension SectionBook on CareerBook {
  /// The sections in use (or, with [templates], the saved templates), of one
  /// application or all, oldest first.
  Future<List<SectionRow>> sections({String? applicationId, bool templates = false}) =>
      (db.select(db.careerSections)
            ..where(
              (s) =>
                  s.deleted.not() &
                  s.template.equals(templates) &
                  (applicationId == null ? const Constant(true) : s.applicationId.equals(applicationId)),
            )
            ..orderBy([(s) => OrderingTerm(expression: s.created)]))
          .get();

  Future<SectionRow?> section(String id) =>
      (db.select(db.careerSections)..where((s) => s.id.equals(id) & s.deleted.not())).getSingleOrNull();

  /// The items of section [sectionId], in order.
  Future<List<SectionItemRow>> sectionItems(String sectionId) =>
      (db.select(db.careerSectionItems)
            ..where((i) => i.deleted.not() & i.sectionId.equals(sectionId))
            ..orderBy([(i) => OrderingTerm(expression: i.position)]))
          .get();

  /// Every item of every section, for the section lists and Today.
  Future<List<SectionItemRow>> allSectionItems() =>
      (db.select(db.careerSectionItems)..where((i) => i.deleted.not())).get();

  Future<SectionItemRow?> sectionItem(String id) =>
      (db.select(db.careerSectionItems)..where((i) => i.id.equals(id) & i.deleted.not())).getSingleOrNull();

  /// Saves [draft] as a new section (or, with [templateName], a template)
  /// and returns its id.
  Future<String> createSection(
    SectionDraft draft, {
    String? applicationId,
    String? templateName,
    DateTime? now,
  }) => db.transaction(() async {
    final id = newId();
    final at = activityTime(now ?? DateTime.now());
    final url = pageAddress(draft.sourceUrl);
    await save(
      db.careerSections,
      CareerSectionsCompanion.insert(
        id: id,
        title: draft.title.trim().isEmpty ? 'My section' : draft.title.trim(),
        applicationId: Value(templateName == null ? applicationId : null),
        template: Value(templateName != null),
        templateName: Value(templateName?.trim() ?? ''),
        origin: Value(draft.origin),
        sourceUrl: Value(url),
        created: at,
        changed: at,
      ),
      id,
    );
    for (final (n, d) in draft.items.indexed) {
      await _writeItem(id, n, d, at);
    }
    return id;
  });

  Future<String> _writeItem(String sectionId, int position, ItemDraft d, String at) async {
    final id = newId();
    await save(
      db.careerSectionItems,
      CareerSectionItemsCompanion.insert(
        id: id,
        sectionId: sectionId,
        position: Value(position),
        kind: d.kind.name,
        title: d.title.trim(),
        help: Value(d.help.trim()),
        options: Value(jsonEncode(d.options)),
        checklist: Value(ChecklistEntry.encode(d.checklist)),
        due: Value(d.due),
        done: Value(d.done),
        suggested: Value(d.suggested),
        changed: at,
      ),
      id,
    );
    return id;
  }

  Future<void> renameSection(String id, String title) async {
    final s = await section(id);
    if (s == null || title.trim().isEmpty) return;
    await save(db.careerSections, s.copyWith(title: title.trim(), changed: activityTime(DateTime.now())), id);
  }

  /// Removes a section (or template) and its items from every device.
  Future<void> deleteSection(String id) => db.transaction(() async {
    for (final i in await sectionItems(id)) {
      await remove(db.careerSectionItems, i.id);
    }
    await remove(db.careerSections, id);
  });

  /// Removes every section of application [applicationId], with its items,
  /// as the application is deleted.
  Future<void> deleteSectionsOf(String applicationId) async {
    for (final s in await sections(applicationId: applicationId)) {
      await deleteSection(s.id);
    }
  }

  /// Renames a saved template.
  Future<void> renameTemplate(String id, String name) async {
    final s = await section(id);
    if (s == null || !s.template || name.trim().isEmpty) return;
    await save(
      db.careerSections,
      s.copyWith(templateName: name.trim(), changed: activityTime(DateTime.now())),
      id,
    );
  }

  /// Adds an item at the end of section [sectionId]; returns its id.
  Future<String> addSectionItem(String sectionId, ItemDraft d) async {
    final items = await sectionItems(sectionId);
    final last = items.isEmpty ? -1 : items.map((i) => i.position).reduce((a, b) => a > b ? a : b);
    return _writeItem(sectionId, last + 1, d, activityTime(DateTime.now()));
  }

  /// Changes an item's title, kind, help, options, steps or due date. Its
  /// value and done state stay, except that a new kind, or a choice whose
  /// answer is no longer offered, clears the value.
  Future<void> editSectionItem(String id, ItemDraft d) async {
    final i = await sectionItem(id);
    if (i == null) return;
    final keep =
        i.kind == d.kind.name &&
        (d.kind != SectionItemKind.choice || i.value.isEmpty || d.options.contains(i.value));
    await save(
      db.careerSectionItems,
      i.copyWith(
        value: keep ? i.value : '',
        title: d.title.trim(),
        kind: d.kind.name,
        help: d.help.trim(),
        options: jsonEncode(d.options),
        checklist: ChecklistEntry.encode(d.checklist),
        due: Value(d.due),
        changed: activityTime(DateTime.now()),
      ),
      id,
    );
  }

  Future<void> deleteSectionItem(String id) => remove(db.careerSectionItems, id);

  /// Keeps an item Udyoga or the AI drafted, as the person's own.
  Future<void> confirmSectionItem(String id) async {
    final i = await sectionItem(id);
    if (i == null || !i.suggested) return;
    await save(db.careerSectionItems, i.copyWith(suggested: false), id);
  }

  /// Fills in an item's [value] and logs the step: the item's title only,
  /// never the value. Returns the step's id, or null when nothing changed.
  Future<String?> fillSectionItem(String id, String value, {DateTime? now}) async {
    final i = await sectionItem(id);
    if (i == null || i.value == value.trim()) return null;
    final at = now ?? DateTime.now();
    final v = value.trim();
    // A date item's date is its due date too (so it shows on Today), unless
    // a different due date was set by hand.
    final dated =
        i.kind == SectionItemKind.date.name &&
        (v.isEmpty || RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(v)) &&
        (i.due == null || i.due == i.value);
    await save(
      db.careerSectionItems,
      i.copyWith(
        value: v,
        due: dated ? Value(v.isEmpty ? null : v) : Value(i.due),
        suggested: false,
        changed: activityTime(at),
      ),
      id,
    );
    return _log(i, v.isEmpty ? 'Cleared' : 'Filled in', at);
  }

  /// Marks an item done or not done. Logs the step when done.
  Future<String?> setSectionItemDone(String id, bool done, {DateTime? now}) async {
    final i = await sectionItem(id);
    if (i == null || i.done == done) return null;
    final at = now ?? DateTime.now();
    await save(
      db.careerSectionItems,
      i.copyWith(done: done, suggested: false, changed: activityTime(at)),
      id,
    );
    return done ? _log(i, 'Marked done', at) : null;
  }

  /// Ticks or unticks step [index] of a checklist item. When every step is
  /// ticked the item is done. Logs the step (the item's title only).
  Future<String?> tickChecklist(String id, int index, bool done, {DateTime? now}) async {
    final i = await sectionItem(id);
    if (i == null) return null;
    final list = ChecklistEntry.listOf(i.checklist);
    if (index < 0 || index >= list.length || list[index].done == done) return null;
    list[index] = ChecklistEntry(list[index].title, done: done);
    final all = list.every((e) => e.done);
    final at = now ?? DateTime.now();
    await save(
      db.careerSectionItems,
      i.copyWith(
        checklist: ChecklistEntry.encode(list),
        done: all,
        suggested: false,
        changed: activityTime(at),
      ),
      id,
    );
    if (!done) return null;
    return _log(
      i,
      all ? 'Every step ticked' : 'Ticked ${list.where((e) => e.done).length} of ${list.length}',
      at,
    );
  }

  Future<String> _log(SectionItemRow i, String what, DateTime at) async {
    final s = await section(i.sectionId);
    return addStep(
      ActivityKind.sectionStep,
      i.title,
      detail: [what, if (s != null) 'Section: ${s.title}'].join('. '),
      applicationId: s?.applicationId,
      at: at,
    );
  }

  /// Saves section [id] as a template called [name]: its items without
  /// their values, dates done or ticks. Returns the template's id.
  Future<String> saveAsTemplate(String id, String name) async {
    final s = await section(id);
    if (s == null) throw StateError('No such section');
    final items = await sectionItems(id);
    return createSection(
      SectionDraft(
        title: s.title,
        origin: 'you',
        items: [
          for (final i in items)
            ItemDraft(
              i.title,
              kind: SectionItemKind.of(i.kind),
              help: i.help,
              options: strs(decodeList(i.options)),
              checklist: [for (final e in ChecklistEntry.listOf(i.checklist)) ChecklistEntry(e.title)],
            ),
        ],
      ),
      templateName: name.trim().isEmpty ? s.title : name,
    );
  }

  /// The templates to start from: the built-in ones, then the person's own.
  Future<List<({String id, String name, String why, bool builtIn})>> sectionTemplates() async => [
    for (final t in builtInTemplates) (id: t.id, name: t.name, why: t.why, builtIn: true),
    for (final s in await sections(templates: true))
      (id: s.id, name: s.templateName.isEmpty ? s.title : s.templateName, why: '', builtIn: false),
  ];

  /// A new section from template [templateId] (built-in or saved); returns
  /// its id.
  Future<String> startFromTemplate(String templateId, {String? applicationId}) async {
    final builtIn = builtInTemplates.where((t) => t.id == templateId).firstOrNull;
    if (builtIn != null) return createSection(builtIn.draft, applicationId: applicationId);
    final t = await section(templateId);
    if (t == null || !t.template) throw StateError('No such template');
    final items = await sectionItems(templateId);
    return createSection(
      SectionDraft(
        title: t.title,
        origin: 'template',
        items: [
          for (final i in items)
            ItemDraft(
              i.title,
              kind: SectionItemKind.of(i.kind),
              help: i.help,
              options: strs(decodeList(i.options)),
              checklist: ChecklistEntry.listOf(i.checklist),
            ),
        ],
      ),
      applicationId: applicationId,
    );
  }
}
