# Udyoga patch to webview_windows 0.4.0

Copied unchanged from pub.dev webview_windows 0.4.0 (BSD 3-Clause, see LICENSE),
except two changes in `windows/webview.cc`.

`Webview::SendScroll`:

- Before: mouse-wheel input was sent to point (0, 0), the top-left corner of the page.
  Pages that scroll inside panels rather than as a whole (LinkedIn job search) did not
  scroll with the mouse wheel.
- After: it is sent to the last mouse position (`last_cursor_pos_`), like a real
  mouse.

`NewWindowRequested`, policy `ShowInSameWindow`:

- Before: the web view handed itself back as the new window, which WebView2 does
  not allow, so nothing opened.
- After: the new window is refused and its http or https address opens in the same
  view; other addresses stay refused. Udyoga uses this so an Apply button that opens
  the employer's site in a new window (LinkedIn) works.

Drop this folder and the `dependency_overrides` entry in `pubspec.yaml` once an
upstream release has the same fix.
