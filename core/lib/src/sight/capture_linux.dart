/// Screen capture on Linux, through a screenshot tool the desktop has.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'capture.dart';
import 'picture.dart';
import 'tool.dart';

/// Uses grim (Wayland), maim (X11), Spectacle (KDE) or GNOME Screenshot,
/// whichever is there. The first two hand the picture over directly. The
/// others only write files, so theirs goes to the session's own folder in
/// memory (`XDG_RUNTIME_DIR`), is read and deleted at once. GNOME Screenshot
/// may also write a temporary file of its own, in a place it chooses.
class LinuxScreenCapture implements ScreenCapture {
  LinuxScreenCapture({
    Map<String, String>? environment,
    bool Function(String path)? exists,
    this._start = startSightTool,
    this._makeFolder = _privateFolder,
  }) : _env = environment ?? Platform.environment,
       _exists = exists ?? ((path) => File(path).existsSync());

  final Map<String, String> _env;
  final bool Function(String) _exists;
  final SightStart _start;
  final Future<Directory> Function(String runtime) _makeFolder;

  static Future<Directory> _privateFolder(String runtime) => Directory(runtime).createTemp('brahma-sight-');

  static const _limit = Duration(seconds: 20);
  static const _tooLong = 'Taking the screenshot took too long and was stopped.';

  bool get _wayland => _env['XDG_SESSION_TYPE'] == 'wayland' || (_env['WAYLAND_DISPLAY'] ?? '').isNotEmpty;
  String? get _runtime => switch (_env['XDG_RUNTIME_DIR']) {
    final String d when d.startsWith('/run/') => d,
    _ => null,
  };

  /// Only the system's own folders, never one the user's PATH names first.
  String? _find(String name) => [
    for (final d in const ['/usr/bin', '/usr/local/bin', '/run/current-system/sw/bin'])
      if (_exists('$d/$name')) '$d/$name',
  ].firstOrNull;

  ({String name, String path})? get _tool {
    for (final name in [
      if (_wayland) 'grim' else 'maim',
      if (_runtime != null) ...['spectacle', 'gnome-screenshot'],
    ]) {
      if (_find(name) case final path?) return (name: name, path: path);
    }
    return null;
  }

  @override
  String? get unsupported => _tool != null
      ? null
      : 'Reading the screen needs a screenshot tool. Install '
            '${_wayland ? 'grim, Spectacle or GNOME Screenshot' : 'maim, Spectacle or GNOME Screenshot'} with '
            'your package manager, or choose a picture instead.';

  /// Only X11 lets one program list and picture another's windows.
  @override
  bool get listsWindows => !_wayland && _tool?.name == 'maim' && _find('wmctrl') != null;

  @override
  Future<List<SightWindow>> windows() async {
    if (!listsWindows) return const [];
    final r = await runSightTool(
      _find('wmctrl')!,
      ['-l', '-p'],
      timeout: _limit,
      start: _start,
      tooLong: _tooLong,
    );
    if (r.code != 0) return const [];
    return parseSightWindows(utf8.decode(r.out, allowMalformed: true), without: pid);
  }

  @override
  Future<SightFrame> capture(SightTarget target) async {
    final tool = _tool;
    if (tool == null) throw SightUnavailableException(unsupported!);
    final area = switch (target) {
      SightWindow(:final part) => part,
      SightScreenArea(:final area) => area,
    };
    final Uint8List png;
    if (target is SightWindow) {
      if (!listsWindows) {
        throw SightUnavailableException('This desktop only lets the app read the whole screen.');
      }
      if (!(await windows()).any((w) => w.id == target.id && w.processId == target.processId)) {
        throw SightGoneException();
      }
      png = await _printed(tool.path, ['-u', '-i', '${target.id}']);
    } else {
      png = switch (tool.name) {
        'grim' => await _printed(tool.path, ['-']),
        'maim' => await _printed(tool.path, ['-u']),
        'spectacle' => await _filed(tool.path, (file) => ['-b', '-n', '-f', '-o', file]),
        _ => await _filed(tool.path, (file) => ['-f', file]),
      };
    }
    // Full size: a named area counts in real pixels.
    final frame = await decodeSightPicture(png, maxSide: 1 << 15);
    if (target is SightWindow || area == null) refuseBlackSight(frame);
    return area == null ? frame : frame.cropped(area);
  }

  Future<Uint8List> _printed(String tool, List<String> arguments) async {
    final r = await runSightTool(tool, arguments, timeout: _limit, start: _start, tooLong: _tooLong);
    if (r.code != 0 || r.out.isEmpty) throw SightException('The screenshot tool could not read the screen.');
    return r.out;
  }

  Future<Uint8List> _filed(String tool, List<String> Function(String file) arguments) =>
      inSightFolder(() => _makeFolder(_runtime!), (dir) async {
        final file = File('${dir.path}/screen.png');
        final r = await runSightTool(
          tool,
          arguments(file.path),
          timeout: _limit,
          start: _start,
          tooLong: _tooLong,
        );
        if (r.code != 0 || !file.existsSync()) {
          throw SightException('The screenshot tool could not read the screen.');
        }
        return await file.readAsBytes();
      }, waitForRemoval: true);
}

/// The windows in `wmctrl -l -p`: number, desktop, process, computer, title.
List<SightWindow> parseSightWindows(String text, {int without = -1}) {
  final windows = <SightWindow>[];
  final row = RegExp(r'^0x([0-9a-fA-F]+)\s+(-?\d+)\s+(\d+)\s+\S+\s+(\S.*)$');
  for (final line in const LineSplitter().convert(text)) {
    final m = row.firstMatch(line);
    if (m == null) continue;
    final process = int.parse(m[3]!);
    // Desktop -1 is a panel or the desktop itself.
    if (m[2] == '-1' || process == without) continue;
    windows.add(SightWindow(id: int.parse(m[1]!, radix: 16), title: m[4]!.trim(), processId: process));
  }
  return windows;
}
