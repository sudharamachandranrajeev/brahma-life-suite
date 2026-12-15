import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:desktop_webview_window/desktop_webview_window.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../domain/assist_fill.dart';
import '../domain/form_fill.dart';
import '../domain/ocr.dart';
import '../domain/page_reader.dart';

/// An employer's or job board's site opened inside Udyoga, so the candidate
/// applies there (signing in and pressing submit themselves) while Udyoga
/// keeps the answers beside it and can keep a copy of the page.
abstract class SiteBrowser {
  /// Opens [url]. Returns the page to show inside Udyoga (Android), or null
  /// when it opens in its own window (desktop).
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
  /// more. It runs [fillFormScript], which presses nothing. With
  /// [fillTextBox], the only ways Udyoga changes a page.
  Future<Object?> fillBoxes(List<({String selector, String value})> items);

  /// Runs one of Udyoga's read-only scripts ([listFieldsScript],
  /// [scrollProbeScript], [visibleTextScript]) and returns its reply.
  Future<Object?> read(String script);

  /// Brings this page to the front: its own window on a computer. Nothing
  /// to do on a phone, where the page is inside Udyoga.
  Future<void> focus();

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
  if (Platform.isLinux || Platform.isWindows) return _DesktopSiteBrowser();
  return null;
}

/// Reads the page as text (what a person would select and copy).
const _readPage =
    "JSON.stringify({url: location.href, title: document.title, text: document.body ? document.body.innerText : ''})";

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
/// Udyoga's own data folder, apart from the system browser. Udyoga never
/// reads passwords; the portal's own "remember me" keeps the person signed
/// in across restarts.
Future<String> browserDataFolder() async =>
    '${(await getApplicationSupportDirectory()).path}${Platform.pathSeparator}webview';

/// Linux (WebKitGTK) and Windows (WebView2): a separate window with back,
/// forward and reload in its title bar. Each tab is its own window; on
/// Windows every window shares one WebView2 browser process and profile
/// (the same data folder), so a sign-in in one tab holds in all.
class _DesktopSiteBrowser implements SiteBrowser {
  Webview? _view;

  @override
  void Function()? onClosed;

  @override
  Future<Widget?> open(String url, {required String title}) async {
    if (_view != null) {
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
    view.onClose.whenComplete(() {
      if (_view == null) return;
      _view = null;
      onClosed?.call();
    });
    view.launch(url);
    return null;
  }

  @override
  Future<Object?> fillBoxes(List<({String selector, String value})> items) async =>
      _view?.evaluateJavaScript(fillFormScript(items));

  @override
  Future<Object?> read(String script) async => _view?.evaluateJavaScript(script);

  @override
  Future<void> focus() async => _view?.bringToForeground();

  @override
  Future<({String url, String title, String text})?> page() async {
    final view = _view;
    if (view == null) return null;
    return _decodePage(await view.evaluateJavaScript(_readPage));
  }

  @override
  Future<PageSnapshot?> snapshot() async {
    final view = _view;
    if (view == null) return null;
    return PageSnapshot.decode(await view.evaluateJavaScript(readPageScript));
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

/// Android: the site inside the page, with the answers a tab away. Every
/// tab is a view on the app's one Chromium engine, whose cookies and site
/// storage live in Udyoga's app storage, so sign-ins hold across restarts.
class _AndroidSiteBrowser implements SiteBrowser {
  WebViewController? _controller;

  @override
  void Function()? onClosed;

  @override
  Future<Object?> fillBoxes(List<({String selector, String value})> items) async =>
      _controller?.runJavaScriptReturningResult(fillFormScript(items));

  @override
  Future<Object?> read(String script) async => _controller?.runJavaScriptReturningResult(script);

  @override
  Future<void> focus() async {}

  @override
  Future<Widget?> open(String url, {required String title}) async {
    final c = _controller ??= WebViewController()..setJavaScriptMode(JavaScriptMode.unrestricted);
    await c.loadRequest(Uri.parse(url));
    return WebViewWidget(controller: c);
  }

  @override
  Future<({String url, String title, String text})?> page() async {
    final c = _controller;
    if (c == null) return null;
    return _decodePage(await c.runJavaScriptReturningResult(_readPage));
  }

  @override
  Future<PageSnapshot?> snapshot() async {
    final c = _controller;
    if (c == null) return null;
    return PageSnapshot.decode(await c.runJavaScriptReturningResult(readPageScript));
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
