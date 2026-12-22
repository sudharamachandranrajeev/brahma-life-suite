import 'dart:async';
import 'dart:io' show pid;
import 'dart:typed_data';

import 'package:brahma_core/brahma_core.dart';
import 'package:flutter_test/flutter_test.dart';

const _window = SightWindow(id: 1, title: 'Notes', processId: 2);

/// Time that moves only when told. Limits on a look are timers too.
class _Clock extends SightClock {
  DateTime time = DateTime(2026);
  final timers = <_Timer>[];

  /// The one wait there is, when there is exactly one.
  Duration? get waiting => timers.length == 1 ? timers.single.wait : null;

  @override
  DateTime now() => time;

  @override
  Timer after(Duration wait, void Function() run) {
    final timer = _Timer(this, wait, run);
    timers.add(timer);
    return timer;
  }

  /// Lets the wait pass and what it starts finish.
  Future<void> pass() async {
    final timer = timers.single;
    timers.clear();
    time = time.add(timer.wait);
    timer.run();
    await settle();
  }
}

class _Timer implements Timer {
  _Timer(this.clock, this.wait, this.run);
  final _Clock clock;
  final Duration wait;
  final void Function() run;
  @override
  void cancel() => clock.timers.remove(this);
  @override
  bool get isActive => clock.timers.contains(this);
  @override
  int get tick => 0;
}

Future<void> settle() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.value();
  }
  await Future<void>.delayed(Duration.zero);
}

class _Screen implements ScreenCapture {
  Object show = _frame();
  Completer<void>? hold;
  final asked = <SightTarget>[];
  int now = 0, most = 0;

  @override
  String? get unsupported => null;
  @override
  bool get listsWindows => true;
  @override
  Future<List<SightWindow>> windows() async => const [_window];
  @override
  Future<SightFrame> capture(SightTarget target) async {
    asked.add(target);
    now++;
    if (now > most) most = now;
    try {
      await hold?.future;
      if (show case final SightFrame f) return f;
      throw show;
    } finally {
      now--;
    }
  }
}

class _Reader implements SightReader {
  Completer<void>? hold;
  SightStop? stop;
  String says = 'one';
  Object? fails;
  int reads = 0;
  @override
  String get name => 'fake';
  @override
  Future<SightText> read(SightFrame frame) async {
    reads++;
    stop = SightStop.current;
    await hold?.future;
    if (fails case final e?) throw e;
    return SightText([
      for (final l in says.split('\n')) SightLine([SightWord(l, left: 0, top: 0, right: 1, bottom: 1)]),
    ]);
  }
}

/// 80 by 80 in white, with a black box.
SightFrame _frame({int x = 0, int y = 0, int w = 0, int h = 0, int size = 80}) {
  final p = Uint8List(size * size * 4)..fillRange(0, size * size * 4, 255);
  for (var r = y; r < y + h; r++) {
    p.fillRange((r * size + x) * 4, (r * size + x + w) * 4, 0);
  }
  return SightFrame(size, size, p);
}

void main() {
  late _Clock clock;
  late _Screen screen;
  late _Reader reader;
  late SightWatcher watcher;
  late List<SightEvent> events;

  setUp(() {
    clock = _Clock();
    screen = _Screen();
    reader = _Reader();
    watcher = SightWatcher(_window, capture: screen, reader: reader, clock: clock);
    events = [];
    watcher.events.listen(events.add);
  });
  tearDown(() => watcher.stop());

  Future<void> start() async {
    watcher.start();
    await settle();
  }

  test('the first look tells everything; the same picture is not read again', () async {
    await start();
    final first = events.single as SightChanged;
    expect((first.first, first.text.text), (true, 'one'));
    expect(first.added, ['one']);
    await clock.pass();
    await clock.pass();
    expect(reader.reads, 1);
    expect(events, hasLength(1));
    expect(screen.asked, List.filled(3, _window));
  });

  test('new words are told with what came and went', () async {
    await start();
    screen.show = _frame(w: 20, h: 10);
    reader.says = 'one\ntwo';
    await clock.pass();
    final e = events.last as SightChanged;
    expect((e.first, e.textChanged), (false, true));
    expect(e.added, ['two']);
    expect(e.removed, isEmpty);
    expect(e.at, DateTime(2026).add(watcher.every));
    // And back again is a change too.
    screen.show = _frame();
    reader.says = 'one';
    await clock.pass();
    expect((events.last as SightChanged).removed, ['two']);
  });

  test('a single changed digit is enough to read again', () async {
    await start();
    screen.show = _frame(x: 40, y: 40, w: 2, h: 7);
    reader.says = 'two';
    await clock.pass();
    expect((events.last as SightChanged).added, ['two']);
  });

  test('a blinking caret is read once each way, then left alone', () async {
    await start();
    for (var i = 0; i < 6; i++) {
      screen.show = i.isEven ? _frame(x: 10, y: 10, w: 1, h: 12) : _frame();
      await clock.pass();
    }
    expect(reader.reads, 2);
    expect(events, hasLength(1));
  });

  test('faint noise is not a change; a big picture change without words is', () async {
    await start();
    final faint = _frame();
    for (var i = 0; i < faint.pixels.length; i += 5) {
      faint.pixels[i] = 245;
    }
    screen.show = faint;
    await clock.pass();
    expect(reader.reads, 1);
    screen.show = _frame(w: 80, h: 40);
    await clock.pass();
    final e = events.last as SightChanged;
    expect((e.textChanged, e.share), (false, 0.5));
  });

  test('looks never overlap: the next is timed after the last has finished', () async {
    screen.hold = Completer();
    await start();
    // Only the limit on this look; no next one yet.
    expect(clock.waiting, watcher.captureLimit);
    screen.hold!.complete();
    await settle();
    expect(clock.waiting, watcher.every);
    await clock.pass();
    expect(screen.most, 1);
    expect(clock.timers, hasLength(1));
  });

  test('failures wait longer each time, up to the most, and recover', () async {
    screen.show = SightException('Minimised.');
    await start();
    for (var i = 0; i < 9; i++) {
      await clock.pass();
    }
    final waits = [for (final e in events.cast<SightTrouble>()) e.retryIn.inSeconds];
    expect(waits, [6, 12, 24, 48, 96, 192, 300, 300, 300, 300]);
    expect((events.first as SightTrouble).message, 'Minimised.');
    screen.show = _frame();
    await clock.pass();
    expect(events.last, isA<SightChanged>());
    expect(clock.waiting, watcher.every);
  });

  test('a picture whose reading failed is read again', () async {
    reader.fails = SightException('Busy.');
    await start();
    expect(events.single, isA<SightTrouble>());
    reader.fails = null;
    await clock.pass();
    expect((events.last as SightChanged).first, isTrue);
  });

  test('a closed window, or a device that cannot, ends it', () async {
    await start();
    screen.show = SightGoneException();
    await clock.pass();
    expect((events.last as SightEnded).message, contains('closed'));
    expect(watcher.isWatching, isFalse);
    expect(clock.timers, isEmpty);
  });

  test('stop cancels the wait and tells nothing more', () async {
    await start();
    await watcher.stop();
    await settle();
    expect(clock.timers, isEmpty);
    expect(events.last, isA<SightEnded>().having((e) => e.message, 'message', isNull));
    expect(watcher.isWatching, isFalse);
    await watcher.stop();
    expect(() => watcher.start(), throwsStateError);
  });

  test('stop during a look drops what it brings', () async {
    screen.hold = Completer();
    await start();
    var stopped = false;
    final stop = watcher.stop().then((_) => stopped = true);
    await settle();
    expect(stopped, isFalse);
    screen.hold!.complete();
    await stop;
    await settle();
    expect(reader.reads, 0);
    expect(events.single, isA<SightEnded>());
    expect(clock.timers, isEmpty);
  });

  test('stop before start keeps it from ever looking', () async {
    await watcher.stop();
    await start();
    expect(screen.asked, isEmpty);
    expect(clock.timers, isEmpty);
    expect(watcher.isWatching, isFalse);
  });

  test('this app\'s own window is refused without a look', () async {
    watcher = SightWatcher(
      SightWindow(id: 1, title: 'Mine', processId: pid),
      capture: screen,
      reader: reader,
      clock: clock,
    );
    watcher.events.listen(events.add);
    await start();
    expect(screen.asked, isEmpty);
    expect((events.single as SightEnded).message, contains('own windows'));
  });

  test('a capture that never comes back is told, and no other is started until it does', () async {
    final hold = screen.hold = Completer();
    await start();
    await clock.pass();
    expect((events.single as SightTrouble).message, contains('too long'));
    await clock.pass();
    await clock.pass();
    expect(screen.asked, hasLength(1));
    expect((events.last as SightTrouble).message, contains('still not finished'));
    expect((events.last as SightTrouble).failures, 3);
    screen.hold = null;
    hold.complete();
    await settle();
    // What came late is not used; the next look is.
    expect(reader.reads, 0);
    await clock.pass();
    expect(events.last, isA<SightChanged>());
    expect(screen.most, 1);
  });

  test('a reading that never comes back is told as well', () async {
    reader.hold = Completer();
    await start();
    expect(clock.waiting, watcher.readLimit);
    await clock.pass();
    expect((events.single as SightTrouble).message, contains('too long'));
    await clock.pass();
    expect(reader.reads, 1);
  });

  test('stop reaches the program that is reading', () async {
    final hold = reader.hold = Completer();
    await start();
    expect(reader.stop!.stopped, isFalse);
    final done = watcher.stop();
    expect(reader.stop!.stopped, isTrue);
    hold.complete();
    await done;
    expect(events.whereType<SightChanged>(), isEmpty);
  });

  test('another size counts as all changed', () {
    final a = SightSignature.of(_frame()), b = SightSignature.of(_frame(size: 90));
    expect(a.shareChanged(b), 1);
    expect(a.shareChanged(SightSignature.of(_frame())), 0);
  });

  test('a large picture is sampled, and still shows a word changing', () {
    final before = SightSignature.of(_frame(size: 2000));
    expect(before.columns * before.rows, lessThanOrEqualTo(500000));
    final after = SightSignature.of(_frame(size: 2000, x: 900, y: 900, w: 40, h: 14));
    expect(before.shareChanged(after), greaterThan(0));
  });
}
