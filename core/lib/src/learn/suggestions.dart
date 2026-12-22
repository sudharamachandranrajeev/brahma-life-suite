import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../dates.dart';
import 'knowledge.dart';
import 'knowledge_store.dart';
import 'observation.dart';
import 'workflow.dart';
import 'workflow_engine.dart';

/// Something the user keeps doing by hand: one action, either right after
/// the same kind of event or around the same time of day.
class WorkflowHabit {
  const WorkflowHabit({
    required this.actionId,
    required this.count,
    required this.days,
    required this.lastSeen,
    required this.values,
    this.source = '',
    this.kind = '',
    this.minute,
  });

  final String actionId;

  /// The event before it; empty for a habit by the clock.
  final String source, kind;

  /// Minutes after midnight, for a habit by the clock.
  final int? minute;
  final int count;

  /// The latest days it happened on.
  final List<String> days;
  final DateTime lastSeen;

  /// For each parameter, every place its value could have come from in all
  /// the times so far.
  final Map<String, List<StepValue>> values;

  /// Three times after the same event, or on three days at the same time.
  bool get repeated => minute == null ? count >= 3 : days.length >= 3;

  /// Same for the same habit. A habit by the clock ends in "@" and its time,
  /// so [WorkflowHabits] can tell when two are close.
  String get id {
    final mark = sha256
        .convert(utf8.encode(jsonEncode([actionId, source, kind])))
        .toString()
        .substring(0, 24);
    return minute == null ? mark : '$mark@$minute';
  }

  /// Whether [other] is this habit: the same event, or nearly the same time.
  bool isSameAs(String other) {
    final m = minute;
    if (m == null) return other == id;
    final [mark, ...time] = other.split('@');
    final at = time.isEmpty ? null : int.tryParse(time.single);
    if (at == null || !id.startsWith('$mark@')) return false;
    final gap = (at - m).abs();
    return (gap > 720 ? 1440 - gap : gap) <= WorkflowHabits.sameTime;
  }

  WorkflowTrigger get trigger => switch (minute) {
    final m? => TimeTrigger(minute: m),
    null => SeenTrigger(source: source, kind: kind),
  };

  Map<String, Object?> toJson() => {
    'action': actionId,
    'source': source,
    'kind': kind,
    'minute': minute,
    'count': count,
    'days': days,
    'lastSeen': lastSeen.toUtc().toIso8601String(),
    'values': {
      for (final MapEntry(:key, :value) in values.entries) key: [for (final v in value) v.toJson()],
    },
  };

  static WorkflowHabit? fromJson(Object? j) {
    if (j
        case {
          'action': final String action,
          'source': final String source,
          'kind': final String kind,
          'minute': final int? minute,
          'count': final int count,
          'days': final List<Object?> days,
          'lastSeen': final String lastSeen,
          'values': final Map<Object?, Object?> values,
        }
        when minute == null ? source.isNotEmpty && kind.isNotEmpty : minute >= 0 && minute < 24 * 60) {
      final at = DateTime.tryParse(lastSeen);
      if (at == null) return null;
      try {
        return WorkflowHabit(
          actionId: action,
          source: source,
          kind: kind,
          minute: minute,
          count: count,
          days: days.whereType<String>().toList(),
          lastSeen: at.toLocal(),
          values: {
            for (final MapEntry(:key, :value) in values.entries)
              if (key is String && value is List) key: [for (final v in value) StepValue.fromJson(v)],
          },
        );
      } on FormatException {
        return null;
      }
    }
    return null;
  }
}

/// The habits being counted, and marks of the suggestions already answered.
class WorkflowHabits {
  const WorkflowHabits({
    this.counting = const [],
    this.answered = const [],
    this.counted = const [],
    this.damaged = false,
    this.notSetAside = false,
  });
  final List<WorkflowHabit> counting;

  /// Ids only. An answered suggestion never comes back by itself.
  final List<String> answered;

  /// Marks of the latest actions that counted, newest first, so the same one
  /// reported again never counts twice, also after a restart.
  final List<String> counted;

  /// Some of this could not be read; a copy was set aside, unless
  /// [notSetAside].
  final bool damaged, notSetAside;

  WorkflowHabits _with({
    List<WorkflowHabit>? counting,
    List<String>? answered,
    List<String>? counted,
    bool? damaged,
  }) => WorkflowHabits(
    counting: counting ?? this.counting,
    answered: answered ?? this.answered,
    counted: (counted ?? this.counted).take(maxCounted).toList(),
    damaged: damaged ?? this.damaged,
    notSetAside: (damaged ?? true) && notSetAside,
  );

  static const maxCounting = 100, maxAnswered = 500, maxCounted = 500;

  /// How far apart two times of day may be and still be the same habit.
  static const sameTime = 30;

  /// The user ran [actionId] with [given] values at [at], right after
  /// [before] if anything.
  WorkflowHabits add(String actionId, Map<String, String> given, DateTime at, Observation? before) {
    final now = at.hour * 60 + at.minute;
    final clock = WorkflowHabit(
      actionId: actionId,
      minute: now - now % 5,
      count: 0,
      days: const [],
      lastSeen: at,
      values: const {},
    );
    final event = before == null || before.source.isEmpty || before.kind.isEmpty
        ? null
        : WorkflowHabit(
            actionId: actionId,
            source: before.source,
            kind: before.kind,
            count: 0,
            days: const [],
            lastSeen: at,
            values: const {},
          );
    var next = _count(counting, clock, at, {
      for (final MapEntry(:key, :value) in given.entries) key: _sources(value, null),
    });
    if (event != null) {
      next = _count(next, event, at, {
        for (final MapEntry(:key, :value) in given.entries) key: _sources(value, before),
      });
    }
    return _with(counting: next);
  }

  List<WorkflowHabit> _count(
    List<WorkflowHabit> all,
    WorkflowHabit fresh,
    DateTime at,
    Map<String, List<StepValue>> now,
  ) {
    if (answered.any(fresh.isSameAs)) return all;
    final h = all.where((h) => fresh.isSameAs(h.id)).firstOrNull ?? fresh;
    final day = isoDate(at);
    final counted = WorkflowHabit(
      actionId: h.actionId,
      source: h.source,
      kind: h.kind,
      minute: h.minute,
      count: h.count + 1,
      days: {day, ...h.days}.take(10).toList(),
      lastSeen: at,
      values: h.count == 0
          ? now
          : {
              // Only what held every time so far.
              for (final MapEntry(:key, :value) in h.values.entries)
                key: [
                  for (final v in value)
                    if (now[key]?.contains(v) ?? false) v,
                ],
            },
    );
    // Newest first, so the ones not seen for longest drop off the end.
    return [
      counted,
      for (final x in all)
        if (x.id != h.id) x,
    ].take(maxCounting).toList();
  }

  static List<StepValue> _sources(String value, Observation? before) {
    final v = value.trim();
    if (v.isEmpty) return const [];
    return [
      if (before != null) ...[
        for (final MapEntry(key: name, value: fact) in before.facts.entries)
          if (fact.trim() == v) StepValue.fact(name),
        if (before.text.trim() == v) const StepValue.text(),
      ],
      StepValue.fixed(v),
    ];
  }

  WorkflowHabits answer(String id) => _with(
    counting: [
      for (final h in counting)
        if (h.id != id) h,
    ],
    answered: {id, ...answered}.take(maxAnswered).toList(),
  );
}

/// A workflow Brahma offers to set up. It does nothing until the user turns
/// it on with [WorkflowHabitStore.accept].
class WorkflowSuggestion {
  const WorkflowSuggestion({
    required this.id,
    required this.workflow,
    required this.why,
    this.missing = const [],
  });
  final String id;

  /// Ready to show or edit; switched off.
  final Workflow workflow;

  /// Why it is offered, in plain words.
  final String why;

  /// Labels of the values the user has to fill in first.
  final List<String> missing;
}

/// Watches what the user repeats, and keeps the counts in this device's
/// encrypted settings. Pausing learning pauses this too.
class WorkflowHabitStore extends AsyncNotifier<WorkflowHabits> with SerialWork {
  static const _key = 'learn.habits.v1';

  /// On its own, so damage to the counts cannot bring back a refused
  /// suggestion.
  static const _answered = 'learn.answered.v1';

  /// An event and an action this close together belong together.
  static const together = Duration(minutes: 5);

  Observation? _before;

  @override
  Future<WorkflowHabits> build() async {
    final db = ref.watch(coreSessionProvider).db;
    final raw = await db.localSetting(_key) ?? '', refused = await db.localSetting(_answered) ?? '';
    final habits = raw.isEmpty ? null : _decode(raw), answers = refused.isEmpty ? null : _decode(refused);
    final counting = habits is Map ? habits['counting'] : null;
    // Counts saved before the answers had their own place hold them too.
    final old = habits is Map ? habits['answered'] : null;
    final counted = counting is List
        ? counting.map(WorkflowHabit.fromJson).nonNulls.toList()
        : <WorkflowHabit>[];
    final answered = {
      for (final list in [answers, old])
        if (list is List) ...list.whereType<String>(),
    }.toList();
    final lostCounts = raw.isNotEmpty && (counting is! List || counted.length < counting.length);
    final lostAnswers = refused.isNotEmpty && (answers is! List || answers.any((a) => a is! String));
    final safe = [
      if (lostCounts) await keepDamaged(db, _key, raw),
      if (lostAnswers) await keepDamaged(db, _answered, refused),
    ];
    return WorkflowHabits(
      // Without the answers a refused suggestion could come straight back,
      // so counting starts again.
      counting: lostAnswers ? const [] : counted.take(WorkflowHabits.maxCounting).toList(),
      answered: answered.take(WorkflowHabits.maxAnswered).toList(),
      counted: habits is Map && habits['counted'] is List
          ? (habits['counted'] as List).whereType<String>().take(WorkflowHabits.maxCounted).toList()
          : const [],
      damaged: lostCounts || lostAnswers,
      notSetAside: safe.contains(false),
    );
  }

  static Object? _decode(String raw) {
    try {
      return jsonDecode(raw);
    } on FormatException {
      return null;
    }
  }

  Future<void> _change(WorkflowHabits Function(WorkflowHabits h) change) => serialized(() async {
    if (!ref.mounted) return;
    final cur = state.value ?? await future;
    if (!ref.mounted) return;
    final next = change(cur);
    if (identical(next, cur)) return;
    final db = ref.read(coreSessionProvider).db;
    if (!identical(next.answered, cur.answered) || cur.damaged || await db.localSetting(_answered) == null) {
      await db.setLocalSetting(_answered, jsonEncode(next.answered));
    }
    await db.setLocalSetting(
      _key,
      jsonEncode({
        'counting': [for (final h in next.counting) h.toJson()],
        'counted': next.counted,
      }),
    );
    if (ref.mounted) state = AsyncData(next);
  });

  /// Counts [o] when it is the user running a registered action
  /// ([ObservationKinds.action]); otherwise remembers it as what came before.
  Future<void> note(Observation o) async {
    if (insideWorkflow || o.sensitivity == Sensitivity.secret) return;
    if (!(await ref.read(knowledgeProvider.future)).learning || !ref.mounted) return;
    if (o.kind != ObservationKinds.action) {
      _before = o;
      return;
    }
    if (!o.byUser) return;
    final mark = eventMark(o.source, o.kind, o.id);
    if ((state.value ?? await future).counted.contains(mark) || !ref.mounted) return;
    final action = ref.read(workflowActionsProvider).where((a) => a.id == o.facts['action']).firstOrNull;
    if (action == null) return;
    final before = _before;
    _before = null; // One event explains one action.
    final near = before != null && !o.at.isBefore(before.at) && o.at.difference(before.at) <= together;
    final given = {
      for (final p in action.params)
        if (o.facts[p.id] case final v? when !p.refusesFact(o, p.id)) p.id: v,
    };
    await _change(
      (h) => h.counted.contains(mark)
          ? h
          : h.add(action.id, given, o.at, near ? before : null)._with(counted: [mark, ...h.counted]),
    );
  }

  /// The user turned [suggestion] on, as it is or [edited]. Throws a
  /// [LearnException] when values are still missing.
  Future<void> accept(WorkflowSuggestion suggestion, {Workflow? edited}) async {
    final w = (edited ?? suggestion.workflow).copyWith(id: suggestion.workflow.id, enabled: true);
    await ref.read(workflowProvider.notifier).save(w);
    await _change((h) => h.answer(suggestion.id));
    await _learnAnswer(suggestion, w);
  }

  /// The user does not want [suggestion]. It is not offered again.
  Future<void> decline(WorkflowSuggestion suggestion) async {
    await _change((h) => h.answer(suggestion.id));
    await _learnAnswer(suggestion, null);
  }

  Future<void> _learnAnswer(WorkflowSuggestion s, Workflow? kept) async {
    if (!ref.mounted) return;
    final offered = s.workflow, store = ref.read(knowledgeProvider.notifier);
    final now = ref.read(learnClockProvider)(), id = 'suggestion ${s.id}';
    await store.learn(
      LearnEvidence(
        kind: KnowledgeKind.habit,
        topic: 'doing by itself: ${offered.name}',
        value: kept == null ? 'no' : 'yes',
        sentence: '${kept == null ? 'Does not want' : 'Wants'} this done by itself: ${offered.name}',
        source: 'workflows',
        at: now,
        id: id,
        strength: LearnStrength.strong,
      ),
    );
    // What the user changed is worth as much as the yes.
    if (kept != null && kept.trigger.label != offered.trigger.label) {
      await store.learn(
        LearnEvidence(
          kind: KnowledgeKind.correction,
          topic: '${offered.name}: ${offered.trigger.label}',
          value: kept.trigger.label,
          sentence: 'Changed when "${offered.name}" starts to: ${kept.trigger.label}',
          source: 'workflows',
          at: now,
          id: id,
          strength: LearnStrength.strong,
        ),
      );
    }
  }

  /// Drops everything being counted, also from copies of damaged data.
  /// Answered suggestions stay answered.
  Future<void> forget() async {
    _before = null;
    await _change((h) => h._with(counting: const [], damaged: false));
    for (final key in [_key, _answered]) {
      if (ref.mounted) await dropDamaged(ref.read(coreSessionProvider).db, key);
    }
  }
}

final workflowHabitsProvider = AsyncNotifierProvider<WorkflowHabitStore, WorkflowHabits>(
  WorkflowHabitStore.new,
);

/// What to offer the user now: repeated habits no workflow covers yet.
final workflowSuggestionsProvider = Provider<List<WorkflowSuggestion>>((ref) {
  final habits = ref.watch(workflowHabitsProvider).value;
  final known = ref.watch(workflowProvider).value;
  if (habits == null || known == null) return const [];
  final actions = {for (final a in ref.watch(workflowActionsProvider)) a.id: a};
  return [
    for (final h in habits.counting)
      if (h.repeated)
        if (actions[h.actionId] case final action?)
          if (!known.workflows.any(
            (w) => w.trigger.label == h.trigger.label && w.steps.any((s) => s.actionId == h.actionId),
          ))
            _suggest(h, action),
  ];
});

WorkflowSuggestion _suggest(WorkflowHabit h, WorkflowAction action) {
  final when = h.minute == null
      ? 'after "${h.kind}" from ${h.source}'
      : h.trigger.label.replaceFirst('Every day ', '');
  // The most general source that fitted every time comes first in the list.
  final values = {for (final p in action.params) p.id: ?h.values[p.id]?.firstOrNull};
  return WorkflowSuggestion(
    id: h.id,
    why: h.minute == null
        ? 'You did this ${h.count} times $when.'
        : 'You did this on ${h.days.length} days around this time.',
    workflow: Workflow(
      id: 'suggested-${h.id}',
      name: oneLine('${action.label} $when', 80),
      trigger: h.trigger,
      steps: [WorkflowStep(action.id, values)],
      enabled: false,
    ),
    missing: [
      for (final p in action.params)
        if (p.required && !values.containsKey(p.id)) p.label,
    ],
  );
}
