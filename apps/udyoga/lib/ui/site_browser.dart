import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:desktop_webview_window/desktop_webview_window.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_windows/webview_windows.dart' as win;

import '../domain/assist_fill.dart';
import '../domain/form_fill.dart';
import '../domain/ocr.dart';
import '../domain/page_reader.dart';

/// What a page inside Udyoga is doing, as the web view itself reports it:
/// for the address bar, the loading bar and back and forward.
@immutable
class SiteState {
  const SiteState({
    this.url = '',
    this.title = '',
    this.loading = false,
    this.canGoBack = false,
    this.canGoForward = false,
    this.secure,
  });

  /// '' until the web view reports where it is.
  final String url, title;
  final bool loading, canGoBack, canGoForward;

  /// Whether the web view says the connection is secure (a valid
  /// certificate, nothing loaded over plain http); null when it has not
  /// said.
  final bool? secure;

  /// [resetSecure] sets [secure] to the given value even when it is null:
  /// a new address or a new load forgets the old page's security state.
  SiteState copyWith({
    String? url,
    String? title,
    bool? loading,
    bool? canGoBack,
    bool? canGoForward,
    bool? secure,
    bool resetSecure = false,
  }) => SiteState(
    url: url ?? this.url,
    title: title ?? this.title,
    loading: loading ?? this.loading,
    canGoBack: canGoBack ?? this.canGoBack,
    canGoForward: canGoForward ?? this.canGoForward,
    secure: resetSecure ? secure : secure ?? this.secure,
  );
}

/// WebView2's security report (DevTools "Security.securityStateChanged",
/// as JSON): true for "secure", false for any other state it names, null
/// when it cannot be read.
bool? securityFrom(Object? json) {
  try {
    final v = json is String ? jsonDecode(json) : json;
    final state = v is Map ? v['securityState'] : null;
    return state is String ? state == 'secure' : null;
  } on FormatException {
    return null;
  }
}

/// Run in every page before the page's own scripts (Windows): a link or
/// script that would open a new window opens its http or https address in
/// this tab instead, as a click in the same tab would. Other addresses
/// (javascript:, data:, file:, app links) stay refused, as new windows are.
/// Udyoga reads nothing back from it.
const sameTabScript = r'''
(function () {
  function web(raw) {
    try {
      var u = new URL(String(raw), document.baseURI);
      return u.protocol === 'http:' || u.protocol === 'https:' ? u.href : '';
    } catch (e) {
      return '';
    }
  }
  function go(u) {
    try { window.top.location.href = u; } catch (e) { window.location.href = u; }
  }
  function newWindow(a, e) {
    var t = (a.getAttribute('target') || '').toLowerCase();
    return (t !== '' && t !== '_self' && t !== '_parent' && t !== '_top') ||
      e.ctrlKey || e.shiftKey || e.metaKey || e.button === 1;
  }
  function onClick(e) {
    if (e.button !== (e.type === 'auxclick' ? 1 : 0)) return;
    if (e.defaultPrevented || !e.target || !e.target.closest) return;
    var a = e.target.closest('a[href], area[href]');
    if (!a || !newWindow(a, e)) return;
    e.preventDefault();
    var u = web(a.href);
    if (u) go(u);
  }
  window.addEventListener('click', onClick);
  window.addEventListener('auxclick', onClick);
  window.addEventListener('submit', function (e) {
    var f = e.target;
    if (f && f.target && !/^_(self|parent|top)$/i.test(f.target)) f.target = '_self';
  }, true);
  // A blank window that a page fills in later (window.open() and then
  // w.location = address) opens that address in this tab.
  function blankWindow() {
    function to(raw) { var u = web(raw); if (u) go(u); }
    var loc = { assign: to, replace: to, reload: function () {}, toString: function () { return 'about:blank'; } };
    Object.defineProperty(loc, 'href', { get: function () { return 'about:blank'; }, set: to });
    var w = {
      closed: false, opener: null,
      focus: function () {}, blur: function () {}, postMessage: function () {},
      close: function () { w.closed = true; },
      document: { open: function () {}, write: function () {}, writeln: function () {}, close: function () {} }
    };
    Object.defineProperty(w, 'location', { get: function () { return loc; }, set: to });
    return w;
  }
  window.open = function (raw) {
    var u = raw === undefined || raw === null || raw === '' ? '' : web(raw);
    if (u) go(u);
    return blankWindow();
  };
})();
''';

/// Run in every page before the page's own scripts (Windows): a drop-down's
/// list of choices opens as a window of its own, which the web view inside
/// Udyoga cannot show, so a click on a drop-down shows its choices in the
/// page instead, under the box. Picking one sets it as a click in the list
/// would (with "input" and "change"); Escape or a click elsewhere closes it.
/// The arrow keys still change a focused drop-down as usual.
const selectListScript = r'''
(function () {
  var host = null, list = null, sel = null;
  function close() {
    if (host) host.remove();
    host = null; list = null; sel = null;
  }
  function pick(s, i) {
    close();
    if (s.selectedIndex !== i) {
      s.selectedIndex = i;
      s.dispatchEvent(new Event('input', {bubbles: true}));
      s.dispatchEvent(new Event('change', {bubbles: true}));
    }
    s.focus();
  }
  function open(s) {
    close();
    sel = s;
    var r = s.getBoundingClientRect();
    host = document.createElement('div');
    host.style.cssText = 'position:fixed;left:0;top:0;width:0;height:0;z-index:2147483647';
    var root = host.attachShadow({mode: 'open'});
    var style = document.createElement('style');
    style.textContent =
      '.l{position:fixed;box-sizing:border-box;overflow:auto;background:#fff;color:#111;' +
      'border:1px solid #767676;box-shadow:0 4px 16px rgba(0,0,0,.25);font:15px/1.4 system-ui,sans-serif;padding:4px 0}' +
      '.o{padding:6px 12px;cursor:pointer;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}' +
      '.o:hover{background:#e8f0fe}.o.s{background:#1a73e8;color:#fff}' +
      '.o.d{color:#999;cursor:default;background:none}.g{padding:6px 8px 2px;font-weight:600;color:#555}';
    root.appendChild(style);
    list = document.createElement('div');
    list.className = 'l';
    list.setAttribute('role', 'listbox');
    var group = null;
    for (var i = 0; i < s.options.length; i++) {
      var o = s.options[i];
      if (o.hidden) continue;
      var g = o.parentElement && o.parentElement.tagName === 'OPTGROUP' ? o.parentElement : null;
      if (g && g !== group) {
        var h = document.createElement('div');
        h.className = 'g';
        h.textContent = g.label || '';
        list.appendChild(h);
      }
      group = g;
      var d = document.createElement('div');
      var off = o.disabled || (g && g.disabled);
      d.className = 'o' + (i === s.selectedIndex ? ' s' : '') + (off ? ' d' : '');
      d.setAttribute('role', 'option');
      d.textContent = o.text || ' ';
      if (!off) {
        (function (n) {
          d.addEventListener('mousedown', function (e) { e.preventDefault(); e.stopPropagation(); pick(s, n); });
        })(i);
      }
      list.appendChild(d);
    }
    root.appendChild(list);
    document.documentElement.appendChild(host);
    var below = window.innerHeight - r.bottom - 8, above = r.top - 8;
    var down = below >= 200 || below >= above;
    var room = Math.max(120, down ? below : above);
    list.style.left = Math.max(0, r.left) + 'px';
    list.style.minWidth = r.width + 'px';
    list.style.maxWidth = Math.max(r.width, window.innerWidth - Math.max(0, r.left) - 8) + 'px';
    list.style.maxHeight = Math.min(room, 360) + 'px';
    if (down) {
      list.style.top = r.bottom + 'px';
    } else {
      list.style.bottom = (window.innerHeight - r.top) + 'px';
    }
    var cur = list.querySelector('.s');
    if (cur) cur.scrollIntoView({block: 'nearest'});
  }
  document.addEventListener('mousedown', function (e) {
    if (host && e.composedPath().indexOf(host) >= 0) return;
    var s = e.button === 0 && e.target && e.target.closest ? e.target.closest('select') : null;
    if (!s || s.multiple || s.size > 1 || s.disabled) { close(); return; }
    e.preventDefault();
    if (sel === s) { close(); s.focus(); return; }
    s.focus();
    open(s);
  }, true);
  document.addEventListener('keydown', function (e) { if (host && e.key === 'Escape') { close(); } }, true);
  window.addEventListener('scroll', function (e) {
    if (host && e.composedPath().indexOf(host) < 0) close();
  }, true);
  window.addEventListener('resize', function () { if (sel) open(sel); });
})();
''';

/// How far one wheel step scrolls a page inside Udyoga, against Flutter's
/// scroll delta (60 a notch): about 100 pixels, as in a browser.
const wheelPixels = 5 / 3;

/// Scrolls the page by [by] (pixels) at [at] (the pointer, in the page's
/// pixels): the innermost box under the pointer that can still scroll that
/// way (a list or panel), through open shadow roots and same-site frames,
/// else the page itself. Udyoga reads nothing back from it.
String wheelScrollScript(Offset at, Offset by) {
  String n(double v) => v.isFinite ? v.toStringAsFixed(1) : '0';
  return '''(function (x, y, dx, dy) {
  function can(el, dx, dy) {
    var s = getComputedStyle(el);
    var oy = /(auto|scroll|overlay)/.test(s.overflowY), ox = /(auto|scroll|overlay)/.test(s.overflowX);
    var v = dy !== 0 && oy && el.scrollHeight > el.clientHeight + 1 &&
      (dy > 0 ? el.scrollTop + el.clientHeight < el.scrollHeight - 1 : el.scrollTop > 0);
    var h = dx !== 0 && ox && el.scrollWidth > el.clientWidth + 1 &&
      (dx > 0 ? el.scrollLeft + el.clientWidth < el.scrollWidth - 1 : el.scrollLeft > 0);
    return v || h;
  }
  var doc = document, win = window;
  for (var depth = 0; depth < 5; depth++) {
    var el = doc.elementFromPoint(x, y);
    while (el && el.shadowRoot && el.shadowRoot.elementFromPoint) {
      var inner = el.shadowRoot.elementFromPoint(x, y);
      if (!inner || inner === el) break;
      el = inner;
    }
    if (el && el.tagName === 'IFRAME') {
      var fd = null;
      try { fd = el.contentDocument; } catch (e) {}
      if (fd) {
        var r = el.getBoundingClientRect();
        x -= r.left + el.clientLeft; y -= r.top + el.clientTop;
        doc = fd; win = el.contentWindow;
        continue;
      }
    }
    for (var p = el; p && p.nodeType === 1; p = p.parentElement || (p.getRootNode && p.getRootNode().host)) {
      if (p === doc.documentElement || p === doc.body) break;
      if (can(p, dx, dy)) { p.scrollBy(dx, dy); return; }
    }
    win.scrollBy(dx, dy);
    return;
  }
})(${n(at.dx)}, ${n(at.dy)}, ${n(by.dx)}, ${n(by.dy)})''';
}

/// An employer's or job board's site opened inside Udyoga, so the candidate
/// applies there (signing in and pressing submit themselves) while Udyoga
/// keeps the answers beside it and can keep a copy of the page.
abstract class SiteBrowser {
  /// Opens [url]. Returns the page to show inside Udyoga (Windows and
  /// Android), or null when it opens in its own window (Linux).
  Future<Widget?> open(String url, {required String title});

  /// The address and the readable text of the page now showing, or null
  /// when nothing is open.
  Future<({String url, String title, String text})?> page();

  /// The page read in full for the page reader (text, JSON-LD, HTML), or
  /// null when nothing is open.
  Future<PageSnapshot?> snapshot();

  /// The page's largest canvas as a PNG, or null when there is none or the
  /// page does not allow it to be read.
  Future<Uint8List?> canvasImage();

  /// Puts [text] into the text box at [selector] and nothing more. It runs
  /// [fillScript], which presses nothing.
  Future<Object?> fillTextBox(String selector, String text);

  /// Puts each value into its box ("Fill from my answers") and nothing
  /// more, and only while the page is still on [origin]. It runs
  /// [fillFormScript], which presses nothing. With [fillTextBox], the only
  /// ways Udyoga changes a page.
  Future<Object?> fillBoxes(List<({String selector, String value})> items, {required String origin});

  /// The address the web view itself says it is on (not the page's own
  /// script, which a page can fake), or null when it cannot say.
  Future<String?> currentUrl();

  /// Runs one of Udyoga's read-only scripts ([listFieldsScript],
  /// [scrollProbeScript], [visibleTextScript]) and returns its reply.
  Future<Object?> read(String script);

  /// Brings this page to the front: its own window on Linux. Nothing to do
  /// where the page is inside Udyoga.
  Future<void> focus();

  /// Pauses a page that is out of sight (a tab behind another) so it stops
  /// drawing and running, and brings it back. Nothing to do where the
  /// system already does this (Android) or pages have windows (Linux).
  Future<void> suspend();
  Future<void> resume();

  /// The page's address, title, loading and history as the web view
  /// reports them, for Udyoga's own address bar; null when the page is in
  /// a window of its own, which has its own buttons.
  ValueListenable<SiteState>? get state;

  /// Back, forward and reload, as in any browser. They only move between
  /// pages the person has visited; nothing on the page is pressed.
  Future<void> back();
  Future<void> forward();
  Future<void> reload();

  /// Called when the person closes the page's own window (computers).
  void Function()? onClosed;

  /// Closes the page and frees its memory.
  Future<void> close();
}

/// [canvasImageScript]'s reply as bytes.
Uint8List? _decodeImage(Object? raw) {
  var v = raw;
  if (v is String && v.startsWith('"')) {
    try {
      v = jsonDecode(v);
    } on FormatException {
      return null;
    }
  }
  return v is String ? dataUrlBytes(v) : null;
}

/// A new browser for each site page, or null on devices without one (the
/// site then opens in the system browser).
final siteBrowserProvider = Provider<SiteBrowser? Function()>((ref) => platformSiteBrowser);

SiteBrowser? platformSiteBrowser() {
  if (Platform.isAndroid) return _AndroidSiteBrowser();
  if (Platform.isWindows) return _WindowsSiteBrowser();
  if (Platform.isLinux) return _DesktopSiteBrowser();
  return null;
}

/// Reads the page as text (what a person would select and copy).
const _readPage =
    "JSON.stringify({url: location.href, title: document.title, text: document.body ? document.body.innerText : ''})";

/// [page] with its address checked against the web view's own [native]
/// one (see [trustedPageUrl]).
({String url, String title, String text})? _trusted(
  ({String url, String title, String text})? page,
  String? native,
) => page == null ? null : (url: trustedPageUrl(native, page.url), title: page.title, text: page.text);

/// [s] with the web view's own address in place of the page's (see
/// [trustedPageUrl]).
PageSnapshot? _trustedSnapshot(PageSnapshot? s, String? native) => s == null
    ? null
    : PageSnapshot(
        url: trustedPageUrl(native, s.url),
        title: s.title,
        text: s.text,
        ld: s.ld,
        html: s.html,
        canvases: s.canvases,
        pdf: s.pdf,
      );

({String url, String title, String text})? _decodePage(Object? raw) {
  var v = raw;
  // Platforms return the JSON string either as is or quoted once more.
  for (var i = 0; i < 2 && v is String; i++) {
    try {
      v = jsonDecode(v);
    } on FormatException {
      return null;
    }
  }
  if (v is! Map) return null;
  String s(Object? x) => x is String ? x : '';
  return (url: s(v['url']), title: s(v['title']).trim(), text: s(v['text']).trim());
}

/// Where the desktop browser keeps sign-ins (cookies and site storage):
/// Udyoga's own data folder, apart from the system browser. Windows has
/// kept its WebView2 profile here since the pages had windows of their own,
/// so sign-ins made then still hold inside the Udyoga window. Udyoga never
/// reads passwords; the portal's own "remember me" keeps the person signed
/// in across restarts.
Future<String> browserDataFolder() async =>
    '${(await getApplicationSupportDirectory()).path}${Platform.pathSeparator}webview';

/// Linux (WebKitGTK): a separate window with back, forward and reload in
/// its title bar. Each tab is its own window.
class _DesktopSiteBrowser implements SiteBrowser {
  Webview? _view;

  @override
  void Function()? onClosed;

  @override
  ValueListenable<SiteState>? get state => null;

  @override
  Future<void> back() async => _view?.back();

  @override
  Future<void> forward() async => _view?.forward();

  @override
  Future<void> reload() async => _view?.reload();

  @override
  Future<void> suspend() async {}

  @override
  Future<void> resume() async {}

  @override
  Future<Widget?> open(String url, {required String title}) async {
    if (_view != null) {
      _url = url;
      _view!.launch(url);
      return null;
    }
    final view = await WebviewWindow.create(
      configuration: CreateConfiguration(
        title: title,
        windowWidth: 1100,
        windowHeight: 860,
        userDataFolderWindows: await browserDataFolder(),
      ),
    );
    _view = view;
    _url = url;
    // The window's own record of each page it goes to (WebView2's
    // navigation events), trusted over what a page's script says.
    view.setOnUrlRequestCallback((u) {
      _url = u;
      return true;
    });
    view.onClose.whenComplete(() {
      if (_view == null) return;
      _view = null;
      onClosed?.call();
    });
    view.launch(url);
    return null;
  }

  @override
  Future<Object?> fillBoxes(List<({String selector, String value})> items, {required String origin}) async =>
      _view?.evaluateJavaScript(fillFormScript(items, origin: origin));

  String? _url;

  @override
  Future<String?> currentUrl() async => _view == null ? null : _url;

  @override
  Future<Object?> read(String script) async => _view?.evaluateJavaScript(script);

  @override
  Future<void> focus() async => _view?.bringToForeground();

  @override
  Future<({String url, String title, String text})?> page() async {
    final view = _view;
    if (view == null) return null;
    return _trusted(_decodePage(await view.evaluateJavaScript(_readPage)), _url);
  }

  @override
  Future<PageSnapshot?> snapshot() async {
    final view = _view;
    if (view == null) return null;
    return _trustedSnapshot(PageSnapshot.decode(await view.evaluateJavaScript(readPageScript)), _url);
  }

  @override
  Future<Uint8List?> canvasImage() async {
    final view = _view;
    if (view == null) return null;
    return _decodeImage(await view.evaluateJavaScript(canvasImageScript));
  }

  @override
  Future<Object?> fillTextBox(String selector, String text) async =>
      _view?.evaluateJavaScript(fillScript(selector, text));

  @override
  Future<void> close() async {
    final v = _view;
    _view = null;
    v?.close();
  }
}

/// Windows: the site inside the Udyoga window (WebView2 drawn into a
/// Flutter texture). Every tab is a view on one WebView2 environment, whose
/// profile lives in [browserDataFolder], so a sign-in in one tab holds in
/// all and across restarts. Closing a tab frees its view.
class _WindowsSiteBrowser implements SiteBrowser {
  /// The one WebView2 environment, started with the first tab.
  static Future<void>? _environment;

  static Future<void> _startEnvironment() async {
    if (await win.WebviewController.getWebViewVersion() == null) {
      throw StateError('the Microsoft Edge WebView2 Runtime is not installed');
    }
    try {
      await win.WebviewController.initializeEnvironment(userDataPath: await browserDataFolder());
    } on PlatformException catch (e) {
      // Started already (a hot restart while developing): use it.
      if (e.code != 'environment_already_initialized') rethrow;
    }
  }

  win.WebviewController? _controller;
  Widget? _view;
  final _subscriptions = <StreamSubscription<Object?>>[];
  final _state = ValueNotifier(const SiteState());

  /// Set by [close]; an [open] still starting up stops and frees its view.
  var _closed = false;

  @override
  void Function()? onClosed;

  @override
  ValueListenable<SiteState> get state => _state;

  @override
  Future<Widget?> open(String url, {required String title}) async {
    final existing = _controller;
    if (existing != null) {
      _state.value = _state.value.copyWith(loading: true, resetSecure: true);
      await existing.loadUrl(url);
      return _closed ? null : _view;
    }
    final environment = _environment ??= _startEnvironment();
    try {
      await environment;
    } on Object {
      // Tried again with the next page.
      _environment = null;
      rethrow;
    }
    if (_closed) return null;
    final c = win.WebviewController();
    await c.initialize();
    if (_closed) {
      await c.dispose().catchError((_) {});
      return null;
    }
    _controller = c;
    _state.value = SiteState(title: title, loading: true);
    // The view's own record of where it is (WebView2's navigation events),
    // trusted over what a page's script says. Every stream the view sends
    // is listened to, so none of them keeps its events waiting in memory.
    _subscriptions.addAll([
      c.url.listen((u) => _state.value = _state.value.copyWith(url: u, resetSecure: true)),
      c.title.listen((t) => _state.value = _state.value.copyWith(title: t)),
      c.loadingState.listen(
        (s) => _state.value = s == win.LoadingState.loading
            ? _state.value.copyWith(loading: true, resetSecure: true)
            : _state.value.copyWith(loading: false),
      ),
      c.historyChanged.listen(
        (h) => _state.value = _state.value.copyWith(canGoBack: h.canGoBack, canGoForward: h.canGoForward),
      ),
      c.securityStateChanged.listen(
        (j) => _state.value = _state.value.copyWith(secure: securityFrom(j), resetSecure: true),
      ),
      c.onLoadError.listen((_) => _state.value = _state.value.copyWith(loading: false)),
      // Udyoga takes no messages from pages.
      c.webMessage.listen((_) {}, onError: (_) {}),
    ]);
    try {
      // New windows open their web addresses in this tab: [sameTabScript]
      // for links, forms and window.open, and the patched web view
      // (third_party/webview_windows) for any other new window, such as
      // one opened from a frame. Other addresses are refused.
      await c.setPopupWindowPolicy(win.WebviewPopupWindowPolicy.sameWindow);
      await c.addScriptToExecuteOnDocumentCreated(sameTabScript);
      await c.addScriptToExecuteOnDocumentCreated(selectListScript);
      if (_closed) return null;
      await c.loadUrl(url);
    } on Object {
      // Closed while it started: the view is already freed.
      if (_closed) return null;
      rethrow;
    }
    if (_closed) return null;
    // The web view drops wheel input sent to it (its page never sees a
    // wheel event), so the wheel and touchpad scroll the page by script:
    // the part under the pointer that can scroll that way, else the page.
    return _view = Listener(
      onPointerSignal: (e) {
        if (e is PointerScrollEvent) _wheel(e.localPosition, e.scrollDelta * wheelPixels);
      },
      onPointerPanZoomUpdate: (e) => _wheel(e.localPosition, -e.panDelta),
      child: win.Webview(c),
    );
  }

  Future<Object?> _run(String script) async => _controller?.executeScript(script);

  void _wheel(Offset at, Offset by) {
    if (by == Offset.zero) return;
    unawaited(_run(wheelScrollScript(at, by)).catchError((Object _) => null));
  }

  @override
  Future<Object?> fillBoxes(List<({String selector, String value})> items, {required String origin}) =>
      _run(fillFormScript(items, origin: origin));

  /// Null until the view has reported an address of its own.
  @override
  Future<String?> currentUrl() async {
    final url = _state.value.url;
    return _controller == null || url.isEmpty ? null : url;
  }

  @override
  Future<Object?> read(String script) => _run(script);

  @override
  Future<void> focus() async {}

  @override
  Future<void> back() async => _controller?.goBack();

  @override
  Future<void> forward() async => _controller?.goForward();

  @override
  Future<void> reload() async => _controller?.reload();

  @override
  Future<void> suspend() async => _controller?.suspend().catchError((_) {});

  @override
  Future<void> resume() async => _controller?.resume().catchError((_) {});

  @override
  Future<({String url, String title, String text})?> page() async {
    if (_controller == null) return null;
    return _trusted(_decodePage(await _run(_readPage)), await currentUrl());
  }

  @override
  Future<PageSnapshot?> snapshot() async {
    if (_controller == null) return null;
    return _trustedSnapshot(PageSnapshot.decode(await _run(readPageScript)), await currentUrl());
  }

  @override
  Future<Uint8List?> canvasImage() async {
    if (_controller == null) return null;
    return _decodeImage(await _run(canvasImageScript));
  }

  @override
  Future<Object?> fillTextBox(String selector, String text) => _run(fillScript(selector, text));

  @override
  Future<void> close() async {
    _closed = true;
    final c = _controller;
    _controller = null;
    _view = null;
    for (final s in _subscriptions) {
      await s.cancel();
    }
    _subscriptions.clear();
    await c?.dispose().catchError((_) {});
  }
}

/// Android: the site inside the page, with the answers a tab away. Every
/// tab is a view on the app's one Chromium engine, whose cookies and site
/// storage live in Udyoga's app storage, so sign-ins hold across restarts.
class _AndroidSiteBrowser implements SiteBrowser {
  WebViewController? _controller;
  final _state = ValueNotifier(const SiteState());

  @override
  void Function()? onClosed;

  @override
  ValueListenable<SiteState> get state => _state;

  /// Where the view is and whether it can go back or forward.
  Future<void> _settle(String? url, {required bool loading}) async {
    final c = _controller;
    if (c == null) return;
    _state.value = _state.value.copyWith(
      url: url,
      loading: loading,
      title: await c.getTitle().catchError((_) => null),
      canGoBack: await c.canGoBack().catchError((_) => false),
      canGoForward: await c.canGoForward().catchError((_) => false),
    );
  }

  @override
  Future<void> back() async => _controller?.goBack();

  @override
  Future<void> forward() async => _controller?.goForward();

  @override
  Future<void> reload() async => _controller?.reload();

  @override
  Future<void> suspend() async {}

  @override
  Future<void> resume() async {}

  @override
  Future<Object?> fillBoxes(List<({String selector, String value})> items, {required String origin}) async =>
      _controller?.runJavaScriptReturningResult(fillFormScript(items, origin: origin));

  @override
  Future<String?> currentUrl() async => _controller?.currentUrl();

  @override
  Future<Object?> read(String script) async => _controller?.runJavaScriptReturningResult(script);

  @override
  Future<void> focus() async {}

  @override
  Future<Widget?> open(String url, {required String title}) async {
    final c = _controller ??= WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (u) => _settle(u, loading: true),
          onPageFinished: (u) => _settle(u, loading: false),
          onUrlChange: (change) => _settle(change.url, loading: _state.value.loading),
        ),
      );
    _state.value = _state.value.copyWith(url: url, loading: true);
    await c.loadRequest(Uri.parse(url));
    return WebViewWidget(controller: c);
  }

  @override
  Future<({String url, String title, String text})?> page() async {
    final c = _controller;
    if (c == null) return null;
    return _trusted(_decodePage(await c.runJavaScriptReturningResult(_readPage)), await c.currentUrl());
  }

  @override
  Future<PageSnapshot?> snapshot() async {
    final c = _controller;
    if (c == null) return null;
    return _trustedSnapshot(
      PageSnapshot.decode(await c.runJavaScriptReturningResult(readPageScript)),
      await c.currentUrl(),
    );
  }

  @override
  Future<Uint8List?> canvasImage() async {
    final c = _controller;
    if (c == null) return null;
    return _decodeImage(await c.runJavaScriptReturningResult(canvasImageScript));
  }

  @override
  Future<Object?> fillTextBox(String selector, String text) async =>
      _controller?.runJavaScriptReturningResult(fillScript(selector, text));

  @override
  Future<void> close() async {
    final c = _controller;
    _controller = null;
    // An empty page first, so the site's scripts and pictures are let go.
    await c?.loadHtmlString('<html></html>').catchError((_) {});
  }
}
