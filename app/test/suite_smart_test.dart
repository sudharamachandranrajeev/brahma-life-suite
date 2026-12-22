// What the suite tells learning and workflows, what workflows may do in it,
// and the windows it watches.
import 'package:brahma/app/app_prefs.dart';
import 'package:brahma/app/providers.dart';
import 'package:brahma/app/sight_watches.dart';
import 'package:brahma/app/suite_actions.dart';
import 'package:brahma/app/suite_events.dart';
import 'package:brahma/app/suite_notes.dart';
import 'package:brahma/app/workflow_help.dart';
import 'package:brahma_core/brahma_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'dart:async';
import 'dart:io' show pid;

import 'smart_support.dart';

/// Keeps every report instead of acting on it.
class _Recorder implements Learning {
  final seen = <Observation>[];
  bool Function()? wanted;
  @override
  Future<List<String>> report(Observation o, {bool Function()? wanted}) async {
    seen.add(o);
    this.wanted = wanted;
    return const [];
  }
}

Workflow _workflow(
  List<WorkflowStep> steps, {
  WorkflowTrigger trigger = const SeenTrigger(source: SuiteEvents.sight, kind: SuiteEvents.textSent),
}) => Workflow(id: 'w1', name: 'Mine', trigger: trigger, steps: steps);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Smart smart;
  late ProviderContainer container;

  void start({HelpAiSetup setup = const HelpAiSetup(), bool locked = false, FakeDb? db}) {
    smart = Smart(setup: setup, locked: locked, db: db);
    container = smart.container();
    addTearDown(container.dispose);
    addTearDown(smart.clock.dispose);
  }

  group('reports', () {
    test('taps count as the user\'s, text from a screen or picture never does', () async {
      smart = Smart();
      final recorder = _Recorder();
      container = ProviderContainer(
        overrides: [...smart.overrides, learningProvider.overrideWithValue(recorder)],
      );
      addTearDown(container.dispose);
      final reporter = container.read(suiteReporterProvider);
      await reporter.openedApp('Artha');
      await reporter.pinnedApp('Artha', pinned: true);
      await reporter.showedApp('Artha', shown: false);
      await reporter.choseResult('art', 'Artha');
      expect(recorder.seen.map((o) => o.byUser), everyElement(isTrue));
      expect(recorder.seen.map((o) => o.source), everyElement(SuiteEvents.brahma));
      expect(recorder.seen.map((o) => o.id).toSet(), hasLength(4), reason: 'same instant, own ids');

      recorder.seen.clear();
      await reporter.sentText('I like tea');
      await reporter.windowChanged(1, 'Prices', added: ['I like tea'], removed: const []);
      await reporter.pictureChanged(1, 'Prices');
      expect(recorder.seen.map((o) => o.byUser), everyElement(isFalse));
      expect(recorder.seen.map((o) => o.source), everyElement(SuiteEvents.sight));
      expect(recorder.seen.map((o) => o.sensitivity), everyElement(Sensitivity.personal));
    });

    test('a choice is learned, words on a screen are not', () async {
      start();
      final reporter = container.read(suiteReporterProvider);
      for (var i = 0; i < 4; i++) {
        await reporter.sentText('I like tea. My name is Someone.');
      }
      expect((await container.read(knowledgeProvider.future)).items, isEmpty);
      for (var i = 0; i < 4; i++) {
        smart.now = smart.now.add(const Duration(days: 1));
        await reporter.pinnedApp('Artha', pinned: true);
      }
      final items = container.read(knowledgeProvider).value!.items;
      expect(items.single.topic.toLowerCase(), contains('artha on home'));
    });
  });

  group('suite actions', () {
    test('only a note and opening an app run without asking', () {
      start();
      final asks = {for (final a in container.read(workflowActionsProvider)) a.id: a.effects};
      expect(asks, {
        'brahma.showNote': <ActionEffect>{},
        'brahma.openApp': <ActionEffect>{},
        'brahma.copyText': {ActionEffect.important},
        'brahma.remember': {ActionEffect.important},
        'brahma.askAi': {ActionEffect.leavesDevice},
      });
    });

    test('a hosted app\'s own actions are offered too', () {
      final action = WorkflowAction(
        id: 'artha.addReceipt',
        label: 'Add a receipt',
        effects: const {},
        run: (_, _) async => null,
      );
      smart = Smart(
        apps: [
          dummyApp('artha', 'Artha', actions: [action]),
        ],
      );
      container = smart.container();
      addTearDown(container.dispose);
      expect(container.read(workflowActionsProvider).map((a) => a.id), contains('artha.addReceipt'));
    });

    test('a note from a workflow stays after a restart until it is cleared', () async {
      start();
      final engine = container.read(workflowProvider.notifier);
      await container.read(workflowProvider.future);
      await engine.save(
        _workflow([
          const WorkflowStep('brahma.showNote', {'text': StepValue.text()}),
        ]),
      );
      final runs = await container.read(suiteReporterProvider).sentText('Parcel delivered');
      expect(runs, hasLength(1));
      expect((await container.read(suiteNotesProvider.future)).single.text, 'Parcel delivered');

      final db = smart.db;
      start(db: db);
      final note = (await container.read(suiteNotesProvider.future)).single;
      expect(note.text, 'Parcel delivered');
      await container.read(suiteNotesProvider.notifier).remove(note.id);
      expect(container.read(suiteNotesProvider).value, isEmpty);
    });

    test('nothing is copied before Yes, and never after No', () async {
      start();
      String? copied;
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
      final engine = container.read(workflowProvider.notifier);
      await container.read(workflowProvider.future);
      await engine.save(
        _workflow([
          const WorkflowStep('brahma.copyText', {'text': StepValue.text()}),
        ]),
      );
      final reporter = container.read(suiteReporterProvider);
      await reporter.sentText('one');
      expect(container.read(workflowProvider).value!.waiting, hasLength(1));
      expect(copied, isNull);
      await engine.decline(container.read(workflowProvider).value!.waiting.single.id);
      expect(copied, isNull);
      smart.pastQuietTime();
      await reporter.sentText('two');
      await engine.approve(container.read(workflowProvider).value!.waiting.single.id);
      expect(copied, 'two');
    });

    /// What the approval card does with a yes: it notes what it showed.
    Future<void> noteShown() async {
      final asked = container.read(workflowProvider).value!.waiting.single;
      final known = await container.read(knowledgeProvider.future);
      final ai = await container.read(helpAiProvider.future);
      final also = learnedFor(known, ai, asked.values[askQuestionLabel]!, smart.now);
      container.read(learnedShownProvider).saidYes(asked, also.used);
    }

    Future<void> ask(Map<String, StepValue> extra, {FutureOr<void> Function()? beforeYes}) async {
      final engine = container.read(workflowProvider.notifier);
      await container.read(helpAiProvider.future);
      await container.read(workflowProvider.future);
      await engine.save(
        _workflow([
          WorkflowStep('brahma.askAi', {
            'question': const StepValue.fixed('What does tea cost?'),
            'text': const StepValue.text(),
            ...extra,
          }),
        ]),
      );
      await container.read(suiteReporterProvider).sentText('Tea 2.50');
      expect(smart.sent, isEmpty, reason: 'nothing leaves before Yes');
      if (extra.containsKey('notes')) await noteShown();
      await beforeYes?.call();
      await engine.approve(container.read(workflowProvider).value!.waiting.single.id);
    }

    test('an online AI gets only the learned items switched on for it', () async {
      start(setup: const HelpAiSetup(via: HelpAi.anthropic));
      await container.read(knowledgeProvider.future);
      final known = container.read(knowledgeProvider.notifier);
      await known.remember(KnowledgeKind.fact, 'I drink green tea');
      await known.remember(KnowledgeKind.fact, 'I owe my brother money');
      final open = container.read(knowledgeProvider).value!.items;
      await known.setOnline(open.firstWhere((i) => i.sentence.contains('green')).id, true);

      await ask({'notes': const StepValue.fixed('Yes')});
      expect(smart.sent.single, allOf(contains('Tea 2.50'), contains('green tea')));
      expect(smart.sent.single, isNot(contains('brother')));
      expect((await container.read(suiteNotesProvider.future)).single.text, 'It costs 2.50.');
    });

    const local = HelpAiSetup(via: HelpAi.local, base: 'http://127.0.0.1:11434/v1', model: 'llama3');

    test('a local AI gets every item only after the user said it keeps questions at home', () async {
      start(setup: local);
      await container.read(knowledgeProvider.future);
      final known = container.read(knowledgeProvider.notifier);
      await known.remember(KnowledgeKind.fact, 'I drink green tea');
      await ask({'notes': const StepValue.fixed('Yes')});
      expect(smart.sent.single, isNot(contains('green tea')));

      smart.sent.clear();
      smart.pastQuietTime();
      await known.confirmLocalAi(LocalAi.of(local)!);
      await ask({'notes': const StepValue.fixed('Yes')});
      expect(smart.sent.single, contains('green tea'));
    });

    test('nothing is sent when the AI changes after the notes were chosen for it', () async {
      start(setup: local);
      await container.read(knowledgeProvider.future);
      final known = container.read(knowledgeProvider.notifier);
      await known.remember(KnowledgeKind.fact, 'I drink green tea');
      await known.confirmLocalAi(LocalAi.of(local)!);
      smart.beforeAsking = () => (container.read(helpAiProvider.notifier) as FakeSetup).change(
        const HelpAiSetup(via: HelpAi.anthropic),
      );
      await ask({'notes': const StepValue.fixed('Yes')});
      expect(smart.sent, isEmpty);
      final entry = container.read(workflowProvider).value!.log.first;
      expect(entry.status, RunStatus.failed);
      expect(entry.lines.join(' '), contains('Nothing was sent'));
    });

    void change(HelpAiSetup setup) => (container.read(helpAiProvider.notifier) as FakeSetup).change(setup);
    WaitingStep waiting() => container.read(workflowProvider).value!.waiting.single;

    test('a yes for one AI sends nothing to another: it asks again and names the new one', () async {
      const other = HelpAiSetup(via: HelpAi.local, base: 'http://10.0.0.9:11434/v1', model: 'llama3');
      for (final to in const [HelpAiSetup(via: HelpAi.openai), other]) {
        start(setup: local);
        await ask(
          const {},
          beforeYes: () {
            expect(waiting().action, 'Ask the AI at http://127.0.0.1:11434 (llama3)');
            change(to);
          },
        );
        expect(smart.sent, isEmpty);
        expect(waiting().action, contains(to == other ? 'http://10.0.0.9:11434 ' : 'Ask OpenAI'));
        await container.read(workflowProvider.notifier).approve(waiting().id);
        expect(smart.sent, hasLength(1));
      }
    });

    test('an action built for one AI refuses to send to another', () async {
      start(setup: local);
      await container.read(helpAiProvider.future);
      final built = container.read(workflowActionsProvider).firstWhere((a) => a.id == 'brahma.askAi');
      change(const HelpAiSetup(via: HelpAi.openai));
      final run = Provider((ref) => built.run(ref, const {'question': 'What does tea cost?'}));
      await expectLater(
        container.read(run),
        throwsA(isA<LearnException>().having((e) => e.message, 'message', contains('Nothing was sent'))),
      );
      expect(smart.sent, isEmpty);
    });

    test('the name of an AI never holds a password or key, and still differs', () {
      const key = 'sk-ant-api03-Zx9Qw7Er5Ty3Ui1Op2As4Df6Gh8Jk0Lz', plain = 'ab12cd34ef56gh78';
      String at(String base, {String model = 'llama3'}) =>
          askAiLabel(HelpAiSetup(via: HelpAi.local, base: base, model: model));
      final labels = [
        at('http://me:hunter2pass@10.0.0.9:8080/v1'),
        at('http://me:other3pass@10.0.0.9:8080/v1'),
        at('http://10.0.0.9:8080/v1?key=$key'),
        at('http://10.0.0.9:8080/$key/v1'),
        at('http://10.0.0.9:8080/$plain/v1'),
        at('http://10.0.0.9:8080/other/v1'),
        at('http://$plain.example.com/v1'),
        at('http://10.0.0.9:8080/v1', model: plain),
        at('http://10.0.0.9:8080/v1', model: key),
      ];
      expect(labels.toSet(), hasLength(labels.length));
      for (final label in labels) {
        expect(label, isNot(anyOf(contains('hunter2'), contains('other3'), contains(key), contains(plain))));
      }
      expect(labels.first, contains('http://10.0.0.9:8080 '));
      expect(askAiLabel(null), 'Ask the chosen AI');
    });

    test('capital letters or a slash at the end of an address hide nothing', () {
      for (final base in ['HTTP://LocalHost:11434/v1', 'http://localhost:11434/v1/']) {
        expect(
          askAiLabel(HelpAiSetup(via: HelpAi.local, base: base, model: 'llama3')),
          'Ask the AI at http://localhost:11434 (llama3)',
        );
      }
    });

    test('what is not built like a model name is not shown', () {
      for (final model in [
        'aB3c-dE5f-gH7i', 'Ab3c-De5f-Gh7i', 'ab3c-de5f-gh7i', '4111-1111-1111-1111', '4111111111111111', //
        '482913', '482-913-482-913', 'KqZpWxRt', 'x7Kp2mQ9', 'Hunter2!', 'my password', 'a' * 32,
      ]) {
        final label = askAiLabel(
          HelpAiSetup(via: HelpAi.local, base: 'http://127.0.0.1:11434/v1', model: model),
        );
        expect(label, allOf(contains('model not shown'), isNot(contains(model))), reason: model);
        expect(looksLikeSecret(label), isFalse, reason: model);
      }
    });

    test('ordinary model names are shown, and the history stays readable', () async {
      for (final (model, shown) in [
        ('llama3.1:8b-instruct-q4_K_M', 'llama3.1:8b instruct q4_K_M'),
        ('Qwen2.5-Coder-32B-Instruct-GGUF:Q4_K_M', 'Qwen2.5 Coder 32B Instruct GGUF:Q4_K_M'),
        ('mixtral:8x7b', 'mixtral:8x7b'),
        ('deepseek-r1:14b', 'deepseek-r1:14b'),
        ('hf.co/bartowski/Llama-3.2-3B-Instruct-GGUF', 'hf.co/bartowski/Llama-3.2-3B-Instruct-GGUF'),
        for (final name in [
          'claude-opus-4-1-20250805', 'gpt-4o-2024-08-06', 'gpt-5.2-mini', 'o4-mini', 'gemma3n:e4b', //
          'gemini-2.5-flash', 'meta-llama/llama-3.3-70b-instruct:free', 'DeepSeek-V3-0324', 'gpt-oss:20b',
          'command-r7b-12-2024', 'WizardLM2', 'phi4-mini',
        ])
          (name, name),
      ]) {
        final setup = HelpAiSetup(via: HelpAi.local, base: 'http://127.0.0.1:11434/v1', model: model);
        expect(askAiLabel(setup), 'Ask the AI at http://127.0.0.1:11434 ($shown)');
        start(setup: setup);
        await ask(const {});
        final entry = container.read(workflowProvider).value!.log.first;
        expect(entry.status, RunStatus.done);
        expect(entry.lines.last, allOf(contains(shown), contains('the answer is on Home')));
      }
      // Nor does a hidden one take the line with it.
      start(
        setup: const HelpAiSetup(
          via: HelpAi.local,
          base: 'http://127.0.0.1:11434/v1',
          model: 'ab12cd34ef56gh78',
        ),
      );
      await ask(const {});
      final line = container.read(workflowProvider).value!.log.first.lines.last;
      expect(line, allOf(contains('model not shown'), contains('the answer is on Home')));
    });

    test('the same yes three times in a row is sent each time, though Brahma learns the habit', () async {
      start(setup: local);
      await container.read(knowledgeProvider.future);
      final known = container.read(knowledgeProvider.notifier);
      await known.confirmLocalAi(LocalAi.of(local)!);
      for (var i = 1; i <= 3; i++) {
        await ask({'notes': const StepValue.fixed('Yes')});
        expect(smart.sent, hasLength(1), reason: 'yes number $i');
        smart.sent.clear();
        // Else it is the same event again.
        smart.now = smart.now.add(const Duration(hours: 1));
        smart.pastQuietTime();
      }
      expect(
        container.read(knowledgeProvider).value!.items.map((i) => i.sentence),
        contains(startsWith('Usually says yes')),
      );
    });

    test('a card number as the address is not shown, a PC is', () {
      String label(String host) => askAiLabel(HelpAiSetup(via: HelpAi.local, base: 'https://$host/v1'));
      expect(label('4111111111111111'), isNot(contains('4111')));
      expect(label('4111-1111-1111-1111'), isNot(contains('4111')));
      for (final host in ['desktop-4f7k2q9.local', '192.168.1.100', '10.0.0.5:11434', 'localhost']) {
        expect(label(host), contains(host));
      }
    });

    test('learned items that changed after the yes, or were never shown, are not sent', () async {
      for (final shownFirst in [true, false]) {
        start(setup: local);
        await container.read(knowledgeProvider.future);
        final known = container.read(knowledgeProvider.notifier);
        await known.confirmLocalAi(LocalAi.of(local)!);
        if (shownFirst) await known.remember(KnowledgeKind.fact, 'I drink green tea');
        await ask({
          'notes': const StepValue.fixed('Yes'),
        }, beforeYes: () => known.remember(KnowledgeKind.fact, 'I owe my brother money'));
        expect(smart.sent, isEmpty);
        final entry = container.read(workflowProvider).value!.log.first;
        expect(entry.status, RunStatus.failed);
        expect(entry.lines.join(' '), contains('changed after the question. Nothing was sent'));
      }
    });

    test('the suite\'s own providers follow the chosen AI', () async {
      smart = Smart(setup: local);
      container = ProviderContainer(
        retry: (_, _) => null,
        overrides: [
          ...suiteOverrides(FakeSuite(const [], db: smart.db)),
          helpAiProvider.overrideWith(() => FakeSetup(local)),
          helpAskerProvider.overrideWithValue((s) async => FakeAsker(s, smart.sent)),
        ],
      );
      addTearDown(container.dispose);
      addTearDown(smart.clock.dispose);
      await ask(const {}, beforeYes: () => change(const HelpAiSetup(via: HelpAi.openai)));
      expect(smart.sent, isEmpty);
      expect(waiting().action, contains('Ask OpenAI'));
      await container.read(workflowProvider.notifier).approve(waiting().id);
      expect(smart.sent, hasLength(1));
    });

    test('what a server says never reaches the history', () async {
      for (final (e, words) in [
        (AskAiException('Error 500: you asked "What does tea cost?" Tea 2.50'), 'gave no answer'),
        (AskAiException('The key was refused (Tea 2.50).'), 'refused the sign-in'),
        (StateError('Tea 2.50'), 'gave no answer'),
        (TimeoutException('Tea 2.50'), 'in time'),
      ]) {
        start(setup: const HelpAiSetup(via: HelpAi.openai));
        smart.aiFails = e;
        await ask(const {});
        final entry = container.read(workflowProvider).value!.log.first;
        expect(entry.status, RunStatus.failed);
        expect(entry.lines.join(' '), contains(words));
        expect(smart.db.settings['learn.workflow_log.v1'], isNot(contains('2.50')));
      }
    });

    test('notes from workflows never push out an answer, and each kind has its limit', () async {
      start();
      await container.read(suiteNotesProvider.future);
      final notes = container.read(suiteNotesProvider.notifier);
      await notes.add('Answer', 'the answer', isAnswer: true);
      for (var i = 0; i < SuiteNotes.maxNotes + 5; i++) {
        await notes.add('Note', 'note $i');
      }
      Future<void> check() async {
        final all = await container.read(suiteNotesProvider.future);
        expect(all, hasLength(SuiteNotes.maxNotes + 1));
        expect(all.last.text, 'the answer');
        expect(all.map((n) => n.text), isNot(contains('note 4')));
      }

      await check();
      start(db: smart.db);
      await check();
      for (var i = 0; i < SuiteNotes.maxNotes; i++) {
        await container.read(suiteNotesProvider.notifier).add('Answer', 'answer $i', isAnswer: true);
      }
      final all = container.read(suiteNotesProvider).value!;
      expect(all.where((n) => n.isAnswer), hasLength(SuiteNotes.maxNotes));
      expect(all.map((n) => n.text), isNot(contains('the answer')));
      expect(container.read(workflowActionsProvider).first.about, contains('newest ${SuiteNotes.maxNotes}'));
    });

    test('every action can be shown: each value has its own name', () {
      start();
      for (final a in container.read(workflowActionsProvider)) {
        expect(a.problem, isNull, reason: a.id);
      }
    });

    test('learned items stay out unless the step asks for them', () async {
      start(setup: const HelpAiSetup(via: HelpAi.anthropic));
      await container.read(knowledgeProvider.future);
      final known = container.read(knowledgeProvider.notifier);
      await known.remember(KnowledgeKind.fact, 'I drink green tea');
      await known.setOnline(container.read(knowledgeProvider).value!.items.single.id, true);
      await ask(const {});
      expect(smart.sent.single, isNot(contains('green tea')));
    });

    test('a chat website cannot answer, and the log says so', () async {
      start();
      await ask(const {});
      expect(smart.sent, isEmpty);
      final entry = container.read(workflowProvider).value!.log.first;
      expect(entry.status, RunStatus.failed);
      expect(entry.lines.join(' '), contains('chat website'));
    });

    test('an app switched off in Manage apps is not opened', () async {
      start();
      await container.read(appPrefsProvider.future);
      await container.read(appPrefsProvider.notifier).setEnabled('artha', false);
      final engine = container.read(workflowProvider.notifier);
      await container.read(workflowProvider.future);
      await engine.save(
        _workflow([
          const WorkflowStep('brahma.openApp', {'app': StepValue.fixed('Artha')}),
        ], trigger: const ManualTrigger()),
      );
      await engine.run('w1');
      final entry = container.read(workflowProvider).value!.log.first;
      expect(entry.status, RunStatus.failed);
      expect(entry.lines.join(' '), contains('switched off'));
    });
  });

  group('testing a workflow', () {
    test('says what each step would use, and what would stop it', () {
      start();
      final actions = container.read(workflowActionsProvider);
      final w = _workflow([
        const WorkflowStep('brahma.copyText', {'text': StepValue.match('price')}),
      ], trigger: const SeenTrigger(source: 'sight', kind: 'text sent', pattern: r'Tea (?<price>\d+\.\d\d)'));
      final now = DateTime(2026, 12, 22, 10);
      final yes = previewWorkflow(w, actions, now: now, text: 'Tea 2.50');
      expect(yes.stoppedBy, isNull);
      expect(yes.steps.single.values, {'Text': '2.50'});
      expect(yes.steps.single.asks, isTrue);
      expect(previewWorkflow(w, actions, now: now, text: 'Coffee').stoppedBy, isNotNull);
      final late = w.copyWith(conditions: const [WorkflowCondition.timeBetween(12 * 60, 13 * 60)]);
      expect(
        previewWorkflow(late, actions, now: now, text: 'Tea 2.50').stoppedBy,
        contains('between 12:00 and 13:00'),
      );
    });

    test('a problem in a later step means that nothing runs, as in the engine', () async {
      start();
      final w = _workflow([
        const WorkflowStep('brahma.showNote', {'text': StepValue.text()}),
        const WorkflowStep('brahma.copyText', {'text': StepValue.fact('price')}),
      ]);
      final preview = previewWorkflow(
        w,
        container.read(workflowActionsProvider),
        now: smart.now,
        text: 'Tea',
      );
      expect(preview.nothingRuns, contains('step 2'));
      await container.read(workflowProvider.future);
      await container.read(workflowProvider.notifier).save(w);
      await container.read(suiteReporterProvider).sentText('Tea');
      expect(await container.read(suiteNotesProvider.future), isEmpty);
      expect(container.read(workflowProvider).value!.log.first.status, RunStatus.failed);
    });
  });

  test('the test refuses what the engine would refuse', () {
    start();
    final actions = container.read(workflowActionsProvider);
    PreviewStep step(StepValue value, String text, Map<String, String> facts) => previewWorkflow(
      _workflow([
        WorkflowStep('brahma.copyText', {'text': value}),
      ], trigger: const SeenTrigger(source: 'sight', kind: 'text sent', pattern: r'(?<n>\d+)')),
      actions,
      now: DateTime(2026, 12, 22, 10),
      text: text,
      facts: facts,
    ).steps.single;
    expect(step(const StepValue.match('n'), 'Room 4821', const {}).problem, isNull);
    expect(step(const StepValue.match('n'), 'PIN: 4821', const {}).problem, contains('password or key'));
    expect(
      step(const StepValue.fact('PIN'), '1', const {'PIN': '4821'}).problem,
      contains('password or key'),
    );
  });

  group('watching', () {
    late SightWatches watches;
    late _Recorder recorder;
    const prices = SightWindow(id: 1, title: 'Prices', processId: -1);

    Future<void> open({bool locked = false, FakeDb? db}) async {
      smart = Smart(locked: locked, db: db);
      recorder = _Recorder();
      container = ProviderContainer(
        overrides: [...smart.overrides, learningProvider.overrideWithValue(recorder)],
      );
      addTearDown(smart.clock.dispose);
      addTearDown(container.dispose);
      container.listen(sightWatchesProvider, (_, _) {});
      await container.read(appLockProvider.future);
      watches = container.read(sightWatchesProvider.notifier);
    }

    SightWatch only() => container.read(sightWatchesProvider).single;

    Future<void> show(List<String> lines) async {
      smart.reader.lines = lines;
      smart.screen.shade = (smart.screen.shade + 90) % 256;
      smart.clock.next();
      await settleEvents();
    }

    test('tells what is new, not the first look, and stops at once', () async {
      await open();
      await watches.start(prices, const Duration(seconds: 15));
      await settleEvents();
      expect(only().status, WatchStatus.watching);
      expect(recorder.seen, isEmpty);

      await show(['Tea 2.50', 'Milk 1.10']);
      final o = recorder.seen.single;
      expect((o.source, o.kind, o.text, o.byUser), ('sight', 'window changed', 'Milk 1.10', false));
      expect(o.facts['window'], 'Prices');
      expect(only().change, contains('Milk 1.10'));

      watches.stop(1);
      final looks = smart.screen.looks;
      await show(['Bread 3.00']);
      expect(smart.screen.looks, looks);
      expect(recorder.seen, hasLength(1));
      expect(only().status, WatchStatus.stopped);
      expect(smart.clock.waiting, 0);
    });

    test('pauses while locked and goes on after, telling what changed meanwhile', () async {
      await open();
      await watches.start(prices, const Duration(seconds: 15));
      await settleEvents();
      final lock = container.read(appLockProvider.notifier) as FakeLock;
      lock.set(locked: true);
      await settleEvents();
      expect(only().status, WatchStatus.paused);
      final looks = smart.screen.looks;
      await show(['Tea 9.99']);
      expect(smart.screen.looks, looks, reason: 'no look while locked');
      expect(recorder.seen, isEmpty);

      lock.set(locked: false);
      await settleEvents();
      expect(only().status, WatchStatus.watching);
      expect(recorder.seen.single.text, 'Tea 9.99');
    });

    test('a watch the user stopped stays stopped after unlocking', () async {
      await open();
      await watches.start(prices, const Duration(seconds: 15));
      await settleEvents();
      watches.stop(1);
      final looks = smart.screen.looks;
      final lock = container.read(appLockProvider.notifier) as FakeLock;
      lock.set(locked: true);
      await settleEvents();
      lock.set(locked: false);
      await settleEvents();
      expect(only().status, WatchStatus.stopped);
      expect(smart.screen.looks, looks);
    });

    test('a change on its way is unwanted after Stop, not after the app lock', () async {
      await open();
      await watches.start(prices, const Duration(seconds: 15));
      await settleEvents();
      await show(['Tea 2.50', 'Milk 1.10']);
      (container.read(appLockProvider.notifier) as FakeLock).set(locked: true);
      await settleEvents();
      expect(recorder.wanted!(), isTrue);
      watches.stop(1);
      expect(recorder.wanted!(), isFalse);
    });

    for (final (name, off) in [
      ('Stop', (SightWatches w, ProviderContainer _) async => w.stop(1)),
      ('Sight off', (SightWatches _, ProviderContainer c) => c.read(sightOnProvider.notifier).set(false)),
    ]) {
      test('$name drops the changes that wait, not text the user sent', () async {
        start();
        container.listen(sightWatchesProvider, (_, _) {});
        await container.read(appLockProvider.future);
        await container.read(workflowProvider.future);
        final engine = container.read(workflowProvider.notifier);
        await engine.save(
          _workflow([
            const WorkflowStep('brahma.copyText', {'text': StepValue.text()}),
          ], trigger: const SeenTrigger(source: SuiteEvents.sight)),
        );
        await container.read(sightWatchesProvider.notifier).start(prices, SightWatches.usual);
        await settleEvents();
        await container.read(suiteReporterProvider).sentText('First');
        await show(['Tea 2.50', 'Milk 1.10']);
        await container.read(suiteReporterProvider).sentText('Second');
        expect(container.read(workflowProvider).value!.held, {'w1': 2});

        await off(container.read(sightWatchesProvider.notifier), container);
        await settleEvents();
        final state = container.read(workflowProvider).value!;
        expect(state.held, {'w1': 1});
        expect(state.waiting, hasLength(1));
        expect(state.missed, isEmpty);
      });
    }

    /// One workflow that is busy with a question, so that what comes waits.
    Future<SightWatches> busy() async {
      start();
      container.listen(sightWatchesProvider, (_, _) {});
      await container.read(appLockProvider.future);
      await container.read(workflowProvider.future);
      await container
          .read(workflowProvider.notifier)
          .save(
            _workflow([
              const WorkflowStep('brahma.copyText', {'text': StepValue.text()}),
            ], trigger: const SeenTrigger(source: SuiteEvents.sight)),
          );
      await container.read(suiteReporterProvider).sentText('First');
      return container.read(sightWatchesProvider.notifier);
    }

    Map<String, int> held() => container.read(workflowProvider).value!.held;

    for (final sightOff in [false, true]) {
      test('${sightOff ? 'Sight off' : 'Stop'} drops what waits from every title the window had', () async {
        final watches = await busy();
        for (final (title, line) in [('Inbox (3)', 'Milk 1.10'), ('Inbox (4)', 'Bread 3.00')]) {
          await watches.start(SightWindow(id: 1, title: title, processId: -1), SightWatches.usual);
          await settleEvents();
          await show(['Tea 2.50', line]);
        }
        expect(held(), {'w1': 2});
        sightOff ? await container.read(sightOnProvider.notifier).set(false) : watches.stop(1);
        await settleEvents();
        expect(held(), isEmpty);
      });
    }

    test('Stop leaves the changes of another window with the same title', () async {
      final watches = await busy();
      for (final id in [1, 2]) {
        await watches.start(SightWindow(id: id, title: 'Prices', processId: -id), SightWatches.usual);
      }
      await settleEvents();
      await show(['Tea 2.50', 'Milk 1.10']);
      expect(held(), {'w1': 2});
      watches.stop(1);
      await settleEvents();
      expect(held(), {'w1': 1});
      watches.stop(2);
      await settleEvents();
      expect(held(), isEmpty);
    });

    test('nothing is watched after a restart', () async {
      await open();
      await watches.start(prices, const Duration(seconds: 15));
      await settleEvents();
      final db = smart.db;
      await open(db: db);
      await settleEvents();
      expect(container.read(sightWatchesProvider), isEmpty);
      expect(smart.screen.looks, 0);
    });

    test('refuses this app\'s own window, more than five, and when turned off', () async {
      await open();
      await expectLater(
        watches.start(SightWindow(id: 9, title: 'Brahma', processId: pid), SightWatches.usual),
        throwsA(isA<SightException>()),
      );
      for (var i = 1; i <= SightWatches.maxOn; i++) {
        await watches.start(SightWindow(id: i, title: 'W$i', processId: -i), SightWatches.usual);
      }
      await expectLater(
        watches.start(const SightWindow(id: 50, title: 'One more', processId: -50), SightWatches.usual),
        throwsA(isA<SightException>()),
      );
      await settleEvents();
      await container.read(sightOnProvider.notifier).set(false);
      await settleEvents();
      expect(container.read(sightWatchesProvider).where((w) => w.isOn), isEmpty);
      await expectLater(watches.start(prices, SightWatches.usual), throwsA(isA<SightException>()));
      expect(recorder.seen, isEmpty);
    });

    test('says why when the window closes, and tries again after trouble', () async {
      await open();
      await watches.start(prices, SightWatches.usual);
      await settleEvents();
      smart.screen.trouble = SightException('It is covered.');
      smart.clock.next();
      await settleEvents();
      expect(only().status, WatchStatus.watching);
      expect(only().note, contains('It is covered.'));
      smart.screen.trouble = SightGoneException();
      smart.clock.next();
      await settleEvents();
      expect(only().status, WatchStatus.stopped);
      expect(only().note, isNotEmpty);
    });
  });
}
