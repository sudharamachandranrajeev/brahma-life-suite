import 'dart:async';
import 'dart:convert';

import 'package:brahma_core/brahma_core.dart';
import 'package:flutter_test/flutter_test.dart';

import 'learn_support.dart';

const _sendText = [
  WorkflowStep('t.send', {'note': StepValue.text()}),
];
const _saveHi = [
  WorkflowStep('t.save', {'note': StepValue.fixed('hi')}),
];
const _workflows = 'learn.workflows.v1', _times = 'learn.workflow_times.v1';

Future<WaitingStep> _ask(Rig rig) async => (await rig.state).waiting.single;

/// Lets everything that can go on without the held writes go on.
Future<void> _settle() => Future<void>.delayed(Duration.zero);

const _fixed = [
  WorkflowStep('t.save', {'note': StepValue.fixed('hi')}),
];

void main() {
  setUp(didRun.clear);

  group('secrets', () {
    test('are judged with their label, fact name and pattern part, and by the whole text', () async {
      const code = ActionParam(id: 'v', label: 'PIN'), plain = ActionParam(id: 'v', label: 'Note');
      Future<void> refused(ActionParam p, StepValue from, Observation o, [String pattern = '']) async {
        didRun.clear();
        final rig = Rig(
          actions: [
            testAction('t.x', params: [p]),
          ],
        );
        await rig.engine.save(
          testFlow(
            'a',
            trigger: SeenTrigger(kind: 'mail', pattern: pattern),
            steps: [
              WorkflowStep('t.x', {'v': from}),
            ],
          ),
        );
        await rig.observe(o);
        expect(didRun, isEmpty, reason: '${o.text} ${o.facts}');
        expect((await rig.state).log.first.status, RunStatus.failed);
        expect((await rig.state).log.first.lines.join(), isNot(contains('4821')));
      }

      await refused(code, const StepValue.text(), testMail('4821'));
      await refused(plain, const StepValue.fact('pin'), testMail('x', facts: {'pin': '4821'}));
      await refused(plain, const StepValue.match('pin'), testMail('number 4821'), r'(?<pin>\d+)');
      await refused(plain, const StepValue.match('n'), testMail('your PIN is 4821'), r'(?<n>\d+)');
      // Cleaning up joins what was apart; the raw text still counts.
      await refused(plain, const StepValue.text(), testMail('PIN:\n\n4821'));
      final long = '${'word ' * 797}my number 4111 1111 1111 1111 4821';
      await refused(plain, const StepValue.match('w'), testMail(long), r'^(?<w>\w+)');
    });

    test('cut in half by the log are hidden, and a secret name is refused before it is cut', () async {
      final rig = Rig(
        actions: [testAction('t.x', run: (_, _) async => '${'word ' * 36}card 4111 1111 1111 1111')],
      );
      await rig.engine.save(
        testFlow('a', trigger: const ManualTrigger(), steps: const [WorkflowStep('t.x')]),
      );
      await rig.engine.run('a');
      expect((await rig.state).log.first.lines.single, isNot(contains('4111')));
      await expectLater(
        rig.engine.save(testFlow('b').copyWith(name: '${'word ' * 13}card 4111 1111 1111 1111')),
        throwsA(isA<LearnException>()),
      );
    });
  });

  group('the yes', () {
    test('is given to an ordered list; labels that repeat are refused', () async {
      const a = ActionParam(id: 'a', label: 'To'), b = ActionParam(id: 'b', label: 'Body');
      const again = ActionParam(id: 'b', label: ' to ');
      const steps = [
        WorkflowStep('t.x', {'b': StepValue.fixed('hello'), 'a': StepValue.fixed('Sam')}),
      ];
      final actions = [
        testAction('t.x', effects: {ActionEffect.sends}, params: [a, b]),
      ];
      final rig = Rig(actions: actions);
      await rig.engine.save(testFlow('a', trigger: const ManualTrigger(), steps: steps));
      await rig.engine.run('a');
      final ask = await _ask(rig);
      expect(ask.shown, [(label: 'To', value: 'Sam'), (label: 'Body', value: 'hello')]);
      actions[0] = testAction('t.x', effects: {ActionEffect.sends}, params: [a, again]);
      await rig.engine.approve(ask.id);
      expect(didRun, isEmpty);
      expect(await rig.lastStatus, RunStatus.failed);
      await expectLater(
        rig.engine.save(testFlow('b', trigger: const ManualTrigger(), steps: steps)),
        throwsA(isA<LearnException>()),
      );
    });

    test('does not cover an action registered differently since', () async {
      WorkflowAction act({
        String label = 'Send it',
        Set<ActionEffect> effects = const {ActionEffect.sends, ActionEffect.pays},
        ActionParam param = noteParam,
      }) => WorkflowAction(
        id: 't.send',
        label: label,
        effects: effects,
        params: [param],
        run: (_, v) async {
          didRun.add('$v');
          return null;
        },
      );
      for (final changed in [
        act(label: 'Send it to everyone'),
        act(effects: {ActionEffect.sends}),
        act(effects: {}),
        act(
          param: const ActionParam(id: 'note', label: 'Receiver'),
        ),
      ]) {
        didRun.clear();
        final actions = [act()];
        final rig = Rig(actions: actions);
        await rig.engine.save(testFlow('a', steps: _sendText));
        await rig.observe(testMail('hello'));
        final first = await _ask(rig);
        actions[0] = changed;
        await rig.engine.approve(first.id);
        expect(didRun, isEmpty);
        final second = await _ask(rig);
        expect(second.action, changed.label);
        expect(second.effects, changed.effects);
        expect(second.id, isNot(first.id));
        expect(first.askedAgain, isNull);
        expect(second.askedAgain, contains('changed after your yes'));
        // Still there after the state is made anew.
        await rig.observe(testMail('more'));
        expect(((await _ask(rig)).askedAgain, (await _ask(rig)).number), (second.askedAgain, second.number));
        await rig.engine.approve(second.id);
        expect(didRun, ['{note: hello}']);
      }
      // Registered again just the same: the yes holds.
      didRun.clear();
      final actions = [act()];
      final rig = Rig(actions: actions);
      await rig.engine.save(testFlow('a', steps: _sendText));
      await rig.observe(testMail('hello'));
      actions[0] = act();
      await rig.engine.approve((await _ask(rig)).id);
      expect(didRun, hasLength(1));
    });

    test('given twice for one question never answers the next', () async {
      final rig = Rig();
      await rig.engine.save(testFlow('a', steps: [..._sendText, ..._sendText]));
      await rig.observe(testMail('hello'));
      final first = await _ask(rig);
      await rig.engine.approve(first.id);
      await expectLater(rig.engine.approve(first.id), throwsA(isA<LearnException>()));
      final second = await _ask(rig);
      expect(second.number, greaterThan(first.number));
      expect(second.askedAgain, isNull);
      expect(didRun, hasLength(1));
      await rig.engine.approve(second.id);
      expect(didRun, hasLength(2));
    });

    test('counts once when given twice at the same time', () async {
      final rig = Rig();
      await rig.engine.save(testFlow('a', steps: _sendText));
      await rig.observe(testMail('hello'));
      final id = (await _ask(rig)).id;
      final results = await Future.wait([
        for (var i = 0; i < 2; i++) rig.engine.approve(id).then((_) => true, onError: (_) => false),
      ]);
      expect(results, unorderedEquals([true, false]));
      expect(didRun, hasLength(1));
    });

    test('loses to a pause at any moment before the step, also a short one', () async {
      for (final held in ['learn.workflow_log.v1', 'learn.knowledge.v1', 'learn.workflows.paused']) {
        for (final approveFirst in [true, false]) {
          didRun.clear();
          final rig = Rig();
          await rig.engine.save(testFlow('a', steps: _sendText));
          await rig.observe(testMail('hello'));
          final id = (await _ask(rig)).id, gate = rig.db.hold[held] = Completer<void>();
          Future<void> yes() => rig.engine.approve(id).then((_) {}, onError: (_) {});
          final all = [
            if (approveFirst) yes(),
            rig.engine.setPaused(true),
            rig.engine.setPaused(false),
            if (!approveFirst) yes(),
          ];
          await _settle();
          gate.complete();
          await Future.wait(all);
          expect(didRun, isEmpty, reason: '$held $approveFirst');
          expect((await rig.state).waiting, isEmpty);
          expect(await rig.lastStatus, RunStatus.stopped);
        }
      }
    });

    test('is learned only after its step ran', () async {
      final rig = Rig();
      await rig.engine.save(testFlow('a', steps: _sendText));
      await rig.observe(testMail('hello'));
      final gate = rig.db.hold['learn.knowledge.v1'] = Completer<void>();
      final yes = rig.engine.approve((await _ask(rig)).id);
      for (var i = 0; i < 5; i++) {
        await _settle();
      }
      expect(didRun, hasLength(1));
      gate.complete();
      await yes;
      expect(rig.db.settings['learn.knowledge.v1'], contains('Usually says yes'));
    });

    test('is not learned when everything was deleted while its step ran', () async {
      final gate = Completer<void>();
      final rig = Rig(
        actions: [
          testAction(
            't.send',
            effects: {ActionEffect.sends},
            params: [noteParam],
            run: (_, _) async {
              await gate.future;
              return null;
            },
          ),
        ],
      );
      await rig.engine.save(testFlow('a', steps: _sendText));
      await rig.observe(testMail('hello'));
      final yes = rig.engine.approve((await _ask(rig)).id);
      await _settle();
      rig.clock.pass(const Duration(seconds: 5));
      await rig.container.read(knowledgeProvider.notifier).deleteAll();
      rig.clock.pass(const Duration(seconds: 5));
      gate.complete();
      await yes;
      expect((await rig.container.read(knowledgeProvider.future)).items, isEmpty);
    });

    test('is refused when it comes too late, by the clock or by time passed', () async {
      for (final late in <void Function(TestClock c)>[
        (c) => c.pass(const Duration(hours: 25)),
        (c) => c.jump(c.now.add(const Duration(hours: 25))),
        (c) => c
          ..pass(const Duration(hours: 25))
          ..jump(monday.subtract(const Duration(days: 3))),
      ]) {
        final rig = Rig();
        await rig.engine.save(testFlow('a', steps: _sendText));
        await rig.observe(testMail('hello'));
        late(rig.clock);
        await expectLater(rig.engine.approve((await _ask(rig)).id), throwsA(isA<LearnException>()));
        expect(didRun, isEmpty);
        expect(await rig.lastStatus, RunStatus.stopped);
      }
    });

    test('is not needed after a no, or for a workflow edited meanwhile', () async {
      final rig = Rig();
      await rig.engine.save(testFlow('a', steps: _sendText));
      await rig.observe(testMail('hello'));
      var id = (await _ask(rig)).id;
      await rig.engine.decline(id);
      await expectLater(rig.engine.approve(id), throwsA(isA<LearnException>()));
      await rig.observeLater(testMail('hello'));
      id = (await _ask(rig)).id;
      final gate = rig.db.hold[_workflows] = Completer<void>();
      final edit = rig.engine.save(testFlow('a'));
      final yes = rig.engine.approve(id).then((_) {}, onError: (_) {});
      await _settle();
      gate.complete();
      await Future.wait([edit, yes]);
      expect(didRun, isEmpty);
      expect((await rig.state).waiting, isEmpty);
    });
  });

  group('changes while storage is slow', () {
    test('a workflow switched off, edited or deleted during tick does not start', () async {
      for (final change in <Future<void> Function(WorkflowEngine e)>[
        (e) => e.setEnabled('a', false),
        (e) => e.save(testFlow('a', trigger: const ManualTrigger(), steps: _saveHi)),
        (e) => e.remove('a'),
      ]) {
        final rig = Rig();
        await rig.engine.save(
          testFlow(
            'a',
            trigger: const TimeTrigger(minute: 10 * 60),
            steps: _saveHi,
          ),
        );
        rig.clock.now = DateTime(2026, 6, 1, 10, 1);
        final gate = rig.db.hold[_times] = Completer<void>();
        final tick = rig.engine.tick(), changed = change(rig.engine);
        await _settle();
        gate.complete();
        await Future.wait([tick, changed]);
        expect(didRun, isEmpty);
      }
    });

    test('nothing starts while the switch is being saved', () async {
      final rig = Rig();
      await rig.engine.save(testFlow('a'));
      final gate = rig.db.hold[_workflows] = Completer<void>();
      final off = rig.engine.setEnabled('a', false);
      final seen = rig.observe(testMail('hello'));
      await _settle();
      gate.complete();
      await Future.wait([off, seen]);
      expect(didRun, isEmpty);
    });

    test('switching on works on what is stored, and never brings back a deleted one', () async {
      final rig = Rig();
      await rig.engine.save(testFlow('a').copyWith(enabled: false));
      final edited = testFlow('a', maxPerHour: 3).copyWith(name: 'New name', enabled: false);
      await Future.wait([rig.engine.save(edited), rig.engine.setEnabled('a', true)]);
      final w = (await rig.state).workflows.single;
      expect((w.name, w.maxPerHour, w.enabled), ('New name', 3, true));
      await rig.engine.setEnabled('a', false);
      await Future.wait([rig.engine.remove('a'), rig.engine.setEnabled('a', true)]);
      expect((await rig.state).workflows, isEmpty);
    });

    test('two events at once start a workflow once', () async {
      final rig = Rig();
      await rig.engine.save(testFlow('a'));
      final gate = rig.db.hold['learn.workflow_events.v1'] = Completer<void>();
      final both = [rig.engine.observe(testMail('one')), rig.engine.observe(testMail('two'))];
      await _settle();
      gate.complete();
      final ids = (await Future.wait(both)).expand((i) => i);
      expect(ids, hasLength(1));
      expect(didRun, hasLength(1));
      await rig.quiet();
      expect(didRun, hasLength(2));
    });
  });

  group('limits', () {
    Future<Rig> full() async {
      final rig = Rig();
      await rig.engine.save(testFlow('a', maxPerHour: 2));
      for (var i = 0; i < 3; i++) {
        await rig.observeLater(testMail('$i'));
      }
      expect(didRun, hasLength(2));
      return rig;
    }

    test('hold when the clock jumps either way, and end after an hour', () async {
      for (final days in [-400, 400]) {
        didRun.clear();
        final rig = await full();
        rig.clock.jump(monday.add(Duration(days: days)));
        await rig.observeLater(testMail('more'));
        expect(didRun, hasLength(2), reason: '$days');
        expect((await rig.state).held, {'a': 2}, reason: '$days');
        rig.clock.pass(const Duration(hours: 1));
        await rig.quiet();
        expect(didRun, hasLength(4), reason: '$days');
      }
    });

    test('hold after clearing the log and starting again, also with the clock set back', () async {
      final rig = await full();
      await rig.engine.clearLog();
      expect((await rig.state).log, isEmpty);
      for (final at in [monday.add(const Duration(minutes: 5)), monday.subtract(const Duration(days: 9))]) {
        final after = Rig(db: rig.db)..clock.jump(at);
        await after.observeLater(testMail('more'));
        expect(didRun, hasLength(2));
      }
      final after = Rig(db: rig.db)..clock.jump(monday.subtract(const Duration(days: 9)));
      await after.state;
      after.clock.pass(const Duration(hours: 1));
      await after.observeLater(testMail('later'));
      expect(didRun, hasLength(3));
    });

    test('fall back on the log when their own record is damaged', () async {
      final rig = await full();
      rig.db.settings['learn.workflow_starts.v1'] = '[{"wor';
      await Rig(db: rig.db).observeLater(testMail('more'));
      expect(didRun, hasLength(2));
    });

    test('and the log cannot be cleared by an action', () async {
      Object? error;
      final rig = Rig(
        actions: [
          testAction(
            't.x',
            run: (ref, _) async {
              await ref.read(workflowProvider.notifier).clearLog().catchError((Object e) => error = e);
              return null;
            },
          ),
        ],
      );
      await rig.engine.save(
        testFlow('a', trigger: const ManualTrigger(), steps: const [WorkflowStep('t.x')]),
      );
      await rig.engine.run('a');
      expect(error, isA<LearnException>());
    });
  });

  group('time triggers', () {
    Future<Rig> daily(int minute, {DateTime? from}) async {
      final rig = Rig()..clock.jump(from ?? monday);
      await rig.engine.save(
        testFlow(
          'a',
          trigger: TimeTrigger(minute: minute),
          steps: _saveHi,
        ),
      );
      return rig;
    }

    test('do not run again when the clock is set back, and go on after a wrong year', () async {
      final rig = await daily(10 * 60);
      rig.clock.now = DateTime(2026, 6, 1, 10, 1);
      await rig.engine.tick();
      expect(didRun, hasLength(1));
      for (final t in [DateTime(2026, 6, 1, 9, 30), DateTime(2026, 6, 1, 10), DateTime(2026, 5, 31, 10, 1)]) {
        rig.clock.jump(t);
        await rig.engine.tick();
        expect(didRun, hasLength(1), reason: '$t');
      }
      rig.clock.jump(DateTime(2031, 1, 1, 10, 1));
      await rig.engine.tick();
      expect(didRun, hasLength(2));
      rig.clock.jump(DateTime(2026, 6, 3, 9));
      await rig.engine.tick();
      rig.clock.now = DateTime(2026, 6, 3, 10);
      await rig.engine.tick();
      expect(didRun, hasLength(3));
    });

    test('saved while the clock was ahead still run', () async {
      final rig = await daily(10 * 60, from: DateTime(2031));
      rig.clock.jump(monday);
      await rig.engine.tick();
      rig.clock.now = DateTime(2026, 6, 1, 10);
      await rig.engine.tick();
      expect(didRun, hasLength(1));
    });

    test('run once a day over midnight and both changes of summer time', () async {
      for (final minute in [0, 90, 1439]) {
        for (final from in [
          DateTime(2026, 3, 27, 12),
          DateTime(2026, 10, 23, 12),
          DateTime(2026, 12, 30, 12),
        ]) {
          didRun.clear();
          final rig = await daily(minute, from: from);
          for (var i = 0; i < 4 * 24 * 4; i++) {
            rig.clock.pass(const Duration(minutes: 15));
            await rig.engine.tick();
          }
          expect(didRun, hasLength(4), reason: '$minute $from');
        }
      }
    });

    test('judge their conditions by when they were due', () async {
      final rig = Rig();
      await rig.engine.save(
        testFlow(
          'a',
          trigger: const TimeTrigger(minute: 23 * 60 + 55),
          conditions: const [
            WorkflowCondition.dayIs({1}),
            WorkflowCondition.timeBetween(23 * 60, 24 * 60 - 1),
          ],
          steps: _saveHi,
        ),
      );
      rig.clock.now = DateTime(2026, 6, 2, 0, 10);
      await rig.engine.tick();
      expect(didRun, hasLength(1));
    });

    test('do not make up what lost marks can no longer rule out', () async {
      final rig = await daily(10 * 60);
      rig.clock.now = DateTime(2026, 6, 1, 10, 1);
      await rig.engine.tick();
      rig.db.settings[_times] = '{"a":';
      final after = Rig(db: rig.db)..clock.jump(DateTime(2026, 6, 1, 10, 5));
      await after.engine.tick();
      expect(didRun, hasLength(1));
      after.clock.now = DateTime(2026, 6, 2, 10);
      await after.engine.tick();
      expect(didRun, hasLength(2));
    });
  });

  test('a listener outside the action cannot keep a workflow going', () async {
    final changes = StreamController<String>();
    late Rig rig;
    final reports = <Future<void>>[];
    // Subscribed here, so outside every action's zone.
    final sub = changes.stream.listen((s) {
      expect(insideWorkflow, isFalse);
      reports.add(
        Future<void>.delayed(Duration.zero).then((_) => rig.engine.observe(testMail(s, kind: 'changed'))),
      );
    });
    addTearDown(sub.cancel);
    rig = Rig(
      actions: [
        testAction(
          't.x',
          run: (_, _) async {
            changes.add('more');
            return null;
          },
        ),
      ],
    );
    await rig.engine.save(
      testFlow(
        'a',
        trigger: const SeenTrigger(kind: 'changed'),
        steps: const [WorkflowStep('t.x')],
      ),
    );
    // Fast, the hourly limit holds it. Slower than that, it ends by itself.
    for (final pause in [Duration.zero, const Duration(minutes: 10)]) {
      didRun.clear();
      await rig.engine.observe(testMail('go', kind: 'changed'));
      for (var i = 0; i < 40; i++) {
        await _settle();
        await _settle();
        await Future.wait(reports);
        rig.clock.pass(pause);
        await rig.quiet();
      }
      final state = await rig.state;
      if (pause == Duration.zero) {
        expect(didRun, hasLength(12));
        expect(
          [state.held, state.missed],
          [
            {'a': 1},
            isEmpty,
          ],
        );
        await rig.engine.setPaused(true);
        await rig.engine.setPaused(false);
      } else {
        expect(didRun, hasLength(13));
        expect(
          [state.held, state.missed],
          [
            isEmpty,
            {'a': 2},
          ],
        );
      }
      rig.clock.pass(const Duration(hours: 2));
    }
  });

  test('an event does its steps once, also over a restart; its id is not kept', () async {
    final rig = Rig();
    await rig.engine.save(testFlow('a'));
    Observation event(String text) => Observation(source: 'vani', kind: 'mail', at: monday, text: text);
    await rig.observe(event('hello'));
    await Rig(db: rig.db).observe(event('hello'));
    expect(didRun, hasLength(1));
    await Rig(db: rig.db).observe(event('other'));
    expect(didRun, hasLength(2));
    expect(rig.db.settings['learn.workflow_events.v1'], isNot(contains(event('hello').id)));
  });

  test('a changed workflow does no further step, however slow the storage is', () async {
    for (final change in <Future<void> Function(WorkflowEngine e, Workflow w)>[
      (e, w) => e.remove('a'),
      (e, w) => e.setEnabled('a', false),
      (e, w) => e.save(w),
    ]) {
      didRun.clear();
      final gate = Completer<void>();
      final rig = Rig(
        actions: [
          testAction(
            't.slow',
            run: (_, _) async {
              await gate.future;
              return null;
            },
          ),
          saveAction,
        ],
      );
      final flow = testFlow('a', steps: const [WorkflowStep('t.slow'), ..._fixed]);
      await rig.engine.save(flow);
      final first = rig.observe(testMail('one'));
      for (var i = 0; i < 5; i++) {
        await _settle();
      }
      await rig.observe(testMail('two'));
      // The step ends while the change is being saved.
      final saving = rig.db.hold['learn.workflows.v1'] = Completer<void>();
      final changed = change(rig.engine, flow);
      for (var i = 0; i < 5; i++) {
        await _settle();
      }
      gate.complete();
      for (var i = 0; i < 5; i++) {
        await _settle();
      }
      saving.complete();
      await changed;
      await first;
      expect(didRun, ['t.slow {}']);
    }
  });

  group('events that come too fast', () {
    List<Observation> batch(int n, {String kind = 'mail'}) => [
      for (var i = 0; i < n; i++) testMail('receipt $i', kind: kind),
    ];
    List<String> saved(int n) => [for (var i = 0; i < n; i++) 't.save {note: receipt $i}'];

    test('all run in the end, in order: ten in one sync', () async {
      for (final together in [true, false]) {
        didRun.clear();
        final rig = Rig();
        await rig.engine.save(testFlow('a'));
        if (together) {
          await Future.wait(batch(10).map(rig.observe));
        } else {
          for (final o in batch(10)) {
            await rig.observe(o);
          }
        }
        expect(didRun, saved(1));
        expect((await rig.state).held, {'a': 9});
        await rig.quiet();
        expect(didRun, saved(10));
        final state = await rig.state;
        expect([state.held, state.missed], everyElement(isEmpty));
        expect(state.log.where((e) => e.status == RunStatus.done), hasLength(10));
      }
    });

    testWidgets('are started by the engine itself when the quiet time is over', (tester) async {
      final rig = Rig();
      await rig.engine.save(testFlow('a'));
      for (final o in batch(3)) {
        await rig.observe(o);
      }
      await tester.pump(WorkflowEngine.quietTime - const Duration(seconds: 1));
      expect(didRun, saved(1));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(didRun, saved(3));
    });

    test('are counted and said when too many wait', () async {
      final rig = Rig();
      await rig.engine.save(testFlow('a', maxPerHour: 40));
      for (final o in batch(WorkflowEngine.maxHeld + 4)) {
        await rig.observe(o);
      }
      final state = await rig.state;
      expect(
        [state.held, state.missed],
        [
          {'a': WorkflowEngine.maxHeld},
          {'a': 3},
        ],
      );
      final said = state.log.where((e) => e.status == RunStatus.skipped);
      expect(said.single.lines.single, contains('Skipped 3 times'));
      expect(rig.db.settings['learn.workflow_log.v1'], contains('Skipped 3 times'));
      await rig.quiet();
      expect(didRun, saved(WorkflowEngine.maxHeld + 1));
    });

    test('keep to the hourly limit, and the rest runs when the hour is over', () async {
      final rig = Rig();
      await rig.engine.save(testFlow('a', maxPerHour: 4));
      for (final o in batch(10)) {
        await rig.observe(o);
      }
      await rig.quiet();
      for (var i = 0; i < 20; i++) {
        await rig.quiet();
      }
      expect(didRun, saved(4));
      var state = await rig.state;
      expect(
        [state.held, state.missed],
        [
          {'a': 6},
          isEmpty,
        ],
      );
      final said = state.log.where((e) => e.status == RunStatus.skipped);
      expect(said.single.lines.single, allOf(contains('4 runs an hour'), contains('waits')));
      rig.clock.pass(const Duration(hours: 1));
      await rig.quiet();
      expect(didRun, saved(8));
      rig.clock.pass(const Duration(hours: 1));
      await rig.quiet();
      expect(didRun, saved(10));
      state = await rig.state;
      expect([state.held, state.missed], everyElement(isEmpty));
    });

    test('also wait when they come at the limit, still at most twenty', () async {
      final rig = Rig();
      await rig.engine.save(testFlow('a', maxPerHour: 1));
      await rig.observe(testMail('receipt 0'));
      rig.clock.pass(const Duration(minutes: 1));
      for (final o in batch(WorkflowEngine.maxHeld + 3).skip(1)) {
        await rig.observe(o);
      }
      final state = await rig.state;
      expect(
        [state.held, state.missed],
        [
          {'a': WorkflowEngine.maxHeld},
          {'a': 2},
        ],
      );
      rig.clock.pass(const Duration(hours: 1));
      await rig.quiet();
      expect(didRun, saved(2));
    });

    testWidgets('start by themselves when the hour is over', (tester) async {
      final rig = Rig();
      await rig.engine.save(testFlow('a', maxPerHour: 1));
      for (final o in batch(2)) {
        await rig.observe(o);
      }
      rig.clock.pass(WorkflowEngine.quietTime);
      await tester.pump(WorkflowEngine.quietTime);
      await tester.pump();
      expect(didRun, saved(1));
      rig.clock.pass(const Duration(hours: 1));
      await tester.pump(const Duration(hours: 1));
      await tester.pump();
      expect(didRun, saved(2));
    });

    test('share the limit for all workflows', () async {
      final rig = Rig();
      for (var i = 0; i < 4; i++) {
        await rig.engine.save(testFlow('$i', trigger: SeenTrigger(kind: 'k$i'), maxPerHour: 30));
        for (final o in batch(16, kind: 'k$i')) {
          await rig.observe(o);
        }
        await rig.quiet();
      }
      expect(didRun, hasLength(WorkflowEngine.maxStartsPerHour));
      expect((await rig.state).held, {'3': 4});
      await rig.quiet();
      expect((await rig.state).log.map((e) => e.lines.first), contains(contains('All workflows together')));
      rig.clock.pass(const Duration(hours: 1));
      await rig.quiet();
      expect(didRun, hasLength(64));
    });

    test('that wait when the app closes are counted and said once', () async {
      final rig = Rig();
      await rig.engine.save(testFlow('a'));
      await rig.engine.save(testFlow('b', trigger: const SeenTrigger(kind: 'other')));
      for (final o in batch(5)) {
        await rig.observe(o);
      }
      expect(rig.db.settings['learn.workflow_held.v1'], '{"a":4}');
      expect(rig.db.settings.values.join(), isNot(contains('receipt')));
      final after = Rig(db: rig.db), state = await after.state;
      expect(
        [state.held, state.missed],
        [
          isEmpty,
          {'a': 4},
        ],
      );
      final said = state.log.where((e) => e.status == RunStatus.skipped);
      expect(said.single.lines.single, 'The app closed while 4 events waited.');
      expect(rig.db.settings['learn.workflow_log.v1'], contains('4 events waited'));
      final later = await Rig(db: rig.db).state;
      expect(later.missed, isEmpty);
      expect(later.log.where((e) => e.status == RunStatus.skipped), hasLength(1));
    });

    test('that waited are counted again when the count could not be moved to the history', () async {
      final rig = Rig();
      await rig.engine.save(testFlow('a'));
      for (final o in batch(3)) {
        await rig.observe(o);
      }
      rig.db.failWrites = true;
      expect((await Rig(db: rig.db).state).missed, {'a': 2});
      rig.db.failWrites = false;
      expect((await Rig(db: rig.db).state).missed, {'a': 2});
      expect((await Rig(db: rig.db).state).missed, isEmpty);
      // Not a number, or for a workflow that is gone: nothing to say.
      for (final raw in ['{"a":', '[]', '{"a":"x"}', '{"gone":3}']) {
        rig.db.settings['learn.workflow_held.v1'] = raw;
        expect((await Rig(db: rig.db).state).missed, isEmpty, reason: raw);
      }
    });

    test('are not cut off in a row while the user answers them', () async {
      for (final yes in [true, false]) {
        didRun.clear();
        final rig = Rig();
        const send = [
          WorkflowStep('t.send', {'note': StepValue.text()}),
        ];
        await rig.engine.save(testFlow('a', steps: send, maxPerHour: 3));
        for (final o in batch(8)) {
          await rig.observe(o);
        }
        for (var i = 0; i < 8; i++) {
          final ask = (await rig.state).waiting.single;
          expect(ask.shown.join(), contains('receipt $i'));
          await (yes ? rig.engine.approve(ask.id) : rig.engine.decline(ask.id));
          // Always under the limit.
          rig.clock.pass(const Duration(minutes: 50));
          await rig.quiet();
          await _settle(); // The next one starts without anyone awaiting it.
        }
        final state = await rig.state;
        expect([state.held, state.missed, state.waiting], everyElement(isEmpty));
        expect(didRun, hasLength(yes ? 8 : 0));
      }
    });

    test('are counted when their start cannot be saved', () async {
      final rig = Rig();
      await rig.engine.save(testFlow('a'));
      final gate = rig.db.hold['learn.workflow_starts.v1'] = Completer<void>();
      final report = rig.observe(testMail('one'));
      for (var i = 0; i < 5; i++) {
        await _settle();
      }
      rig.db.failWrites = true;
      gate.complete();
      expect(await report, isEmpty);
      expect(didRun, isEmpty);
      expect((await rig.state).missed, {'a': 1});
      expect((await rig.state).log.first.lines.single, contains('could not be saved'));
    });

    test('each ask their own question', () async {
      final rig = Rig();
      await rig.engine.save(testFlow('a', steps: _sendText));
      for (final o in batch(WorkflowEngine.maxHeld + 3)) {
        await rig.observe(o);
      }
      final first = await _ask(rig);
      expect((first.held, first.skipped), (WorkflowEngine.maxHeld, 2));
      await rig.engine.approve(first.id);
      expect((await rig.state).waiting, isEmpty);
      await rig.quiet();
      final second = await _ask(rig);
      expect(second.values, {'Note': 'receipt 1'});
      expect(second.held, WorkflowEngine.maxHeld - 1);
      // The rest has waited long enough: the next question follows at once.
      await rig.engine.decline(second.id);
      await _settle();
      expect((await _ask(rig)).values, {'Note': 'receipt 2'});
      expect(didRun, ['t.send {note: receipt 0}']);
    });

    test('are dropped by a pause, an edit, a switch-off and a delete', () async {
      for (final (said, change) in <(String, Future<void> Function(WorkflowEngine e))>[
        ('paused', (e) => e.setPaused(true).then((_) => e.setPaused(false))),
        ('changed', (e) => e.save(testFlow('a'))),
        ('changed', (e) => e.setEnabled('a', false).then((_) => e.setEnabled('a', true))),
        ('', (e) => e.remove('a').then((_) => e.save(testFlow('a')))),
      ]) {
        didRun.clear();
        final rig = Rig();
        await rig.engine.save(testFlow('a'));
        for (final o in batch(5)) {
          await rig.observe(o);
        }
        await change(rig.engine);
        final state = await rig.state;
        expect(state.held, isEmpty);
        // A deleted workflow has nothing to count for, but still the history.
        expect(state.missed, said.isEmpty ? isEmpty : {'a': 4});
        final line = state.log.firstWhere((e) => e.status == RunStatus.skipped).lines.single;
        expect(line, allOf(contains(said), contains('4 times')));
        await rig.quiet();
        expect(didRun, saved(1));
      }
    });

    test('can be dropped for one source, one kind or one watch', () async {
      final long = 'w' * 3000;
      Observation seen(String text, {String source = 'sight', String kind = 'mail', String window = 'A'}) =>
          testMail('x $text', source: source, kind: kind, facts: {'window': window});
      final rig = Rig();
      const send = [
        WorkflowStep('t.send', {'note': StepValue.text()}),
      ];
      await rig.engine.save(
        testFlow(
          'a',
          trigger: const SeenTrigger(contains: 'x'),
          steps: send,
        ),
      );
      await rig.engine.save(testFlow('b', trigger: const SeenTrigger(kind: 'mail')));
      for (final o in [
        seen('first'),
        seen('a1'),
        seen('b1', window: 'B'),
        seen('long', window: long),
        seen('sent', kind: 'sent'),
        seen('other', source: 'vani'),
      ]) {
        await rig.observe(o);
      }
      final ask = (await rig.state).waiting.single;
      expect((await rig.state).held, {'a': 5, 'b': 4});
      final told = <Map<String, int>>[];
      rig.container.listen(workflowProvider, (_, s) => told.add(s.requireValue.held));
      final log = rig.db.settings['learn.workflow_log.v1'];

      expect(await rig.engine.dropHeld('sight', facts: {'window': 'A'}, kind: 'mail'), 2);
      expect(told.last, {'a': 4, 'b': 3});
      expect(await rig.engine.dropHeld('sight', facts: {'window': long}), 2);
      expect(await rig.engine.dropHeld('sight', facts: {'window': 'C'}), 0);
      expect(await rig.engine.dropHeld('sight', kind: 'mail'), 2);
      expect(told.last, {'a': 2, 'b': 1});
      expect(jsonDecode(rig.db.settings['learn.workflow_held.v1']!), {'a': 2, 'b': 1});
      expect(await rig.engine.dropHeld('sight'), 1);

      final state = await rig.state;
      expect(state.held, {'a': 1, 'b': 1});
      expect(state.missed, isEmpty);
      expect(rig.db.settings['learn.workflow_log.v1'], log);
      // The question on screen still stands, and covers what it showed.
      expect([state.waiting.single.id, state.waiting.single.held], [ask.id, 1]);
      await rig.engine.approve(ask.id);
      await rig.quiet();
      expect(didRun, ['t.save {note: x first}', 't.send {note: x first}', 't.save {note: x other}']);
      expect((await rig.state).waiting.single.shown.join(), contains('other'));
    });

    test('dropped while a run is under way leave that run alone', () async {
      final gate = Completer<void>();
      final rig = Rig(
        actions: [
          testAction(
            't.save',
            params: [noteParam],
            run: (_, _) async {
              await gate.future;
              return null;
            },
          ),
        ],
      );
      await rig.engine.save(testFlow('a'));
      final first = rig.observe(testMail('receipt 0'));
      await _settle();
      await rig.observe(testMail('receipt 1'));
      expect(await rig.engine.dropHeld('vani'), 1);
      expect((await rig.state).log.first.status, RunStatus.running);
      gate.complete();
      await first;
      await rig.quiet();
      expect(didRun, saved(1));
      expect(await rig.lastStatus, RunStatus.done);
      expect((await rig.state).held, isEmpty);
      expect(rig.db.settings['learn.workflow_held.v1'], isEmpty);
    });

    test('dropped while their report is still being saved never start or wait', () async {
      for (final busy in [true, false]) {
        didRun.clear();
        final rig = Rig();
        await rig.engine.save(testFlow('a'));
        if (busy) await rig.observe(testMail('receipt 0'));
        final gate = rig.db.hold['learn.workflow_events.v1'] = Completer<void>();
        final gone = rig.observe(testMail('gone', source: 'sight'));
        final stays = rig.observe(testMail('stays'));
        await _settle();
        expect(await rig.engine.dropHeld('sight'), 0);
        gate.complete();
        expect(await gone, isEmpty);
        await stays;
        expect((await rig.state).held, busy ? {'a': 1} : isEmpty);
        await rig.quiet();
        expect(didRun, [if (busy) 't.save {note: receipt 0}', 't.save {note: stays}']);
        expect((await rig.state).missed, isEmpty);
      }
    });

    test('of the workflow that waited longest go first when the shared limit is short', () async {
      final rig = Rig();
      await rig.engine.save(testFlow('x', trigger: const ManualTrigger(), steps: _fixed));
      await rig.engine.save(testFlow('a', trigger: const SeenTrigger(kind: 'a')));
      await rig.engine.save(testFlow('b', trigger: const SeenTrigger(kind: 'b')));
      await rig.engine.run('x');
      rig.clock.pass(const Duration(minutes: 10));
      await rig.engine.run('x');
      rig.clock.pass(const Duration(minutes: 20));
      for (var i = 2; i < WorkflowEngine.maxStartsPerHour; i++) {
        await rig.engine.run('x');
      }
      for (var i = 0; i < 5; i++) {
        await rig.observe(testMail('a$i', kind: 'a'));
      }
      rig.clock.pass(const Duration(minutes: 1));
      await rig.observe(testMail('b0', kind: 'b'));
      didRun.clear();
      // One place is free again, and ten minutes later another.
      for (final minutes in [29, 10]) {
        rig.clock.pass(Duration(minutes: minutes));
        await rig.quiet();
        await _settle();
      }
      expect(didRun, ['t.save {note: a0}', 't.save {note: b0}']);
      expect((await rig.state).held, {'a': 4});
      rig.clock.pass(const Duration(hours: 1));
      await rig.quiet();
      expect(didRun, hasLength(6));
    });

    test('a new one does not take the last place from one that waits', () async {
      final rig = Rig();
      await rig.engine.save(testFlow('x', trigger: const ManualTrigger(), steps: _fixed));
      await rig.engine.save(testFlow('a', trigger: const SeenTrigger(kind: 'a')));
      await rig.engine.save(testFlow('b', trigger: const SeenTrigger(kind: 'b')));
      await rig.engine.run('x');
      rig.clock.pass(const Duration(minutes: 30));
      for (var i = 1; i < WorkflowEngine.maxStartsPerHour; i++) {
        await rig.engine.run('x');
      }
      await rig.observe(testMail('a0', kind: 'a'));
      didRun.clear();
      rig.clock.pass(const Duration(minutes: 30));
      await rig.observe(testMail('b0', kind: 'b'));
      await _settle();
      expect(didRun, ['t.save {note: a0}']);
      expect((await rig.state).held, {'b': 1});
    });

    test('of many workflows cost no more than one look at each other when the limit is full', () async {
      const waiting = 25;
      final rig = Rig();
      await rig.engine.save(testFlow('x', trigger: const ManualTrigger(), steps: _fixed));
      for (var i = 0; i < waiting; i++) {
        await rig.engine.save(testFlow('$i', trigger: SeenTrigger(kind: 'k$i')));
      }
      for (var i = 0; i < WorkflowEngine.maxStartsPerHour; i++) {
        await rig.engine.run('x');
      }
      // Counted by the looks at the clock: a turn takes a few. Past the bound
      // the clock breaks, or the test would never end.
      var looks = 0;
      const most = waiting * waiting * 10;
      rig.clock.onTicks = () {
        if (++looks > most) throw StateError('too many turns');
      };
      for (var i = 0; i < waiting; i++) {
        looks = 0;
        await rig.observe(testMail('m$i', kind: 'k$i'));
        expect(looks, lessThan(most));
        rig.clock.pass(const Duration(seconds: 1));
      }
      looks = 0;
      await rig.quiet();
      expect(looks, lessThan(most));
      expect((await rig.state).held, hasLength(waiting));
      rig.clock.onTicks = null;
      didRun.clear();
      rig.clock.pass(const Duration(hours: 1));
      await rig.quiet();
      expect(didRun, hasLength(waiting));
    });

    for (final (what, change) in <(String, Future<void> Function(WorkflowEngine e))>[
      ('a pause', (e) => e.setPaused(true)),
      ('an edit', (e) => e.save(testFlow('a'))),
    ]) {
      test('and a question dropped by $what are counted before it is saved that none wait', () async {
        final rig = Rig();
        await rig.engine.save(testFlow('a', steps: _sendText));
        for (final o in batch(4)) {
          await rig.observe(o);
        }
        expect((await rig.state).held, {'a': 3});
        const held = 'learn.workflow_held.v1', log = 'learn.workflow_log.v1';
        expect(rig.db.settings[held], isNotEmpty);
        // The app closes at the moment the number of waiting events is saved.
        rig.db.hold[held] = Completer<void>();
        change(rig.engine).ignore();
        for (var i = 0; i < 20; i++) {
          await _settle();
        }
        expect(rig.db.writes.last, held);
        expect(rig.db.settings[log], contains('Skipped 3 times'));
      });
    }

    test('a pause is saved before the history of what it dropped', () async {
      final rig = Rig();
      await rig.engine.save(testFlow('a', steps: _sendText));
      for (final o in batch(4)) {
        await rig.observe(o);
      }
      // The app closes at the moment the history is saved.
      const log = 'learn.workflow_log.v1';
      rig.db.hold[log] = Completer<void>();
      rig.engine.setPaused(true).ignore();
      for (var i = 0; i < 20; i++) {
        await _settle();
      }
      expect(rig.db.writes.last, log);
      expect(rig.db.settings['learn.workflows.paused'], 'on');
    });

    test(
      'a pause that is saved only in part says what it dropped, and what is saved fits the screen',
      () async {
        const log = 'learn.workflow_log.v1', switched = 'learn.workflows.paused';
        final rig = Rig();
        await rig.engine.save(testFlow('a', steps: _sendText));
        for (final o in batch(4)) {
          await rig.observe(o);
        }
        Future<void> failing(String key, bool paused) async {
          final fails = rig.db.hold[key] = Completer<void>();
          fails.future.ignore();
          fails.completeError(StateError('disk full'));
          await expectLater(rig.engine.setPaused(paused), throwsStateError);
          rig.db.hold.clear();
        }

        // The screen says paused, as it is, although it could not be saved.
        await failing(switched, true);
        expect((await rig.state).paused, isTrue);
        expect(rig.db.settings[switched], isNot('on'));
        // Nothing else is saved while paused, so the ticker tries again.
        await rig.engine.tick();
        expect(rig.db.settings[switched], 'on');
        expect(rig.db.settings[log], contains('Skipped 3 times'));
        expect((await rig.state).log.expand((e) => e.lines), contains(contains('Skipped 3 times')));
        // The switch is saved and the history is not.
        await rig.engine.setPaused(false);
        for (final o in batch(4)) {
          await rig.observe(o);
        }
        await failing(log, true);
        expect((await rig.state).paused, isTrue);
        expect(rig.db.settings[switched], 'on');
        await failing(switched, false);
        expect((await rig.state).paused, isTrue);
        await rig.engine.setPaused(false);
        expect(rig.db.settings[switched], 'off');
      },
    );

    test('an edit while they run one after another stops the rest', () async {
      final gate = Completer<void>();
      final rig = Rig(
        actions: [
          testAction(
            't.save',
            params: [noteParam],
            run: (_, v) async {
              if (v['note'] == 'receipt 1') await gate.future;
              return null;
            },
          ),
        ],
      );
      await rig.engine.save(testFlow('a'));
      for (final o in batch(5)) {
        await rig.observe(o);
      }
      final rest = rig.quiet();
      for (var i = 0; i < 5; i++) {
        await _settle();
      }
      expect(didRun, saved(2));
      await rig.engine.save(testFlow('a'));
      gate.complete();
      await rest;
      expect(didRun, saved(2));
    });
  });

  testWidgets('a step that takes too long fails, and stays busy until it ends', (tester) async {
    final gate = Completer<void>();
    final rig = Rig(
      actions: [
        testAction(
          't.slow',
          run: (_, _) async {
            await gate.future;
            return null;
          },
        ),
      ],
    );
    await rig.engine.save(testFlow('a', steps: const [WorkflowStep('t.slow')]));
    final first = rig.observe(testMail('one'));
    await tester.pump(WorkflowEngine.stepTimeout - const Duration(seconds: 1));
    expect(await rig.lastStatus, RunStatus.running);
    await tester.pump(const Duration(seconds: 2));
    await first;
    expect((await rig.state).log.first.lines.single, contains('took too long'));
    expect(await rig.observe(testMail('two')), isEmpty);
    expect(didRun, hasLength(1));
    gate.complete();
    await tester.pump();
    await tester.pump(WorkflowEngine.quietTime);
    await tester.pump();
    expect(didRun, hasLength(2));
  });

  test('what an action left running keeps to the hourly limit when it runs a workflow', () async {
    final changes = StreamController<String>();
    addTearDown(changes.close);
    late Rig rig;
    var refused = 0;
    rig = Rig(
      actions: [
        testAction(
          't.x',
          run: (_, _) async {
            changes.stream.listen(
              (_) => rig.engine
                  .run('b')
                  .then(
                    (_) {},
                    onError: (_) {
                      refused++;
                    },
                  ),
            );
            return null;
          },
        ),
        saveAction,
      ],
    );
    await rig.engine.save(testFlow('a', trigger: const ManualTrigger(), steps: const [WorkflowStep('t.x')]));
    await rig.engine.save(
      testFlow(
        'b',
        maxPerHour: 2,
        steps: const [
          WorkflowStep('t.save', {'note': StepValue.fixed('hi')}),
        ],
      ),
    );
    await rig.engine.run('a');
    for (var i = 0; i < 5; i++) {
      changes.add('go');
      await _settle();
    }
    expect([didRun.length, refused], [3, 3]);
    // The user's own press still works.
    await rig.engine.run('b');
    expect(didRun, hasLength(4));
  });

  test('deleting a workflow also takes it out of the copy of damaged ones', () async {
    final rig = Rig();
    await rig.engine.save(testFlow('a'));
    await rig.engine.save(testFlow('b'));
    final saved = jsonDecode(rig.db.settings[_workflows]!) as List;
    rig.db.settings[_workflows] = jsonEncode([...saved, 7]);
    final after = Rig(db: rig.db);
    expect((await after.state).damaged, isTrue);
    await after.engine.remove('a');
    expect(rig.db.settings['$_workflows.damaged'], allOf(contains('Flow b'), isNot(contains('Flow a'))));
  });

  test('a record id from an event fills an id parameter, and only that', () async {
    const uuid = '3f2504e0-4f89-41d3-9a0c-0305e82c3301';
    Future<RunStatus> ran(StepValue from, {ParamType type = ParamType.id, String label = 'Receipt'}) async {
      didRun.clear();
      final rig = Rig(
        actions: [
          testAction(
            't.x',
            params: [ActionParam(id: 'r', label: label, type: type)],
          ),
        ],
      );
      await rig.engine.save(
        testFlow(
          'a',
          trigger: const SeenTrigger(kind: 'mail', pattern: r'saved (?<part>\S+)'),
          steps: [
            WorkflowStep('t.x', {'r': from}),
          ],
        ),
      );
      await rig.observe(testMail('saved $uuid', facts: {'record': uuid, 'token': uuid}));
      expect(didRun, (await rig.lastStatus) == RunStatus.done ? ['t.x {r: $uuid}'] : isEmpty);
      return rig.lastStatus;
    }

    expect(await ran(const StepValue.fact('record')), RunStatus.done);
    expect(await ran(const StepValue.match('part')), RunStatus.done);
    expect(await ran(const StepValue.fact('record'), label: 'Pass'), RunStatus.done);
    expect(await ran(const StepValue.fact('token')), RunStatus.failed);
    expect(await ran(const StepValue.fact('record'), label: 'Secret'), RunStatus.failed);
    expect(await ran(const StepValue.fact('record'), type: ParamType.text), RunStatus.failed);
  });

  test('a record id is learned as a value for a suggestion', () async {
    const uuid = '3f2504e0-4f89-41d3-9a0c-0305e82c3301';
    final rig = Rig(
      actions: [
        testAction(
          't.x',
          params: const [ActionParam(id: 'r', label: 'Receipt', type: ParamType.id)],
        ),
      ],
    );
    await rig.container
        .read(learningProvider)
        .report(
          Observation(
            source: 'app',
            kind: ObservationKinds.action,
            facts: const {'action': 't.x', 'r': uuid},
            at: monday,
            byUser: true,
          ),
        );
    final habit = (await rig.container.read(workflowHabitsProvider.future)).counting.single;
    expect(habit.values['r'], [const StepValue.fixed(uuid)]);
  });

  test('two apps may use the same id for different events', () async {
    final rig = Rig();
    await rig.engine.save(testFlow('a'));
    for (final source in ['artha', 'vidya', 'artha']) {
      await rig.observeLater(Observation(source: source, kind: 'mail', at: monday, text: source, id: '12'));
    }
    expect(didRun, ['t.save {note: artha}', 't.save {note: vidya}']);
  });

  test('switching on what is already on leaves its question alone', () async {
    final rig = Rig();
    await rig.engine.save(testFlow('a', steps: _sendText));
    await rig.observe(testMail('hello'));
    await rig.observe(testMail('more'));
    final ask = await _ask(rig);
    await rig.engine.setEnabled('a', true);
    expect((await rig.state).held, {'a': 1});
    await rig.engine.approve(ask.id);
    expect(didRun, ['t.send {note: hello}']);
  });

  test('what an action was the first to start is not the workflow for ever', () async {
    final changes = StreamController<String>();
    late Rig rig;
    final inside = <bool>[];
    final refused = <Object>[];
    addTearDown(changes.close);
    rig = Rig(
      actions: [
        testAction(
          't.x',
          run: (_, _) async {
            changes.stream.listen((s) async {
              inside.add(insideWorkflow);
              await rig.engine.setEnabled('a', false).catchError((Object e) => refused.add(e));
              final local = rig.container.read(knowledgeProvider.notifier);
              await local
                  .confirmLocalAi(const LocalAi('http://localhost:1', 'm'))
                  .catchError((Object e) => refused.add(e));
              await rig.engine.observe(testMail(s));
            });
            changes.add('during');
            await _settle();
            return null;
          },
        ),
        saveAction,
      ],
    );
    await rig.engine.save(testFlow('a', trigger: const ManualTrigger(), steps: const [WorkflowStep('t.x')]));
    await rig.engine.save(testFlow('b'));
    await rig.engine.run('a');
    changes.add('after');
    await _settle();
    await rig.quiet();
    expect(inside, [true, false]);
    // Both are events, but neither is the user's own tap.
    expect(didRun, containsAll(['t.save {note: during}', 't.save {note: after}']));
    expect([for (final e in refused) '$e'], List.filled(4, contains('Only you can do that')));
  });

  test('the ticker leaves damaged history alone while it has no copy', () async {
    const log = 'learn.workflow_log.v1';
    final rig = Rig();
    await rig.engine.save(testFlow('a'));
    rig.db.settings[log] = '[{';
    rig.db.settings['learn.workflow_held.v1'] = '{"a":2}';
    rig.db.failWrites = true;
    final after = Rig(db: rig.db);
    expect((await after.state).notSetAside, isTrue);
    rig.db.failWrites = false;
    expect((await after.state).log, hasLength(1));
    await after.engine.tick();
    expect(rig.db.settings[log], '[{');
  });

  test('damaged history is said and set aside, and the copies can be deleted', () async {
    final rig = Rig();
    await rig.engine.save(testFlow('a'));
    await rig.observe(testMail('hello'));
    const log = 'learn.workflow_log.v1';
    final whole = rig.db.settings[log]!;
    rig.db.settings[log] = whole.replaceFirst('[', '[7,');
    var after = Rig(db: rig.db);
    var state = await after.state;
    expect((state.damaged, state.logDamaged, state.notSetAside, state.log.length), (true, true, false, 1));
    expect(rig.db.settings['$log.damaged'], isNotEmpty);
    await after.engine.clearLog();
    state = await after.state;
    expect((state.damaged, state.logDamaged), (false, false));
    expect(rig.db.settings['$log.damaged'], isEmpty);

    rig.db.settings[log] = '[{';
    rig.db.settings[_workflows] = rig.db.settings[_workflows]!.replaceFirst('[', '[7,');
    after = Rig(db: rig.db);
    expect((await after.state).damaged, isTrue);
    await after.engine.forgetDamaged();
    expect((await after.state).damaged, isFalse);
    expect(rig.db.settings['$log.damaged'], isEmpty);
    expect(rig.db.settings['$_workflows.damaged'], isEmpty);
    state = await Rig(db: rig.db).state;
    expect((state.damaged, state.workflows.length), (false, 1));
  });
}
