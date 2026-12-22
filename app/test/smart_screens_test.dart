// The Sight, Workflows and "What Brahma has learned" screens and the ways in.
import 'dart:async';
import 'dart:convert';

import 'package:brahma/app/app.dart';
import 'package:brahma/app/sight_watches.dart';
import 'package:brahma/app/suite_events.dart';
import 'package:brahma/app/suite_notes.dart';
import 'package:brahma/ui/help_page.dart';
import 'package:brahma/ui/home_page.dart';
import 'package:brahma/ui/learned_page.dart';
import 'package:brahma/ui/settings_page.dart';
import 'package:brahma/ui/sight_page.dart';
import 'package:brahma/ui/smart_cards.dart';
import 'package:brahma/ui/workflow_editor_page.dart';
import 'package:brahma/ui/workflows_page.dart';
import 'package:brahma_core/brahma_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'smart_support.dart';

const _prices = SightWindow(id: 1, title: 'Prices', processId: -1);

/// A hosted app that reports from inside its own provider scope.
class _Reporting extends ConsumerWidget {
  const _Reporting();
  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    body: TextButton(
      onPressed: () => ref
          .read(learningProvider)
          .report(
            Observation(source: 'artha', kind: 'receipt', at: DateTime(2026, 12, 22), text: 'Tea 2.50'),
          ),
      child: const Text('Report'),
    ),
  );
}

void main() {
  late Smart smart;
  late ProviderContainer container;

  Future<void> pump(
    WidgetTester tester,
    Widget app, {
    Smart? using,
    Size size = const Size(1200, 2400),
  }) async {
    smart = using ?? Smart();
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(smart.clock.dispose);
    await tester.pumpWidget(ProviderScope(overrides: smart.overrides, retry: (_, _) => null, child: app));
    await tester.pumpAndSettle();
    container = ProviderScope.containerOf(tester.element(find.byWidget(app)));
  }

  Future<void> page(WidgetTester tester, Widget page, {Smart? using, Size size = const Size(1200, 2400)}) =>
      pump(
        tester,
        MaterialApp(home: page),
        using: using,
        size: size,
      );

  /// Takes the tree down so no clock or ticker is left running.
  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    smart.clock.dispose();
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> waitingCopy(WidgetTester tester) async {
    await container
        .read(workflowProvider.notifier)
        .save(
          const Workflow(
            id: 'w1',
            name: 'Copy prices',
            trigger: SeenTrigger(source: SuiteEvents.sight, kind: SuiteEvents.textSent),
            steps: [
              WorkflowStep('brahma.copyText', {'text': StepValue.text()}),
            ],
          ),
        );
    await container.read(suiteReporterProvider).sentText('Tea 2.50 exactly');
    await tester.pumpAndSettle();
  }

  Finder yes() => find.widgetWithText(FilledButton, 'Yes');

  /// Says yes to the question on screen, once its button is on.
  Future<void> sayYes(WidgetTester tester) async {
    await tester.pump(ApprovalCard.pause);
    await tester.tap(yes());
    await tester.pumpAndSettle();
  }

  /// Keeps what reaches the clipboard, which stays as it is.
  List<String> catchCopies(WidgetTester tester) {
    final copied = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied.add((call.arguments as Map)['text'] as String);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
    return copied;
  }

  testWidgets('Home shows what waits with its exact value, and nothing runs before Yes', (tester) async {
    await pump(tester, const BrahmaApp());
    final copied = catchCopies(tester);
    await waitingCopy(tester);
    expect(find.byType(ApprovalCard), findsOneWidget);
    expect(find.textContaining('is waiting. When I send text from Sight, '), findsOneWidget);
    expect(find.text('Tea 2.50 exactly'), findsOneWidget);
    expect(copied, isEmpty);
    await tester.tap(find.widgetWithText(OutlinedButton, 'No'));
    await tester.pumpAndSettle();
    expect(copied, isEmpty);
    expect(find.byType(ApprovalCard), findsNothing);

    smart.pastQuietTime();
    await container.read(suiteReporterProvider).sentText('Milk 1.10');
    await tester.pumpAndSettle();
    await sayYes(tester);
    expect(copied, ['Milk 1.10']);
    await close(tester);
  });

  testWidgets('a quick double tap answers one question, not the next of the same workflow', (tester) async {
    await page(tester, const WorkflowsPage());
    final copied = catchCopies(tester);
    await waitingCopy(tester);
    for (final text in ['Milk 1.10', 'Bread 3.00']) {
      await container.read(suiteReporterProvider).sentText(text);
    }
    await sayYes(tester);
    expect(copied, ['Tea 2.50 exactly']);
    expect(find.byType(ApprovalCard), findsNothing);

    // Both had their quiet time, so the last question follows at once.
    await tester.pump(WorkflowEngine.quietTime);
    await tester.pumpAndSettle();
    expect(find.text('Milk 1.10'), findsOneWidget);
    await tester.pump(ApprovalCard.pause);
    await tester.tap(yes());
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Bread 3.00'), findsOneWidget);
    await tester.tap(yes());
    await tester.pumpAndSettle();
    expect(copied, ['Tea 2.50 exactly', 'Milk 1.10']);
    expect(find.text('Bread 3.00'), findsOneWidget);

    await sayYes(tester);
    expect(copied.last, 'Bread 3.00');
    await close(tester);
  });

  testWidgets('nor the question of another workflow that moves up', (tester) async {
    await page(tester, const WorkflowsPage());
    final copied = catchCopies(tester);
    await waitingCopy(tester);
    final engine = container.read(workflowProvider.notifier);
    await engine.save(
      const Workflow(
        id: 'w2',
        name: 'Copy others',
        trigger: ManualTrigger(),
        steps: [
          WorkflowStep('brahma.copyText', {'text': StepValue.fixed('The other one')}),
        ],
      ),
    );
    await engine.run('w2');
    await tester.pumpAndSettle();
    await tester.pump(ApprovalCard.pause);
    final at = tester.getCenter(yes().first);
    await tester.tapAt(at);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    expect((tester.getCenter(yes()) - at).distance, lessThan(8), reason: 'it moved up');
    await tester.tapAt(at);
    await tester.pumpAndSettle();
    expect(copied, ['Tea 2.50 exactly']);
    expect(find.text('The other one'), findsOneWidget);
    await sayYes(tester);
    expect(copied.last, 'The other one');
    await close(tester);
  });

  testWidgets('after its pause, Yes works by keyboard and for a screen reader', (tester) async {
    final semantics = tester.ensureSemantics();
    await page(tester, const WorkflowsPage());
    final copied = catchCopies(tester);
    await waitingCopy(tester);
    bool offered() => tester.getSemantics(find.text('Yes')).getSemanticsData().hasAction(SemanticsAction.tap);
    expect(offered(), isFalse);
    expect(tester.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'No')).onPressed, isNotNull);
    await tester.pump(ApprovalCard.pause);
    expect(offered(), isTrue);
    Focus.of(tester.element(find.text('Yes'))).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(copied, ['Tea 2.50 exactly']);
    await close(tester);
    semantics.dispose();
  });

  testWidgets('Sight says when a workflow takes the text later, and when none does', (tester) async {
    await page(tester, const SightPage());
    // The text comes from core's sheet, which has its own tests.
    await tester.tap(find.text('Read a picture'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    Navigator.of(tester.element(find.byType(SightSheet))).pop(const SightResult(text: 'Read'));
    await tester.pumpAndSettle();
    Future<void> send(String text) async {
      await tester.enterText(find.byKey(const ValueKey('sight.text')), text);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Send to workflows'));
      await tester.pumpAndSettle();
    }

    await send('Nobody wants this');
    expect(find.text('No workflow took this text.'), findsOneWidget);
    await waitingCopy(tester);
    tester.state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger)).removeCurrentSnackBar();
    await tester.pumpAndSettle();
    await send('Milk 1.10');
    expect(find.textContaining('1 workflow will take it after what came before'), findsOneWidget);
    await close(tester);
  });

  testWidgets('a question shows every value in order, and how many events wait or were left out', (
    tester,
  ) async {
    await page(tester, const WorkflowsPage());
    await container
        .read(workflowProvider.notifier)
        .save(
          const Workflow(
            id: 'w1',
            name: 'Ask about it',
            trigger: SeenTrigger(source: SuiteEvents.sight, kind: SuiteEvents.textSent),
            steps: [
              WorkflowStep('brahma.askAi', {
                'text': StepValue.text(),
                'question': StepValue.fixed('Is it fair?'),
              }),
            ],
          ),
        );
    final reporter = container.read(suiteReporterProvider);
    await reporter.sentText('Tea 2.50');
    await tester.pumpAndSettle();
    expect(find.textContaining('after this'), findsNothing);
    expect(find.textContaining('left out'), findsNothing);
    final question = tester.getTopLeft(find.text('Is it fair?')),
        text = tester.getTopLeft(find.text('Tea 2.50'));
    expect(question.dy, lessThan(text.dy), reason: 'the action\'s own order');
    expect(find.text('Question (11 characters)'), findsOneWidget);

    await reporter.sentText('Milk 1.10');
    await tester.pumpAndSettle();
    expect(find.textContaining('One event has its turn after this'), findsOneWidget);
    expect(find.textContaining('One event waiting for a turn'), findsOneWidget);
    await reporter.sentText('Bread 3.00');
    await tester.pumpAndSettle();
    expect(find.textContaining('2 events have their turn after this'), findsOneWidget);
    for (var i = 0; i < WorkflowEngine.maxHeld; i++) {
      await reporter.sentText('More $i');
    }
    await tester.pumpAndSettle();
    expect(find.textContaining('20 events have their turn after this'), findsOneWidget);
    expect(find.textContaining('2 events left out for good'), findsOneWidget);
    expect(find.textContaining('20 events waiting for a turn'), findsOneWidget);
    expect(find.textContaining('2 events left out, or lost when'), findsOneWidget);
    expect(find.text('Tea 2.50'), findsOneWidget);
    expect(find.byType(ApprovalCard), findsOneWidget);
    await close(tester);
  });

  testWidgets('a step that changed after the yes asks again, says why, and does nothing yet', (tester) async {
    final sent = <String>[];
    WorkflowAction send(String label) => WorkflowAction(
      id: 'test.send',
      label: label,
      effects: const {ActionEffect.sends},
      params: const [ActionParam(id: 'text', label: 'Message')],
      run: (_, values) async {
        sent.add('$label ${values['text']}');
        return null;
      },
    );
    final using = Smart()..actions = [send('Send to Sam')];
    await page(tester, const WorkflowsPage(), using: using);
    await container
        .read(workflowProvider.notifier)
        .save(
          const Workflow(
            id: 'w1',
            name: 'Tell',
            trigger: SeenTrigger(source: SuiteEvents.sight, kind: SuiteEvents.textSent),
            steps: [
              WorkflowStep('test.send', {'text': StepValue.text()}),
            ],
          ),
        );
    await container.read(suiteReporterProvider).sentText('Hello');
    await tester.pumpAndSettle();
    expect(find.text('Send to Sam?'), findsOneWidget);
    expect(find.textContaining('asks again'), findsNothing);

    smart.actions = [send('Send to everyone')];
    container.invalidate(workflowActionsProvider);
    await sayYes(tester);
    expect(sent, isEmpty);
    expect(find.text('Send to everyone?'), findsOneWidget);
    expect(find.textContaining('changed after your yes, so it asks again'), findsWidgets);
    expect(
      find.descendant(of: find.byType(ApprovalCard), matching: find.textContaining('it asks again')),
      findsOneWidget,
    );

    await sayYes(tester);
    expect(sent, ['Send to everyone Hello']);
    expect(find.byType(ApprovalCard), findsNothing);
    await close(tester);
  });

  testWidgets('a report from inside a hosted app reaches the suite\'s workflows', (tester) async {
    await pump(
      tester,
      const BrahmaApp(),
      using: Smart(apps: [dummyApp('artha', 'Artha', home: const _Reporting())]),
    );
    await container
        .read(workflowProvider.notifier)
        .save(
          const Workflow(
            id: 'w1',
            name: 'Receipts',
            trigger: SeenTrigger(source: 'artha', kind: 'receipt'),
            steps: [
              WorkflowStep('brahma.showNote', {'text': StepValue.text()}),
            ],
          ),
        );
    await tester.tap(find.text('Artha').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Report'));
    await tester.pumpAndSettle();
    expect(container.read(suiteNotesProvider).value?.single.text, 'Tea 2.50');
    await close(tester);
  });

  testWidgets('a workflow opens an app once, from any page', (tester) async {
    await pump(tester, const BrahmaApp());
    final engine = container.read(workflowProvider.notifier);
    await engine.save(
      const Workflow(
        id: 'w1',
        name: 'Open it',
        trigger: ManualTrigger(),
        steps: [
          WorkflowStep('brahma.openApp', {'app': StepValue.fixed('Vidya')}),
        ],
      ),
    );
    await engine.run('w1');
    await tester.pumpAndSettle();
    expect(find.text('Vidya home screen'), findsOneWidget);
    await engine.run('w1');
    await tester.pumpAndSettle();
    expect(container.read(workflowProvider).value!.log.first.lines.join(), contains('already open'));
    await close(tester);
  });

  testWidgets('Home says Watching for as long as it does, stops in one tap, and pauses under the lock', (
    tester,
  ) async {
    await pump(tester, const BrahmaApp());
    expect(find.textContaining('Watching'), findsNothing);
    await container.read(sightWatchesProvider.notifier).start(_prices, SightWatches.usual);
    await tester.pumpAndSettle();
    expect(find.text('Watching Prices'), findsOneWidget);

    // The real app, where everything under the lock's cover stands still.
    final lock = container.read(appLockProvider.notifier) as FakeLock;
    lock.set(locked: true);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(container.read(sightWatchesProvider).single.status, WatchStatus.paused);
    final looks = smart.screen.looks;
    smart.clock.next();
    await tester.pump(const Duration(seconds: 1));
    expect(smart.screen.looks, looks);
    lock.set(locked: false);
    await tester.pumpAndSettle();
    expect(container.read(sightWatchesProvider).single.status, WatchStatus.watching);

    await tester.tap(find.widgetWithText(FilledButton, 'Stop'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Watching'), findsNothing);
    expect(container.read(sightWatchesProvider).single.status, WatchStatus.stopped);
    await close(tester);
  });

  testWidgets('Quick Search opens each screen', (tester) async {
    await pump(tester, const BrahmaApp());
    for (final (query, type) in [
      ('Sight', SightPage),
      ('Workflows', WorkflowsPage),
      ('What Brahma has learned', LearnedPage),
    ]) {
      await tester.tap(find.byTooltip('Quick search (Ctrl+K)'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), query);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, query));
      await tester.pumpAndSettle();
      expect(find.byType(type), findsOneWidget, reason: query);
      await tester.pageBack();
      await tester.pumpAndSettle();
    }
    await close(tester);
  });

  testWidgets('Sight: pick a window to watch, stop it, start it', (tester) async {
    await page(tester, const SightPage());
    expect(container.read(sightWatchesProvider), isEmpty);
    await tester.tap(find.text('Pick a window to watch'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Parcel tracking'));
    await tester.pumpAndSettle();
    expect(find.text('Watching, every 15 seconds'), findsOneWidget);
    expect(find.text('No change seen yet.'), findsOneWidget);
    await tester.tap(find.text('Stop'));
    await tester.pumpAndSettle();
    expect(find.text('Stopped'), findsOneWidget);
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    expect(container.read(sightWatchesProvider).single.isOn, isTrue);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(container.read(sightWatchesProvider).where((w) => w.isOn), isEmpty);
    expect(find.text('Read a picture'), findsNothing);
    await close(tester);
  });

  testWidgets('Sight: the yes to Google ML Kit is taken back without a read, and watching stops', (
    tester,
  ) async {
    for (final watching in [false, true]) {
      var reads = 0;
      final db = FakeDb()..settings['sight.mlkit'] = 'yes';
      final using = Smart(db: db)
        ..androidReader = MlKitSightReader(
          consent: () async => db.settings['sight.mlkit'] == 'yes',
          recognise: (_) async {
            reads++;
            return const SightText([]);
          },
        );
      await page(tester, const SightPage(), using: using);
      if (watching) {
        await container.read(sightWatchesProvider.notifier).start(_prices, SightWatches.usual);
        await tester.pumpAndSettle();
        expect(container.read(sightWatchesProvider).single.isOn, isTrue);
      }
      final before = reads;
      if (!watching) expect(before, 0);
      await tester.tap(find.text('Stop using Google ML Kit'));
      await tester.pumpAndSettle();
      expect(db.settings['sight.mlkit'], 'no');
      expect(find.text('Stop using Google ML Kit'), findsNothing);
      expect(container.read(sightWatchesProvider).where((w) => w.isOn), isEmpty);
      smart.clock.next();
      await tester.pumpAndSettle();
      expect(reads, before);
      await close(tester);
    }
  });

  testWidgets('Sight: nothing to take back without a yes, or where ML Kit does not read', (tester) async {
    for (final android in [false, true]) {
      final using = Smart(db: FakeDb()..settings['sight.mlkit'] = android ? 'no' : 'yes');
      if (android) {
        using.androidReader = MlKitSightReader(
          consent: () async => false,
          recognise: (_) async => const SightText([]),
        );
      }
      await page(tester, const SightPage(), using: using);
      expect(find.text('Read a picture'), findsOneWidget);
      expect(find.text('Stop using Google ML Kit'), findsNothing);
      await close(tester);
    }
  });

  testWidgets('What Brahma has learned: add, find, change, allow online, export, delete', (tester) async {
    String? saved;
    smart = Smart();
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const app = MaterialApp(home: LearnedPage());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...smart.overrides,
          textSaverProvider.overrideWithValue((name, text) async {
            saved = text;
            return true;
          }),
        ],
        child: app,
      ),
    );
    await tester.pumpAndSettle();
    container = ProviderScope.containerOf(tester.element(find.byWidget(app)));
    List<KnowledgeItem> items() => container.read(knowledgeProvider).value!.items;

    Future<void> say(String sentence, String button) async {
      final box = find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField));
      await tester.enterText(box, sentence);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, button).last);
      await tester.pumpAndSettle();
    }

    for (final s in ['I like green tea', 'I work on Mondays']) {
      await tester.tap(find.widgetWithText(FilledButton, 'Add'));
      await tester.pumpAndSettle();
      await say(s, 'Add');
    }
    expect(items(), hasLength(2));
    expect(find.textContaining('In your own words'), findsNWidgets(2));

    await tester.enterText(find.widgetWithText(TextField, 'Search'), 'mondays');
    await tester.pumpAndSettle();
    expect(find.text('I like green tea'), findsNothing);
    expect(items().any((i) => i.allowOnline), isFalse);
    await tester.tap(find.widgetWithText(SwitchListTile, 'May be sent to an online AI'));
    await tester.pumpAndSettle();
    expect(items().where((i) => i.allowOnline).single.sentence, 'I work on Mondays');
    await tester.tap(find.byTooltip('Change'));
    await tester.pumpAndSettle();
    await say('I work on Mondays and Tuesdays', 'Save');
    expect(items().map((i) => i.sentence), contains('I work on Mondays and Tuesdays'));

    await tester.tap(find.text('Save a copy'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose where'));
    await tester.pumpAndSettle();
    expect(saved, contains('Tuesdays'));

    await tester.tap(find.byTooltip('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(items(), hasLength(2));
    await tester.tap(find.byTooltip('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(items(), hasLength(1));

    await tester.tap(find.widgetWithText(SwitchListTile, 'Learn from what I do'));
    await tester.pumpAndSettle();
    expect(container.read(knowledgeProvider).value!.learning, isFalse);
    await tester.tap(find.text('Delete all'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete all'));
    await tester.pumpAndSettle();
    expect(items(), isEmpty);
    await close(tester);
  });

  testWidgets('a local AI counts as online until the user says yes, and again after taking it back', (
    tester,
  ) async {
    const setup = HelpAiSetup(via: HelpAi.local, base: 'http://127.0.0.1:11434/v1', model: 'llama3');
    await page(tester, const LearnedPage(), using: Smart(setup: setup));
    expect(find.textContaining('It counts as online'), findsOneWidget);
    expect(find.text('Address: http://127.0.0.1:11434/v1\nModel: llama3'), findsOneWidget);
    await tester.tap(find.text('Yes, it keeps them'));
    await tester.pumpAndSettle();
    expect(container.read(knowledgeProvider).value!.confirmedAi, LocalAi.of(setup));
    expect(find.textContaining('It does not count as online'), findsOneWidget);
    expect(find.text('Yes, it keeps them'), findsNothing);

    // Another model is another question.
    final ai = container.read(helpAiProvider.notifier) as FakeSetup;
    ai.change(const HelpAiSetup(via: HelpAi.local, base: 'http://127.0.0.1:11434/v1', model: 'other'));
    await tester.pumpAndSettle();
    expect(find.textContaining('It counts as online'), findsOneWidget);
    expect(find.text('Yes, it keeps them'), findsOneWidget);
    ai.change(setup);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Take this back'));
    await tester.pumpAndSettle();
    expect(container.read(knowledgeProvider).value!.confirmedAi, isNull);
    expect(find.textContaining('It counts as online'), findsOneWidget);
    expect(find.text('Yes, it keeps them'), findsOneWidget);
    await close(tester);
  });

  testWidgets('an online AI brings no question', (tester) async {
    await page(
      tester,
      const LearnedPage(),
      using: Smart(setup: const HelpAiSetup(via: HelpAi.anthropic)),
    );
    expect(find.textContaining('It counts as online'), findsOneWidget);
    expect(find.text('Yes, it keeps them'), findsNothing);
    expect(find.text('Take this back'), findsNothing);
    await close(tester);
  });

  /// Saved guesses last seen at [at].
  String guesses(List<String> values, DateTime at) => jsonEncode({
    'items': [
      for (final v in values)
        {
          'kind': 'habit',
          'topic': 'topic of $v',
          'value': v,
          'sentence': 'Usually picks $v',
          'source': 'artha',
          'confidence': 0.6,
          'confirmed': 1,
          'firstSeen': at.toUtc().toIso8601String(),
          'lastSeen': at.toUtc().toIso8601String(),
        },
    ],
  });

  testWidgets('faded items are shown apart, found by search, and can be deleted', (tester) async {
    final db = FakeDb()..settings['learn.knowledge.v1'] = guesses(['tea', 'coffee'], DateTime(2026, 1, 1));
    await page(tester, const LearnedPage(), using: Smart(db: db));
    Knowledge known() => container.read(knowledgeProvider).value!.knowledge;
    expect(known().items, hasLength(2));
    expect(find.text('Learned (0)'), findsOneWidget);
    expect(find.text('Faded (2)'), findsOneWidget);
    expect(find.text('Usually picks tea'), findsNothing, reason: 'the section starts closed');

    await tester.enterText(find.widgetWithText(TextField, 'Search'), 'tea');
    await tester.pumpAndSettle();
    expect(find.text('Usually picks tea'), findsOneWidget);
    expect(find.textContaining('Faded · '), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Search'), '');
    await tester.pumpAndSettle();

    await tester.tap(find.text('Faded (2)'));
    await tester.pumpAndSettle();
    expect(find.text('Usually picks coffee'), findsOneWidget);
    await tester.tap(find.byTooltip('Delete').first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(known().items, hasLength(1));

    await tester.tap(find.text('Delete all'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete all'));
    await tester.pumpAndSettle();
    expect(known().items, isEmpty);
    expect(find.textContaining('Faded ('), findsNothing);
    await close(tester);
  });

  testWidgets('damaged data is told, and whether a copy could be kept', (tester) async {
    for (final fails in [false, true]) {
      FakeDb damaged() => FakeDb()
        ..copiesFail = fails
        ..settings.addAll({
          'learn.knowledge.v1': '{broken',
          'learn.workflows.v1': '{broken',
          'learn.habits.v1': '{broken',
        });
      final told = fails ? 'Setting a copy aside failed too' : 'A copy was set aside';
      await page(tester, const LearnedPage(), using: Smart(db: damaged()));
      expect(find.text('Some of what Brahma learned could not be read'), findsOneWidget);
      expect(find.textContaining(told), findsOneWidget);
      await close(tester);

      await page(tester, const WorkflowsPage(), using: Smart(db: damaged()));
      expect(find.text('Some workflows could not be read'), findsOneWidget);
      expect(find.text('Some habits behind the suggestions could not be read'), findsOneWidget);
      expect(find.textContaining(told), findsNWidgets(2));
      await close(tester);
    }
  });

  testWidgets('what could not be read is deleted only after a yes, and the notice goes', (tester) async {
    const workflows = 'learn.workflows.v1', history = 'learn.workflow_log.v1';
    for (final (broken, fails) in [(workflows, false), (history, false), (workflows, true)]) {
      final db = FakeDb()
        ..copiesFail = fails
        ..settings[broken] = '{broken';
      await page(tester, const WorkflowsPage(), using: Smart(db: db));
      expect(
        find.text('Some of the workflow history could not be read'),
        broken == history ? findsOneWidget : findsNothing,
      );
      final button = fails ? 'Delete what could not be read' : 'Delete the set-aside copy';
      await tester.tap(find.text(button));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(db.settings[broken], '{broken');
      expect(db.settings['$broken.damaged'], fails ? isNull : contains('{broken'));

      await tester.tap(find.text(button));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(db.settings[broken], '[]');
      expect(db.settings['$broken.damaged'] ?? '', isEmpty);
      expect(find.byType(UnreadableCard), findsNothing);
      await close(tester);
    }
  });

  testWidgets('Workflows: a bad pattern cannot be saved; a good one can, be tested, paused, deleted', (
    tester,
  ) async {
    await page(tester, const WorkflowsPage());
    await tester.tap(find.text('New workflow'));
    await tester.pumpAndSettle();
    FilledButton save() => tester.widget(find.widgetWithText(FilledButton, 'Save'));
    expect(save().onPressed, isNull);
    await tester.enterText(find.byKey(const ValueKey('workflow.name')), 'Delivered');
    await tester.tap(find.text('Add a step'));
    await tester.pumpAndSettle();
    expect(save().onPressed, isNotNull);

    await tester.enterText(find.byKey(const ValueKey('workflow.pattern')), '(unclosed');
    await tester.pumpAndSettle();
    expect(save().onPressed, isNull);
    await tester.enterText(find.byKey(const ValueKey('workflow.pattern')), r'(?<what>\w+) delivered');
    await tester.pumpAndSettle();
    expect(find.textContaining('Its parts: what'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(find.byType(WorkflowEditorPage), findsNothing);
    WorkflowState state() => container.read(workflowProvider).value!;
    expect(state().workflows.single.enabled, isTrue);

    // Testing does nothing.
    await tester.tap(find.widgetWithText(TextButton, 'Test'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('test.text')), 'Parcel delivered');
    await tester.pumpAndSettle();
    expect(find.text('Note: Parcel delivered'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(state().log, isEmpty);

    await tester.tap(find.byType(Switch).last);
    await tester.pumpAndSettle();
    expect(state().workflows.single.enabled, isFalse);
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    expect(state().paused, isTrue);
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(state().workflows, isEmpty);
    await close(tester);
  });

  testWidgets('a suggestion can be turned on or turned down', (tester) async {
    Future<void> offer() async {
      for (var i = 0; i < 6; i++) {
        smart.now = smart.now.add(const Duration(days: 1));
        await container.read(suiteReporterProvider).openedApp('Vidya');
      }
      await tester.pumpAndSettle();
    }

    await page(tester, const WorkflowsPage());
    await offer();
    expect(find.text('Suggested for you'), findsOneWidget);
    await tester.tap(find.text('Turn on').first);
    await tester.pumpAndSettle();
    expect(container.read(workflowProvider).value!.workflows.single.enabled, isTrue);

    await page(tester, const WorkflowsPage(), using: Smart());
    await close(tester);
    await page(tester, const WorkflowsPage(), using: Smart());
    await offer();
    await tester.tap(find.text('No thanks').first);
    await tester.pumpAndSettle();
    expect(find.text('Suggested for you'), findsNothing);
    expect(container.read(workflowProvider).value!.workflows, isEmpty);
    await close(tester);
  });

  testWidgets('a question to an AI names it and the learned items that go with it', (tester) async {
    await page(
      tester,
      const WorkflowsPage(),
      using: Smart(setup: const HelpAiSetup(via: HelpAi.anthropic)),
    );
    await container.read(helpAiProvider.future);
    await container.read(knowledgeProvider.future);
    final known = container.read(knowledgeProvider.notifier);
    await known.remember(KnowledgeKind.fact, 'I drink green tea');
    await known.remember(KnowledgeKind.fact, 'I owe my brother money');
    final items = container.read(knowledgeProvider).value!.items;
    await known.setOnline(items.firstWhere((i) => i.sentence.contains('green')).id, true);
    final engine = container.read(workflowProvider.notifier);
    await engine.save(
      const Workflow(
        id: 'w1',
        name: 'Ask',
        trigger: ManualTrigger(),
        steps: [
          WorkflowStep('brahma.askAi', {
            'question': StepValue.fixed('What does tea cost?'),
            'notes': StepValue.fixed('Yes'),
          }),
        ],
      ),
    );
    await engine.run('w1');
    await tester.pumpAndSettle();
    expect(find.textContaining('Ask Anthropic'), findsWidgets);
    final sent = find.textContaining('from what Brahma has learned (1)');
    expect(tester.widget<Text>(sent).data, allOf(contains('green tea'), isNot(contains('brother'))));

    (container.read(helpAiProvider.notifier) as FakeSetup).change(const HelpAiSetup(via: HelpAi.openai));
    await tester.pumpAndSettle();
    expect(find.textContaining('The chosen AI has changed'), findsOneWidget);
    await sayYes(tester);
    expect(smart.sent, isEmpty);
    expect(find.textContaining('Ask OpenAI'), findsWidgets);
    await close(tester);
  });

  testWidgets('Yes to an AI stays off until the learned items are known, and when they cannot be', (
    tester,
  ) async {
    const asking = Workflow(
      id: 'w1',
      name: 'Ask',
      trigger: ManualTrigger(),
      steps: [
        WorkflowStep('brahma.askAi', {
          'question': StepValue.fixed('What does tea cost?'),
          'notes': StepValue.fixed('Yes'),
        }),
      ],
    );
    FilledButton button() => tester.widget(yes());
    const setup = HelpAiSetup(via: HelpAi.anthropic);

    // Something learned and switched on, kept from an earlier start.
    final db = FakeDb();
    await page(
      tester,
      const WorkflowsPage(),
      using: Smart(setup: setup, db: db),
    );
    await container.read(knowledgeProvider.future);
    final known = container.read(knowledgeProvider.notifier);
    await known.remember(KnowledgeKind.fact, 'I drink green tea');
    await known.setOnline(container.read(knowledgeProvider).value!.items.single.id, true);
    await container.read(workflowProvider.notifier).save(asking);
    await close(tester);

    for (final fails in [false, true]) {
      final loading = Completer<void>();
      db.knowing = loading.future;
      await page(
        tester,
        const WorkflowsPage(),
        using: Smart(setup: setup, db: db),
      );
      await container.read(workflowProvider.notifier).run('w1');
      await tester.pumpAndSettle();
      await tester.pump(ApprovalCard.pause);
      expect(find.textContaining('Loading what Brahma has learned'), findsOneWidget);
      expect(find.textContaining('has changed'), findsNothing);
      expect(button().onPressed, isNull);

      fails ? loading.completeError(StateError('unreadable')) : loading.complete();
      await tester.pumpAndSettle();
      if (fails) {
        expect(find.textContaining('What Brahma has learned could not be loaded'), findsOneWidget);
        expect(button().onPressed, isNull);
      } else {
        expect(find.textContaining('green tea'), findsOneWidget);
        await sayYes(tester);
        expect(smart.sent.single, contains('green tea'));
      }
      await close(tester);
    }
  });

  /// Needs its text; there was a time it did not.
  WorkflowAction needy() => WorkflowAction(
    id: 'artha.add',
    label: 'Add an entry',
    about: 'Adds it.',
    effects: const {ActionEffect.important},
    params: const [ActionParam(id: 'text', label: 'What')],
    run: (_, _) async => null,
  );

  Future<void> fillIn(WidgetTester tester, String button) async {
    expect(tester.takeException(), isNull);
    expect(find.byType(WorkflowEditorPage), findsOneWidget);
    FilledButton save() => tester.widget(find.widgetWithText(FilledButton, button));
    expect(save().onPressed, isNull);
    await tester.enterText(find.widgetWithText(TextField, 'What').last, 'Tea');
    await tester.pumpAndSettle();
    expect(save().onPressed, isNotNull);
    await tester.tap(find.widgetWithText(FilledButton, button));
    await tester.pumpAndSettle();
    final step = container.read(workflowProvider).value!.workflows.single.steps.single;
    expect(step.values['text'], const StepValue.fixed('Tea'));
  }

  testWidgets('a suggestion that needs something filled in opens, and can be saved then', (tester) async {
    final offer = WorkflowSuggestion(
      id: 's1',
      workflow: const Workflow(
        id: 'w1',
        name: 'Add tea',
        trigger: ManualTrigger(),
        steps: [WorkflowStep('artha.add', {})],
      ),
      why: 'You did it three times.',
      missing: const ['What'],
    );
    await page(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () =>
              Navigator.of(context)
                  .push(MaterialPageRoute<void>(builder: (_) => WorkflowEditorPage(suggestion: offer))),
          child: const Text('Open'),
        ),
      ),
      using: Smart()..actions = [needy()],
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await fillIn(tester, 'Turn on');
    await close(tester);
  });

  testWidgets('a saved workflow whose action needs more now can still be edited', (tester) async {
    const saved = Workflow(
      id: 'w1',
      name: 'Add tea',
      trigger: ManualTrigger(),
      steps: [WorkflowStep('artha.add', {})],
    );
    final db = FakeDb()..settings['learn.workflows.v1'] = jsonEncode([saved.toJson()]);
    await page(tester, const WorkflowsPage(), using: Smart(db: db)..actions = [needy()]);
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await fillIn(tester, 'Save');
    await close(tester);
  });

  testWidgets('notes are cleared only after a yes, one or all', (tester) async {
    await page(tester, const HomePage());
    await container.read(suiteNotesProvider.future);
    final notes = container.read(suiteNotesProvider.notifier);
    for (final text in ['one', 'two', 'three']) {
      await notes.add('Note', text);
    }
    await tester.pumpAndSettle();
    int left() => container.read(suiteNotesProvider).value!.length;
    Future<void> clear(Finder button, String word, int before, int after) async {
      for (final (answer, count) in [('Cancel', before), (word, after)]) {
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(left(), before);
        await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text(answer)));
        await tester.pumpAndSettle();
        expect(left(), count);
      }
    }

    await clear(find.byTooltip('Clear this note').first, 'Clear', 3, 2);
    await clear(find.text('Clear all'), 'Clear all', 2, 0);
    await close(tester);
  });

  testWidgets('"What happened" is cleared only after a yes, which tells of the set-aside copy', (
    tester,
  ) async {
    const history = 'learn.workflow_log.v1';
    final db = FakeDb();
    await page(tester, const WorkflowsPage(), using: Smart(db: db));
    await waitingCopy(tester);
    await container
        .read(workflowProvider.notifier)
        .decline(container.read(workflowProvider).value!.waiting.single.id);
    await tester.pumpAndSettle();
    await close(tester);
    db.settings[history] = jsonEncode([...jsonDecode(db.settings[history]!) as List, 'broken']);

    await page(tester, const WorkflowsPage(), using: Smart(db: db));
    int entries() => container.read(workflowProvider).value!.log.length;
    expect(entries(), greaterThan(0));
    for (final answer in ['Cancel', 'Clear']) {
      await tester.tap(find.widgetWithText(TextButton, 'Clear'));
      await tester.pumpAndSettle();
      expect(entries(), greaterThan(0));
      expect(db.settings['$history.damaged'], contains('broken'));
      expect(find.textContaining('set-aside copy of history'), findsOneWidget);
      await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text(answer)));
      await tester.pumpAndSettle();
    }
    expect(entries(), 0);
    expect(db.settings['$history.damaged'] ?? '', isEmpty);
    await close(tester);
  });

  testWidgets('counts of repeated actions can be seen and deleted when nothing else is kept', (tester) async {
    await page(tester, const LearnedPage());
    OutlinedButton all() =>
        tester.widget(find.ancestor(of: find.text('Delete all'), matching: find.bySubtype<OutlinedButton>()));
    expect(all().onPressed, isNull);
    await container.read(workflowHabitsProvider.future);
    await container.read(suiteReporterProvider).openedApp('Vidya');
    await tester.pumpAndSettle();
    final known = container.read(knowledgeProvider.notifier);
    for (final i in container.read(knowledgeProvider).value!.knowledge.items) {
      await known.delete(i.id);
    }
    await tester.pumpAndSettle();
    WorkflowHabits habits() => container.read(workflowHabitsProvider).value!;
    expect(habits().counting, isNotEmpty);
    await tester.tap(find.text('Repeated actions (${habits().counting.length})'));
    await tester.pumpAndSettle();
    expect(find.textContaining(': once. '), findsWidgets);

    await tester.tap(find.text('Delete all'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete all'));
    await tester.pumpAndSettle();
    expect(habits().counting, isEmpty);
    expect(all().onPressed, isNull);
    await close(tester);
  });

  testWidgets('damaged counts can be deleted, on both pages, after a yes', (tester) async {
    const habits = 'learn.habits.v1';
    for (final screen in [const LearnedPage(), const WorkflowsPage()]) {
      final db = FakeDb()..settings[habits] = '{broken';
      await page(tester, screen, using: Smart(db: db));
      expect(db.settings['$habits.damaged'], contains('{broken'));
      await tester.tap(find.text(screen is LearnedPage ? 'Delete all' : 'Delete the counts'));
      await tester.pumpAndSettle();
      expect(db.settings['$habits.damaged'], contains('{broken'));
      await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.byType(FilledButton)));
      await tester.pumpAndSettle();
      expect(db.settings['$habits.damaged'] ?? '', isEmpty);
      expect(container.read(workflowHabitsProvider).value!.damaged, isFalse);
      expect(find.byType(UnreadableCard), findsNothing);
      await close(tester);
    }
  });

  testWidgets('Sight switched off while a picture is picked or read drops it', (tester) async {
    final picked = Completer<void>();
    await page(tester, const SightPage(), using: Smart()..picking = picked.future);
    await tester.tap(find.text('Read a picture'));
    await tester.pump();
    await container.read(sightOnProvider.notifier).set(false);
    picked.complete();
    await tester.pumpAndSettle();
    expect(find.byType(SightSheet), findsNothing);
    await close(tester);

    await page(tester, const SightPage(), using: Smart());
    await tester.tap(find.text('Read a picture'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await container.read(sightOnProvider.notifier).set(false);
    Navigator.of(tester.element(find.byType(SightSheet))).pop(const SightResult(text: 'Read'));
    await tester.pumpAndSettle();
    await container.read(sightOnProvider.notifier).set(true);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('sight.text')), findsNothing);
    await close(tester);
  });

  testWidgets('Sight switched off while the list of windows is open looks at none', (tester) async {
    await page(tester, const SightPage());
    for (final button in ['Read a window', 'Pick a window to watch']) {
      await container.read(sightOnProvider.notifier).set(true);
      await tester.pumpAndSettle();
      await tester.tap(find.text(button));
      await tester.pumpAndSettle();
      await container.read(sightOnProvider.notifier).set(false);
      await tester.tap(find.text('Parcel tracking'));
      await tester.pumpAndSettle();
    }
    expect(smart.screen.looks, 0);
    expect(container.read(sightWatchesProvider), isEmpty);
    await close(tester);
  });

  testWidgets('a double tap that closes a page over a question does not answer it', (tester) async {
    await page(tester, const WorkflowsPage());
    final copied = catchCopies(tester);
    await waitingCopy(tester);
    await tester.pump(ApprovalCard.pause);
    final shown = tester.element(find.byType(ApprovalCard));
    unawaited(
      showDialog<void>(
        context: shown,
        builder: (_) => const AlertDialog(content: Text('Over it')),
      ),
    );
    await tester.pumpAndSettle();
    await tester.pump(ApprovalCard.pause);
    Navigator.of(shown).pop();
    // The dialog is still fading, but no longer takes taps.
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(yes(), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(copied, isEmpty);
    await sayYes(tester);
    expect(copied, ['Tea 2.50 exactly']);
    await close(tester);
  });

  testWidgets('phone width with large text does not overflow', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    const phone = Size(360, 6000);
    final editing = Workflow(
      id: 'w1',
      name: 'A workflow with quite a long name to wrap',
      trigger: const SeenTrigger(source: 'sight', kind: 'window changed', pattern: r'(?<amount>\d+)'),
      conditions: const [
        WorkflowCondition.timeBetween(540, 1020),
        WorkflowCondition.dayIs({1, 2, 3}),
        WorkflowCondition.factIs('window', 'Prices'),
      ],
      steps: const [
        WorkflowStep('brahma.copyText', {'text': StepValue.match('amount')}),
        WorkflowStep('brahma.askAi', {'question': StepValue.fixed('Is it fair?')}),
      ],
    );
    final trouble = <String>[];
    for (final screen in [
      const SightPage(),
      const WorkflowsPage(),
      const LearnedPage(),
      WorkflowEditorPage(workflow: editing),
      const HomePage(),
      const SettingsPage(),
    ]) {
      await page(tester, screen, size: phone, using: Smart());
      await container.read(knowledgeProvider.notifier).remember(KnowledgeKind.fact, 'I like green tea ' * 6);
      await container.read(workflowProvider.notifier).save(editing);
      await container.read(sightWatchesProvider.notifier).start(_prices, SightWatches.usual);
      await waitingCopy(tester);
      if (tester.takeException() case final e?) trouble.add('${screen.runtimeType}: $e');
      await close(tester);
    }
    expect(trouble, isEmpty);
  });

  test('Help covers the three screens', () {
    expect(
      brahmaHelpArticles.map((a) => a.id),
      containsAll(['start.sight', 'start.workflows', 'start.learned']),
    );
  });
}
