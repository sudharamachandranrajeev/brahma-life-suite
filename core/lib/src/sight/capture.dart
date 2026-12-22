/// Taking a picture of one window or an area of the screen that the caller
/// names. This app keeps pictures in memory and writes none to disk. On Linux
/// the desktop's screenshot tool takes them, and GNOME's may write a temporary
/// file of its own.
library;

import 'dart:async';
import 'dart:io';

import 'capture_linux.dart';
import 'capture_windows.dart';
import 'picture.dart';

/// What to look at: a [SightWindow] or a [SightScreenArea].
sealed class SightTarget {
  const SightTarget();

  /// How to name it to the user.
  String get label;
}

/// An open window, as [ScreenCapture.windows] listed it.
class SightWindow extends SightTarget {
  const SightWindow({required this.id, required this.title, this.processId = 0, this.part});
  final int id;
  final String title;

  /// Whose window it was when listed. The system reuses window numbers, so a
  /// window of another program is never taken for it.
  final int processId;

  /// Only this part of the window, in its own pixels; null for all of it.
  final SightArea? part;

  /// Whether this is one of this app's own windows, which are never listed or
  /// watched: showing what was read would change what is read next.
  bool get isOwn => processId == pid;

  SightWindow only(SightArea part) => SightWindow(id: id, title: title, processId: processId, part: part);

  @override
  String get label => title;
}

/// Hold a capture to a time, and refuse the next while one that ran over it
/// is still stuck: its thread cannot be stopped, and more would pile up.
class SightCaptureLimit {
  SightCaptureLimit(this.limit);
  final Duration limit;
  int _stuck = 0;

  Future<T> run<T>(Future<T> Function() capture) async {
    if (_stuck > 0) {
      throw SightException(
        'An earlier look at a window is still stuck. Close the window that does not answer.',
      );
    }
    final work = capture();
    return work.timeout(
      limit,
      onTimeout: () {
        _stuck++;
        work.whenComplete(() => _stuck--).ignore();
        throw SightException('The window took too long to show itself.');
      },
    );
  }
}

/// Gives back [frame] unless it is all black: Windows and some desktops hand
/// that over for windows that forbid pictures of themselves.
SightFrame refuseBlackSight(SightFrame frame) => frame.isBlack
    ? throw SightException(
        'Only black came back. The window may be protected (films and banking often are), or have nothing '
        'to show yet.',
      )
    : frame;

/// An area of the screen in real pixels, or all screens when [area] is null.
/// It takes in this app's own windows when they stand there.
class SightScreenArea extends SightTarget {
  const SightScreenArea([this.area]);
  final SightArea? area;

  @override
  String get label => area == null ? 'the whole screen' : 'part of the screen';
}

/// The window is closed; looking again is no use.
class SightGoneException extends SightException {
  SightGoneException() : super('That window has closed.');
}

abstract interface class ScreenCapture {
  /// Why this device cannot do it and what to do instead, or null when it can.
  String? get unsupported;

  /// Whether single windows can be listed; otherwise only the screen.
  bool get listsWindows;

  /// The windows open now, front to back where the system says, without this
  /// app's own.
  Future<List<SightWindow>> windows();

  Future<SightFrame> capture(SightTarget target);
}

/// This device's screen capture; one that explains itself where there is none.
ScreenCapture platformScreenCapture() {
  if (Platform.isWindows) return WindowsScreenCapture();
  if (Platform.isLinux) return LinuxScreenCapture();
  return NoScreenCapture(
    Platform.isAndroid
        ? 'Reading the screen does not work on Android yet. Take a screenshot and choose it as a picture.'
        : 'Reading the screen does not work on this device. Choose a picture instead.',
  );
}

class NoScreenCapture implements ScreenCapture {
  const NoScreenCapture(this.unsupported);
  @override
  final String unsupported;
  @override
  bool get listsWindows => false;
  @override
  Future<List<SightWindow>> windows() async => const [];
  @override
  Future<SightFrame> capture(SightTarget target) => throw SightUnavailableException(unsupported);
}
