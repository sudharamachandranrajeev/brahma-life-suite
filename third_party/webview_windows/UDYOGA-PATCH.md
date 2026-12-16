# Udyoga patch to webview_windows 0.4.0

Copied unchanged from pub.dev webview_windows 0.4.0 (BSD 3-Clause, see LICENSE),
except one change in `windows/webview.cc`, `Webview::SendScroll`:

- Before: mouse-wheel input was sent to point (0, 0), the top-left corner of the page.
  Pages that scroll inside panels rather than as a whole (LinkedIn job search) did not
  scroll with the mouse wheel.
- After: it is sent to the last mouse position (`last_cursor_pos_`), like a real
  mouse.

Drop this folder and the `dependency_overrides` entry in `pubspec.yaml` once an
upstream release has the same fix.
