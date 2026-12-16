# Udyoga patch to webview_windows 0.4.0

Copied unchanged from pub.dev webview_windows 0.4.0 (BSD 3-Clause, see LICENSE),
except two changes: one in `lib/src/webview.dart` and one in `windows/webview.cc`.

`lib/src/webview.dart`, the `Webview` widget's `Listener`:

- Before: mouse-wheel and touchpad scrolling were sent to WebView2 with
  `SendMouseInput`. In this hosting (a composition controller on a message-only
  window) WebView2 drops them: the page never gets a wheel event, at any point
  (checked with a test app on 16 Dec 2026, with and without a cursor position).
- After: they are not sent; Udyoga scrolls the page by script
  (`wheelScrollScript` in `lib/ui/site_browser.dart`), so nothing scrolls twice if
  a later WebView2 starts taking them.

`NewWindowRequested`, policy `ShowInSameWindow`:

- Before: the web view handed itself back as the new window, which WebView2 does
  not allow, so nothing opened.
- After: the new window is refused and its http or https address opens in the same
  view; other addresses stay refused. Udyoga uses this so an Apply button that opens
  the employer's site in a new window (LinkedIn) works.

Drop this folder and the `dependency_overrides` entry in `pubspec.yaml` once an
upstream release has the same fix.
