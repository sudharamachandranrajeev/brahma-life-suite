import 'dart:async';
import 'dart:convert';
import 'dart:io' show ContentType, HttpOverrides, HttpServer, InternetAddress, pid;
import 'dart:typed_data';

import 'package:brahma_core/brahma_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

SightFrame _frame(int shade) => SightFrame(16, 16, Uint8List(1024)..fillRange(0, 1024, shade));

class _Screen implements ScreenCapture {
  _Screen([this.unsupported]);
  @override
  final String? unsupported;
  SightFrame show = _frame(255);
  int looks = 0;
  bool ownToo = false;
  bool fails = false;
  @override
  bool get listsWindows => true;
  @override
  Future<List<SightWindow>> windows() async => [
    const SightWindow(id: 1, title: 'Notes', processId: 2),
    const SightWindow(id: 2, title: 'Prices', processId: 3),
    if (ownToo) SightWindow(id: 3, title: 'This app', processId: pid),
  ];
  @override
  Future<SightFrame> capture(SightTarget target) async {
    looks++;
    if (fails) throw SightException('It did not show itself.');
    return show;
  }
}

class _Reader implements SightReader {
  _Reader(this.says, {this.allowed});
  String says;
  final Future<bool> Function()? allowed;
  Completer<void>? hold;
  SightStop? stop;
  @override
  String get name => 'fake';
  @override
  Future<SightText> read(SightFrame frame) async {
    stop = SightStop.current;
    await hold?.future;
    if (allowed != null && !await allowed!()) throw SightConsentNeededException();
    return SightText([
      SightLine([SightWord(says, left: 0, top: 0, right: 1, bottom: 1)]),
    ]);
  }
}

class _Setup extends HelpAiSettings {
  _Setup(this.initial);
  final HelpAiSetup initial;
  @override
  Future<HelpAiSetup> build() async => initial;
}

class _Seer extends SightSeer {
  _Seer(super.setup, this.asked);
  final List<String> asked;
  static Completer<void>? hold;
  static SightReach? found;
  static SightStop? stop;
  static final frames = <SightFrame>[];
  @override
  Future<SightReach> checkReach({bool mayUseKey = false}) async => reach;
  @override
  SightReach get reach => found ?? super.reach;
  @override
  Future<SightSeen> see(SightFrame frame, {String question = ''}) async {
    asked.add(question);
    frames.add(frame);
    stop = SightStop.current;
    await hold?.future;
    return SightSeen(
      summary: 'A price list.',
      reach: reach,
      facts: const [SightFact('Tea', '2.50')],
      nextStep: 'Compare the prices.',
      confidence: 0.8,
    );
  }
}

class _Consent implements SightConsent {
  bool yes = false;
  @override
  Future<bool> given() async => yes;
  @override
  Future<void> give() async => yes = true;
  @override
  Future<void> withdraw() async => yes = false;
}

void main() {
  late _Screen screen;
  late _Reader reader;
  late _Consent consent;
  late List<String> asked;
  SightResult? result;
  var closed = false;

  setUp(() {
    screen = _Screen();
    reader = _Reader('Tea 2.50');
    consent = _Consent();
    asked = [];
    _Seer.hold = null;
    _Seer.found = null;
    _Seer.stop = null;
    _Seer.frames.clear();
    result = null;
    closed = false;
  });

  Future<void> open(
    WidgetTester tester, {
    HelpAiSetup setup = const HelpAiSetup(),
    SightReader? using,
    bool noReader = false,
    SightPicturePicker? pick,
    SightSeer Function(HelpAiSetup)? seer,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appIdentityProvider.overrideWithValue(
            const AppIdentity(id: 'vidya', name: 'Vidya', androidPackage: 'dev.brahma.vidya'),
          ),
          screenCaptureProvider.overrideWithValue(screen),
          sightReaderProvider.overrideWithValue(noReader ? null : using ?? reader),
          sightConsentProvider.overrideWithValue(consent),
          helpAiProvider.overrideWith(() => _Setup(setup)),
          sightSeerProvider.overrideWithValue((s) async => seer?.call(s) ?? _Seer(s, asked)),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  result = await showSightSheet(context, pickPicture: pick);
                  closed = true;
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.ensureVisible(find.text(label));
    await tester.pumpAndSettle();
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  testWidgets('reads the window the user picks and hands the text back, corrected', (tester) async {
    await open(tester);
    expect(screen.looks, 0);
    await tap(tester, 'Choose a window');
    await tap(tester, 'Prices');
    expect(screen.looks, 0);
    expect(find.text('Chosen: Prices'), findsOneWidget);
    await tap(tester, 'Read it now');
    expect(find.text('Tea 2.50'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Tea 2.50'), 'Tea 2.60');
    await tester.pump();
    await tap(tester, 'Use this');
    expect(closed, isTrue);
    expect(result!.text, 'Tea 2.60');
    expect(result!.seen, isNull);
  });

  testWidgets('watching shows, tells of a change, and stops with one press', (tester) async {
    await open(tester);
    await tap(tester, 'Choose a window');
    await tap(tester, 'Prices');
    await tap(tester, 'Watch for changes');
    expect(find.text('Watching Prices'), findsOneWidget);
    expect(find.textContaining('No change yet.'), findsOneWidget);
    screen.show = _frame(0);
    reader.says = 'Tea 3.00';
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.textContaining('New: Tea 3.00'), findsOneWidget);
    await tap(tester, 'Stop');
    expect(find.text('Watching Prices'), findsNothing);
    final looks = screen.looks;
    await tester.pump(const Duration(minutes: 1));
    expect(screen.looks, looks);
    // What it read last can still be used.
    await tap(tester, 'Use this');
    expect(result!.text, 'Tea 3.00');
  });

  /// Pumps while something spins, which never settles.
  Future<void> press(WidgetTester tester, String label) async {
    await tester.ensureVisible(find.text(label));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text(label));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  Future<void> watchPrices(WidgetTester tester) async {
    await tap(tester, 'Choose a window');
    await tap(tester, 'Prices');
    await tap(tester, 'Watch for changes');
  }

  testWidgets('closing the sheet stops watching', (tester) async {
    await open(tester);
    await watchPrices(tester);
    Navigator.pop(tester.element(find.text('Watching Prices')));
    await tester.pumpAndSettle();
    final looks = screen.looks;
    await tester.pump(const Duration(minutes: 1));
    expect(screen.looks, looks);
    expect(closed, isTrue);
    expect(result, isNull);
  });

  testWidgets('the whole screen can be read but not watched, and own windows are not offered', (
    tester,
  ) async {
    screen.ownToo = true;
    await open(tester);
    await tap(tester, 'Choose a window');
    expect(find.text('Prices'), findsOneWidget);
    expect(find.text('This app'), findsNothing);
    await tap(tester, 'The whole screen');
    expect(find.text('Read it now'), findsOneWidget);
    expect(find.text('Watch for changes'), findsNothing);
  });

  testWidgets('text the user changed is kept, with the newer reading on offer', (tester) async {
    await open(tester);
    await watchPrices(tester);
    await tester.enterText(find.widgetWithText(TextField, 'Tea 2.50'), 'My note');
    screen.show = _frame(0);
    reader.says = 'Tea 3.00';
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('My note'), findsOneWidget);
    await tap(tester, 'Your text was kept. Show the newer reading');
    expect(find.text('Tea 3.00'), findsOneWidget);
    expect(find.text('My note'), findsNothing);
    await tap(tester, 'Stop');
  });

  group('nothing of an earlier picture is left', () {
    Uint8List? picked;
    setUp(() => picked = Uint8List(3));

    /// Reads the window Notes, asks about it and changes its text.
    Future<void> readNotes(WidgetTester tester) async {
      await open(
        tester,
        setup: const HelpAiSetup(via: HelpAi.gemini),
        pick: () async => picked,
      );
      await tap(tester, 'Choose a window');
      await tap(tester, 'Notes');
      await tap(tester, 'Read it now');
      await tap(tester, 'Send and ask');
      expect(find.text('A price list.'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextField, 'Tea 2.50'), 'Mine');
      await tester.pump();
    }

    void expectNothing() {
      for (final text in ['Mine', 'Tea 2.50', 'A price list.', 'Send and ask', 'Use this']) {
        expect(find.text(text), findsNothing, reason: text);
      }
    }

    testWidgets('after choosing another window or the whole screen', (tester) async {
      await readNotes(tester);
      await tap(tester, 'Prices');
      expect(find.text('Chosen: Prices'), findsOneWidget);
      expectNothing();
      final shown = screen.show = _frame(0);
      reader.says = 'Tea 3.00';
      await tap(tester, 'Read it now');
      expect(find.text('Tea 3.00'), findsOneWidget);
      await tap(tester, 'Send and ask');
      expect(_Seer.frames.last, same(shown));
      await tap(tester, 'The whole screen');
      expect(find.text('Tea 3.00'), findsNothing);
      expectNothing();
    });

    testWidgets('after a capture that failed', (tester) async {
      await readNotes(tester);
      screen.fails = true;
      await tap(tester, 'Read it now');
      expect(find.textContaining('did not show itself'), findsOneWidget);
      expectNothing();
    });

    testWidgets('after a file that is no picture', (tester) async {
      await readNotes(tester);
      await tester.ensureVisible(find.text('Choose a picture'));
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(find.text('Choose a picture'));
        // The answer shows several; what is left at the end is the error.
        for (var i = 0; i < 100 && find.byType(SelectableText).evaluate().length != 1; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
          await tester.pump();
        }
      });
      await tester.pumpAndSettle();
      expect(find.byType(SelectableText), findsOneWidget);
      expectNothing();
    });

    testWidgets('after the picker was cancelled', (tester) async {
      picked = null;
      await readNotes(tester);
      await tap(tester, 'Choose a picture');
      expect(find.byType(SelectableText), findsNothing);
      expectNothing();
    });

    testWidgets('while watching cannot get its first look', (tester) async {
      await readNotes(tester);
      screen.fails = true;
      await tap(tester, 'Watch for changes');
      expect(find.text('Watching Notes'), findsOneWidget);
      expect(find.textContaining('did not show itself'), findsOneWidget);
      expectNothing();
      await tap(tester, 'Stop');
      expectNothing();
    });
  });

  for (final (what, name, key) in [('key', '', 'sk-secret'), ('name and password', 'me:pass@', null)]) {
    testWidgets('a home server gets no $what before the user asks', (tester) async {
      // A real server on this computer, through the real client.
      final old = HttpOverrides.current;
      HttpOverrides.global = null;
      addTearDown(() => HttpOverrides.global = old);
      final requests = <(String, String?)>[];
      var tags = <String, Object?>{'name': 'gemma3'};
      final server = (await tester.runAsync(() => HttpServer.bind(InternetAddress.loopbackIPv4, 0)))!;
      server.listen((r) async {
        final auth = r.headers.value('authorization');
        requests.add((r.method, auth));
        await r.drain<void>();
        r.response
          ..statusCode = auth == null ? 401 : 200
          ..headers.contentType = ContentType.json
          ..write(
            jsonEncode({
              'models': [tags],
              'choices': [
                {
                  'message': {'content': 'A cat.'},
                },
              ],
            }),
          );
        await r.response.close();
      });
      addTearDown(() => server.close(force: true));
      Future<void> until(String text) async {
        for (var i = 0; i < 300 && find.textContaining(text).evaluate().isEmpty; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
          await tester.pump();
        }
        expect(find.textContaining(text), findsOneWidget);
      }

      await open(
        tester,
        setup: HelpAiSetup(
          via: HelpAi.local,
          model: 'gemma3',
          base: 'http://${name}127.0.0.1:${server.port}/v1',
        ),
        seer: (s) => SightSeer(s, key: key),
      );
      await tap(tester, 'The whole screen');
      await press(tester, 'Read it now');
      await until('not known yet');
      expect(requests, [('GET', null)]);

      // It turns out to pass pictures on: told, and nothing but the check sent.
      tags = {'name': 'gemma3', 'remote_host': 'https://example.com'};
      await press(tester, 'Send and ask');
      await until('The picture was not sent');
      expect(requests.map((r) => r.$1), isNot(contains('POST')));
      expect(requests.last.$2, isNotNull);

      tags = {'name': 'gemma3'};
      await press(tester, 'Send and ask');
      await until('A cat.');
      expect(requests.where((r) => r.$1 == 'POST'), hasLength(1));
      await tester.pumpAndSettle();
    });
  }

  testWidgets('says plainly what is sent', (tester) async {
    await open(tester);
    expect(find.textContaining('No picture or text is sent unless you ask an AI'), findsOneWidget);
    expect(find.text('Stop using Google ML Kit'), findsNothing);
  });

  testWidgets('an answer about a picture no longer shown is dropped', (tester) async {
    await open(tester, setup: const HelpAiSetup(via: HelpAi.gemini));
    await watchPrices(tester);
    final hold = _Seer.hold = Completer();
    await press(tester, 'Send and ask');
    expect(asked, hasLength(1));
    screen.show = _frame(0);
    reader.says = 'Tea 3.00';
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    hold.complete();
    await tester.pumpAndSettle();
    expect(find.text('A price list.'), findsNothing);
    expect(find.textContaining('picture changed while the AI was answering'), findsOneWidget);
    await tap(tester, 'Stop');
  });

  testWidgets('closing during a read or a question ends it quietly', (tester) async {
    await open(tester, setup: const HelpAiSetup(via: HelpAi.gemini));
    await tap(tester, 'The whole screen');
    await tap(tester, 'Read it now');
    final asking = _Seer.hold = Completer();
    await press(tester, 'Send and ask');
    expect(_Seer.stop!.stopped, isFalse);
    Navigator.pop(tester.element(find.text('Read a picture or the screen')));
    await tester.pumpAndSettle();
    expect(_Seer.stop!.stopped, isTrue);
    asking.complete();
    await tester.pumpAndSettle();

    final reading = reader.hold = Completer();
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tap(tester, 'The whole screen');
    await press(tester, 'Read it now');
    Navigator.pop(tester.element(find.text('Read a picture or the screen')));
    await tester.pumpAndSettle();
    expect(reader.stop!.stopped, isTrue);
    reading.complete();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(result, isNull);
  });

  testWidgets('Android without the ML Kit package says so and does not speak of Google', (tester) async {
    await open(tester, using: MlKitSightReader(consent: () async => fail('asked')));
    expect(find.textContaining('Google'), findsNothing);
    await tap(tester, 'The whole screen');
    await tap(tester, 'Read it now');
    expect(find.textContaining('not available in this app'), findsOneWidget);
    expect(find.text('Before the first picture'), findsNothing);
  });

  testWidgets('a server that starts passing pictures on is not sent one until the user has been told', (
    tester,
  ) async {
    await open(
      tester,
      setup: const HelpAiSetup(via: HelpAi.local, model: 'gemma3'),
    );
    await tap(tester, 'The whole screen');
    await tap(tester, 'Read it now');
    expect(find.textContaining('may pass it on'), findsOneWidget);
    _Seer.found = SightReach.online;
    await tap(tester, 'Ask');
    expect(asked, isEmpty);
    expect(find.textContaining('The picture was not sent'), findsOneWidget);
    expect(find.textContaining('sent to an online service'), findsOneWidget);
    await tap(tester, 'Send and ask');
    expect(asked, hasLength(1));
  });

  testWidgets('a server that passes pictures on is said to be online', (tester) async {
    _Seer.found = SightReach.online;
    await open(
      tester,
      setup: const HelpAiSetup(via: HelpAi.local, model: 'gemma3'),
    );
    await tap(tester, 'The whole screen');
    await tap(tester, 'Read it now');
    expect(find.textContaining('sent to an online service'), findsOneWidget);
    expect(find.text('Send and ask'), findsOneWidget);
  });

  testWidgets('says where the picture goes before the AI is asked', (tester) async {
    await open(tester, setup: const HelpAiSetup(via: HelpAi.gemini));
    await tap(tester, 'The whole screen');
    await tap(tester, 'Read it now');
    expect(find.textContaining('sent to an online service'), findsOneWidget);
    expect(asked, isEmpty);
    await tester.enterText(find.widgetWithText(TextField, 'What do you want to know?'), 'Which is cheaper?');
    await tap(tester, 'Send and ask');
    expect(asked, ['Which is cheaper?']);
    expect(find.text('A price list.'), findsOneWidget);
    expect(find.text('Tea: 2.50'), findsOneWidget);
    expect(find.text('Suggestion: Compare the prices.'), findsOneWidget);
    expect(find.textContaining('80% sure'), findsOneWidget);
    await tap(tester, 'Use this');
    expect(result!.seen!.summary, 'A price list.');
  });

  testWidgets('an AI server on this computer says so, and that it may pass the picture on', (tester) async {
    await open(
      tester,
      setup: const HelpAiSetup(via: HelpAi.local, model: 'gemma3'),
    );
    await tap(tester, 'The whole screen');
    await tap(tester, 'Read it now');
    expect(find.textContaining('may pass it on'), findsOneWidget);
    expect(find.text('Ask'), findsOneWidget);
  });

  testWidgets('an AI that takes no pictures says so and offers another', (tester) async {
    await open(tester);
    await tap(tester, 'The whole screen');
    await tap(tester, 'Read it now');
    expect(find.textContaining('chat website can\'t be sent a picture'), findsOneWidget);
    expect(find.text('Send and ask'), findsNothing);
    expect(find.text('Change AI'), findsOneWidget);
  });

  testWidgets('Android asks before the first read, and not again', (tester) async {
    final hello = _Reader('Hello', allowed: () => consent.given());
    await open(
      tester,
      using: MlKitSightReader(consent: consent.given, recognise: hello.read),
    );
    expect(find.textContaining('tells Google that it was used'), findsOneWidget);
    expect(find.textContaining('Nothing is saved or sent'), findsNothing);
    // The sheet shows it is busy behind the question, so nothing settles.
    Future<void> press(String label) async {
      await tester.tap(find.text(label));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
    }

    await tap(tester, 'The whole screen');
    await press('Read it now');
    expect(find.text('Before the first picture'), findsOneWidget);
    await press('Not now');
    expect(consent.yes, isFalse);
    expect(find.text('Hello'), findsNothing);
    await press('Read it now');
    await press('Use it');
    expect(consent.yes, isTrue);
    expect(find.text('Hello'), findsOneWidget);
    await press('Read it now');
    expect(find.text('Before the first picture'), findsNothing);
    // It can be taken back, and is then asked again.
    await tap(tester, 'Stop using Google ML Kit');
    expect(consent.yes, isFalse);
    expect(find.text('Stop using Google ML Kit'), findsNothing);
    await press('Read it now');
    expect(find.text('Before the first picture'), findsOneWidget);
    await press('Not now');
  });

  testWidgets('no text reader and no screen capture are both explained', (tester) async {
    screen = _Screen('Take a screenshot and choose it.');
    await open(tester, noReader: true, pick: () async => null);
    expect(find.text('Take a screenshot and choose it.'), findsOneWidget);
    expect(find.text('Choose a window'), findsNothing);
    expect(find.text('Choose a picture'), findsOneWidget);
    screen = _Screen();
    await tester.pumpWidget(const SizedBox());
    await open(tester, noReader: true);
    await tap(tester, 'The whole screen');
    await tap(tester, 'Read it now');
    expect(find.text(sightNoReader), findsOneWidget);
  });

  testWidgets('reads a picture from the app\'s own picker', (tester) async {
    final png = (await tester.runAsync(() => _frame(200).toPng()))!;
    await open(tester, pick: () async => png);
    await tester.runAsync(() async {
      await tester.tap(find.text('Choose a picture'));
      // Decoding is real work outside the test's clock.
      for (var i = 0; i < 100 && find.text('Tea 2.50').evaluate().isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();
    expect(find.text('Tea 2.50'), findsOneWidget);
  });
}
