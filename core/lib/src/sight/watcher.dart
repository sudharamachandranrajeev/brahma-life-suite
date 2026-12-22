/// Watching one window or area the caller names, and telling when it changes.
library;

import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'capture.dart';
import 'picture.dart';
import 'text.dart';

/// What a [SightWatcher] tells.
sealed class SightEvent {
  const SightEvent(this.at);
  final DateTime at;
}

/// The window looks or reads differently. The first look is one too.
class SightChanged extends SightEvent {
  const SightChanged(
    super.at, {
    required this.frame,
    required this.text,
    required this.first,
    required this.textChanged,
    required this.share,
    this.added = const [],
    this.removed = const [],
  });
  final SightFrame frame;

  /// Everything it says now (empty when no reader was given).
  final SightText text;

  /// The first look, with nothing before it to compare.
  final bool first;

  /// Whether the words changed, not only the picture.
  final bool textChanged;

  /// How much of the picture changed, 0 to 1.
  final double share;

  /// Lines that are new, and lines that are gone.
  final List<String> added, removed;
}

/// A look failed; the next one comes at [retryIn].
class SightTrouble extends SightEvent {
  const SightTrouble(super.at, {required this.message, required this.failures, required this.retryIn});
  final String message;

  /// How many in a row.
  final int failures;
  final Duration retryIn;
}

/// Watching is over. [message] says why, or is null after [SightWatcher.stop].
class SightEnded extends SightEvent {
  const SightEnded(super.at, {this.message});
  final String? message;
}

/// Time, so tests need not wait for it.
class SightClock {
  const SightClock();
  DateTime now() => DateTime.now();
  Timer after(Duration wait, void Function() run) => Timer(wait, run);
}

/// Looks at [target] every [every], reads it only when the picture has really
/// changed, and tells on [events]. One look at a time: the next is timed from
/// the end of the last. This app's own windows are refused; an area of the
/// screen takes them in, so what shows the result must stand outside it.
/// For one use; make another to watch again.
class SightWatcher {
  SightWatcher(
    this.target, {
    required this.capture,
    this.reader,
    this.every = const Duration(seconds: 3),
    this.longestWait = const Duration(minutes: 5),
    this.pictureShare = 0.05,
    this.captureLimit = const Duration(seconds: 45),
    this.readLimit = const Duration(minutes: 3),
    this.clock = const SightClock(),
  });

  final SightTarget target;
  final ScreenCapture capture;

  /// Null to watch the picture only.
  final SightReader? reader;
  final Duration every;

  /// The most it backs off to after failures.
  final Duration longestWait;

  /// How much of the picture must change to tell when the words did not.
  final double pictureShare;
  final SightClock clock;

  /// How long taking and reading a picture may each last before it counts as
  /// a failure. No new look starts while one that ran over is still stuck.
  final Duration captureLimit, readLimit;

  final _events = StreamController<SightEvent>.broadcast();
  Stream<SightEvent> get events => _events.stream;

  bool _started = false, _over = false;
  bool get isWatching => _started && !_over;

  Timer? _timer;
  Future<void>? _look;
  final _stop = SightStop();
  bool _stuck = false;
  int _failures = 0;
  SightText? _text;

  /// Looks that all read as [_text]. Keeping a few means a blinking caret is
  /// read once lit and once unlit, then skipped.
  final _known = <SightSignature>[];

  /// Starts with a look at once. Listen to [events] first.
  void start() {
    if (_started) throw StateError('A SightWatcher watches once');
    _started = true;
    // Stopped before it began.
    if (_over) return;
    if (target case SightWindow(isOwn: true)) return _end('This app does not watch its own windows.');
    _next();
  }

  /// Stops at once: nothing more is told but [SightEnded], and a program that
  /// is reading is ended. Completes when a look under way has finished. Before
  /// [start] it keeps the watcher from ever looking.
  Future<void> stop() async {
    _end(null);
    await _look;
  }

  void _end(String? message) {
    if (_over) return;
    _over = true;
    _timer?.cancel();
    _stop.stop();
    _known.clear();
    _text = null;
    _events
      ..add(SightEnded(clock.now(), message: message))
      ..close();
  }

  void _next() {
    _look = _lookOnce().whenComplete(() => _look = null);
  }

  Future<void> _lookOnce() async {
    var wait = every;
    try {
      if (_stuck) throw SightException('The last look has still not finished.');
      await _compare(
        await _within(
          captureLimit,
          () => capture.capture(target),
          'The window took too long to show itself.',
        ),
      );
      _failures = 0;
    } on SightGoneException catch (e) {
      return _end(e.message);
    } on SightUnavailableException catch (e) {
      return _end(e.message);
    } on SightConsentNeededException catch (e) {
      return _end(e.message);
    } catch (e) {
      if (_over) return;
      _failures++;
      final times = math.pow(2, math.min(_failures, 20)).toInt();
      final longest = longestWait > every ? longestWait : every;
      wait = every * times < longest ? every * times : longest;
      _events.add(
        SightTrouble(
          clock.now(),
          message: e is SightException ? e.message : 'The window could not be read.',
          failures: _failures,
          retryIn: wait,
        ),
      );
    }
    if (!_over) _timer = clock.after(wait, _next);
  }

  /// Runs [action] for at most [limit], and remembers it when it is stuck.
  Future<T> _within<T>(Duration limit, Future<T> Function() action, String tooLong) {
    final result = Completer<T>();
    var late = false;
    final timer = clock.after(limit, () {
      if (result.isCompleted) return;
      late = _stuck = true;
      result.completeError(SightException(tooLong));
    });
    _stop
        .run(() async => action())
        .then(
          (value) {
            if (!result.isCompleted) result.complete(value);
          },
          onError: (Object e, StackTrace s) {
            if (!result.isCompleted) result.completeError(e, s);
          },
        )
        .whenComplete(() {
          timer.cancel();
          if (late) _stuck = false;
        });
    return result.future;
  }

  Future<void> _compare(SightFrame frame) async {
    if (_over) return;
    final signature = SightSignature.of(frame);
    if (_known.any((k) => k.shareChanged(signature) == 0)) return;
    final text = switch (reader) {
      null => SightText.empty,
      final r => await _within(readLimit, () => r.read(frame), 'Reading the window took too long.'),
    };
    if (_over) return;

    final before = _text;
    final first = before == null;
    final share = _known.isEmpty ? 1.0 : _known.map((k) => k.shareChanged(signature)).reduce(math.min);
    final (:added, :removed) = sightTextDiff(before ?? SightText.empty, text);
    final textChanged = added.isNotEmpty || removed.isNotEmpty;
    if (!first && !textChanged && share < pictureShare) {
      _known.add(signature);
      if (_known.length > 4) _known.removeAt(0);
      return;
    }
    _known
      ..clear()
      ..add(signature);
    _text = text;
    _events.add(
      SightChanged(
        clock.now(),
        frame: frame,
        text: text,
        first: first,
        textChanged: textChanged,
        share: share,
        added: added,
        removed: removed,
      ),
    );
  }
}

/// The lines only in [after] and only in [before], ignoring spacing.
({List<String> added, List<String> removed}) sightTextDiff(SightText before, SightText after) {
  List<String> lines(SightText t) => [
    for (final l in t.lines)
      if (l.text.replaceAll(RegExp(r'\s+'), ' ').trim() case final s when s.isNotEmpty) s,
  ];
  final gone = lines(before);
  final added = [
    for (final l in lines(after))
      if (!gone.remove(l)) l,
  ];
  return (added: added, removed: gone);
}

/// A small gray copy of a picture, to tell cheaply whether another looks the
/// same.
class SightSignature {
  SightSignature._(this.width, this.height, this.columns, this.rows, this._gray);

  /// Every [_step]th pixel both ways, so at most about 500,000 are kept.
  factory SightSignature.of(SightFrame frame) {
    final step = math.max(1, math.sqrt(frame.width * frame.height / 500000).ceil());
    final columns = (frame.width + step - 1) ~/ step, rows = (frame.height + step - 1) ~/ step;
    final gray = Uint8List(columns * rows);
    final p = frame.pixels;
    final (r, b) = frame.bgra ? (2, 0) : (0, 2);
    var i = 0;
    for (var y = 0; y < frame.height; y += step) {
      var j = y * frame.width * 4;
      for (var x = 0; x < frame.width; x += step, j += step * 4) {
        gray[i++] = (p[j + r] * 77 + p[j + 1] * 150 + p[j + b] * 29) >> 8;
      }
    }
    return SightSignature._(frame.width, frame.height, columns, rows, gray);
  }

  final int width, height, columns, rows;
  final Uint8List _gray;

  static const _block = 8;

  /// A difference smaller than this is dithering or video noise.
  static const _tolerance = 24;

  /// How much of the picture differs, in blocks of 8 by 8: 0 for the same, 1
  /// for all of it or another size.
  double shareChanged(SightSignature other) {
    if (width != other.width || height != other.height) return 1;
    var changed = 0, blocks = 0;
    for (var top = 0; top < rows; top += _block) {
      for (var left = 0; left < columns; left += _block) {
        blocks++;
        final bottom = math.min(top + _block, rows), right = math.min(left + _block, columns);
        var differing = 0;
        for (var y = top; y < bottom; y++) {
          for (var i = y * columns + left, end = y * columns + right; i < end; i++) {
            if ((_gray[i] - other._gray[i]).abs() > _tolerance) differing++;
          }
        }
        // A few pixels, about a letter's stroke.
        if (differing >= 3) changed++;
      }
    }
    return changed / blocks;
  }
}
