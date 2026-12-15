/// Research mode (plan A4): while it is on and the page open in Udyoga is
/// LinkedIn or Facebook, each new screen the person scrolls to is kept as
/// a research note, read on the device from what is already showing.
///
/// Udyoga never scrolls, clicks, navigates or loads anything on these
/// sites: the scripts here only read the position of the page and the text
/// in view, and no request is made for them. Off by default.
library;

import 'dart:convert';

import 'employer_notes.dart' show isSocialSite;
import 'form_fill.dart' show capText, maxLabel, safeWebUrl;

/// Local setting: 'on' when research mode is on, on this device.
const researchModeKey = 'udyoga.research.mode';

/// What the person agrees to before research mode turns on.
const researchModeWarning =
    'LinkedIn\'s and Facebook\'s user agreements forbid scraping and copying their content, even when you '
    'scroll it yourself. Research mode keeps a copy of the text on each screen you scroll to, so using it can '
    'break those agreements.\n\n'
    'The chance of being noticed is low: Udyoga reads only what is already on your screen, on this device, and '
    'makes no extra requests to these sites. But the account at risk is yours: they can restrict or close it.\n\n'
    'Udyoga never scrolls, clicks or opens pages on these sites. You do all of that. It keeps at most '
    '$researchCapCap screens each time you open the site.';

/// Screens kept at most each time a site is opened.
const researchCapCap = 40;

/// Whether research mode may work on [url]: LinkedIn and Facebook only.
bool researchActiveOn(String url, {required bool on}) => on && isSocialSite(url);

/// Reads where the page is scrolled to. Reads only.
const scrollProbeScript =
    "JSON.stringify({url: location.href, y: Math.round(window.scrollY || 0), h: document.body ? document.body.scrollHeight : 0})";

/// The page's address and how far down it is, from [scrollProbeScript].
({String url, int y})? decodeScroll(Object? raw) {
  final v = _json(raw);
  if (v is! Map) return null;
  // The page says where it is; only an http(s) address is believed.
  return (url: safeWebUrl(v['url']), y: v['y'] is num ? (v['y'] as num).toInt().clamp(0, 100000000) : 0);
}

Object? _json(Object? raw) {
  var v = raw;
  for (var i = 0; i < 2 && v is String; i++) {
    try {
      v = jsonDecode(v);
    } on FormatException {
      return null;
    }
  }
  return v;
}

/// Reads the text now in view, line by line, and the descriptions (alt
/// text) of the pictures in view. Reads only.
const visibleTextScript = r'''(function () {
  var vh = window.innerHeight, vw = window.innerWidth;
  function inView(r) { return r.bottom > 0 && r.top < vh && r.right > 0 && r.left < vw && r.width > 0 && r.height > 0; }
  var lines = []; var seen = {}; var size = 0;
  var walk = document.createTreeWalker(document.body || document.documentElement, NodeFilter.SHOW_TEXT);
  var n;
  while ((n = walk.nextNode()) && size < 12000) {
    var t = (n.nodeValue || '').replace(/\s+/g, ' ').trim();
    if (t.length < 2 || !n.parentElement) continue;
    var tag = n.parentElement.tagName;
    if (tag === 'SCRIPT' || tag === 'STYLE' || tag === 'NOSCRIPT') continue;
    if (!inView(n.parentElement.getBoundingClientRect())) continue;
    if (seen[t]) continue;
    seen[t] = 1; lines.push(t); size += t.length;
  }
  var alts = [];
  var imgs = document.images;
  for (var i = 0; i < imgs.length && alts.length < 20; i++) {
    var a = (imgs[i].alt || '').trim();
    if (a.length > 3 && inView(imgs[i].getBoundingClientRect())) alts.push(a);
  }
  return JSON.stringify({url: location.href, title: document.title, lines: lines, alts: alts});
})()''';

/// One screen as [visibleTextScript] read it.
class ScreenText {
  const ScreenText({required this.url, required this.title, required this.lines, this.alts = const []});
  final String url, title;
  final List<String> lines;

  /// Picture descriptions in view.
  final List<String> alts;

  /// Most lines and picture descriptions kept from one screen, and the
  /// most characters of text in all, whatever the page's script sends.
  static const maxLines = 400, maxAlts = 40, maxChars = 20000;

  /// From what the page's script said, which the page controls: the
  /// address only when http(s), and everything capped.
  static ScreenText? decode(Object? raw) {
    final v = _json(raw);
    if (v is! Map) return null;
    var room = maxChars;
    List<String> list(Object? x, int most) {
      final out = <String>[];
      for (final e in (x is List ? x : const []).take(most)) {
        if (e is! String || room <= 0) continue;
        final line = capText(e, room > 1000 ? 1000 : room);
        room -= line.length;
        out.add(line);
      }
      return out;
    }

    return ScreenText(
      url: safeWebUrl(v['url']),
      title: v['title'] is String ? capText((v['title'] as String).trim(), maxLabel) : '',
      lines: list(v['lines'], maxLines),
      alts: list(v['alts'], maxAlts),
    );
  }
}

/// Tells when the person has scrolled to a new screen and stopped there:
/// the page has moved since the last capture, by at least a third of a
/// screen, and has stayed put since the last look. Fed one reading per
/// look (every second or so).
class ScrollWatcher {
  ScrollWatcher({this.minMove = 250});
  final int minMove;
  ({String url, int y})? _last;
  ({String url, int y})? _captured;

  /// Whether to capture now, given where the page is.
  bool settled(String url, int y) {
    final last = _last;
    _last = (url: url, y: y);
    if (last == null || last.url != url || last.y != y) return false;
    final c = _captured;
    if (c != null && c.url == url && (c.y - y).abs() < minMove) return false;
    _captured = (url: url, y: y);
    return true;
  }
}

/// Keeps what is new on each screen, once: lines already kept this session
/// are dropped, a screen with little new text is skipped, and no more than
/// [cap] screens are kept.
class ResearchCapturer {
  ResearchCapturer({this.cap = researchCapCap, this.minNew = 60});
  final int cap;

  /// Fewer new characters than this and the screen is skipped.
  final int minNew;
  final _seen = <String>{};
  var _kept = 0;

  int get kept => _kept;
  bool get full => _kept >= cap;

  /// The new text on [screen], or null when there is nothing new enough or
  /// the cap is reached.
  String? offer(ScreenText screen) {
    if (full) return null;
    final fresh = <String>[];
    for (final l in [...screen.lines, for (final a in screen.alts) 'Picture: $a']) {
      final key = l.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
      if (key.isEmpty || _seen.contains(key)) continue;
      fresh.add(l);
    }
    if (fresh.fold<int>(0, (n, l) => n + l.length) < minNew) return null;
    for (final l in fresh) {
      _seen.add(l.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim());
    }
    _kept++;
    return fresh.join('\n');
  }
}

/// The employer a screen is about, when it is clear: one of [known]
/// (applications' and watched employers' names) in the page title, or else
/// in the first lines.
String guessEmployer(ScreenText screen, List<String> known) {
  String plain(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
  final names = known.where((k) => k.trim().length > 2).toList()
    ..sort((a, b) => b.length.compareTo(a.length));
  for (final where in [screen.title, screen.lines.take(15).join(' ')]) {
    final w = ' ${plain(where)} ';
    for (final k in names) {
      if (w.contains(' ${plain(k)} ')) return k.trim();
    }
  }
  return '';
}
