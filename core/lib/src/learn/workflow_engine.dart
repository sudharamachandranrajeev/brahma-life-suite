import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../app/providers.dart';
import 'knowledge.dart';
import 'knowledge_store.dart';
import 'observation.dart';
import 'secrets.dart';
import 'workflow.dart';

/// Every action workflows may use. The app's root overrides this with its
/// own; the suite joins the lists of all its apps.
final workflowActionsProvider = Provider<List<WorkflowAction>>((ref) => const []);

/// What actions reach the app's providers through: not the engine's own ref,
/// which could not read anything that depends on the engine.
final _actionRefProvider = Provider<Ref>((ref) => ref);

enum RunStatus {
  running('Running'),
  waiting('Waiting for your yes'),
  done('Done'),
  declined('You said no'),
  stopped('Stopped'),
  failed('Failed'),
  skipped('Not started');

  const RunStatus(this.label);
  final String label;
}

/// One line of history the user can read. It names the workflow and its
/// steps, never the text that started it.
class WorkflowLogEntry {
  const WorkflowLogEntry({
    required this.id,
    required this.workflowId,
    required this.name,
    required this.at,
    required this.why,
    required this.status,
    this.lines = const [],
  });

  final String id, workflowId, name;
  final DateTime at;

  /// What started it, in plain words.
  final String why;
  final RunStatus status;

  /// What each step did, or why it ended.
  final List<String> lines;

  WorkflowLogEntry _with(RunStatus status, [String? line]) => WorkflowLogEntry(
    id: id,
    workflowId: workflowId,
    name: name,
    at: at,
    why: why,
    status: status,
    lines: line == null ? lines : [...lines, line],
  );

  WorkflowLogEntry _saying(String line) => WorkflowLogEntry(
    id: id,
    workflowId: workflowId,
    name: name,
    at: at,
    why: why,
    status: status,
    lines: [line],
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'workflow': workflowId,
    'name': name,
    'at': at.toUtc().toIso8601String(),
    'why': why,
    'status': status.name,
    'lines': lines,
  };

  static WorkflowLogEntry? fromJson(Object? j) {
    if (j is! Map) return null;
    final status = RunStatus.values.where((s) => s.name == j['status']).firstOrNull;
    final at = j['at'] is String ? DateTime.tryParse(j['at'] as String)?.toLocal() : null;
    if (status == null || at == null) return null;
    if (j case {'id': final String id, 'workflow': final String workflow, 'name': final String name}) {
      final entry = WorkflowLogEntry(
        id: id,
        workflowId: workflow,
        name: name,
        at: at,
        why: j['why'] is String ? j['why'] as String : '',
        status: status,
        lines: j['lines'] is List ? (j['lines'] as List).whereType<String>().toList() : const [],
      );
      // Runs live only while the app does.
      return status == RunStatus.running || status == RunStatus.waiting
          ? entry._with(RunStatus.stopped, 'The app closed before this finished.')
          : entry;
    }
    return null;
  }
}

/// A step that needs the user's yes, with exactly what it will do.
class WaitingStep {
  const WaitingStep({
    required this.id,
    required this.workflowId,
    required this.workflowName,
    required this.why,
    required this.action,
    required this.effects,
    required this.values,
    required this.at,
    this.skipped = 0,
    this.held = 0,
    this.number = 0,
    this.askedAgain,
  });

  /// Names this one question: a yes to it can never answer another.
  final String id;
  final String workflowId, workflowName, why;

  /// The action's label, e.g. "Send the message".
  final String action;
  final Set<ActionEffect> effects;

  /// The exact values it will use, by their labels, in the action's order.
  /// Every label is there once. See [shown] for a list.
  final Map<String, String> values;

  /// When it was asked.
  final DateTime at;

  /// Grows with every question since the app started, whichever workflow asks.
  /// A higher number than the one just answered is a new question: keep its
  /// Yes off for a moment, so a double tap cannot answer it unread.
  final int number;

  /// Why it asks again after a yes, to show with the question; null when it
  /// asks for the first time.
  final String? askedAgain;

  /// How many events were left out while it waited here, because too many
  /// came. Say so when it is not 0: they are not made up later.
  final int skipped;

  /// How many more events have their turn after this one. Each asks its own
  /// question.
  final int held;

  /// Every line to show the user, in order. Nothing but these values reaches
  /// the action, and when anything here would change they are asked again.
  List<({String label, String value})> get shown => [
    for (final MapEntry(:key, :value) in values.entries) (label: key, value: value),
  ];

  WaitingStep _counting({required int skipped, required int held}) => WaitingStep(
    id: id,
    workflowId: workflowId,
    workflowName: workflowName,
    why: why,
    action: action,
    effects: effects,
    values: values,
    at: at,
    skipped: skipped,
    held: held,
    number: number,
    askedAgain: askedAgain,
  );
}

class WorkflowState {
  const WorkflowState({
    this.workflows = const [],
    this.log = const [],
    this.waiting = const [],
    this.paused = false,
    this.damaged = false,
    this.logDamaged = false,
    this.notSetAside = false,
    this.held = const {},
    this.missed = const {},
  });

  final List<Workflow> workflows;

  /// Newest first.
  final List<WorkflowLogEntry> log;
  final List<WaitingStep> waiting;

  /// The user's "pause all" switch.
  final bool paused;

  /// Some saved workflows, or some of the history when [logDamaged], could
  /// not be read; a copy was set aside. [WorkflowEngine.forgetDamaged]
  /// deletes the copies.
  final bool damaged;

  /// Some of the history could not be read.
  final bool logDamaged;

  /// With [damaged]: making that copy failed, so the next change overwrites
  /// what could not be read.
  final bool notSetAside;

  /// How many events wait for their turn, by workflow id: they came while it
  /// was busy, had only just run or was at its limit for the hour, and start
  /// it one after another.
  final Map<String, int> held;

  /// How many events were left out, by workflow id: too many came at once, or
  /// the workflow was paused or changed while they waited. It counts from the
  /// start of the app, with those that waited when it was last closed. The
  /// history says so too. Show it, because nothing makes them up later.
  final Map<String, int> missed;

  WorkflowState _with({
    List<Workflow>? workflows,
    List<WorkflowLogEntry>? log,
    List<WaitingStep>? waiting,
    bool? paused,
    bool? damaged,
    bool? logDamaged,
    Map<String, int>? held,
    Map<String, int>? missed,
  }) => WorkflowState(
    workflows: workflows ?? this.workflows,
    log: log ?? this.log,
    waiting: waiting ?? this.waiting,
    paused: paused ?? this.paused,
    damaged: damaged ?? this.damaged,
    logDamaged: logDamaged ?? this.logDamaged,
    notSetAside: (damaged ?? true) && notSetAside,
    held: held ?? this.held,
    missed: missed ?? this.missed,
  );
}

class _Run {
  _Run(this.id, this.workflow, this.why, this.chain, this.values, this.params);
  final String id;
  final Workflow workflow;
  final String why;

  /// The workflows whose actions led to this one.
  final List<String> chain;

  /// Checked values for every step, settled before the first one ran.
  final List<Map<String, String>> values;
  int next = 0;

  /// What each step's action took when [values] were checked.
  final List<String> params;

  /// Everything the question about step [next] showed, and the same once the
  /// user said yes to it; null when there is none.
  String? asked, approved;

  /// When it asked, in ticks.
  Duration askedAt = Duration.zero;

  /// Events left out while it waited for a yes.
  int skipped = 0;

  /// Why it must stop before its next step: paused, or the workflow was
  /// changed, removed or switched off meanwhile.
  String? stop;
}

/// An automatic or manual start, for the hourly limits. [age] is how long
/// ago it was when this session's ticks were at [ticks].
class _Started {
  const _Started(this.workflow, this.ticks, [this.age = Duration.zero]);
  final String workflow;
  final Duration ticks, age;

  Duration ago(Duration now) => now - ticks + age;
}

/// An event that waits for its turn.
class _Held {
  _Held(this.workflow, this.observation, this.parts, this.chain, this.since);
  final Workflow workflow;
  final Observation observation;
  final Map<String, String> parts;
  final List<String> chain;

  /// In ticks: when it came.
  final Duration since;

  /// The quiet time after it came is over, so it need not wait again.
  bool ready = false;
}

/// An observation that is being taken in. [dropped] when its source was
/// switched off meanwhile.
class _Report {
  _Report(this.observation);
  final Observation observation;
  bool dropped = false;
}

/// One reason to leave events out, and how often it was one within the hour.
class _Skip {
  _Skip(this.entry, this.since);

  /// The line of history that says so.
  final String entry;
  final Duration since;
  int times = 0;
}

/// The workflows whose actions led here. [over] once the action has ended.
class _Mark {
  _Mark(this.chain);
  final List<String> chain;
  bool over = false;
}

/// Marks everything an action does, so an event it causes is known to come
/// from a workflow and not from the user.
///
/// This only follows the action's own code and what it calls, until the
/// action ends: something it was the first to start (a provider, a stream)
/// lives on, and what that reports later is not the workflow's doing.
/// Something that was already listening reports from outside, and its events
/// look like any other. For those there is [WorkflowEngine.quietTime], a
/// limit on held events in a row, and the hourly limits, which keep such a
/// loop slow but do not end it.
const _chainKey = #brahmaWorkflowChain;
_Mark? get _mark => Zone.current[_chainKey] as _Mark?;
List<String> get _chain => switch (_mark) {
  final m? when !m.over => m.chain,
  _ => const [],
};

/// True for code a workflow's action is running.
bool get insideWorkflow => _chain.isNotEmpty;

/// True also for what an action left running after it ended. That can be
/// anything, but it is never the user's own tap.
bool get startedByWorkflow => _mark?.chain.isNotEmpty ?? false;

/// Runs the user's workflows.
///
/// The rules it keeps, whoever calls it:
/// - Steps come only from the saved workflow and the registered actions. An
///   observation can fill declared parameters, after checks, and nothing else.
/// - An action with any [ActionEffect] waits for [approve], each time.
/// - The yes covers exactly what was shown: the action's name, what it does
///   and every value. If any of it changed, the user is asked again.
/// - One run at a time per workflow, a limit per hour for each and for all
///   together, and no workflow can set itself off again.
/// - Events that come while a workflow is busy, just after, or over its limit
///   wait their turn. What does not fit or is dropped is counted and said.
/// - Limits go by [learnTicksProvider], so changing the clock does not lift
///   them, and nor does a restart or clearing the log.
class WorkflowEngine extends AsyncNotifier<WorkflowState> with SerialWork {
  static const _workflows = 'learn.workflows.v1', _log = 'learn.workflow_log.v1';
  static const _paused = 'learn.workflows.paused', _fired = 'learn.workflow_times.v1';
  static const _started = 'learn.workflow_starts.v1', _done = 'learn.workflow_events.v1';
  static const _waiting = 'learn.workflow_held.v1';

  static const maxWorkflows = 100, maxLog = 200;

  /// Automatic starts in an hour, over all workflows.
  static const maxStartsPerHour = 60;

  /// How many workflows can set each other off in a row.
  static const maxChain = 3;
  static const stepTimeout = Duration(minutes: 5), waitLimit = Duration(hours: 24);

  /// How late a time trigger may still run, e.g. after a restart.
  static const lateLimit = Duration(minutes: 60);

  /// For this long after a workflow's run ends, events do not start it
  /// again but wait: they may be its own doing, and the user gets a chance
  /// to stop it.
  static const quietTime = Duration(seconds: 5);

  /// How many events can wait for one workflow. Only their number is saved,
  /// so closing the app drops them, and the next start says how many.
  static const maxHeld = 20;

  static const _maxEvents = 500;

  /// A time mark further ahead than this comes from a clock that was wrong.
  static const _wrongClock = Duration(hours: 36);

  static const _uuid = Uuid();
  static const _hour = Duration(hours: 1);

  final _busy = <String>{};
  final _asking = <String, _Run>{};
  final _runs = <_Run>{};

  /// Ids of workflows being changed right now, once per change.
  final _changing = <String>[];
  final _starts = <_Started>[];

  /// In ticks: when a run last ended.
  final _ended = <String, Duration>{};

  /// By workflow id: the events waiting, what ends their quiet time, how
  /// many of them started it in a row, and how many were left out.
  final _held = <String, List<_Held>>{}, _timers = <String, Timer>{};
  final _inRow = <String, int>{}, _missed = <String, int>{};

  /// What [observe] is still working on.
  final _reports = <_Report>{};

  /// The workflows whose held events are being started.
  final _draining = <String>{};
  bool _lettingFirst = false;

  /// By workflow and reason.
  final _skips = <String, _Skip>{};

  /// What is saved under [_waiting].
  String _savedHeld = '';

  /// What is saved under [_paused]. The screen may say something else after a
  /// save that failed halfway.
  bool _savedPaused = false;

  /// The history has lines that could not be saved.
  bool _logBehind = false;

  /// Marks of the latest events that started something.
  final _seen = <String>[];

  /// The latest due time each time trigger has had.
  var _lastRuns = <String, DateTime>{};

  /// Some saved workflows, not just history, could not be read.
  bool _lostWorkflows = false;

  /// How many questions were asked so far.
  int _questions = 0;

  /// Set at once by [setPaused], before anything is saved.
  bool _halted = false;

  /// Counts presses of the switch: only the last one decides.
  int _presses = 0;

  @override
  Future<WorkflowState> build() async {
    final db = ref.watch(coreSessionProvider).db;
    ref.onDispose(() {
      _held.clear();
      for (final t in _timers.values) {
        t.cancel();
      }
      _timers.clear();
    });
    final saved = await db.localSetting(_workflows), history = await db.localSetting(_log);
    final (workflows, damaged) = _read(saved, Workflow.fromJson);
    final (log, logDamaged) = _read(history, WorkflowLogEntry.fromJson);
    final safe = [
      if (damaged) await keepDamaged(db, _workflows, saved!),
      if (logDamaged) await keepDamaged(db, _log, history!),
    ];
    final paused = await db.localSetting(_paused) == 'on';
    final times = _readTimes(await db.localSetting(_fired));
    final (events, _) = _read(await db.localSetting(_done), (j) => j is String ? j : null);
    final (starts, lost) = _read(await db.localSetting(_started), _readStart);
    final now = _now(), ticks = _ticks();
    // When the marks are lost, what was due before now may have run already.
    _lastRuns =
        times ??
        {
          for (final w in workflows)
            if (w.trigger is TimeTrigger) w.id: now,
        };
    _seen.addAll(events);
    _halted = paused;
    _lostWorkflows = damaged;
    // A restart does not reset the hourly limits. A start dated later than
    // now was made while the clock was ahead, and counts as just made.
    for (final (:workflow, :at)
        in lost
            ? [
                for (final e in log)
                  if (e.status != RunStatus.skipped) (workflow: e.workflowId, at: e.at),
              ]
            : starts) {
      final age = now.difference(at);
      _starts.add(_Started(workflow, ticks, age.isNegative ? Duration.zero : age));
    }
    final ids = <String>{};
    final all = [
      for (final w in workflows)
        if (ids.add(w.id)) w,
    ];
    _savedPaused = paused;
    // What waited when the app closed is gone.
    final waited = _savedHeld = await db.localSetting(_waiting) ?? '';
    final dropped = _readHeld(waited);
    final lines = [
      for (final w in all)
        if (dropped[w.id] case final n?)
          _entry(w, w.trigger.label, now, RunStatus.skipped, 'The app closed while $n ${_events(n)} waited.'),
    ];
    _missed.addAll({for (final w in all) w.id: ?dropped[w.id]});
    final kept = [...lines, ...log].take(maxLog).toList();
    if (waited.isNotEmpty) {
      try {
        // The line first: counted twice is better than not at all.
        if (lines.isNotEmpty && !safe.contains(false)) {
          await db.setLocalSetting(_log, jsonEncode([for (final e in kept) e.toJson()]));
        } else {
          _logBehind = lines.isNotEmpty;
        }
        if (!_logBehind) {
          await db.setLocalSetting(_waiting, '');
          _savedHeld = '';
        }
      } catch (_) {
        _logBehind = true;
      }
    }
    return WorkflowState(
      workflows: all,
      missed: Map.of(_missed),
      log: kept,
      paused: paused,
      damaged: damaged || logDamaged,
      logDamaged: logDamaged,
      notSetAside: safe.contains(false),
    );
  }

  static (List<T>, bool) _read<T extends Object>(String? raw, T? Function(Object? j) fromJson) {
    if (raw == null || raw.isEmpty) return (const [], false);
    try {
      final j = jsonDecode(raw);
      if (j is! List) return (const [], true);
      final read = j.map(fromJson).nonNulls.toList();
      return (read, read.length < j.length);
    } on FormatException {
      return (const [], true);
    }
  }

  /// How many events waited for each workflow, as far as it can be read.
  static Map<String, int> _readHeld(String raw) {
    if (raw.isEmpty) return const {};
    try {
      return {
        for (final MapEntry(:key, :value) in (jsonDecode(raw) as Map<String, Object?>).entries)
          if (value is int && value > 0) key: min(value, maxHeld),
      };
    } catch (_) {
      return const {};
    }
  }

  static String _events(int n) => n == 1 ? 'event' : 'events';

  /// Null when any of it cannot be read.
  static Map<String, DateTime>? _readTimes(String? raw) {
    if (raw == null || raw.isEmpty) return {};
    try {
      return {
        for (final MapEntry(:key, :value) in (jsonDecode(raw) as Map<String, Object?>).entries)
          key: DateTime.parse(value as String).toLocal(),
      };
    } catch (_) {
      return null;
    }
  }

  static ({String workflow, DateTime at})? _readStart(Object? j) {
    if (j case {'workflow': final String workflow, 'at': final String at}) {
      if (DateTime.tryParse(at) case final time?) return (workflow: workflow, at: time);
    }
    return null;
  }

  Future<void> _saveSetting(String key, Object? Function() value) => serialized(() async {
    if (ref.mounted) await ref.read(coreSessionProvider).db.setLocalSetting(key, jsonEncode(value()));
  });

  Future<void> _saveStarts() => _saveSetting(_started, () {
    final now = _now(), ticks = _ticks();
    return [
      for (final s in _starts)
        if (s.ago(ticks) < _hour)
          {'workflow': s.workflow, 'at': now.subtract(s.ago(ticks)).toUtc().toIso8601String()},
    ];
  });

  Duration _ticks() => ref.read(learnTicksProvider)();

  DateTime _now() => ref.read(learnClockProvider)();

  Future<WorkflowState> _current() async => state.value ?? await future;

  WorkflowAction? _action(String id) {
    final found = ref.read(workflowActionsProvider).where((a) => a.id == id).toList();
    // Two actions with one name: neither can be trusted to be the one meant.
    return found.length == 1 ? found.single : null;
  }

  /// Applies [change] and saves it. With [bestEffort] a failed save still
  /// counts here, for notes about things that already happened.
  Future<void> _update(WorkflowState Function(WorkflowState s) change, {bool bestEffort = false}) =>
      serialized(() async {
        if (!ref.mounted) return;
        final cur = await _current();
        if (!ref.mounted) return;
        final next = _counts(change(cur));
        final db = ref.read(coreSessionProvider).db;
        _logBehind = _logBehind || !identical(next.log, cur.log);
        try {
          if (!identical(next.workflows, cur.workflows)) {
            await db.setLocalSetting(_workflows, jsonEncode([for (final w in next.workflows) w.toJson()]));
          }
          // Before the history: a pause must hold even if the app closes now.
          if (next.paused != _savedPaused) {
            await db.setLocalSetting(_paused, next.paused ? 'on' : 'off');
            _savedPaused = next.paused;
          }
          if (_logBehind) {
            await db.setLocalSetting(_log, jsonEncode([for (final e in next.log) e.toJson()]));
            _logBehind = false;
          }
          // Last: until the history says what became of an event, it waits.
          final waiting = next.held.isEmpty ? '' : jsonEncode(next.held);
          if (waiting != _savedHeld) {
            await db.setLocalSetting(_waiting, waiting);
            _savedHeld = waiting;
          }
        } catch (_) {
          if (!bestEffort) rethrow;
        }
        if (ref.mounted) state = AsyncData(next);
      });

  /// How many events wait and were left out, as they are now.
  WorkflowState _counts(WorkflowState s) => s._with(
    held: {
      for (final MapEntry(:key, :value) in _held.entries)
        if (value.isNotEmpty) key: value.length,
    },
    missed: Map.of(_missed),
    waiting: [
      for (final a in s.waiting)
        a._counting(skipped: _asking[a.id]?.skipped ?? a.skipped, held: _held[a.workflowId]?.length ?? 0),
    ],
  );

  static void _userOnly() {
    if (startedByWorkflow) throw const LearnException('Only you can do that, not a workflow.');
  }

  // What the user manages.

  /// Saves a new or changed workflow. Throws a [LearnException] with the
  /// reason when it is not complete.
  Future<void> save(Workflow workflow) async {
    _userOnly();
    if (looksLikeSecret(workflow.name)) throw const LearnException('The name looks like a password or key.');
    final w = workflow.copyWith(name: oneLine(workflow.name, 80), changedAt: _now());
    final problem = w.problem(_action);
    if (problem != null) throw LearnException(problem);
    await _changeOne(w.id, (s) {
      final known = s.workflows.any((x) => x.id == w.id);
      if (!known && s.workflows.length >= maxWorkflows) {
        throw const LearnException('There are already $maxWorkflows workflows. Delete some first.');
      }
      return s._with(
        workflows: known ? [for (final x in s.workflows) x.id == w.id ? w : x] : [...s.workflows, w],
      );
    });
  }

  /// Changes one workflow. From now on it does not start and its run does
  /// not go on, without waiting for the change to be saved.
  Future<void> _changeOne(String id, WorkflowState Function(WorkflowState s) change) async {
    var changed = false;
    _changing.add(id);
    try {
      await _update((s) {
        final next = change(s);
        changed = !identical(next, s);
        return next;
      });
    } finally {
      _changing.remove(id);
      if (!changed) _turn(id).ignore(); // What waits goes on.
    }
    if (changed) await _cancel(id);
  }

  Future<void> setEnabled(String id, bool on) async {
    _userOnly();
    // Already so, and no change on its way: its run and its question go on.
    final now = (await _current()).workflows.where((w) => w.id == id).firstOrNull;
    if (now?.enabled == on && !_changing.contains(id)) return;
    await _changeOne(id, (s) {
      // The one that is there now: it may have been changed or deleted since
      // the switch was drawn.
      final w = s.workflows.where((w) => w.id == id).firstOrNull;
      if (w == null || w.enabled == on) return s;
      final next = on ? w.copyWith(enabled: true, changedAt: _now()) : w.copyWith(enabled: false);
      if (on) {
        if (next.problem(_action) case final problem?) throw LearnException(problem);
      }
      return s._with(workflows: [for (final x in s.workflows) x.id == id ? next : x]);
    });
  }

  Future<void> remove(String id) async {
    _userOnly();
    await _changeOne(
      id,
      (s) => s._with(
        workflows: [
          for (final w in s.workflows)
            if (w.id != id) w,
        ],
      ),
    );
    _missed.remove(id);
    await serialized(() async {
      if (!ref.mounted) return;
      await removeFromDamaged(ref.read(coreSessionProvider).db, _workflows, '', id, const []);
    });
  }

  /// The "pause all" switch. Pausing also stops running workflows before
  /// their next step, even when the switch goes back at once, and drops the
  /// questions waiting for a yes.
  Future<void> setPaused(bool on) async {
    if (!on) _userOnly();
    final press = ++_presses;
    var asking = const <_Run>[];
    var dropped = const <List<_Held>>[];
    if (on) {
      // All at once, before anything is saved.
      _halted = true;
      for (final r in _runs) {
        r.stop ??= _wasPaused;
      }
      asking = _asking.values.toList();
      _asking.clear();
      dropped = [for (final id in _held.keys.toList()) _take(id)];
    }
    final counted = [
      for (final events in dropped)
        if (events.isNotEmpty)
          ?_missing(
            events.first.workflow,
            events.first.workflow.trigger.label,
            _now(),
            'Workflows were paused while it waited.',
            times: events.length,
          ),
    ];
    WorkflowState count(WorkflowState s) => counted.fold(s, (s, count) => count(s));
    try {
      // In one go: the switch first, then what it dropped.
      await _update((s) => count(s._with(paused: on)));
      if (press == _presses) _halted = on;
    } catch (_) {
      // What it dropped is gone all the same, and the history says so. A pause
      // holds, saved or not, and [tick] tries again to save it.
      await _update((s) => count(press == _presses ? s._with(paused: _halted) : s), bestEffort: true);
      rethrow;
    } finally {
      for (final run in asking) {
        await _finish(run, RunStatus.stopped, _wasPaused);
      }
    }
  }

  static const _wasPaused = 'Workflows were paused.', _wasChanged = 'The workflow was changed.';

  /// Deletes the copies of saved data that could not be read, and with them
  /// the notice.
  Future<void> forgetDamaged() async {
    _userOnly();
    await serialized(() async {
      if (!ref.mounted) return;
      final cur = await _current();
      if (!ref.mounted || !cur.damaged) return;
      final db = ref.read(coreSessionProvider).db;
      // What could be read, over what could not, or it is back next time.
      await db.setLocalSetting(_workflows, jsonEncode([for (final w in cur.workflows) w.toJson()]));
      await db.setLocalSetting(_log, jsonEncode([for (final e in cur.log) e.toJson()]));
      await dropDamaged(db, _workflows);
      await dropDamaged(db, _log);
      if (ref.mounted) state = AsyncData(cur._with(damaged: false, logDamaged: false));
    });
  }

  /// Empties the history, also in copies of it that could not be read. The
  /// hourly limits do not depend on it.
  Future<void> clearLog() async {
    _userOnly();
    await serialized(() async {
      if (ref.mounted) await dropDamaged(ref.read(coreSessionProvider).db, _log);
    });
    await _update(
      (s) => s._with(
        log: [
          for (final e in s.log)
            if (e.status == RunStatus.running || e.status == RunStatus.waiting) e,
        ],
        damaged: s.damaged && _lostWorkflows,
        logDamaged: false,
      ),
    );
  }

  Future<void> _cancel(String workflowId) async {
    // All at once, before anything is saved: no step may slip in between.
    for (final r in _runs) {
      if (r.workflow.id == workflowId) r.stop ??= _wasChanged;
    }
    final asking = [
      for (final MapEntry(:key, value: run) in _asking.entries)
        if (run.workflow.id == workflowId) (key, run),
    ];
    for (final (id, _) in asking) {
      _asking.remove(id);
    }
    // Counted before anything says that nothing waits any more.
    final counted = _missAll(_take(workflowId), 'The workflow was changed while it waited.');
    for (final (_, run) in asking) {
      await _finish(run, RunStatus.stopped, _wasChanged);
    }
    await counted;
  }

  /// Takes away everything that waits for a workflow.
  List<_Held> _take(String workflowId) {
    _timers.remove(workflowId)?.cancel();
    return _held.remove(workflowId) ?? const [];
  }

  /// Drops the events from [source] that still wait for their turn, for every
  /// workflow, and returns how many: call it when the user switches that
  /// source off, after it has stopped reporting. With [kind] and [facts] only
  /// those that have exactly these go, e.g. the facts that name one watch.
  /// A report that [observe] is still taking in goes too, uncounted.
  ///
  /// It leaves alone the question on screen, a run already under way and what
  /// waits from elsewhere. The user asked for it, so it is not counted in
  /// [WorkflowState.missed] and not in the history. Only the saved number of
  /// waiting events goes down.
  Future<int> dropHeld(String source, {String? kind, Map<String, String> facts = const {}}) async {
    // Cut as an observation cuts them, or a long one would never be found.
    final wanted = Observation(source: source, kind: kind ?? '', at: _now(), facts: facts);
    bool goes(Observation o) {
      return o.source == wanted.source &&
          (kind == null || o.kind == wanted.kind) &&
          wanted.facts.entries.every((f) => o.facts[f.key] == f.value);
    }

    for (final r in _reports) {
      if (goes(r.observation)) r.dropped = true;
    }
    var dropped = 0;
    for (final MapEntry(key: id, value: queue) in _held.entries.toList()) {
      final before = queue.length;
      queue.removeWhere((h) => goes(h.observation));
      dropped += before - queue.length;
      if (queue.isEmpty) _take(id);
    }
    if (dropped > 0) await _update((s) => s, bestEffort: true);
    return dropped;
  }

  Future<void> _missAll(List<_Held> events, String reason) async {
    if (events.isEmpty || !ref.mounted) return;
    final w = events.first.workflow;
    await _miss(w, w.trigger.label, _now(), reason, times: events.length);
  }

  // What starts a workflow.

  /// Starts every workflow [o] sets off, and returns their run ids once each
  /// has finished or waits for a yes. Never throws because of a workflow.
  /// When one is busy or has only just run, the observation waits its turn
  /// (see [WorkflowState.held]) and its run id is not returned here.
  /// An observation that started something does so once, also after a restart.
  Future<List<String>> observe(Observation o) async {
    if (o.sensitivity == Sensitivity.secret) return const [];
    final report = _Report(o);
    _reports.add(report);
    try {
      return await _observe(report);
    } finally {
      _reports.remove(report);
    }
  }

  Future<List<String>> _observe(_Report report) async {
    final o = report.observation, cur = await _current();
    final mark = eventMark(o.source, o.kind, o.id);
    if (!ref.mounted || _halted || report.dropped || _seen.contains(mark)) return const [];
    final now = _now();
    final matching = <(Workflow, Map<String, String>)>[];
    for (final w in cur.workflows) {
      if (!w.enabled) continue;
      final trigger = w.trigger;
      if (trigger is! SeenTrigger) continue;
      final Map<String, String>? parts;
      try {
        parts = trigger.match(o);
      } on LearnException {
        continue; // A damaged pattern matches nothing.
      }
      if (parts == null || !w.conditions.every((c) => c.holds(o, now))) continue;
      matching.add((w, parts));
    }
    if (matching.isEmpty) return const [];
    _seen.add(mark);
    if (_seen.length > _maxEvents) _seen.removeAt(0);
    try {
      // Saved first, so a restart cannot repeat the steps.
      await _saveSetting(_done, () => _seen);
    } catch (_) {
      _seen.remove(mark);
      return const []; // Nothing ran, so it may be reported again.
    }
    if (!ref.mounted || report.dropped) return const [];
    return (await Future.wait([for (final (w, parts) in matching) _automatic(w, o, parts)])).nonNulls
        .toList();
  }

  Future<String?> _automatic(Workflow w, [Observation? o, Map<String, String> parts = const {}]) async {
    try {
      return (await _start(w, w.trigger.label, o, parts, limited: true)).id;
    } catch (_) {
      // It could not be saved, so nothing ran.
      if (o != null && ref.mounted) await _miss(w, w.trigger.label, _now(), _notSaved);
      return null;
    }
  }

  static const _notSaved = 'Its start could not be saved.';

  /// Runs a workflow because the user pressed Run. Its conditions are not
  /// asked, and the hourly limits do not apply, unless the call comes from
  /// what another workflow started. Throws a [LearnException] when it cannot
  /// start.
  Future<String> run(String id) async {
    final cur = await _current();
    if (_halted) throw const LearnException('Workflows are paused. Turn them back on first.');
    final w = cur.workflows.where((w) => w.id == id).firstOrNull;
    if (w == null) throw const LearnException('That workflow is no longer here.');
    if (!w.enabled) throw const LearnException('Turn this workflow on first.');
    final (id: runId, :refused) = await _start(w, 'You ran it', null, const {}, limited: startedByWorkflow);
    return runId ?? (throw LearnException(refused!));
  }

  /// Runs what is due by time and drops questions nobody answered. Call it
  /// about twice a minute (see [workflowTickerProvider]).
  Future<void> tick() async {
    var cur = await _current();
    // An earlier save failed. History that is damaged and has no copy yet is
    // not written over before the user could make one.
    if (ref.mounted && (cur.paused != _savedPaused || (_logBehind && !cur.notSetAside))) {
      await _update((s) => s, bestEffort: true);
      cur = await _current();
    }
    if (!ref.mounted) return;
    final now = _now();
    bool ahead(Workflow w) => w.changedAt?.isAfter(now) ?? false;
    if (isPlausibleTime(now) && cur.workflows.any(ahead)) {
      // Saved while the clock was ahead; left so, it would not run until then.
      await _update(
        (s) => s._with(workflows: [for (final w in s.workflows) ahead(w) ? w.copyWith(changedAt: now) : w]),
      );
      if (!ref.mounted) return;
      cur = await _current();
    }
    final due = <(Workflow, DateTime)>[], before = Map.of(_lastRuns);
    for (final w in cur.workflows) {
      final trigger = w.trigger;
      if (!w.enabled || trigger is! TimeTrigger) continue;
      var last = _lastRuns[w.id];
      if (last != null && last.difference(now) > _wrongClock && isPlausibleTime(now)) {
        last = _lastRuns[w.id] = now;
      }
      final at = trigger.lastDue(now), changed = w.changedAt;
      if (at == null || now.difference(at) > lateLimit) continue;
      if (changed != null && !at.isAfter(changed)) continue;
      if (last != null && !at.isAfter(last)) continue;
      _lastRuns[w.id] = at;
      due.add((w, at));
    }
    await _dropOld();
    await Future.wait([for (final id in _held.keys.toList()) _turn(id)]);
    if (due.isEmpty || !ref.mounted) return;
    // Saved first, so a crash cannot make it run twice.
    final ids = {for (final w in cur.workflows) w.id};
    _lastRuns.removeWhere((id, _) => !ids.contains(id));
    try {
      await _saveSetting(
        _fired,
        () => {for (final MapEntry(:key, :value) in _lastRuns.entries) key: value.toUtc().toIso8601String()},
      );
    } catch (_) {
      _lastRuns = before; // Nothing ran, so the next tick tries again.
      rethrow;
    }
    if (!ref.mounted || _halted) return;
    await Future.wait([
      for (final (w, at) in due)
        // Late or not, it is the run that was due at that time.
        if (w.conditions.every((c) => c.holds(null, at))) _automatic(w),
    ]);
  }

  // Running.

  Future<({String? id, String? refused})> _start(
    Workflow w,
    String why,
    Observation? o,
    Map<String, String> parts, {
    required bool limited,
    bool held = false,
  }) async {
    final now = _now(), ticks = _ticks(), chain = _chain;
    // What was decided a moment ago may no longer hold: the workflow must be
    // the very one that is saved now, and on.
    if (_halted ||
        _changing.contains(w.id) ||
        !(state.value?.workflows.any((x) => identical(x, w)) ?? false)) {
      final reason = _halted ? _wasPaused : _wasChanged;
      if (o != null) await _miss(w, why, now, reason);
      return (id: null, refused: reason);
    }
    if (!w.enabled) return (id: null, refused: 'It is switched off.');
    // No awaits until the workflow is marked busy, so two triggers at the
    // same moment cannot both get through.
    _starts.removeWhere((s) => s.ago(ticks) >= _hour);
    final ended = _ended[w.id], busy = _busy.contains(w.id);
    final loop = chain.contains(w.id)
        ? 'It would have set itself off again.'
        : chain.length >= maxChain
        ? 'Too many workflows set each other off in a row.'
        : null;
    if (limited && o != null && !held) _letOthersFirst(w.id);
    final full = limited ? _full(w) : null;
    if (loop == null && limited && o != null && !held) {
      final others = _held[w.id] ?? const [];
      if (busy || others.isNotEmpty || full != null || (ended != null && ticks - ended < quietTime)) {
        return (id: null, refused: await _hold(w, o, parts, chain, now));
      }
    }
    // A loop through something outside can go slower than the hourly limit
    // notices. Mostly it does so on held events, so those are limited in a
    // row too, until the user answers a question or the hour is full.
    final inRow = held ? (_inRow[w.id] ?? 0) + 1 : 0;
    final refused =
        loop ??
        (busy
            ? 'It was still busy with the last run.'
            : inRow > w.maxPerHour
            ? 'It kept starting on events that came while it ran.'
            : full?.reason);
    if (refused != null) {
      await _miss(w, why, now, refused, lost: o != null && loop == null);
      return (id: null, refused: refused);
    }
    _busy.add(w.id);
    _inRow[w.id] = inRow;
    _starts.add(_Started(w.id, ticks));
    final id = _uuid.v4();
    final List<Map<String, String>> values;
    final List<String> params;
    try {
      values = [for (final s in w.steps) _values(s, o, parts)];
      params = [for (final s in w.steps) _paramsOf(_action(s.actionId)!)];
    } on LearnException catch (e) {
      _busy.remove(w.id);
      await _note(w, why, now, RunStatus.failed, e.message, id: id);
      return (id: id, refused: null);
    }
    final run = _Run(id, w, why, chain, values, params);
    _runs.add(run);
    try {
      await _saveStarts();
      await _note(w, why, now, RunStatus.running, null, id: id);
    } catch (_) {
      _release(run);
      _turn(w.id).ignore();
      rethrow;
    }
    await _advance(run);
    return (id: id, refused: null);
  }

  /// Which hourly limit [w] is at and when that ends; null when there is room.
  ({String reason, Duration left})? _full(Workflow w) {
    final ticks = _ticks();
    Duration left(Iterable<_Started> starts, int most) {
      final times = [
        for (final s in starts)
          if (s.ago(ticks) < _hour) _hour - s.ago(ticks),
      ]..sort();
      return times.length < most ? Duration.zero : times[times.length - most];
    }

    final own = left(_starts.where((s) => s.workflow == w.id), w.maxPerHour);
    final all = left(_starts, maxStartsPerHour);
    if (own == Duration.zero && all == Duration.zero) return null;
    return (
      reason: own >= all
          ? 'It reached its limit of ${w.maxPerHour} runs an hour.'
          : 'All workflows together reached $maxStartsPerHour runs an hour.',
      left: own >= all ? own : all,
    );
  }

  /// When the places all workflows share run short, those that wait longer
  /// than [id] get theirs first, so one busy workflow cannot take them all.
  void _letOthersFirst(String id) {
    // The turns it gives come back here. The list is in order already.
    if (_lettingFirst) return;
    final ticks = _ticks();
    final free = maxStartsPerHour - _starts.where((s) => s.ago(ticks) < _hour).length;
    if (free > _held.length) return;
    // Since its first event came or its last run ended.
    Duration since(String id) {
      final came = _held[id]?.firstOrNull?.since ?? ticks, ended = _ended[id];
      return ended != null && ended > came ? ended : came;
    }

    final mine = since(id);
    final before = [
      for (final other in _held.keys)
        if (other != id && since(other) < mine) other,
    ]..sort((a, b) => since(a).compareTo(since(b)));
    _lettingFirst = true;
    try {
      for (final other in before) {
        _turn(other).ignore(); // Takes its place at once, if it can start.
      }
    } finally {
      _lettingFirst = false;
    }
  }

  /// Keeps [o] until [w] has time for it, or counts it when too many wait.
  Future<String> _hold(
    Workflow w,
    Observation o,
    Map<String, String> parts,
    List<String> chain,
    DateTime now,
  ) async {
    final queue = _held.putIfAbsent(w.id, () => []);
    if (queue.length >= maxHeld) {
      const reason = 'More than $maxHeld events were waiting.';
      await _miss(w, w.trigger.label, now, reason);
      return reason;
    }
    queue.add(_Held(w, o, parts, chain, _ticks()));
    // Only the timer for now, so whoever reported it does not wait for it.
    _turn(w.id).ignore();
    await _update((s) => s, bestEffort: true);
    return 'It waits for its turn.';
  }

  /// Starts what waits for workflow [id], now or once its quiet time is over
  /// and the hourly limits have room.
  Future<void> _turn(String id) async {
    final queue = _held[id];
    if (!ref.mounted || queue == null || queue.isEmpty) return;
    if (_busy.contains(id) || _draining.contains(id)) return;
    // Being changed or paused: that decides what becomes of them.
    Workflow? ready() => _halted || _changing.contains(id)
        ? null
        : state.value?.workflows.where((w) => w.id == id).firstOrNull;
    final ended = _ended[id];
    final left = ended == null ? Duration.zero : quietTime - (_ticks() - ended);
    if (left <= Duration.zero) {
      for (final h in queue) {
        h.ready = true;
      }
    } else if (!queue.first.ready) {
      _timers.remove(id)?.cancel();
      _timers[id] = Timer(left, () {
        _timers.remove(id);
        for (final h in _held[id] ?? const <_Held>[]) {
          h.ready = true;
        }
        _turn(id).ignore();
      });
      return;
    }
    _timers.remove(id)?.cancel();
    final now = ready();
    if (now == null) return;
    _letOthersFirst(id);
    if (_full(now) case final full?) {
      _timers[id] = Timer(full.left, () {
        _timers.remove(id);
        _turn(id).ignore();
      });
      // So many in an hour is no longer "in a row".
      _inRow.remove(id);
      await _miss(
        now,
        now.trigger.label,
        _now(),
        '${full.reason} What comes now waits.',
        lost: false,
        once: true,
      );
      return;
    }
    _draining.add(id);
    try {
      // All that waited go one after another, until one asks for a yes. What
      // comes meanwhile has its own quiet time.
      while (ref.mounted &&
          identical(_held[id], queue) &&
          !_busy.contains(id) &&
          queue.isNotEmpty &&
          queue.first.ready) {
        // Without an await, so a pause or a change cannot come in between.
        _letOthersFirst(id);
        final w = ready();
        if (w == null || _full(w) != null) break;
        final h = queue.removeAt(0);
        try {
          await runZoned(
            () => _start(w, w.trigger.label, h.observation, h.parts, limited: true, held: true),
            zoneValues: {_chainKey: _Mark(h.chain)},
          );
        } catch (_) {
          if (ref.mounted) await _miss(w, w.trigger.label, _now(), _notSaved);
        }
      }
    } finally {
      _draining.remove(id);
    }
    if (_held[id]?.isEmpty ?? false) _held.remove(id);
    // What came meanwhile.
    _turn(id).ignore();
  }

  /// Says in the history that something did not start and why: one line an
  /// hour for each reason, with how often, so nothing can flood it. With
  /// [lost] it was [times] events that nothing makes up later. With [once] it
  /// is said once an hour and not counted.
  Future<void> _miss(
    Workflow w,
    String why,
    DateTime at,
    String reason, {
    bool lost = true,
    bool once = false,
    int times = 1,
  }) async {
    final count = _missing(w, why, at, reason, lost: lost, once: once, times: times);
    if (count != null) await _update(count, bestEffort: true);
  }

  /// Counts what was left out at once, and returns how the history says it.
  WorkflowState Function(WorkflowState s)? _missing(
    Workflow w,
    String why,
    DateTime at,
    String reason, {
    bool lost = true,
    bool once = false,
    int times = 1,
  }) {
    final ticks = _ticks(), key = '${w.id} $reason';
    var skip = _skips[key];
    if (skip == null || ticks - skip.since >= _hour) skip = _skips[key] = _Skip(_uuid.v4(), ticks);
    if (once && skip.times > 0) return null;
    final entry = skip.entry, all = skip.times += times;
    if (lost && (state.value?.workflows.any((x) => x.id == w.id) ?? false)) {
      _missed.update(w.id, (n) => n + times, ifAbsent: () => times);
      for (final run in _asking.values) {
        if (run.workflow.id == w.id) run.skipped += times;
      }
    }
    final line = all == 1 ? reason : '$reason Skipped $all times.';
    return (s) => s._with(
      log: s.log.any((e) => e.id == entry)
          ? [for (final e in s.log) e.id == entry ? e._saying(line) : e]
          : _logged(s, w, why, at, RunStatus.skipped, line, id: entry),
    );
  }

  static List<WorkflowLogEntry> _logged(
    WorkflowState s,
    Workflow w,
    String why,
    DateTime at,
    RunStatus status,
    String? line, {
    String? id,
  }) => [_entry(w, why, at, status, line, id: id), ...s.log].take(maxLog).toList();

  static WorkflowLogEntry _entry(
    Workflow w,
    String why,
    DateTime at,
    RunStatus status,
    String? line, {
    String? id,
  }) => WorkflowLogEntry(
    id: id ?? _uuid.v4(),
    workflowId: w.id,
    name: w.name,
    at: at,
    why: why,
    status: status,
    lines: [?line],
  );

  Future<void> _note(Workflow w, String why, DateTime at, RunStatus status, String? line, {String? id}) =>
      _update((s) => s._with(log: _logged(s, w, why, at, status, line, id: id)));

  /// The checked values for one step. Only parameters the action declares
  /// are filled, each from where the user said.
  Map<String, String> _values(WorkflowStep step, Observation? o, Map<String, String> parts) {
    final action = _action(step.actionId);
    if (action == null) throw const LearnException(_noAction);
    if (action.problem case final wrong?) throw LearnException(wrong);
    return {for (final p in action.params) p.id: ?_value(p, step.values[p.id], o, parts)};
  }

  static const _noAction = 'A step uses something no app offers any more.';

  static String? _value(ActionParam p, StepValue? from, Observation? o, Map<String, String> parts) {
    final secret =
        o != null &&
        switch (from?.from) {
          ValueFrom.text => p.refusesText(o, o.text),
          ValueFrom.match => p.refusesText(o, parts[from!.name]),
          ValueFrom.fact => p.refusesFact(o, from!.name),
          _ => false,
        };
    if (secret) throw LearnException('${p.label} looks like a password or key, so it was not used.');
    return switch (from) {
      null => p.check(null),
      StepValue(from: ValueFrom.fixed, :final name) => p.check(name),
      StepValue(from: ValueFrom.text) => p.check(o?.text),
      StepValue(from: ValueFrom.fact, :final name) => p.check(o?.facts[name], from: name),
      StepValue(from: ValueFrom.match, :final name) => p.check(parts[name], from: name),
    };
  }

  static String _paramsOf(WorkflowAction a) => jsonEncode([
    for (final p in a.params) [p.id, p.label, p.type.name, p.required, p.maxLength, p.min, p.max, p.choices],
  ]);

  /// Everything the user is shown about a step, to compare later.
  static String _shownOf(WorkflowAction a, Map<String, String> values) => jsonEncode([
    a.id,
    a.label,
    a.effects.map((e) => e.name).toList()..sort(),
    _paramsOf(a),
    for (final MapEntry(:key, :value) in values.entries) [key, value],
  ]);

  Future<void> _advance(_Run run) async {
    final steps = run.workflow.steps;
    while (run.next < steps.length) {
      if (!ref.mounted) return;
      final stop = _halted
          ? _wasPaused
          : run.stop ?? (_changing.contains(run.workflow.id) ? _wasChanged : null);
      if (stop != null) return _finish(run, RunStatus.stopped, stop);
      final action = _action(steps[run.next].actionId);
      if (action == null) return _finish(run, RunStatus.failed, _noAction);
      if (action.problem case final wrong?) return _finish(run, RunStatus.failed, wrong);
      final params = _paramsOf(action);
      if (params != run.params[run.next]) {
        // The app describes the action differently now: check again.
        try {
          run.values[run.next] = {for (final p in action.params) p.id: ?p.check(run.values[run.next][p.id])};
        } on LearnException catch (e) {
          return _finish(run, RunStatus.failed, e.message);
        }
        run.params[run.next] = params;
      }
      final values = run.values[run.next], shown = _shownOf(action, values), yes = run.approved;
      if (yes == null ? action.asksFirst : yes != shown) {
        return _ask(run, action, values, shown, yes == null ? null : _askAgain);
      }
      run.approved = null;
      run.next++;
      final mark = _Mark([...run.chain, run.workflow.id]);
      final String? said;
      try {
        final work = runZoned(
          () => Future.sync(() => action.run(ref.read(_actionRefProvider), Map.unmodifiable(values))),
          zoneValues: {_chainKey: mark},
        ).whenComplete(() => mark.over = true);
        said = await work.timeout(
          stepTimeout,
          onTimeout: () {
            // It cannot be stopped from here, so the workflow stays busy
            // until it really ends.
            void ended() {
              _release(run);
              _turn(run.workflow.id).ignore();
            }

            work.then<void>((_) => ended(), onError: (_) => ended());
            throw const _TookTooLong();
          },
        );
      } on _TookTooLong {
        return _finish(run, RunStatus.failed, '${action.label}: took too long.', release: false);
      } catch (e) {
        return _finish(run, RunStatus.failed, _line('${action.label}: ${describeError(e)}'));
      }
      final line = _line(said == null || said.trim().isEmpty ? action.label : '${action.label}: $said');
      await _markRun(run, RunStatus.running, line);
    }
    await _finish(run, RunStatus.done, null);
  }

  static const _askAgain = 'What it would do changed after your yes, so it asks again.';

  /// One line for the log. The whole is judged before it is cut short, both
  /// as it came and cleaned up.
  static String _line(String s) {
    final raw = clip(s, 20000), clean = oneLine(raw, raw.length);
    final hidden = hideSecret(raw);
    return oneLine(hidden == raw ? hideSecret(clean) : hidden, 200);
  }

  Future<void> _markRun(_Run run, RunStatus status, String? line, {WaitingStep? ask}) => _update(
    (s) => s._with(
      log: [for (final e in s.log) e.id == run.id ? e._with(status, line) : e],
      // Questions whose run has ended go with it.
      waiting: [
        for (final a in s.waiting)
          if (_asking.containsKey(a.id)) a,
        ?ask,
      ],
    ),
    bestEffort: true,
  );

  Future<void> _finish(_Run run, RunStatus status, String? line, {bool release = true}) async {
    if (release) _release(run);
    if (ref.mounted) await _markRun(run, status, line);
    if (release) _turn(run.workflow.id).ignore();
  }

  void _release(_Run run) {
    if (!_runs.remove(run)) return;
    _busy.remove(run.workflow.id);
    if (ref.mounted) _ended[run.workflow.id] = _ticks();
  }

  // Asking.

  Future<void> _ask(
    _Run run,
    WorkflowAction action,
    Map<String, String> values,
    String shown,
    String? line,
  ) async {
    final ask = WaitingStep(
      id: _uuid.v4(),
      workflowId: run.workflow.id,
      workflowName: run.workflow.name,
      why: run.why,
      action: action.label,
      effects: Set.unmodifiable(action.effects),
      values: Map.unmodifiable({for (final p in action.params) p.label: ?values[p.id]}),
      at: _now(),
      skipped: run.skipped,
      number: ++_questions,
      askedAgain: line,
    );
    run
      ..approved = null
      ..asked = shown
      ..askedAt = _ticks();
    _asking[ask.id] = run;
    await _markRun(run, RunStatus.waiting, line, ask: ask);
  }

  /// Takes question [id] off the list, or throws when it is not there.
  Future<(_Run, WaitingStep)> _answer(String id) async {
    _userOnly();
    final ask = (await _current()).waiting.where((a) => a.id == id).firstOrNull;
    final run = _asking.remove(id);
    if (ask == null || run == null) throw const LearnException('That question is no longer waiting.');
    // The user is there and sees each one, so this is no loop.
    _inRow.remove(run.workflow.id);
    await _update((s) => s._with(waiting: _without(s.waiting, id)));
    return (run, ask);
  }

  static List<WaitingStep> _without(List<WaitingStep> all, String id) => [
    for (final a in all)
      if (a.id != id) a,
  ];

  /// The user's yes to one waiting step, with the values shown. Call it only
  /// from the button the user presses, with the [WaitingStep.id] that was on
  /// screen when the button was drawn, never one looked up at the tap: then a
  /// second tap throws instead of answering the next question. Completes when the workflow has
  /// finished or asks its next question.
  Future<void> approve(String id) async {
    final (run, ask) = await _answer(id);
    if (_tooOld(run, ask)) {
      await _finish(run, RunStatus.stopped, 'Nobody answered in time.');
      throw const LearnException('That question is too old. Run the workflow again.');
    }
    run.approved = run.asked;
    final at = _now();
    try {
      await _advance(run);
    } finally {
      // Only now: what a step may send with it is what was known at the yes.
      await _learnAnswer(ask, yes: true, at: at);
    }
  }

  /// The user's no: the workflow ends here.
  Future<void> decline(String id) async {
    final (run, ask) = await _answer(id);
    final at = _now();
    await _finish(run, RunStatus.declined, '${ask.action}: you said no.');
    await _learnAnswer(ask, yes: false, at: at);
  }

  /// Remembers the answer for later suggestions. It never makes a step skip
  /// its question.
  Future<void> _learnAnswer(WaitingStep ask, {required bool yes, required DateTime at}) async {
    if (!ref.mounted) return;
    try {
      await ref
          .read(knowledgeProvider.notifier)
          .learn(
            LearnEvidence(
              kind: KnowledgeKind.habit,
              topic: '${ask.action} in ${ask.workflowName}',
              value: yes ? 'yes' : 'no',
              sentence: 'Usually says ${yes ? 'yes' : 'no'} to "${ask.action}" in "${ask.workflowName}"',
              source: 'workflows',
              at: at,
              id: ask.id,
            ),
          );
    } catch (_) {
      // Learning is extra; the answer itself still counts.
    }
  }

  /// By either measure: ticks may stand still while the device sleeps, and
  /// the clock may have been set back.
  bool _tooOld(_Run run, WaitingStep ask) =>
      _ticks() - run.askedAt > waitLimit || _now().difference(ask.at) > waitLimit;

  Future<void> _dropOld() async {
    for (final ask in (await _current()).waiting) {
      final run = _asking[ask.id];
      if (run == null || !_tooOld(run, ask)) continue;
      _asking.remove(ask.id);
      await _finish(run, RunStatus.stopped, 'Nobody answered in time.');
    }
  }
}

class _TookTooLong implements Exception {
  const _TookTooLong();
}

final workflowProvider = AsyncNotifierProvider<WorkflowEngine, WorkflowState>(WorkflowEngine.new);

/// Keeps time triggers going while something watches it: the app's root
/// watches it once.
final workflowTickerProvider = Provider<void>((ref) {
  final timer = Timer.periodic(
    const Duration(seconds: 30),
    (_) => ref.read(workflowProvider.notifier).tick().ignore(),
  );
  ref.onDispose(timer.cancel);
});
