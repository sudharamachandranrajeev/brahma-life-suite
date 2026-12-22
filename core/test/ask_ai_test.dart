import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:brahma_core/brahma_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _Setup extends HelpAiSettings {
  _Setup(this.initial);
  final HelpAiSetup initial;
  @override
  Future<HelpAiSetup> build() async => initial;
}

/// The app's own settings, in memory.
class _Db extends Fake implements SyncedDatabase {
  final settings = <String, String>{};
  @override
  Future<String?> localSetting(String key) async => settings[key];
  @override
  Future<void> setLocalSetting(String key, String value) async {
    if (full) throw StateError('disk full');
    settings[key] = value;
  }

  bool full = false;
}

class _Session extends Fake implements CoreSession {
  @override
  final _Db db = _Db();
}

/// A program that only exists here.
class _Program extends Fake implements Process {
  _Program({this.out = '', this.hangs = false});
  final String out;
  final bool hangs;
  final given = <int>[];
  final _done = Completer<int>();
  bool killed = false;
  @override
  int get pid => 1;
  @override
  Stream<List<int>> get stdout => Stream.value(utf8.encode(out));
  @override
  Stream<List<int>> get stderr => const Stream.empty();
  @override
  Future<int> get exitCode => _done.future;
  @override
  late final IOSink stdin = IOSink(_Input(this));
  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) {
    killed = true;
    if (!_done.isCompleted) _done.complete(-1);
    return true;
  }
}

class _Input implements StreamConsumer<List<int>> {
  _Input(this.to);
  final _Program to;
  @override
  Future<void> addStream(Stream<List<int>> stream) => stream.forEach(to.given.addAll);
  @override
  Future<void> close() async {
    if (!to.hangs) to._done.complete(0);
  }
}

const _hints = {
  'nav.home': 'Your day.',
  'page.home': 'Three quests a day.',
  'action.focus': 'A quiet timer.',
};

const _turn = <HelpTurn>[(user: true, text: 'How do I sync?')];

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

void main() {
  test('the guide holds the screens, page tips, buttons and the shared parts', () {
    final p = helpSystemPrompt(app: 'Vidya', hints: _hints);
    expect(p, contains('- home: Your day.'));
    expect(p, contains('- home: Three quests a day.'));
    expect(p, contains('- action.focus: A quiet timer.'));
    expect(p, contains('Sync setup wizard'));
    expect(p, contains('Never ask for passwords'));
    expect(
      helpQuestion(question: 'What now?', screen: 'Home', topic: 'Three quests a day.'),
      'I am on the Home screen.\nIt says: Three quests a day.\nWhat now?',
    );
  });

  test('chat websites open with the question, except Gemini, which takes none', () {
    final long = 'x' * 3000;
    final gpt = chatLink(chatSites[0], 'How do I sync?');
    expect(gpt.host, 'chatgpt.com');
    expect(gpt.queryParameters['q'], 'How do I sync?');
    expect(chatLink(chatSites[1], long).queryParameters['q']!.length, lessThan(1900));
    expect(chatLink(chatSites[2], 'How?').hasQuery, isFalse);
  });

  test('the setup reads back, with each service\'s defaults', () {
    final s = HelpAiSetup.fromJson(
      jsonDecode(jsonEncode(const HelpAiSetup(via: HelpAi.local, base: 'http://10.0.0.5:11434/v1').toJson())),
    );
    expect(s.via, HelpAi.local);
    expect(s.effectiveBase, 'http://10.0.0.5:11434/v1');
    expect(HelpAiSetup.fromJson('junk').via, HelpAi.chat);
    expect(const HelpAiSetup(via: HelpAi.anthropic).effectiveModel, 'claude-opus-5-5');
  });

  test('Gemini gets the guide as the system instruction and its key in a header', () async {
    late http.Request sent;
    final asker = HelpAsker(
      const HelpAiSetup(via: HelpAi.gemini),
      key: ' k1 ',
      client: MockClient((r) async {
        sent = r;
        return _json({
          'candidates': [
            {
              'content': {
                'parts': [
                  {'text': 'Open '},
                  {'text': 'Settings.'},
                ],
              },
            },
          ],
        });
      }),
    );
    expect(await asker.ask('GUIDE', _turn), 'Open Settings.');
    expect(sent.url.path, endsWith('/models/gemini-3.5-flash-lite:generateContent'));
    expect(sent.headers['x-goog-api-key'], 'k1');
    final body = jsonDecode(sent.body) as Map;
    expect(jsonEncode(body['system_instruction']), contains('GUIDE'));
    expect((body['contents'] as List).single['role'], 'user');
  });

  test('Claude by API key: low effort, server-side fallbacks, refusals reported', () async {
    late http.Request sent;
    var refuse = false;
    final asker = HelpAsker(
      const HelpAiSetup(via: HelpAi.anthropic),
      key: 'sk',
      client: MockClient((r) async {
        sent = r;
        return _json({
          'stop_reason': refuse ? 'refusal' : 'end_turn',
          'content': [
            {'type': 'thinking', 'thinking': ''},
            {'type': 'text', 'text': 'Settings > Sync.'},
          ],
        });
      }),
    );
    expect(await asker.ask('GUIDE', _turn), 'Settings > Sync.');
    expect(sent.headers['x-api-key'], 'sk');
    expect(sent.headers['anthropic-beta'], 'server-side-fallback-2026-07-01');
    final body = jsonDecode(sent.body) as Map;
    expect(body['model'], 'claude-opus-5-5');
    expect(body['output_config'], {'effort': 'low'});
    expect(body['fallbacks'], 'default');
    expect(body.containsKey('temperature'), isFalse);
    refuse = true;
    await expectLater(asker.ask('GUIDE', _turn), throwsA(isA<AskAiException>()));
  });

  test('a local server may be plain http at home, never on the internet', () async {
    final client = MockClient(
      (r) async => _json({
        'choices': [
          {
            'message': {'content': 'Tap Sync now.'},
          },
        ],
      }),
    );
    HelpAsker local(String base) => HelpAsker(
      HelpAiSetup(via: HelpAi.local, base: base, model: 'gemma3'),
      client: client,
    );
    expect(await local('http://192.168.1.4:11434/v1').ask('G', _turn), 'Tap Sync now.');
    expect(await local('http://localhost:1234/v1/').ask('G', _turn), 'Tap Sync now.');
    await expectLater(
      local('http://example.com/v1').ask('G', _turn),
      throwsA(isA<AskAiException>().having((e) => e.message, 'message', contains('https'))),
    );
  });

  test('keys are needed, and a refused key says so', () async {
    final none = HelpAsker(const HelpAiSetup(via: HelpAi.openai, model: 'm'));
    await expectLater(
      none.ask('G', _turn),
      throwsA(isA<AskAiException>().having((e) => e.message, 'message', contains('key first'))),
    );
    final bad = HelpAsker(
      const HelpAiSetup(via: HelpAi.openai, model: 'm'),
      key: 'bad',
      client: MockClient(
        (r) async => _json({
          'error': {'message': 'Incorrect API key'},
        }, 401),
      ),
    );
    await expectLater(
      bad.ask('G', _turn),
      throwsA(isA<AskAiException>().having((e) => e.message, 'message', contains('Incorrect API key'))),
    );
  });

  test('a name and password in the server\'s address are not shown', () async {
    Future<void> says(String base, String part) => expectLater(
      HelpAsker(
        HelpAiSetup(via: HelpAi.local, base: base, model: 'm'),
        client: MockClient((_) => throw const SocketException('down')),
      ).ask('G', _turn),
      throwsA(
        isA<AskAiException>().having(
          (e) => e.message,
          'message',
          allOf(contains(part), isNot(contains('me:')), isNot(contains('ss@'))),
        ),
      ),
    );
    await says('http://me:pa%40ss@localhost:1/v1', 'at http://localhost:1/v1.');
    // An @ that is not written as %40 makes it no address at all.
    await says('http://me:pa@ss@localhost:1/v1', 'not a server address');
  });

  test('a key is never quoted: not an odd one, nor by errors from below or the service', () async {
    Future<void> says(String key, Future<http.Response> Function(http.Request) reply, String part) async {
      final asker = HelpAsker(
        const HelpAiSetup(via: HelpAi.openai, model: 'm'),
        key: key,
        client: MockClient(reply),
      );
      final fixed = throwsA(
        isA<AskAiException>().having(
          (e) => e.message,
          'message',
          allOf(contains(part), isNot(contains('secret'))),
        ),
      );
      await expectLater(asker.ask('G', _turn), fixed);
      await expectLater(asker.models(), fixed);
    }

    await says('sk-secret\u2013x', (_) async => fail('sent'), 'character that keys never have');
    await says('sk-secret\nx', (_) async => fail('sent'), 'character that keys never have');
    await says('sk-secret', (_) => throw const FormatException('sk-secret'), 'could not be reached');
    await says('sk-secret', (_) => throw http.ClientException('sk-secret'), 'could not be reached');
    await says(
      'sk-secret',
      (_) async => _json({
        'error': {'message': 'Bad key sk-secret'},
      }, 401),
      '(key)',
    );
  });

  group('the command-line tools', () {
    Future<void> goes(Directory folder) async {
      for (var i = 0; i < 100 && folder.existsSync(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(folder.existsSync(), isFalse);
    }

    for (final via in [HelpAi.claudeCode, HelpAi.codex]) {
      final claude = via == HelpAi.claudeCode;
      test('${via.name} gets the same as ever, in a folder that goes away', () async {
        final p = _Program(out: jsonEncode({'is_error': false, 'result': 'Open Sync é.'}));
        late List<String> args;
        late Directory folder;
        final said = await HelpAsker(
          HelpAiSetup(via: via, model: 'm'),
          locate: (name) => '$name.exe',
          start: (exe, a, f) async {
            expect(exe, claude ? 'claude.exe' : 'codex.exe');
            args = a;
            folder = Directory(f);
            if (!claude) File(a[a.indexOf('-o') + 1]).writeAsStringSync('Open Sync é.');
            return p;
          },
        ).ask('GUIDE é', _turn);
        expect(said, 'Open Sync é.');
        expect(
          args,
          claude
              ? [
                  ...['-p', '--output-format', 'json', '--model', 'm', '--system-prompt', 'GUIDE é'],
                  ...['--tools', '', '--no-session-persistence', '--strict-mcp-config'],
                  ...['--setting-sources', 'project'],
                ]
              : [
                  ...['exec', '--skip-git-repo-check', '--ephemeral', '--sandbox', 'read-only'],
                  ...['-o', '${folder.path}${Platform.pathSeparator}answer.txt', '-m', 'm', '-'],
                ],
        );
        expect(utf8.decode(p.given), claude ? 'User: How do I sync?' : 'GUIDE é\n\nUser: How do I sync?');
        await goes(folder);
      });

      test('${via.name} is ended when it takes too long, before its folder goes', () async {
        final p = _Program(hangs: true);
        late Directory folder;
        var there = false;
        await expectLater(
          HelpAsker(
            HelpAiSetup(via: via),
            locate: (name) => '$name.exe',
            start: (_, _, f) async {
              folder = Directory(f);
              return p;
            },
            kill: (p) async {
              await Future<void>.delayed(const Duration(milliseconds: 100));
              there = folder.existsSync();
              p.kill();
            },
            toolTimeout: const Duration(milliseconds: 30),
          ).ask('G', _turn),
          throwsA(
            isA<AskAiException>().having((e) => e.message, 'message', contains('did not answer in time')),
          ),
        );
        expect(p.killed, isTrue);
        expect(there, isTrue);
        await goes(folder);
      });
    }
  });

  group('the command-line tools, when it goes wrong', () {
    Future<String> ask(HelpAi via, SightStartIn start) => HelpAsker(
      HelpAiSetup(via: via),
      locate: (name) => '$name.exe',
      start: start,
      kill: (p) async => p.kill(),
      toolTimeout: const Duration(milliseconds: 100),
    ).ask('SECRET GUIDE', _turn);

    test('an answer Codex wrote before the time was up is used', () async {
      Future<Process> start(String _, List<String> a, String _, String said) async {
        File(a[a.indexOf('-o') + 1]).writeAsStringSync(said);
        return _Program(hangs: true);
      }

      expect(await ask(HelpAi.codex, (e, a, f) => start(e, a, f, 'Open Sync.')), 'Open Sync.');
      await expectLater(
        ask(HelpAi.codex, (e, a, f) => start(e, a, f, ' ')),
        throwsA(isA<AskAiException>().having((e) => e.message, 'message', contains('in time'))),
      );
    });

    test('a stop is a stop, whatever Codex wrote', () async {
      final started = Completer<void>();
      final asked = HelpAsker(
        const HelpAiSetup(via: HelpAi.codex),
        locate: (name) => '$name.exe',
        start: (_, a, _) async {
          File(a[a.indexOf('-o') + 1]).writeAsStringSync('Open Sync.');
          started.complete();
          return _Program(hangs: true);
        },
        kill: (p) async => p.kill(),
      ).ask('G', _turn);
      final stopped = expectLater(asked, throwsA(isA<AskAiException>()));
      await started.future;
      await stopSightTools();
      await stopped;
    });

    for (final via in [HelpAi.claudeCode, HelpAi.codex]) {
      test('${via.name} that cannot start does not show the command', () async {
        await expectLater(
          ask(via, (exe, args, _) => throw ProcessException(exe, args, 'no such file', 2)),
          throwsA(
            isA<AskAiException>()
                .having((e) => e.message, 'message', contains('could not be started'))
                .having((e) => '$e', 'text', isNot(contains('SECRET'))),
          ),
        );
      });
    }
  });

  group('a home server\'s key stays with its address', () {
    const app = AppIdentity(id: 'vidya', name: 'Vidya', androidPackage: 'dev.brahma.vidya');
    const saved = HelpAiSetup(via: HelpAi.local, base: 'http://localhost:11434/v1', model: 'm');
    late KeyVault vault;
    late _Session session;
    late List<(String, String?)> sent;

    setUp(() async {
      vault = KeyVault(MemorySecretStore(), app);
      session = _Session();
      sent = [];
      await vault.setAiKey('local', 'sk-old');
      session.db.settings['ai.help'] = jsonEncode(saved.toJson());
    });

    Future<void> openSetup(WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appIdentityProvider.overrideWithValue(app),
            keyVaultProvider.overrideWithValue(vault),
            coreSessionProvider.overrideWithValue(session),
            helpAskerProvider.overrideWithValue(
              (s) async => HelpAsker(
                s,
                key: await vault.aiKey(s.via.name),
                client: MockClient((r) async {
                  sent.add((r.url.host, r.headers['authorization']));
                  return _json({
                    'data': [
                      {'id': 'm'},
                    ],
                  });
                }),
              ),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Consumer(
                builder: (context, ref, _) => TextButton(
                  onPressed: ref.watch(helpAiProvider).hasValue ? () => showAskAiSetup(context) : null,
                  child: const Text('Set up'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Set up'));
      await tester.pumpAndSettle();
    }

    Future<void> tap(WidgetTester tester, String label) async {
      await tester.ensureVisible(find.text(label));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    testWidgets('another address is asked for its own, and the old one goes', (tester) async {
      await openSetup(tester);
      expect(find.textContaining('A key is kept'), findsOneWidget);
      await tap(tester, 'Check');
      expect(sent, [('localhost', 'Bearer sk-old')]);
      sent.clear();
      await tester.enterText(find.widgetWithText(TextField, 'Server address'), 'http://192.168.1.9:11434/v1');
      await tester.pumpAndSettle();
      expect(find.textContaining('for another address'), findsOneWidget);
      await tap(tester, 'Check');
      expect(sent, [('192.168.1.9', null)]);
      await tap(tester, 'Save');
      expect(await vault.aiKey('local'), isNull);
      expect(session.db.settings['ai.help'], contains('192.168.1.9'));
    });

    testWidgets('the same address keeps it, and a new key is kept for a new address', (tester) async {
      await openSetup(tester);
      await tester.enterText(find.widgetWithText(TextField, 'Model'), 'other');
      await tap(tester, 'Save');
      expect(await vault.aiKey('local'), 'sk-old');
      await tester.tap(find.text('Set up'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Server address'), 'http://192.168.1.9:11434/v1');
      await tester.enterText(find.widgetWithText(TextField, 'Key (only if the server needs one)'), 'sk-new');
      await tap(tester, 'Save');
      expect(await vault.aiKey('local'), 'sk-new');
    });

    test('settings that cannot be read count as none saved', () async {
      final container = ProviderContainer(
        overrides: [
          appIdentityProvider.overrideWithValue(app),
          keyVaultProvider.overrideWithValue(vault),
          coreSessionProvider.overrideWithValue(session),
        ],
      );
      addTearDown(container.dispose);
      session.db.settings['ai.help'] = '{broken';
      await vault.setAiKey('gemini', 'g');
      final settings = container.read(helpAiProvider.notifier);
      await settings.save(const HelpAiSetup(via: HelpAi.gemini)).timeout(const Duration(seconds: 5));
      expect(await vault.aiKey('gemini'), 'g');
      session.db.settings['ai.help'] = '{broken';
      await settings.save(saved).timeout(const Duration(seconds: 5));
      expect(await vault.aiKey('local'), isNull);
      expect(jsonDecode(session.db.settings['ai.help']!), saved.toJson());
    });

    test('a setting that cannot be saved leaves no key beside the wrong address', () async {
      final container = ProviderContainer(
        overrides: [
          appIdentityProvider.overrideWithValue(app),
          keyVaultProvider.overrideWithValue(vault),
          coreSessionProvider.overrideWithValue(session),
        ],
      );
      addTearDown(container.dispose);
      session.db.full = true;
      final settings = container.read(helpAiProvider.notifier);
      // Same address: the working key stays.
      await expectLater(settings.save(saved, key: 'sk-new'), throwsStateError);
      expect(await vault.aiKey('local'), 'sk-old');
      const moved = HelpAiSetup(via: HelpAi.local, base: 'http://192.168.1.9:11434/v1', model: 'm');
      await expectLater(settings.save(moved, key: 'sk-new'), throwsStateError);
      expect(await vault.aiKey('local'), isNull);
      expect(jsonDecode(session.db.settings['ai.help']!), saved.toJson());
    });

    test('what counts as the same server', () {
      HelpAiSetup at(String base) => HelpAiSetup(via: HelpAi.local, base: base);
      expect(at('').keepsKeyOf(saved), isTrue);
      expect(at(' http://localhost:11434/v1/ ').keepsKeyOf(saved), isTrue);
      expect(at('http://localhost:1234/v1').keepsKeyOf(saved), isFalse);
      // Where the kept key belongs is not known any more.
      expect(saved.keepsKeyOf(const HelpAiSetup(via: HelpAi.gemini)), isFalse);
      expect(const HelpAiSetup(via: HelpAi.gemini).keepsKeyOf(saved), isTrue);
    });
  });

  Future<void> open(WidgetTester tester, HelpAiSetup setup, {http.Client? client}) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appIdentityProvider.overrideWithValue(
            const AppIdentity(id: 'vidya', name: 'Vidya', androidPackage: 'dev.brahma.vidya'),
          ),
          hintTextsProvider.overrideWithValue(_hints),
          helpAiProvider.overrideWith(() => _Setup(setup)),
          helpAskerProvider.overrideWithValue((s) async => HelpAsker(s, key: 'k', client: client)),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => const AskAiButton(screen: 'Home', topic: 'Tip'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Ask AI'));
    await tester.pumpAndSettle();
  }

  testWidgets('with no setup, Ask AI hands the question to a chat website', (tester) async {
    await open(tester, const HelpAiSetup());
    expect(find.text('Answers from: A chat website'), findsOneWidget);
    expect(find.text('Ask ChatGPT'), findsOneWidget);
    expect(find.text('Ask Claude'), findsOneWidget);
    expect(find.text('Ask Gemini'), findsOneWidget);
    expect(find.byIcon(Icons.send), findsNothing);
  });

  testWidgets('with an AI set up, the answer appears in the dialog', (tester) async {
    late String asked;
    await open(
      tester,
      const HelpAiSetup(via: HelpAi.gemini),
      client: MockClient((r) async {
        asked = r.body;
        return _json({
          'candidates': [
            {
              'content': {
                'parts': [
                  {'text': 'Choose Learn, then New program.'},
                ],
              },
            },
          ],
        });
      }),
    );
    await tester.enterText(find.byType(TextField), 'How do I start a course?');
    await tester.tap(find.byIcon(Icons.send));
    await tester.pumpAndSettle();
    expect(find.text('Choose Learn, then New program.'), findsOneWidget);
    expect(asked, contains('I am on the Home screen'));
    expect(asked, contains('How do I start a course?'));
  });
}
