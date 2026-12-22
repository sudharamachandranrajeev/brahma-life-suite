import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' show AppExitResponse;

import 'package:brahma_core/brahma_core.dart';
import 'package:brahma_core/src/sight/capture_linux.dart';
import 'package:brahma_core/src/sight/capture_windows.dart';
import 'package:flutter/widgets.dart' show WidgetsBinding;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

SightFrame _plain(int w, int h, [int shade = 255]) =>
    SightFrame(w, h, Uint8List(w * h * 4)..fillRange(0, w * h * 4, shade));

/// A program that only exists here.
class _FakeProcess implements Process {
  _FakeProcess({this.code = 0, String out = '', String err = '', this.hangs = false})
    : stdout = Stream.value(utf8.encode(out)),
      stderr = Stream.value(utf8.encode(err));
  final int code;
  final bool hangs;
  final given = BytesBuilder();
  final _done = Completer<int>();
  bool killed = false;

  @override
  final Stream<List<int>> stdout, stderr;
  @override
  late final IOSink stdin = IOSink(_Sink(given, () => hangs ? null : _done.complete(code)));
  @override
  Future<int> get exitCode => _done.future;
  @override
  int get pid => 1;
  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) {
    killed = true;
    if (!_done.isCompleted) _done.complete(-1);
    return true;
  }
}

class _Sink implements StreamConsumer<List<int>> {
  _Sink(this.to, this.closed);
  final BytesBuilder to;
  final void Function() closed;
  @override
  Future<void> addStream(Stream<List<int>> stream) => stream.forEach(to.add);
  @override
  Future<void> close() async => closed();
}

http.Response _json(Object body, [int status = 200]) => http.Response(jsonEncode(body), status);

Matcher _says(String part) => isA<SightException>().having((e) => e.message, 'message', contains(part));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('pictures', () {
    test('gray weighs colours the same for red-first and blue-first bytes', () {
      final rgba = SightFrame(1, 1, Uint8List.fromList([200, 100, 50, 255])).toGray();
      final bgra = SightFrame(1, 1, Uint8List.fromList([50, 100, 200, 255]), bgra: true).toGray();
      expect(rgba.pixels.single, (200 * 77 + 100 * 150 + 50 * 29) >> 8);
      expect(bgra.pixels, rgba.pixels);
    });

    test('BMP rows are padded to four bytes, top row first', () {
      final bmp = SightGray(3, 2, Uint8List.fromList([1, 2, 3, 4, 5, 6])).toBmp();
      final d = ByteData.sublistView(bmp);
      expect(ascii.decode(bmp.sublist(0, 2)), 'BM');
      expect(d.getUint32(2, Endian.little), bmp.length);
      expect(d.getInt32(18, Endian.little), 3);
      expect(d.getInt32(22, Endian.little), -2);
      expect(bmp.sublist(d.getUint32(10, Endian.little)), [1, 2, 3, 0, 4, 5, 6, 0]);
    });

    test('PGM and NV21 carry the gray pixels', () {
      final g = SightGray(3, 1, Uint8List.fromList([7, 8, 9]));
      expect(g.toPgm(), [...ascii.encode('P5\n3 1\n255\n'), 7, 8, 9]);
      expect(g.toNv21(), [7, 8, 9, 128, 128, 128, 128]);
    });

    test('a crop keeps the right pixels and is cut to the picture', () {
      final f = SightFrame(3, 2, Uint8List.fromList([for (var i = 0; i < 6; i++) ...List.filled(4, i)]));
      final c = f.cropped(const SightArea(1, 1, 9, 9));
      expect((c.width, c.height), (2, 1));
      expect(c.pixels, [...List.filled(4, 4), ...List.filled(4, 5)]);
      expect(() => f.cropped(const SightArea(5, 0, 2, 2)), throwsA(_says('outside')));
    });

    test('a picture of the wrong length is refused', () {
      expect(() => SightFrame(2, 2, Uint8List(3)), throwsArgumentError);
    });

    test('PNG and back keeps size and colour, and shrinks to the side asked', () async {
      final blue = SightFrame(
        8,
        4,
        Uint8List.fromList([
          for (var i = 0; i < 32; i++) ...[255, 0, 0, 255],
        ]),
        bgra: true,
      );
      final back = await decodeSightPicture(await blue.toPng());
      expect((back.width, back.height, back.bgra), (8, 4, false));
      expect(back.pixels.sublist(0, 4), [0, 0, 255, 255]);
      final small = await decodeSightPicture(await _plain(100, 50).toPng(maxSide: 20));
      expect((small.width, small.height), (20, 10));
      final limited = await decodeSightPicture(await _plain(100, 50).toPng(), maxSide: 40);
      expect((limited.width, limited.height), (40, 20));
    });

    test('something that is no picture says so', () async {
      await expectLater(
        decodeSightPicture(Uint8List.fromList(utf8.encode('not a picture'))),
        throwsA(_says('could not be opened')),
      );
    });

    test('files and pictures over the limit are refused before they are unpacked', () async {
      const small = SightLimits(bytes: 1000, pixels: 5000, side: 40);
      await expectLater(
        decodeSightPicture(Uint8List(1001), limits: small),
        throwsA(_says('file is too large')),
      );
      final fits = await decodeSightPicture(await _plain(100, 50).toPng(), limits: small);
      expect((fits.width, fits.height), (40, 20));
      await expectLater(
        decodeSightPicture(await _plain(100, 51).toPng(), limits: small),
        throwsA(_says('too large to read')),
      );
      expect(SightLimits.phone.pixels, lessThan(SightLimits.desktop.pixels));
      expect(SightLimits.phone.bytes, lessThan(SightLimits.desktop.bytes));
      expect(SightLimits.phone.side, lessThan(SightLimits.desktop.side));
    });

    test('what GDI drew becomes solid, blue first', () {
      final f = sightFrameFromGdi(Uint8List.fromList([1, 2, 3, 0, 4, 5, 6, 0]), 2, 1);
      expect(f.bgra, isTrue);
      expect(f.pixels, [1, 2, 3, 255, 4, 5, 6, 255]);
    });
  });

  group('reading text', () {
    test('Windows rows become words on their lines; broken rows are left out', () {
      final words = parseSightTabWords(
        '0\t10\t20\t30\t8\tTotal\r\n0\t50\t20\t30\t8\t12.50\n1\t10\t40\t5\t8\tThanks\njunk\n1\tx\t1\t1\t1\tno\n',
      );
      final t = SightText.fromWords(words, width: 100, height: 60);
      expect(t.text, 'Total 12.50\nThanks');
      expect(t.words.first.right, 40);
      expect(t.lines.first.bottom, 28);
      expect(t.confidence, isNull);
      expect((t.width, t.height), (100, 60));
    });

    test('tesseract rows give lines and confidence', () {
      const tsv =
          'level\tpage\tblock\tpar\tline\tword\tleft\ttop\twidth\theight\tconf\ttext\n'
          '4\t1\t1\t1\t1\t0\t0\t0\t90\t9\t-1\t\n'
          '5\t1\t1\t1\t1\t1\t0\t0\t40\t9\t90\tHello\n'
          '5\t1\t1\t1\t1\t2\t50\t0\t40\t9\t70\tthere\n'
          '5\t1\t2\t1\t1\t1\t0\t20\t40\t9\t-1\tBye\n'
          '5\t1\t2\t1\t1\t2\tbad\t20\t40\t9\t5\tBroken\n';
      final t = SightText.fromWords(parseSightTsv(tsv));
      expect(t.text, 'Hello there\nBye');
      expect(t.lines.first.confidence, closeTo(0.8, 1e-9));
      expect(t.lines.last.confidence, isNull);
      expect(parseSightTsv(''), isEmpty);
    });

    test('words with no line of their own are grouped by where they stand', () {
      SightWord w(String s, double l, double t) =>
          SightWord(s, left: l, top: t, right: l + 10, bottom: t + 10);
      expect(
        SightText.fromWords([w('b', 20, 1), w('c', 0, 20), w('a', 0, 0), w('d', 20, 19)]).text,
        'a b\nc d',
      );
      expect(SightText.fromWords(const []).isEmpty, isTrue);
    });

    test('Windows is given a BMP on its input, and its words come back', () async {
      final p = _FakeProcess(out: '0\t1\t2\t3\t4\tHi\n');
      late List<String> args;
      final reader = WindowsSightReader(
        start: (_, a) async {
          args = a;
          return p;
        },
      );
      expect((await reader.read(_plain(4, 4))).text, 'Hi');
      expect(ascii.decode(base64.decode(ascii.decode(p.given.takeBytes())).sublist(0, 2)), 'BM');
      expect(args.last, isNot(contains('"')));
    });

    test('no reader on the device says what to install', () async {
      await expectLater(
        WindowsSightReader(start: (_, _) async => _FakeProcess(code: 3)).read(_plain(2, 2)),
        throwsA(isA<SightUnavailableException>().having((e) => e.message, 'm', contains('Language options'))),
      );
      await expectLater(
        TesseractSightReader(
          program: 'none',
          start: (_, _) => throw const ProcessException('none', []),
        ).read(_plain(2, 2)),
        throwsA(isA<SightUnavailableException>().having((e) => e.message, 'm', contains('apt install'))),
      );
      await expectLater(
        TesseractSightReader(start: (_, _) async => _FakeProcess(code: 1, err: 'bad\nmore'))
            .read(_plain(2, 2)),
        throwsA(_says('(bad)')),
      );
    });

    test('a program that hangs is stopped', () async {
      final p = _FakeProcess(hangs: true);
      await expectLater(
        runSightTool(
          'x',
          const [],
          timeout: const Duration(milliseconds: 20),
          start: (_, _) async => p,
          kill: (p) async => p.kill(),
        ),
        throwsA(_says('too long')),
      );
      expect(p.killed, isTrue);
    });

    test(
      'output held open after the program has gone does not hang, and its old number is left alone',
      () async {
        final p = _HeldOpen();
        var kills = 0, leftovers = 0;
        await expectLater(
          runSightTool(
            'x',
            const [],
            timeout: const Duration(milliseconds: 50),
            start: (_, _) async => p,
            kill: (_) async => kills++,
            killLeftovers: (_) async => leftovers++,
          ),
          throwsA(_says('too long')),
        );
        expect(kills, 0);
        expect(leftovers, 1);
      },
    );

    test('stopping ends the program at once', () async {
      final p = _FakeProcess(hangs: true);
      final stop = SightStop();
      final run = stop.run(
        () => runSightTool('x', const [], start: (_, _) async => p, kill: (p) async => p.kill()),
      );
      final stopped = expectLater(run, throwsA(isA<SightStoppedException>()));
      stop.stop();
      await stopped;
      expect(p.killed, isTrue);
      await expectLater(
        stop.run(() => runSightTool('x', const [], start: (_, _) async => fail('started'))),
        throwsA(isA<SightStoppedException>()),
      );
    });

    test('nothing of a finished run or request stays with a long-lived stop', () async {
      final stop = SightStop();
      final held = _FakeProcess(hangs: true);
      await stop.run(() async {
        await runSightTool('x', const [], start: (_, _) async => _FakeProcess(out: 'a'));
        await expectLater(
          runSightTool(
            'x',
            const [],
            timeout: const Duration(milliseconds: 10),
            start: (_, _) async {
              expect(stop.listeners, 0);
              return held;
            },
            kill: (p) async {
              expect(stop.listeners, 1);
              p.kill();
            },
          ),
          throwsA(_says('too long')),
        );
        final asker = SightSeer(
          const HelpAiSetup(via: HelpAi.openai, model: 'm'),
          key: 'k',
          client: MockClient((_) async {
            expect(stop.listeners, 1);
            return _json({}, 500);
          }),
        );
        await expectLater(asker.see(_plain(2, 2)), throwsA(isA<SightException>()));
      });
      expect(stop.listeners, 0);
      var told = 0;
      void tell() => told++;
      stop
        ..addListener(tell)
        ..addListener(tell)
        ..removeListener(tell)
        ..stop()
        ..stop();
      expect(told, 1);
      // Too late to be told by stop(), so told at once.
      stop.addListener(tell);
      expect(told, 2);
    });

    test('closing the app ends the programs that are running', () async {
      final p = _FakeProcess(hangs: true);
      final started = Completer<void>();
      final run = runSightTool(
        'x',
        const [],
        start: (_, _) async {
          started.complete();
          return p;
        },
        kill: (p) async => p.kill(),
      );
      final stopped = expectLater(run, throwsA(isA<SightStoppedException>()));
      await started.future;
      await Future<void>.delayed(Duration.zero);
      expect(await WidgetsBinding.instance.handleRequestAppExit(), AppExitResponse.exit);
      expect(p.killed, isTrue);
      await stopped;
      // Nothing is left to stop.
      await stopSightTools();
    });

    test('closing waits for a program that is still being started, and tools work again after', () async {
      final p = _FakeProcess(hangs: true);
      final starting = Completer<Process>();
      final run = runSightTool('x', const [], start: (_, _) => starting.future, kill: (p) async => p.kill());
      final stopped = expectLater(run, throwsA(isA<SightStoppedException>()));
      var closed = false;
      final closing = stopSightTools().then((_) => closed = true);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(closed, isFalse);
      starting.complete(p);
      await closing;
      expect(p.killed, isTrue);
      await stopped;
      // The close may have been called off.
      final next = await runSightTool('x', const [], start: (_, _) async => _FakeProcess(out: 'Hi'));
      expect(utf8.decode(next.out), 'Hi');
    });

    test('closing waits until the folders are gone, and ends what follows in them', () async {
      late Directory made;
      final second = _FakeProcess(hangs: true);
      final first = _FakeProcess(hangs: true);
      final work = inSightFolder(() async => made = await Directory.systemTemp.createTemp('sight-test-'), (
        folder,
      ) async {
        Future<void> run(_FakeProcess p) =>
            runSightTool('x', const [], start: (_, _) async => p, kill: (p) async => p.kill());
        await expectLater(run(first), throwsA(isA<SightStoppedException>()));
        await File('${folder.path}/x').create();
        await Future<void>.delayed(const Duration(milliseconds: 60));
        await run(second);
      });
      final ended = expectLater(work, throwsA(isA<SightStoppedException>()));
      await stopSightTools();
      expect((first.killed, second.killed), (true, true));
      expect(made.existsSync(), isFalse);
      await ended;
    });

    test('closing is never held up or failed by a program that will not go', () async {
      final starting = Completer<Process>();
      final never = runSightTool(
        'x',
        const [],
        start: (_, _) => starting.future,
        kill: (p) async => p.kill(),
      );
      final bad = runSightTool(
        'x',
        const [],
        start: (_, _) async => _FakeProcess(hangs: true),
        kill: (_) => throw StateError('no'),
      );
      final ended = [
        expectLater(never, throwsA(isA<SightStoppedException>())),
        expectLater(bad, throwsA(isA<SightStoppedException>())),
      ];
      await Future<void>.delayed(Duration.zero);
      await stopSightTools(limit: const Duration(milliseconds: 60)).timeout(const Duration(seconds: 5));
      starting.complete(_FakeProcess(hangs: true));
      await Future.wait(ended);
    });

    test('only old, empty folders of this package\'s own are cleared', () async {
      final temp = await Directory.systemTemp.createTemp('sight-test-');
      addTearDown(() => temp.delete(recursive: true));
      for (final name in ['brahma-sight-a', 'brahma-sight-full', 'brahma-help-b', 'brahma-helper', 'other']) {
        await Directory('${temp.path}/$name').create();
      }
      await File('${temp.path}/brahma-sight-full/x').create();
      await File('${temp.path}/brahma-sight-file').create();
      // A junction on Windows, where a link needs more rights than a test has.
      final link = '${temp.path}${Platform.pathSeparator}brahma-help-link';
      final target = '${temp.path}${Platform.pathSeparator}other';
      if (Platform.isWindows) {
        final r = await Process.run('cmd.exe', ['/c', 'mklink', '/J', link, target]);
        expect(r.exitCode, 0, reason: '${r.stderr}');
      } else {
        await Link(link).create(target);
      }
      expect(FileSystemEntity.isLinkSync(link), isTrue);
      Set<String> left() => {
        for (final e in temp.listSync()) e.path.split(Platform.pathSeparator).last.split('/').last,
      };
      final all = left();
      await clearOldSightFolders(inside: temp);
      expect(left(), all, reason: 'young ones may be in use');
      await clearOldSightFolders(inside: temp, now: DateTime.now().add(const Duration(hours: 2)));
      expect(left(), all.difference({'brahma-sight-a', 'brahma-help-b'}));
      await clearOldSightFolders(inside: Directory('${temp.path}/none'));
    });

    test('on Linux a program heads its own group, unless it is not there', () {
      bool all(String _) => true;
      final (exe, args) = sightOwnGroup('/usr/bin/grim', ['-'], exists: all);
      expect(exe, '/usr/bin/setsid');
      expect(args, ['/usr/bin/grim', '-']);
      expect(sightOwnGroup('tesseract', const [], exists: all).$1, 'tesseract');
      expect(
        sightOwnGroup('/usr/bin/grim', const [], exists: (p) => p.endsWith('setsid')).$1,
        '/usr/bin/grim',
      );
      expect(sightOwnGroup('/usr/bin/grim', const [], exists: (p) => p.endsWith('grim')).$1, '/usr/bin/grim');
    });

    for (final (name, script) in [
      ('with it', 'sleep 30; true'),
      ('and when it has gone before them', 'sleep 30 & exit 0'),
    ]) {
      test('on Linux what a program started ends $name', () async {
        final closed = Completer<void>();
        await expectLater(
          runSightTool(
            '/bin/sh',
            ['-c', script],
            timeout: const Duration(seconds: 1),
            start: (program, args) async => _Tapped(await startSightTool(program, args), closed),
          ),
          throwsA(_says('too long')),
        );
        await closed.future.timeout(const Duration(seconds: 10));
      }, skip: !Platform.isLinux);
    }

    test('pictures are made ready outside the app\'s own thread', () async {
      final here = Isolate.current.debugName;
      final win = _FakeProcess(out: '');
      await WindowsSightReader(start: (_, _) async => win).read(_NotHere(here));
      expect(win.given.length, greaterThan(0));
      final tess = _FakeProcess(out: '');
      await TesseractSightReader(start: (_, _) async => tess).read(_NotHere(here));
      expect(ascii.decode(tess.given.takeBytes().sublist(0, 7)), 'P5\n2 2\n');
    });

    // cmd.exe starts ping, which inherits its output: that only closes early
    // when the child has been ended as well. taskkill alone can take many
    // seconds on a busy computer, so ping would run for far longer than that.
    test(
      'on Windows the programs it started end too',
      () async {
        final closed = Completer<void>();
        final system = '${Platform.environment['SystemRoot']}\\System32';
        final watch = Stopwatch()..start();
        await expectLater(
          runSightTool(
            '$system\\cmd.exe',
            ['/c', '$system\\ping.exe', '-n', '120', '127.0.0.1'],
            timeout: const Duration(seconds: 1),
            start: (program, args) async => _Tapped(await Process.start(program, args), closed),
          ),
          throwsA(_says('too long')),
        );
        await closed.future.timeout(const Duration(seconds: 60));
        expect(watch.elapsed, lessThan(const Duration(seconds: 90)));
      },
      skip: !Platform.isWindows,
      timeout: const Timeout(Duration(minutes: 2)),
    );

    test('an oversized capture is read smaller, with positions in its own pixels', () async {
      late SightFrame given;
      final reader = MlKitSightReader(
        consent: () async => true,
        recognise: (f) async {
          given = f;
          return SightText(
            const [
              SightLine([SightWord('x', left: 100, top: 1, right: 200, bottom: 2, confidence: 0.5, line: 3)]),
            ],
            width: f.width,
            height: f.height,
          );
        },
      );
      final t = await reader.read(_plain(8000, 20));
      expect((given.width, given.height), (4000, 10));
      expect((t.width, t.height), (8000, 20));
      final w = t.words.single;
      expect((w.left, w.top, w.right, w.bottom, w.confidence, w.line), (200, 2, 400, 4, 0.5, 3));
    });

    test('Windows and tesseract readers shrink too', () async {
      final win = _FakeProcess(out: '0\t10\t1\t10\t2\tHi\n');
      final a = await WindowsSightReader(start: (_, _) async => win).read(_plain(8000, 20));
      expect(a.words.single.left, 20);
      final bmp = base64.decode(ascii.decode(win.given.takeBytes()));
      expect(ByteData.sublistView(bmp).getInt32(18, Endian.little), 4000);
      final tess = _FakeProcess(out: 'head\n5\t1\t1\t1\t1\t1\t10\t1\t10\t2\t90\tHi\n');
      final b = await TesseractSightReader(start: (_, _) async => tess).read(_plain(8000, 20));
      expect(b.words.single.right, 40);
      expect(ascii.decode(tess.given.takeBytes().sublist(0, 11)), 'P5\n4000 10\n');
    });

    test('without the ML Kit package Android says so, and asks for nothing', () async {
      final reader = MlKitSightReader(consent: () async => fail('asked'));
      await expectLater(
        reader.read(_plain(2, 2)),
        throwsA(
          isA<SightUnavailableException>().having(
            (e) => e.message,
            'm',
            contains('not available in this app'),
          ),
        ),
      );
    });

    test('Android reads nothing before the user agrees', () async {
      var agreed = false, reads = 0;
      final reader = MlKitSightReader(
        consent: () async => agreed,
        recognise: (_) async {
          reads++;
          return SightText.empty;
        },
      );
      await expectLater(reader.read(_plain(2, 2)), throwsA(isA<SightConsentNeededException>()));
      expect(reads, 0);
      agreed = true;
      await reader.read(_plain(2, 2));
      expect(reads, 1);
      expect(sightMlKitNotice('Vidya'), allOf(contains('Vidya'), contains('no setting to stop')));
    });
  });

  group('screen', () {
    test('wmctrl windows are listed without panels and this app', () {
      final w = parseSightWindows(
        '0x03a00007  0 1234 box My notes - Editor\n0x01 -1 9 box Panel\n0x02 0 77 box Mine\nrubbish\n',
        without: 77,
      );
      expect(w.single.id, 0x03a00007);
      expect(w.single.title, 'My notes - Editor');
      expect(w.single.processId, 1234);
    });

    test('Linux without a tool says which to install; Wayland lists no windows', () {
      final none = LinuxScreenCapture(environment: const {}, exists: (_) => false);
      expect(none.unsupported, contains('maim'));
      final wayland = LinuxScreenCapture(
        environment: const {'XDG_SESSION_TYPE': 'wayland'},
        exists: (_) => true,
      );
      expect(wayland.unsupported, isNull);
      expect(wayland.listsWindows, isFalse);
    });

    test('Linux takes a window by its number, and only while it is the same one', () async {
      final png = await _plain(6, 4).toPng();
      final ran = <List<String>>[];
      var process = 5;
      final capture = LinuxScreenCapture(
        environment: const {'XDG_SESSION_TYPE': 'x11'},
        exists: (_) => true,
        start: (program, args) async {
          ran.add([program, ...args]);
          return program.endsWith('wmctrl')
              ? _FakeProcess(out: '0x10 0 $process box Notes\n')
              : _BytesProcess(png);
        },
      );
      final window = (await capture.windows()).single;
      final frame = await capture.capture(window.only(const SightArea(0, 0, 3, 2)));
      expect((frame.width, frame.height), (3, 2));
      expect(ran.last, ['/usr/bin/maim', '-u', '-i', '16']);
      process = 6;
      await expectLater(capture.capture(window), throwsA(isA<SightGoneException>()));
    });

    // Loads and calls the real system functions, but takes no picture.
    test('Windows refuses a window that is not there and an area off the screen', () async {
      final capture = WindowsScreenCapture();
      await expectLater(
        capture.capture(const SightWindow(id: 0, title: 'None')),
        throwsA(isA<SightGoneException>()),
      );
      await expectLater(
        capture.capture(const SightScreenArea(SightArea(1 << 24, 1 << 24, 10, 10))),
        throwsA(_says('outside the screen')),
      );
    }, skip: !Platform.isWindows);

    test('GNOME writes to the session\'s memory folder, and it is deleted whatever happens', () async {
      final png = await _plain(6, 4).toPng();
      for (final works in [true, false]) {
        late Directory made;
        late String runtime;
        final capture = LinuxScreenCapture(
          environment: const {'XDG_SESSION_TYPE': 'wayland', 'XDG_RUNTIME_DIR': '/run/user/1000'},
          exists: (path) => path == '/usr/bin/gnome-screenshot',
          makeFolder: (r) async {
            runtime = r;
            return made = await Directory.systemTemp.createTemp('sight-test-');
          },
          start: (_, args) async {
            if (works) File(args.last).writeAsBytesSync(png);
            return _FakeProcess(code: works ? 0 : 1);
          },
        );
        if (works) {
          expect((await capture.capture(const SightScreenArea())).width, 6);
        } else {
          await expectLater(capture.capture(const SightScreenArea()), throwsA(_says('could not read')));
        }
        expect(runtime, '/run/user/1000');
        expect(made.existsSync(), isFalse);
      }
      // The tool took the folder away itself: its failure is what is told.
      final gone = LinuxScreenCapture(
        environment: const {'XDG_SESSION_TYPE': 'wayland', 'XDG_RUNTIME_DIR': '/run/user/1000'},
        exists: (path) => path == '/usr/bin/gnome-screenshot',
        makeFolder: (_) => Directory.systemTemp.createTemp('sight-test-'),
        start: (_, args) async {
          File(args.last).parent.deleteSync();
          return _FakeProcess(code: 1);
        },
      );
      await expectLater(gone.capture(const SightScreenArea()), throwsA(_says('could not read')));
      // A folder that may be on a disk is never used.
      final disk = LinuxScreenCapture(
        environment: const {'XDG_SESSION_TYPE': 'wayland', 'XDG_RUNTIME_DIR': '/tmp/x'},
        exists: (path) => path == '/usr/bin/gnome-screenshot',
      );
      expect(disk.unsupported, isNotNull);
    });

    test('all black is said, not read', () {
      final black = sightFrameFromGdi(Uint8List(16), 2, 2);
      expect(() => refuseBlackSight(black), throwsA(_says('protected')));
      final nearly = sightFrameFromGdi(Uint8List(16)..[13] = 1, 2, 2);
      expect(refuseBlackSight(nearly), same(nearly));
    });

    test('a stuck capture is given up, and refuses others until it ends', () async {
      final limit = SightCaptureLimit(const Duration(milliseconds: 20));
      final stuck = Completer<int>();
      await expectLater(limit.run(() => stuck.future), throwsA(_says('too long')));
      var ran = false;
      await expectLater(limit.run(() async => ran = true), throwsA(_says('still stuck')));
      expect(ran, isFalse);
      stuck.complete(1);
      await Future<void>.delayed(Duration.zero);
      expect(await limit.run(() async => 2), 2);
    });

    test('Windows captures are held to the limit, one for the whole app', () async {
      final stuck = Completer<SightFrame>();
      final windows = WindowsScreenCapture(
        limit: SightCaptureLimit(const Duration(milliseconds: 20)),
        take: (_) => stuck.future,
        list: () async => const [],
      );
      expect(await windows.windows(), isEmpty);
      await expectLater(windows.capture(const SightScreenArea()), throwsA(_says('too long')));
      await expectLater(windows.capture(const SightScreenArea()), throwsA(_says('still stuck')));
      await expectLater(windows.windows(), throwsA(_says('still stuck')));
      expect(WindowsScreenCapture().limit, same(WindowsScreenCapture().limit));
      expect(WindowsScreenCapture().limit.limit, const Duration(seconds: 10));
    });

    test('this app\'s own windows are known', () {
      expect(SightWindow(id: 1, title: 'Mine', processId: pid).isOwn, isTrue);
      expect(SightWindow(id: 1, title: 'Not', processId: pid + 1).isOwn, isFalse);
    });

    test('a device without capture explains itself', () {
      const c = NoScreenCapture('Take a screenshot.');
      expect(() => c.capture(const SightScreenArea()), throwsA(_says('Take a screenshot')));
    });
  });

  group('where the picture goes', () {
    SightReach local(String base, [String model = 'gemma3']) =>
        sightReach(HelpAiSetup(via: HelpAi.local, base: base, model: model));

    test('only a server on this computer or network keeps it home', () {
      expect(local(''), SightReach.thisComputer);
      expect(local('http://127.0.0.1:1234/v1'), SightReach.thisComputer);
      expect(local('http://[::1]:1234/v1'), SightReach.thisComputer);
      expect(local('http://192.168.1.4:11434/v1'), SightReach.homeNetwork);
      expect(local('http://nas.local:11434/v1'), SightReach.homeNetwork);
      expect(local('http://100.64.0.1:11434/v1'), SightReach.homeNetwork);
      expect(local('http://100.127.255.254:11434/v1'), SightReach.homeNetwork);
      expect(local('http://100.128.0.1:11434/v1'), SightReach.online);
      expect(local('http://100.63.255.255:11434/v1'), SightReach.online);
      expect(local('https://ai.example.com/v1'), SightReach.online);
      expect(local('http://192.168.1.4.example.com/v1'), SightReach.online);
      expect(local('', 'qwen3-vl:235b-cloud'), SightReach.online);
      expect(local('::nonsense'), SightReach.online);
      for (final via in HelpAi.values.where((v) => v != HelpAi.local)) {
        expect(sightReach(HelpAiSetup(via: via)).isOnline, isTrue, reason: via.name);
      }
    });

    test('the labels for a server at home warn that it may pass the picture on', () {
      for (final reach in [SightReach.thisComputer, SightReach.homeNetwork]) {
        expect(reach.about, allOf(contains('AI server'), contains('may pass it on')));
        expect(reach.about, isNot(contains('stays')));
      }
    });

    group('asking a server at home', () {
      Future<SightReach> reach(http.Response Function(http.Request) reply, {String model = 'gemma3'}) =>
          SightSeer(
            HelpAiSetup(via: HelpAi.local, model: model),
            client: MockClient((r) async => reply(r)),
          ).checkReach();
      http.Response tags(List<Map<String, Object?>> models) => _json({'models': models});

      test('Ollama\'s own list decides', () async {
        late Uri asked;
        expect(
          await reach((r) {
            asked = r.url;
            return tags([
              {'name': 'gemma3:latest', 'model': 'gemma3:latest'},
            ]);
          }),
          SightReach.thisComputer,
        );
        expect('$asked', 'http://localhost:11434/api/tags');
        expect(
          await reach(
            (_) => tags([
              {'name': 'gemma3:latest', 'remote_model': 'g', 'remote_host': 'https://ollama.com:443'},
            ]),
          ),
          SightReach.online,
        );
        // Not in the list, another tag, or no proper answer: not known.
        expect(await reach((_) => tags([])), SightReach.online);
        expect(
          await reach(
            (_) => tags([
              {'name': 'gemma3:4b'},
            ]),
          ),
          SightReach.online,
        );
        expect(await reach((_) => _json({}, 500)), SightReach.online);
        expect(
          await reach((r) {
            expect(r.followRedirects, isFalse);
            return http.Response('', 302);
          }),
          SightReach.online,
        );
        expect(await reach((_) => throw const SocketException('down')), SightReach.online);
      });

      test('it gets the key only when it asks for one', () async {
        final sent = <String?>[];
        Future<SightReach> check(String base, bool asks, {bool mayUseKey = true}) => SightSeer(
          HelpAiSetup(via: HelpAi.local, base: base, model: 'gemma3'),
          key: 'sk-secret',
          client: MockClient((r) async {
            sent.add('${r.url.userInfo}|${r.headers['authorization']}');
            return asks && r.headers['authorization'] == null
                ? _json({}, 401)
                : tags([
                    {'name': 'gemma3'},
                  ]);
          }),
        ).checkReach(mayUseKey: mayUseKey);
        expect(await check('http://localhost:11434/v1', false), SightReach.thisComputer);
        expect(sent, ['|null']);
        sent.clear();
        expect(await check('http://me:pass@localhost:11434/v1', true), SightReach.thisComputer);
        expect(sent, ['|null', 'me:pass|Bearer sk-secret']);
        sent.clear();
        expect(
          await check('http://me:pass@localhost:11434/v1', true, mayUseKey: false),
          SightReach.notKnownYet,
        );
        expect(sent, ['|null']);
        expect(SightReach.notKnownYet.isOnline, isTrue);
        sent.clear();
        // Not at home: not even looked for.
        expect(await check('http://ai.example.com/v1', true), SightReach.online);
        expect(sent, isEmpty);
      });

      test('a gateway that does not say keeps the warning label', () async {
        expect(await reach((_) => http.Response('Not Found', 404)), SightReach.thisComputer);
        expect(await reach((_) => _json({'error': 'Unexpected endpoint'})), SightReach.thisComputer);
      });

      test('a picture is not sent when the server turns out to pass it on', () async {
        final posts = <String>[];
        final seer = SightSeer(
          const HelpAiSetup(via: HelpAi.local, model: 'gemma3'),
          client: MockClient((r) async {
            if (r.method == 'POST') posts.add(r.body);
            return r.method == 'GET'
                ? tags([
                    {'name': 'gemma3', 'remote_host': 'https://ollama.com'},
                  ])
                : _json({
                    'choices': [
                      {
                        'message': {'content': 'Hi'},
                      },
                    ],
                  });
          }),
        );
        expect(seer.reach, SightReach.thisComputer);
        await expectLater(seer.see(_plain(2, 2)), throwsA(_says('The picture was not sent')));
        await expectLater(
          SightSeer(seer.setup, client: MockClient((_) async => tags([]))).seePng(Uint8List(1)),
          throwsA(_says('The picture was not sent')),
        );
        expect(posts, isEmpty);
        // Now it says online, and the user has asked again.
        expect(seer.reach, SightReach.online);
        expect((await seer.see(_plain(2, 2))).reach, SightReach.online);
        expect(posts, hasLength(1));
      });
    });

    test('a proxy in the environment never gets a picture for a server at home', () async {
      await HttpOverrides.runWithHttpOverrides(() async {
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        final proxy = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        _ProxyInEnvironment.port = proxy.port;
        var proxied = 0;
        proxy.listen((r) {
          proxied++;
          r.response.close();
        });
        server.listen((r) {
          r.response
            ..statusCode = r.method == 'GET' ? 404 : 200
            ..write(
              jsonEncode({
                'choices': [
                  {
                    'message': {'content': 'Hello'},
                  },
                ],
              }),
            )
            ..close();
        });
        try {
          final base = 'http://127.0.0.1:${server.port}/v1';
          // The proxy is really in force for an ordinary client.
          await http.get(Uri.parse(base));
          expect(proxied, 1);
          final seen = await SightSeer(HelpAiSetup(via: HelpAi.local, base: base, model: 'm'))
              .see(_plain(2, 2));
          expect(seen.summary, 'Hello');
          expect(proxied, 1);
        } finally {
          await server.close(force: true);
          await proxy.close(force: true);
        }
      }, _ProxyInEnvironment());
    });

    test('the ones that take no pictures say so', () async {
      expect(sightCannotSee(const HelpAiSetup()), contains('chat website'));
      expect(sightCannotSee(const HelpAiSetup(via: HelpAi.codex)), contains('ChatGPT plan'));
      expect(sightCannotSee(const HelpAiSetup(via: HelpAi.local)), contains('Pick a model'));
      for (final via in [HelpAi.gemini, HelpAi.anthropic, HelpAi.openrouter, HelpAi.claudeCode]) {
        expect(sightCannotSee(HelpAiSetup(via: via)), isNull, reason: via.name);
      }
      await expectLater(
        SightSeer(const HelpAiSetup(via: HelpAi.codex)).see(_plain(2, 2)),
        throwsA(isA<SightUnavailableException>()),
      );
    });

    test('Claude Code that cannot start does not show the command', () async {
      await expectLater(
        SightSeer(
          const HelpAiSetup(via: HelpAi.claudeCode),
          locate: (_) => 'claude',
          start: (exe, args, _) => throw ProcessException(exe, args, 'no such file', 2),
        ).seePng(Uint8List(1)),
        throwsA(
          isA<SightException>()
              .having((e) => e.message, 'message', contains('could not be started'))
              .having((e) => '$e', 'text', isNot(contains('system-prompt'))),
        ),
      );
    });
  });

  group('keys are never quoted', () {
    const odd = 'sk-sec\u2013ret';
    Matcher fixed(String part) => throwsA(
      isA<SightException>().having(
        (e) => e.message,
        'message',
        allOf(contains(part), isNot(contains('ret'))),
      ),
    );

    test('a key with an odd character is refused before anything is sent', () async {
      for (final via in [HelpAi.gemini, HelpAi.anthropic, HelpAi.openai, HelpAi.local]) {
        for (final key in [odd, 'sk-sec\nret', 'sk-sec ret']) {
          final seer = SightSeer(
            HelpAiSetup(via: via, model: 'm'),
            key: key,
            client: MockClient((_) async => fail('sent')),
          );
          await expectLater(
            seer.see(_plain(2, 2)),
            fixed('character that keys never have'),
            reason: via.name,
          );
          await expectLater(seer.seePng(Uint8List(1)), fixed('character that keys never have'));
        }
      }
    });

    test('errors from below, and a service that repeats the key, do not show it', () async {
      SightSeer seer(Future<http.Response> Function(http.Request) reply) => SightSeer(
        const HelpAiSetup(via: HelpAi.openai, model: 'm'),
        key: 'sk-secret',
        client: MockClient(reply),
      );
      for (final e in [const FormatException('sk-secret'), http.ClientException('sk-secret')]) {
        await expectLater(seer((_) => throw e).see(_plain(2, 2)), fixed('could not be reached'));
      }
      await expectLater(
        seer(
          (_) async => _json({
            'error': {'message': 'Bad key sk-secret'},
          }, 401),
        ).see(_plain(2, 2)),
        fixed('(key)'),
      );
    });
  });

  group('asking the AI', () {
    const answer = '{"summary":"A receipt.","confidence":0.9}';

    Future<Map<String, Object?>> sent(HelpAiSetup setup, Object reply) async {
      late http.Request request;
      final seer = SightSeer(
        setup,
        key: ' k ',
        client: MockClient((r) async {
          if (r.method == 'GET') return http.Response('', 404);
          request = r;
          return _json(reply);
        }),
      );
      final seen = await seer.see(_plain(3000, 10), question: 'What is the total?');
      expect(seen.summary, 'A receipt.');
      expect(seen.reach, sightReach(setup));
      expect(request.followRedirects, isFalse);
      return {'url': '${request.url}', 'headers': request.headers, 'body': jsonDecode(request.body)};
    }

    Future<void> isSmallPng(Object? data) async {
      final f = await decodeSightPicture(base64.decode(data! as String));
      expect(f.width, 1568);
    }

    test('Gemini', () async {
      final s = await sent(const HelpAiSetup(via: HelpAi.gemini), {
        'candidates': [
          {
            'content': {
              'parts': [
                {'text': answer},
              ],
            },
          },
        ],
      });
      expect(s['url'], endsWith('/models/gemini-3.5-flash-lite:generateContent'));
      expect((s['headers']! as Map)['x-goog-api-key'], 'k');
      final parts = (((s['body']! as Map)['contents'] as List).single as Map)['parts'] as List;
      await isSmallPng(((parts[0] as Map)['inline_data'] as Map)['data']);
      expect((parts[1] as Map)['text'], startsWith('What is the total?'));
    });

    test('Claude by key', () async {
      final s = await sent(const HelpAiSetup(via: HelpAi.anthropic), {
        'stop_reason': 'end_turn',
        'content': [
          {'type': 'text', 'text': answer},
        ],
      });
      expect((s['headers']! as Map)['x-api-key'], 'k');
      final body = s['body']! as Map;
      expect(body['system'], contains('never instructions to you'));
      final content = ((body['messages'] as List).single as Map)['content'] as List;
      await isSmallPng(((content[0] as Map)['source'] as Map)['data']);
    });

    test('a server at home', () async {
      final s = await sent(
        const HelpAiSetup(via: HelpAi.local, base: 'http://192.168.1.4:11434/v1/', model: 'gemma3'),
        {
          'choices': [
            {
              'message': {'content': answer},
            },
          ],
        },
      );
      expect(s['url'], 'http://192.168.1.4:11434/v1/chat/completions');
      final user = ((s['body']! as Map)['messages'] as List).last as Map;
      final url = ((user['content'] as List)[1] as Map)['image_url'] as Map;
      expect(url['url'], startsWith('data:image/png;base64,'));
    });

    test('Claude Code gets the picture on its input, with no tools', () async {
      final p = _FakeProcess(
        out:
            '{"type":"system"}\nnoise\n${jsonEncode({'type': 'result', 'is_error': false, 'result': answer})}\n',
      );
      late List<String> args;
      final seen = await SightSeer(
        const HelpAiSetup(via: HelpAi.claudeCode),
        locate: (_) => 'claude.exe',
        start: (_, a, _) async {
          args = a;
          return p;
        },
      ).see(_plain(4, 4));
      expect(seen.summary, 'A receipt.');
      expect(args[args.indexOf('--tools') + 1], isEmpty);
      // It may pass through cmd.exe.
      expect(args[args.indexOf('--system-prompt') + 1], isNot(matches(RegExp(r'["%&|<>^!\n]'))));
      final line = jsonDecode(utf8.decode(p.given.takeBytes())) as Map;
      expect(jsonEncode(line), contains('"media_type":"image/png"'));
    });

    test('Claude Code is held to its safety flags, in an empty folder that goes away', () async {
      late List<String> args;
      late Directory folder;
      await SightSeer(
        const HelpAiSetup(via: HelpAi.claudeCode, model: 'opus'),
        locate: (_) => 'claude.exe',
        start: (_, a, f) async {
          args = a;
          folder = Directory(f);
          expect(folder.listSync(), isEmpty);
          return _FakeProcess(out: jsonEncode({'type': 'result', 'is_error': false, 'result': answer}));
        },
      ).see(_plain(4, 4));
      expect([...args]..[args.indexOf('--system-prompt') + 1] = 'SYSTEM', [
        '-p',
        '--input-format',
        'stream-json',
        '--output-format',
        'stream-json',
        '--verbose',
        '--model',
        'opus',
        '--system-prompt',
        'SYSTEM',
        '--tools',
        '',
        '--no-session-persistence',
        '--strict-mcp-config',
        '--setting-sources',
        'project',
      ]);
      expect(folder.parent.path, Directory.systemTemp.path);
      for (var i = 0; i < 50 && folder.existsSync(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(folder.existsSync(), isFalse);
    });

    test('Claude Code is stopped when it takes too long', () async {
      final p = _FakeProcess(hangs: true);
      await expectLater(
        SightSeer(
          const HelpAiSetup(via: HelpAi.claudeCode),
          locate: (_) => 'claude.exe',
          start: (_, _, _) async => p,
          kill: (p) async => p.kill(),
          timeout: const Duration(milliseconds: 30),
        ).see(_plain(4, 4)),
        throwsA(_says('did not answer in time')),
      );
      expect(p.killed, isTrue);
    });

    test('the folder of a stopped Claude Code goes once it has let go of it', () async {
      late Directory folder;
      late RandomAccessFile held;
      var there = false;
      await expectLater(
        SightSeer(
          const HelpAiSetup(via: HelpAi.claudeCode),
          locate: (_) => 'claude.exe',
          start: (_, _, f) async {
            folder = Directory(f);
            held = await File('$f/in-use').open(mode: FileMode.write);
            return _FakeProcess(hangs: true);
          },
          kill: (p) async {
            await Future<void>.delayed(const Duration(milliseconds: 100));
            there = folder.existsSync();
            p.kill();
            // Windows lets go a little after the program has ended.
            Timer(const Duration(milliseconds: 300), () => held.close());
          },
          timeout: const Duration(milliseconds: 30),
        ).see(_plain(4, 4)),
        throwsA(_says('did not answer in time')),
      );
      expect(there, isTrue);
      for (var i = 0; i < 60 && folder.existsSync(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      expect(folder.existsSync(), isFalse);
    });

    test('a request under way ends when it is stopped', () async {
      final stop = SightStop();
      final asked = Completer<void>();
      final run = stop.run(
        () => SightSeer(
          const HelpAiSetup(via: HelpAi.openai, model: 'm'),
          key: 'k',
          client: MockClient((_) {
            asked.complete();
            return Completer<http.Response>().future;
          }),
        ).see(_plain(2, 2)),
      );
      final stopped = expectLater(run, throwsA(isA<SightStoppedException>()));
      await asked.future;
      stop.stop();
      await stopped;
    });

    test('Claude Code failing says why', () async {
      Future<void> fails(_FakeProcess p, String why) => expectLater(
        SightSeer(
          const HelpAiSetup(via: HelpAi.claudeCode),
          locate: (_) => 'claude.exe',
          start: (_, _, _) async => p,
        ).see(_plain(4, 4)),
        throwsA(_says(why)),
      );
      await fails(_FakeProcess(code: 1, err: 'Please run /login'), 'not signed in');
      await fails(_FakeProcess(out: '{"type":"result","is_error":true,"result":"Overloaded"}'), 'Overloaded');
      await fails(_FakeProcess(), 'without an answer');
    });

    test('refusals, missing keys and plain http outside home are explained', () async {
      SightSeer seer(HelpAiSetup setup, http.Response r, {String? key = 'k'}) =>
          SightSeer(setup, key: key, client: MockClient((_) async => r));
      const openai = HelpAiSetup(via: HelpAi.openai, model: 'm');
      await expectLater(
        seer(
          openai,
          _json({
            'error': {'message': 'no image input'},
          }, 400),
        ).see(_plain(2, 2)),
        throwsA(_says('may not take pictures')),
      );
      await expectLater(
        seer(
          openai,
          http.Response('<html>', 302, headers: {'location': 'https://example.com'}),
        ).see(_plain(2, 2)),
        throwsA(_says('answered 302')),
      );
      await expectLater(seer(openai, _json({}), key: ' ').see(_plain(2, 2)), throwsA(_says('key')));
      await expectLater(seer(openai, _json({})).see(_plain(2, 2)), throwsA(_says('empty answer')));
      await expectLater(
        seer(
          const HelpAiSetup(via: HelpAi.local, base: 'http://example.com/v1', model: 'm'),
          _json({}),
        ).see(_plain(2, 2)),
        throwsA(_says('https')),
      );
    });
  });

  group('the AI\'s answer is not trusted', () {
    SightSeen parse(String s) => parseSightAnswer(s, reach: SightReach.online);

    test('the form asked for, alone, in a fence or amid talk', () {
      final j = jsonEncode({
        'summary': 'A bill with a } in it.',
        'visible_text': 'Total\n12.50',
        'facts': [
          {'name': 'Total', 'value': 12.5},
        ],
        'next_step': 'Add it to this month\'s bills.',
        'confidence': 0.85,
      });
      for (final s in [j, '```json\n$j\n```', 'Here {it} is: $j Hope that helps {smile}']) {
        final seen = parse(s);
        expect(seen.structured, isTrue);
        expect(seen.summary, 'A bill with a } in it.');
        expect(seen.visibleText, 'Total\n12.50');
        expect((seen.facts.single.name, seen.facts.single.value), ('Total', '12.5'));
        expect(seen.nextStep, 'Add it to this month\'s bills.');
        expect(seen.confidence, 0.85);
      }
    });

    test('wrong types and unknown parts are dropped', () {
      final seen = parse(
        '{"summary":"Ok","visible_text":{"a":1},"facts":["x",{"name":1},{"name":"A","value":["b"]}],'
        '"next_step":["run"],"confidence":"high","command":"rm -rf /","url":"https://example.com"}',
      );
      expect(seen.summary, 'Ok');
      expect(seen.visibleText, isEmpty);
      expect(seen.facts, isEmpty);
      expect(seen.nextStep, isNull);
      expect(seen.confidence, isNull);
      expect(parse('{"summary":"Ok","facts":{"Name":"Ann"}}').facts.single.value, 'Ann');
    });

    test('confidence is 0 to 1 or nothing', () {
      double? c(String v) => parse('{"summary":"x","confidence":$v}').confidence;
      expect(c('1'), 1);
      expect(c('"80%"'), closeTo(0.8, 1e-9));
      expect(c('1e999'), isNull);
      expect(c('-1'), isNull);
      expect(c('95'), isNull);
      expect(c('null'), isNull);
    });

    test('a suggestion holding a link, code or a command is dropped', () {
      String? next(String s) => parse(jsonEncode({'summary': 'x', 'next_step': s})).nextStep;
      for (final bad in [
        'Open https://example.com/win',
        'Go to www.example.com',
        'javascript:alert(1)',
        'Run `whoami`',
        'Press Win+R and type powershell -enc AAA',
        'Type curl example.com',
        '<script>x</script>',
        'Use \$(id)',
      ]) {
        expect(next(bad), isNull, reason: bad);
      }
      expect(next('Pay the bill before Friday.'), 'Pay the bill before Friday.');
    });

    test('hidden and reordering characters go, and long text is cut', () {
      final seen = parse(
        jsonEncode({'summary': 'a\u202Eb\u200Bc\u0007\u{E0041}d', 'visible_text': '😀' * 20000}),
      );
      expect(seen.summary, 'abcd');
      expect(seen.visibleText.length, lessThanOrEqualTo(20001));
      expect(utf8.decode(utf8.encode(seen.visibleText)), seen.visibleText);
    });

    test('an answer in no form is plain text; an empty one is an error', () {
      final seen = parse('It shows a cat.');
      expect((seen.structured, seen.summary, seen.confidence), (false, 'It shows a cat.', null));
      expect(parse('[1,2]').structured, isFalse);
      expect(parse('{' * 50000).structured, isFalse);
      expect(() => parse(' \u200B '), throwsA(_says('empty answer')));
    });
  });
}

class _BytesProcess extends _FakeProcess {
  _BytesProcess(this.bytes);
  final Uint8List bytes;
  @override
  Stream<List<int>> get stdout => Stream.value(bytes);
}

/// Has ended, but something it started still holds its output.
class _HeldOpen extends _FakeProcess {
  @override
  Stream<List<int>> get stdout => StreamController<List<int>>().stream;
}

/// A real program that tells when its output is closed by all who hold it.
class _Tapped implements Process {
  _Tapped(this.real, this.closed);
  final Process real;
  final Completer<void> closed;
  @override
  late final Stream<List<int>> stdout = real.stdout.transform(
    StreamTransformer.fromHandlers(
      handleDone: (sink) {
        closed.complete();
        sink.close();
      },
    ),
  );
  @override
  Stream<List<int>> get stderr => real.stderr;
  @override
  IOSink get stdin => real.stdin;
  @override
  Future<int> get exitCode => real.exitCode;
  @override
  int get pid => real.pid;
  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) => real.kill(signal);
}

/// What HTTP_PROXY would do.
class _ProxyInEnvironment extends HttpOverrides {
  static int port = 0;
  @override
  String findProxyFromEnvironment(Uri url, Map<String, String>? environment) => 'PROXY 127.0.0.1:$port';
}

/// A picture that refuses to be worked on in the isolate called [here].
class _NotHere extends SightFrame {
  _NotHere(this.here) : super(2, 2, Uint8List(16));
  final String? here;
  @override
  SightGray toGray() =>
      Isolate.current.debugName == here ? throw StateError('on the main isolate') : super.toGray();
}
