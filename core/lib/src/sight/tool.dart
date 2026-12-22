/// Running another program for a picture, and stopping it for certain.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show AppExitResponse;

import 'package:flutter/widgets.dart' show WidgetsBinding, WidgetsBindingObserver;

import 'picture.dart';

typedef SightStart = Future<Process> Function(String program, List<String> arguments);

/// The same in a folder of its own.
typedef SightStartIn = Future<Process> Function(String program, List<String> arguments, String folder);

/// Ends a program and everything it started.
typedef SightKill = Future<void> Function(Process process);

/// The user stopped it, or closed what was waiting for it.
class SightStoppedException extends SightException {
  SightStoppedException() : super('Stopped.');
}

/// Lets a reading or a question under way be stopped: programs and requests
/// begun inside [run] end when [stop] is called.
class SightStop {
  final _done = Completer<void>();
  final _listeners = <void Function()>[];
  bool get stopped => _done.isCompleted;

  /// Whoever waits on this is held until the stop, which may be the life of a
  /// screen. For a single piece of work use [addListener].
  Future<void> get whenStopped => _done.future;

  /// How many pieces of work would be told now.
  int get listeners => _listeners.length;

  /// Calls [tell] on [stop], or at once when that has already been.
  void addListener(void Function() tell) => stopped ? tell() : _listeners.add(tell);
  void removeListener(void Function() tell) => _listeners.remove(tell);

  void stop() {
    if (stopped) return;
    _done.complete();
    final told = [..._listeners];
    _listeners.clear();
    for (final tell in told) {
      tell();
    }
  }

  Future<T> run<T>(Future<T> Function() action) => runZoned(action, zoneValues: {SightStop: this});

  /// The one this code runs inside, if any.
  static SightStop? get current => Zone.current[SightStop] as SightStop?;
}

/// Starts [program], on Linux at the head of a process group of its own, so
/// that [killSightTool] can end what it starts as well.
Future<Process> startSightTool(
  String program,
  List<String> arguments, {
  String? folder,
  bool runInShell = false,
}) {
  final (exe, args) = Platform.isLinux
      ? sightOwnGroup(program, arguments, exists: (path) => File(path).existsSync())
      : (program, arguments);
  return Process.start(exe, args, workingDirectory: folder, runInShell: runInShell);
}

/// [startSightTool] for a program of the user's own, which on Windows may be
/// a script that only the shell can start.
Future<Process> startSightToolIn(String program, List<String> arguments, String folder) => startSightTool(
  program,
  arguments,
  folder: folder,
  runInShell: Platform.isWindows && !program.toLowerCase().endsWith('.exe'),
);

/// [program] run through setsid, which replaces itself with it. Left as it is
/// without setsid, or when [program] is not a file that is there: starting it
/// must then fail in the usual way.
(String, List<String>) sightOwnGroup(
  String program,
  List<String> arguments, {
  required bool Function(String path) exists,
}) {
  final setsid = const [
    '/usr/bin/setsid',
    '/bin/setsid',
    '/run/current-system/sw/bin/setsid',
  ].where(exists).firstOrNull;
  if (setsid == null || !program.startsWith('/') || !exists(program)) return (program, arguments);
  return (setsid, [program, ...arguments]);
}

/// Kills [process] and what it started, as far as the system can tell.
///
/// Windows follows the chain of parents, so a program whose own parent has
/// already ended is missed. Linux ends the process group [startSightTool]
/// made; a program that left the group is missed, and without setsid only
/// [process] itself is ended.
Future<void> killSightTool(Process process) async {
  if (Platform.isWindows) {
    try {
      // By full path, never whatever is first on PATH.
      await Process.run('${Platform.environment['SystemRoot'] ?? r'C:\Windows'}\\System32\\taskkill.exe', [
        '/PID',
        '${process.pid}',
        '/T',
        '/F',
      ]);
    } on ProcessException {
      // Then only the program itself, below.
    }
  }
  await killSightLeftovers(process);
  process.kill(ProcessSignal.sigkill);
}

/// Kills what [process] started and left behind when it ended. On Linux a
/// group keeps its number from being given out again while anything is in it.
/// Windows has no such thing: there leftovers run on, and the ended program's
/// number must not be used, as it may already be another's.
Future<void> killSightLeftovers(Process process) async {
  // kill(-1) would end everything the user runs.
  if (!Platform.isLinux || process.pid <= 1) return;
  // There is no such group, and so no harm, when setsid was not used.
  DynamicLibrary.process().lookupFunction<Int32 Function(Int32, Int32), int Function(int, int)>('kill')(
    -process.pid,
    9,
  );
}

/// Deletes [folder], trying again for a while: Windows refuses as long as a
/// program that was just ended still holds it.
Future<void> removeSightFolder(Directory folder) async {
  for (var i = 0; i < 20; i++) {
    try {
      await folder.delete(recursive: true);
      return;
    } on FileSystemException {
      if (!folder.existsSync()) return;
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
  }
}

final _ours = RegExp('^brahma-(sight|help)-');

/// Deletes the empty `brahma-sight-…` and `brahma-help-…` folders that an app
/// which was cut off left in the computer's temporary folder ([inside]). One
/// with anything in it stays, and so does one young enough to be in use by
/// another app. Links are left alone.
Future<void> clearOldSightFolders({Directory? inside, DateTime? now}) async {
  final old = (now ?? DateTime.now()).subtract(const Duration(hours: 1));
  try {
    await for (final entry in (inside ?? Directory.systemTemp).list(followLinks: false)) {
      final name = entry.path.split(Platform.pathSeparator).last;
      if (entry is! Directory || !_ours.hasMatch(name)) continue;
      try {
        // Not recursive: the system itself then refuses one that is not empty.
        if ((await entry.stat()).modified.isBefore(old)) await entry.delete();
      } on FileSystemException {
        // Not empty, in use, or gone already.
      }
    }
  } on FileSystemException {
    // Not worth a word to the user.
  }
}

/// Clears them once, which is enough for as long as the app runs.
Future<void> clearOldSightFoldersOnce() => _cleared ??= clearOldSightFolders();
Future<void>? _cleared;

/// Does [work] in the folder [make] gives, and deletes that afterwards, whether
/// or not it worked. The answer waits for that only with [waitForRemoval];
/// [stopSightTools] always does.
Future<T> inSightFolder<T>(
  Future<Directory> Function() make,
  Future<T> Function(Directory folder) work, {
  bool waitForRemoval = false,
}) async {
  final use = Object();
  _folders.add(use);
  Directory? folder;
  try {
    return await work(folder = await make());
  } finally {
    // Never fails, so that what went wrong above is what the user hears.
    final removed = (folder == null ? Future<void>.value() : removeSightFolder(folder)).whenComplete(
      () => _folders.remove(use),
    );
    waitForRemoval ? await removed : removed.ignore();
  }
}

/// The folders in use, until they are deleted.
final _folders = <Object>{};

/// A program being started or running.
class _Run {
  bool _asked = false;
  void Function()? _stop;

  /// Ends it now, or as soon as it has started.
  void stop() {
    _asked = true;
    _stop?.call();
  }

  void started(void Function() stop) {
    _stop = stop;
    if (_asked) stop();
  }
}

final _running = <_Run>{};

/// Ends every program [runSightTool] is starting or running, and completes
/// when they and their folders are gone, or after [limit]. It never fails, and
/// programs can be run again afterwards. It is called when the app is asked to
/// close; an app that ends itself in another way calls it first.
Future<void> stopSightTools({Duration limit = const Duration(seconds: 8)}) async {
  final since = Stopwatch()..start();
  // Again and again: one that ends may be followed by the next.
  while ((_running.isNotEmpty || _folders.isNotEmpty) && since.elapsed < limit) {
    for (final run in [..._running]) {
      try {
        run.stop();
      } on Object {
        // The others are still to be ended.
      }
    }
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

class _ExitWatch with WidgetsBindingObserver {
  static bool _on = false;

  static void start() {
    if (_on) return;
    try {
      WidgetsBinding.instance.addObserver(_ExitWatch());
      _on = true;
    } on Object {
      // No app is running around this, so none can be closed.
    }
  }

  @override
  Future<AppExitResponse> didRequestAppExit() async {
    await stopSightTools();
    return AppExitResponse.exit;
  }
}

/// Runs [program] with [input] on its stdin and gives back what it printed.
/// [timeout] holds until the output has been read to its end, and the wait is
/// over then even if something still holds the output open. After a timeout or
/// a stop it returns once the program has gone, or after a few seconds more.
Future<({int code, Uint8List out, String err})> runSightTool(
  String program,
  List<String> arguments, {
  List<int>? input,
  Duration timeout = const Duration(minutes: 2),
  SightStart start = startSightTool,
  SightKill kill = killSightTool,
  SightKill killLeftovers = killSightLeftovers,
  String tooLong = 'Reading the picture took too long and was stopped.',
}) async {
  if (SightStop.current?.stopped ?? false) throw SightStoppedException();
  _ExitWatch.start();
  final run = _Run();
  _running.add(run);
  try {
    return await _runSightTool(
      run,
      () => start(program, arguments),
      input: input,
      timeout: timeout,
      kill: kill,
      killLeftovers: killLeftovers,
      tooLong: tooLong,
    );
  } finally {
    _running.remove(run);
  }
}

Future<({int code, Uint8List out, String err})> _runSightTool(
  _Run run,
  Future<Process> Function() start, {
  required List<int>? input,
  required Duration timeout,
  required SightKill kill,
  required SightKill killLeftovers,
  required String tooLong,
}) async {
  final stop = SightStop.current;
  final p = await start();
  final result = Completer<({int code, Uint8List out, String err})>();
  var exited = false;
  Future<void>? gone;

  void end(SightException why) {
    if (result.isCompleted) return;
    result.completeError(why);
    // Once it has exited, its number may already be another program's.
    gone = (exited ? killLeftovers(p) : kill(p)).then((_) => p.exitCode);
  }

  void stopped() => end(SightStoppedException());

  Future<void> work() async {
    final out = p.stdout.fold(BytesBuilder(copy: false), (b, d) => b..add(d));
    final err = p.stderr.transform(const Utf8Decoder(allowMalformed: true)).join();
    // Early errors on these must not go unhandled while the input is written.
    out.ignore();
    err.ignore();
    final code = p.exitCode.then((c) {
      exited = true;
      return c;
    });
    try {
      if (input != null) p.stdin.add(input);
      await p.stdin.close();
    } on Object {
      // It stopped before reading everything; its exit code says why.
    }
    final r = (code: await code, out: (await out).takeBytes(), err: await err);
    if (!result.isCompleted) result.complete(r);
  }

  final timer = Timer(timeout, () => end(SightException(tooLong)));
  stop?.addListener(stopped);
  run.started(stopped);
  work().catchError((Object _) => end(SightException('The program that reads it failed.'))).ignore();
  try {
    return await result.future;
  } finally {
    timer.cancel();
    stop?.removeListener(stopped);
    try {
      await gone?.timeout(const Duration(seconds: 5));
    } on Object {
      // It will not go. What went wrong before is what to tell.
    }
  }
}
