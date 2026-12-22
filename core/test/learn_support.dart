import 'dart:async';

import 'package:brahma_core/brahma_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Local settings in memory, so a second [learnContainer] on the same one is
/// a restart of the app.
class MemorySettings implements SyncedDatabase {
  final Map<String, String> settings = {};
  bool failWrites = false;

  /// Keys whose writes wait until the test completes them, so races can show.
  final Map<String, Completer<void>> hold = {};

  /// Every write, in order.
  final List<String> writes = [];

  @override
  Future<String?> localSetting(String key) async => settings[key];

  @override
  Future<void> setLocalSetting(String key, String value) async {
    writes.add(key);
    await hold[key]?.future;
    if (failWrites) throw StateError('disk full');
    settings[key] = value;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Session implements CoreSession {
  _Session(this.db);

  @override
  final SyncedDatabase db;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A clock the test moves by hand.
class TestClock {
  TestClock(this._now);
  DateTime _now;
  Duration ticks = Duration.zero;

  /// Called at every look at [ticks] by the engine.
  void Function()? onTicks;

  DateTime get now => _now;

  /// Time really passes until [t].
  set now(DateTime t) {
    if (t.isAfter(_now)) ticks += t.difference(_now);
    _now = t;
  }

  void pass(Duration d) => now = _now.add(d);

  /// Somebody sets the clock to [t]; no time passes.
  void jump(DateTime t) => _now = t;
}

ProviderContainer learnContainer(
  MemorySettings db,
  TestClock clock, {
  List<WorkflowAction> actions = const [],
}) {
  final container = ProviderContainer(
    overrides: [
      coreSessionProvider.overrideWithValue(_Session(db)),
      learnClockProvider.overrideWithValue(() => clock.now),
      learnTicksProvider.overrideWithValue(() {
        clock.onTicks?.call();
        return clock.ticks;
      }),
      workflowActionsProvider.overrideWithValue(actions),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

/// A Monday.
final monday = DateTime(2026, 6, 1, 9);

/// What the test actions did.
final didRun = <String>[];

WorkflowAction testAction(
  String id, {
  Set<ActionEffect> effects = const {},
  List<ActionParam> params = const [],
  Future<String?> Function(Ref ref, Map<String, String> values)? run,
}) => WorkflowAction(
  id: id,
  label: 'Do $id',
  effects: effects,
  params: params,
  run: (ref, values) async {
    didRun.add('$id $values');
    return run?.call(ref, values);
  },
);

const noteParam = ActionParam(id: 'note', label: 'Note');
final saveAction = testAction('t.save', params: [noteParam]);
final sendAction = testAction('t.send', effects: {ActionEffect.sends}, params: [noteParam]);

Workflow testFlow(
  String id, {
  WorkflowTrigger trigger = const SeenTrigger(kind: 'mail'),
  List<WorkflowCondition> conditions = const [],
  List<WorkflowStep> steps = const [
    WorkflowStep('t.save', {'note': StepValue.text()}),
  ],
  int maxPerHour = 12,
}) => Workflow(
  id: id,
  name: 'Flow $id',
  trigger: trigger,
  conditions: conditions,
  steps: steps,
  maxPerHour: maxPerHour,
);

var _mails = 0;
Observation testMail(
  String text, {
  DateTime? at,
  Map<String, String> facts = const {},
  String source = 'vani',
  String kind = 'mail',
  Sensitivity sensitivity = Sensitivity.normal,
  bool byUser = false,
}) => Observation(
  source: source,
  kind: kind,
  text: text,
  facts: facts,
  at: at ?? monday,
  sensitivity: sensitivity,
  byUser: byUser,
  id: 'o${_mails++}',
);

class Rig {
  Rig({List<WorkflowAction>? actions, MemorySettings? db})
    : db = db ?? MemorySettings(),
      actions = actions ?? [saveAction, sendAction] {
    container = learnContainer(this.db, clock, actions: this.actions);
  }
  final MemorySettings db;
  final List<WorkflowAction> actions;
  final clock = TestClock(monday);
  late final ProviderContainer container;

  /// Reports [o] right now, whatever ran a moment ago.
  Future<List<String>> observe(Observation o) => engine.observe(o);

  /// Lets the quiet time pass and starts what waited for it.
  Future<void> quiet() {
    clock.pass(WorkflowEngine.quietTime);
    return engine.tick();
  }

  /// Reports [o] long enough after the last one to count as new.
  Future<List<String>> observeLater(Observation o) async {
    await quiet();
    return observe(o);
  }

  WorkflowEngine get engine => container.read(workflowProvider.notifier);
  Future<WorkflowState> get state => container.read(workflowProvider.future);
  Future<RunStatus> get lastStatus async => (await state).log.first.status;
}
