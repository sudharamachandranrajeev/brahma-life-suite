/// The employer brief (plan A3) and research notes (plan A4): short items
/// read from pages about an employer, each with its source link and date.
///
/// Sources: the employer's own careers and values pages (Udyoga may fetch
/// these when asked), and anything the person opens in the in-app browser:
/// news, CQC reports, board papers, ombudsman and tribunal records, and
/// reviews. Reviews (Glassdoor, Indeed) and LinkedIn and Facebook are read
/// only from pages the person opened; Udyoga never fetches them.
library;

import 'dart:convert';

import 'package:brahma_core/brahma_core.dart' show newId;
import 'package:crypto/crypto.dart' as crypto;
import 'package:drift/drift.dart';
import 'package:html/parser.dart' as html;
import 'package:http/http.dart' as http;

import '../db/database.dart';
import 'activity.dart' show activityTime;
import 'book.dart';

/// What an item says about the employer.
enum NoteKind {
  value('Their values'),
  word('Words they use'),
  staff('What staff say'),
  candidate('What candidates say'),
  redFlag('Red flags'),
  fact('Facts'),
  capture('Research notes');

  const NoteKind(this.label);
  final String label;

  static NoteKind of(String name) => values.where((k) => k.name == name).firstOrNull ?? fact;
}

/// An employer's name for lookup: lower case letters and digits only.
String employerKeyOf(String name) => name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

/// [host] is one of [domains] or a part of one (www.example.com).
bool _hostIs(String host, List<String> domains) => domains.any((d) => host == d || host.endsWith('.$d'));

/// Review sites (Glassdoor; Indeed's company pages): read only from pages
/// the person opened.
bool isReviewSite(String url) {
  final u = Uri.tryParse(url);
  final h = u?.host.toLowerCase() ?? '';
  return RegExp(r'(^|\.)glassdoor\.').hasMatch(h) ||
      (RegExp(r'(^|\.)indeed\.').hasMatch(h) && (u?.path.contains('/cmp/') ?? false));
}

/// LinkedIn and Facebook: the sites research mode works on, read only from
/// what the person has on screen.
bool isSocialSite(String url) {
  final h = Uri.tryParse(url)?.host.toLowerCase() ?? '';
  return _hostIs(h, ['linkedin.com', 'facebook.com', 'fb.com']);
}

/// What kind of source [url] is, said beside each item.
String sourceKindOf(String url) {
  final u = Uri.tryParse(url);
  final h = u?.host.toLowerCase() ?? '';
  final p = u?.path.toLowerCase() ?? '';
  if (isReviewSite(url)) return 'Reviews';
  if (isSocialSite(url)) return h.contains('facebook') || h.contains('fb.com') ? 'Facebook' : 'LinkedIn';
  if (_hostIs(h, ['cqc.org.uk', 'rqia.org.uk', 'careinspectorate.com', 'ofsted.gov.uk'])) {
    return 'Inspection report';
  }
  if (h.contains('ombudsman')) return 'Ombudsman';
  if (p.contains('employment-tribunal-decisions')) return 'Tribunal record';
  if (p.contains('board') && (p.contains('paper') || p.endsWith('.pdf'))) return 'Board papers';
  if (h.startsWith('news.') || p.contains('/news')) return 'News';
  return 'Web page';
}

/// One item found on a page, before it is kept.
class NoteDraft {
  const NoteDraft(this.kind, this.body);
  final NoteKind kind;
  final String body;
}

/// Words employers use for their values. Counted on their own pages.
const valueWords = [
  'compassion',
  'respect',
  'dignity',
  'integrity',
  'teamwork',
  'excellence',
  'inclusion',
  'inclusive',
  'kindness',
  'openness',
  'honesty',
  'innovation',
  'accountability',
  'collaboration',
  'diversity',
  'equality',
  'courage',
  'trust',
  'care',
  'caring',
  'quality',
  'safety',
  'empathy',
  'improvement',
  'learning',
  'together',
  'people first',
  'person-centred',
  'patient-centred',
  'wellbeing',
  'transparency',
  'commitment',
  'pride',
  'ambition',
];

/// Signs worth knowing before joining.
final _redFlag = RegExp(
  r'requires improvement|\binadequate\b|special measures|enforcement|warning notice|\bbreach(es|ed)?\b|\bfined\b'
  r'|\bdeficit\b|redundanc|restructur|understaff|short[- ]staffed|\bbullying\b|high (staff )?turnover|\btribunal\b'
  r'|\bupheld\b|safeguarding concern|\bsuspended\b|\bnot safe\b|toxic|unpaid|no support|burn ?out',
  caseSensitive: false,
);

final _dateWords = RegExp(
  r'(?:published|updated|posted|last updated|date of (?:inspection|report|decision)|report date|reviewed|decision date)'
  r'\s*(?:on)?\s*[:\-]?\s*'
  r'(\d{1,2}(?:st|nd|rd|th)?\s+(?:jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\.?\s+\d{4}'
  r'|\d{4}-\d{2}-\d{2}|\d{1,2}/\d{1,2}/\d{4})',
  caseSensitive: false,
);

const _months = ['jan', 'feb', 'mar', 'apr', 'may', 'jun', 'jul', 'aug', 'sep', 'oct', 'nov', 'dec'];

/// The date a page says it was published or updated, yyyy-MM-dd, or ''.
String pageDate(String text) {
  final m = _dateWords.firstMatch(text.length > 20000 ? text.substring(0, 20000) : text);
  if (m == null) return '';
  final d = m[1]!.toLowerCase();
  if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(d)) return d;
  final slash = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{4})$').firstMatch(d);
  if (slash != null) return '${slash[3]}-${slash[2]!.padLeft(2, '0')}-${slash[1]!.padLeft(2, '0')}';
  final words = RegExp(r'^(\d{1,2})(?:st|nd|rd|th)?\s+([a-z]{3})[a-z]*\.?\s+(\d{4})$').firstMatch(d);
  if (words == null) return '';
  final month = _months.indexOf(words[2]!) + 1;
  if (month == 0) return '';
  return '${words[3]}-${month.toString().padLeft(2, '0')}-${words[1]!.padLeft(2, '0')}';
}

List<String> _sentences(String text) => [
  for (final line in text.split(RegExp(r'\n+')))
    for (final s in line.split(RegExp(r'(?<=[.!?])\s+')))
      if (s.trim().length > 3) s.replaceAll(RegExp(r'\s+'), ' ').trim(),
];

String _cut(String s, [int n = 280]) => s.length > n ? '${s.substring(0, n - 1)}…' : s;

/// The brief's items on a page: the employer's values and the words they
/// use most, what staff and candidates say (review pages), facts such as
/// an inspection rating, and red flags. Each is a short quote from the page.
List<NoteDraft> briefItemsFromPage({required String url, required String text}) {
  final out = <NoteDraft>[];
  final sentences = _sentences(text);
  final review = isReviewSite(url);
  final lower = text.toLowerCase();
  if (!review) {
    // Lines under an "Our values" heading, and sentences that name values.
    final lines = text.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
    for (var i = 0; i < lines.length; i++) {
      if (RegExp(r'^(our )?(values|core values|what we value)\b', caseSensitive: false).hasMatch(lines[i]) &&
          lines[i].length < 40) {
        for (final l in lines.skip(i + 1).take(8)) {
          if (l.length > 160) break;
          out.add(NoteDraft(NoteKind.value, _cut(l)));
        }
        break;
      }
    }
    if (!out.any((n) => n.kind == NoteKind.value)) {
      for (final s in sentences.where(
        (s) => RegExp(r'\bour values\b|\bwe value\b', caseSensitive: false).hasMatch(s),
      )) {
        out.add(NoteDraft(NoteKind.value, _cut(s)));
        if (out.length >= 4) break;
      }
    }
    final counts = <String, int>{
      for (final w in valueWords)
        if (RegExp('\\b${RegExp.escape(w)}\\b').allMatches(lower).length case final n when n >= 2) w: n,
    };
    if (counts.isNotEmpty) {
      final top = (counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).take(6);
      out.add(NoteDraft(NoteKind.word, top.map((e) => '${e.key} (${e.value})').join(', ')));
    }
    for (final s in sentences.where(
      (s) => RegExp(r'\boverall\b.*\brat(ed|ing)\b', caseSensitive: false).hasMatch(s),
    )) {
      out.add(NoteDraft(NoteKind.fact, _cut(s)));
      break;
    }
  } else {
    final candidate = Uri.tryParse(url)?.path.toLowerCase().contains('interview') ?? false;
    var take = false;
    var n = 0;
    for (final l in text.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty)) {
      if (RegExp(
        r'^(pros|cons|advice to management|interview|interview questions?)$',
        caseSensitive: false,
      ).hasMatch(l)) {
        take = true;
        continue;
      }
      if (take && l.length > 15) {
        out.add(NoteDraft(candidate ? NoteKind.candidate : NoteKind.staff, _cut(l, 240)));
        take = false;
        if (++n >= 10) break;
      }
    }
  }
  var flags = 0;
  for (final s in sentences.where(_redFlag.hasMatch)) {
    out.add(NoteDraft(NoteKind.redFlag, _cut(s)));
    if (++flags >= 8) break;
  }
  final seen = <String>{};
  return [
    for (final d in out)
      if (seen.add('${d.kind.name}|${d.body.toLowerCase()}')) d,
  ];
}

/// Thrown when a source cannot be fetched or may not be.
class BriefSourceException implements Exception {
  BriefSourceException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Fetches one of the employer's own pages (careers, values, about) for
/// the brief and returns its title and text. Review sites, LinkedIn and
/// Facebook are refused: those are read only from pages the person opens.
Future<({String title, String text})> fetchBriefPage(http.Client client, String url) async {
  final u = Uri.tryParse(url.trim());
  if (u == null || !u.hasScheme || !(u.scheme == 'https' || u.scheme == 'http') || u.host.isEmpty) {
    throw BriefSourceException('That is not a web address.');
  }
  if (isReviewSite(url) || isSocialSite(url)) {
    throw BriefSourceException(
      'Udyoga reads review sites, LinkedIn and Facebook only from pages you open yourself in the in-app browser.',
    );
  }
  final r = await client
      .get(u.scheme == 'http' ? u.replace(scheme: 'https') : u, headers: {'Accept': 'text/html'})
      .timeout(const Duration(seconds: 20));
  if (r.statusCode != 200) throw BriefSourceException('The site answered ${r.statusCode}.');
  final doc = html.parse(r.body);
  for (final s in doc.querySelectorAll('script, style, noscript, nav, footer, header')) {
    s.remove();
  }
  final title = doc.querySelector('title')?.text.trim() ?? '';
  final text = (doc.body?.text ?? '')
      .replaceAll(RegExp(r'[ \t]+'), ' ')
      .replaceAll(RegExp(r'\n\s*\n+'), '\n');
  return (title: title, text: text.trim());
}

/// The brief on the candidate's records.
extension EmployerNotesBook on CareerBook {
  /// The notes about [employer] (all notes when null), newest first.
  Future<List<EmployerNote>> employerNotes({String? employer, NoteKind? kind}) {
    final key = employer == null ? null : employerKeyOf(employer);
    return (db.select(db.careerEmployerNotes)
          ..where(
            (n) =>
                n.deleted.not() &
                (key == null ? const Constant(true) : n.employerKey.equals(key)) &
                (kind == null ? const Constant(true) : n.kind.equals(kind.name)),
          )
          ..orderBy([(n) => OrderingTerm.desc(n.seen)]))
        .get();
  }

  /// Keeps [items] from [url] about [employer], each once (the same kind
  /// and words about the same employer are not kept twice). Returns how
  /// many were new.
  Future<int> keepEmployerNotes({
    required String employer,
    required List<NoteDraft> items,
    required String url,
    String title = '',
    String sourceDate = '',
    String? jobId,
    String? applicationId,
    DateTime? at,
  }) async {
    final key = employerKeyOf(employer);
    final have = {for (final n in await employerNotes()) n.hash};
    var added = 0;
    for (final d in items) {
      final hash = noteHash(d.kind, key, d.body);
      if (!have.add(hash)) continue;
      final id = newId();
      await save(
        db.careerEmployerNotes,
        EmployerNote(
          id: id,
          hlc: '',
          deleted: false,
          employer: employer.trim(),
          employerKey: key,
          kind: d.kind.name,
          body: d.body,
          sourceUrl: url,
          sourceTitle: title,
          sourceDate: sourceDate,
          seen: activityTime(at ?? DateTime.now()),
          jobId: jobId,
          applicationId: applicationId,
          hash: hash,
        ),
        id,
      );
      added++;
    }
    return added;
  }
}

/// The key an item is kept once under.
String noteHash(NoteKind kind, String employerKey, String body) => crypto.sha256
    .convert(
      utf8.encode('${kind.name}|$employerKey|${body.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim()}'),
    )
    .toString()
    .substring(0, 32);
