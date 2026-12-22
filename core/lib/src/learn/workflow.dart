import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart' show Ref;

import '../dates.dart';
import 'observation.dart';
import 'patterns.dart';
import 'secrets.dart';

/// What an action does that cannot simply be taken back. An action with any
/// of these always waits for the user's yes, every time it runs.
enum ActionEffect {
  sends('sends something'),
  deletes('deletes something'),
  pays('pays or moves money'),
  posts('posts in public'),
  leavesDevice('lets data leave this device'),

  /// Anything else worth asking about first.
  important('makes an important change');

  const ActionEffect(this.label);
  final String label;
}

enum ParamType {
  text,
  number,
  date,
  choice,

  /// The id of a record in the app, such as a UUID: letters, digits, "-" and
  /// "_". In plain text a UUID counts as a key and is refused.
  id,
}

/// One value an action needs. Everything is checked against this before any
/// step runs, wherever the value came from.
class ActionParam {
  const ActionParam({
    required this.id,
    required this.label,
    this.type = ParamType.text,
    this.required = true,
    this.maxLength = 200,
    this.choices = const [],
    this.min,
    this.max,
  });

  final String id, label;
  final ParamType type;
  final bool required;

  /// For text; longer values are refused, not cut.
  final int maxLength;

  /// For [ParamType.choice].
  final List<String> choices;

  /// For numbers.
  final num? min, max;

  /// [raw] in clean form, or a [LearnException] saying what is wrong.
  /// Null for an optional value left empty. [from] is what the value was
  /// called where it came from, e.g. the name of a fact.
  String? check(String? raw, {String from = ''}) {
    if ((raw?.length ?? 0) > Observation.maxText) throw LearnException('$label is too long.');
    final value = oneLine(raw ?? '', Observation.maxText);
    if (value.isEmpty) {
      if (required) throw LearnException('$label is missing.');
      return null;
    }
    // "1234" says nothing, "PIN: 1234" does; and cleaning up must not hide it.
    // An exact UUID is fine as a record id, unless its name says otherwise.
    final names = {label, id, from}.where((n) => n.isNotEmpty);
    final secret = type == ParamType.id && isRecordId(value)
        ? names.any(nameLooksSecret)
        : [raw!, value].any((v) => looksLikeSecret(v) || names.any((n) => looksLikeSecret('$n: $v')));
    if (secret) {
      throw LearnException('$label looks like a password or key, so it was not used.');
    }
    switch (type) {
      case ParamType.text:
        if (value.length > maxLength) throw LearnException('$label is too long.');
        return value;
      case ParamType.number:
        final n = _plainNumber.hasMatch(value) ? num.tryParse(value.replaceAll(',', '')) : null;
        if (n == null || !n.isFinite) throw LearnException('$label is not a number.');
        if ((min != null && n < min!) || (max != null && n > max!)) {
          throw LearnException('$label is outside the allowed range.');
        }
        return '$n';
      case ParamType.date:
        if (!isValidIsoDate(value)) throw LearnException('$label is not a date like 2026-01-31.');
        return value;
      case ParamType.id:
        if (value.length > 64 || !_plainId.hasMatch(value)) throw LearnException('$label is not an id.');
        return value;
      case ParamType.choice:
        return choices.where((c) => c.toLowerCase() == value.toLowerCase()).firstOrNull ??
            (throw LearnException('$label is not one of the choices.'));
    }
  }

  /// Whether fact [name] of [o] must not fill this: it looks like a secret,
  /// also by its name or the text it came with. A UUID for a
  /// [ParamType.id] is judged by the names only.
  bool refusesFact(Observation o, String name) {
    final value = o.facts[name];
    if (value == null) return false;
    if (_isRecord(value)) return [name, label, id].any(nameLooksSecret);
    return o.factLooksSecret(name) || looksLikeSecret('$label: $value');
  }

  /// The same for [value], which is the text of [o] or a part of it. A part
  /// loses the words that gave it away: "PIN" is not in "4821". So the whole
  /// text decides.
  bool refusesText(Observation o, String? value) =>
      _isRecord(value ?? '') ? o.textHidesSecret : o.textLooksSecret;

  bool _isRecord(String value) => type == ParamType.id && isRecordId(oneLine(value, Observation.maxText));

  static final _plainId = RegExp(r'^[A-Za-z0-9_-]+$');
  static final _plainNumber = RegExp(r'^-?(?:\d{1,15}|\d{1,3}(?:,\d{3}){1,4})(?:\.\d{1,10})?$');
}

/// Something an app lets workflows do. Apps list theirs in
/// SuiteApp.workflowActions; only listed actions can ever run.
class WorkflowAction {
  const WorkflowAction({
    required this.id,
    required this.label,
    required this.effects,
    required this.run,
    this.about = '',
    this.params = const [],
  });

  /// Unique across the suite, starting with the app's id: "artha.addReceipt".
  final String id;

  /// What it does, as the user reads it: "Add a receipt".
  final String label, about;

  /// Everything it does that needs a yes; `{}` only for harmless actions
  /// that stay on this device and can be undone. No default, so every app
  /// has to decide.
  final Set<ActionEffect> effects;
  final List<ActionParam> params;

  /// Does it, with checked [values] by parameter id, and may return a short
  /// line for the log. Only the workflow engine calls this. Use `ref.read`
  /// to reach the app's providers, never `ref.watch`.
  final Future<String?> Function(Ref ref, Map<String, String> values) run;

  bool get asksFirst => effects.isNotEmpty;

  /// What is wrong with how the app describes this action, or null. The user
  /// says yes to a list of labels and values, so every label must be there
  /// and mean one thing.
  String? get problem {
    final labels = <String>{}, ids = <String>{};
    if (oneLine(label, 200).isEmpty) return 'A step uses an action without a name.';
    for (final p in params) {
      final name = oneLine(p.label, 200).toLowerCase();
      if (name.isEmpty || !labels.add(name) || !ids.add(p.id)) {
        return '"$label" cannot be used: two of its values have the same name, or one has none.';
      }
    }
    return null;
  }
}

/// Where a step's parameter comes from.
enum ValueFrom {
  /// Typed in by the user when setting up the workflow.
  fixed,

  /// The whole text of the observation.
  text,

  /// One of the observation's facts, by name.
  fact,

  /// A named part of the trigger's pattern: `(?<amount>...)`.
  match,
}

class StepValue {
  const StepValue(this.from, [this.name = '']);
  const StepValue.fixed(this.name) : from = ValueFrom.fixed;
  const StepValue.text() : from = ValueFrom.text, name = '';
  const StepValue.fact(this.name) : from = ValueFrom.fact;
  const StepValue.match(this.name) : from = ValueFrom.match;

  final ValueFrom from;

  /// The value itself when fixed, otherwise the name to look up.
  final String name;

  Map<String, Object?> toJson() => {'from': from.name, if (name.isNotEmpty) 'name': name};

  static StepValue fromJson(Object? j) =>
      StepValue(_named(ValueFrom.values, _map(j)['from']), _optional(_map(j)['name']));

  @override
  bool operator ==(Object other) => other is StepValue && other.from == from && other.name == name;
  @override
  int get hashCode => Object.hash(from, name);
}

class WorkflowStep {
  const WorkflowStep(this.actionId, [this.values = const {}]);
  final String actionId;
  final Map<String, StepValue> values;

  Map<String, Object?> toJson() => {
    'action': actionId,
    'values': {for (final MapEntry(:key, :value) in values.entries) key: value.toJson()},
  };

  static WorkflowStep fromJson(Object? j) => WorkflowStep(_text(_map(j)['action']), {
    for (final MapEntry(:key, :value) in _map(_map(j)['values']).entries)
      _text(key): StepValue.fromJson(value),
  });
}

/// What starts a workflow.
sealed class WorkflowTrigger {
  const WorkflowTrigger();

  Map<String, Object?> toJson();

  /// In plain words, for lists and the log.
  String get label;

  static WorkflowTrigger fromJson(Object? raw) {
    final j = _map(raw);
    return switch (j['on']) {
      'manual' => const ManualTrigger(),
      'time' => TimeTrigger(minute: _minute(j['minute']), days: _days(j['days'])),
      'seen' => SeenTrigger(
        source: _optional(j['source']),
        kind: _optional(j['kind']),
        contains: _optional(j['contains']),
        pattern: _optional(j['pattern']),
      ),
      _ => throw const FormatException('unknown trigger'),
    };
  }
}

/// Only when the user presses Run.
class ManualTrigger extends WorkflowTrigger {
  const ManualTrigger();
  @override
  String get label => 'When you run it';
  @override
  Map<String, Object?> toJson() => {'on': 'manual'};
}

/// At a time of day.
class TimeTrigger extends WorkflowTrigger {
  const TimeTrigger({required this.minute, this.days = const {}});

  /// Minutes after midnight, this device's time.
  final int minute;

  /// 1 (Monday) to 7 (Sunday); empty for every day.
  final Set<int> days;

  @override
  String get label {
    String two(int n) => n.toString().padLeft(2, '0');
    const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final on = days.isEmpty ? 'Every day' : [for (final d in days.toList()..sort()) names[d - 1]].join(', ');
    return '$on at ${two(minute ~/ 60)}:${two(minute % 60)}';
  }

  /// The latest time at or before [now] this was due, looking back a day.
  DateTime? lastDue(DateTime now) {
    for (final back in const [0, 1]) {
      final at = DateTime(now.year, now.month, now.day - back, minute ~/ 60, minute % 60);
      if (!at.isAfter(now) && (days.isEmpty || days.contains(at.weekday))) return at;
    }
    return null;
  }

  @override
  Map<String, Object?> toJson() => {'on': 'time', 'minute': minute, 'days': days.toList()..sort()};
}

/// When something is seen or happens. Every part that is filled in must match.
class SeenTrigger extends WorkflowTrigger {
  const SeenTrigger({this.source = '', this.kind = '', this.contains = '', this.pattern = ''});

  /// The app or module, and the kind of event, exactly.
  final String source, kind;

  /// Words the text must hold, upper or lower case.
  final String contains;

  /// A [SafePattern] the text must match.
  final String pattern;

  bool get isEmpty => source.isEmpty && kind.isEmpty && contains.isEmpty && pattern.isEmpty;

  @override
  String get label => [
    'When ${kind.isEmpty ? 'anything' : '"$kind"'} comes from ${source.isEmpty ? 'any app' : source}',
    if (contains.isNotEmpty) 'with the words "$contains"',
    if (pattern.isNotEmpty) 'matching a pattern',
  ].join(' ');

  /// The pattern's named parts when [o] matches, otherwise null.
  Map<String, String>? match(Observation o) {
    if (isEmpty) return null;
    if (source.isNotEmpty && o.source != source) return null;
    if (kind.isNotEmpty && o.kind != kind) return null;
    if (contains.isNotEmpty && !o.text.toLowerCase().contains(contains.toLowerCase())) return null;
    return pattern.isEmpty ? const {} : SafePattern(pattern).match(o.text);
  }

  @override
  Map<String, Object?> toJson() => {
    'on': 'seen',
    if (source.isNotEmpty) 'source': source,
    if (kind.isNotEmpty) 'kind': kind,
    if (contains.isNotEmpty) 'contains': contains,
    if (pattern.isNotEmpty) 'pattern': pattern,
  };
}

enum ConditionType {
  /// The text holds [WorkflowCondition.value].
  textContains,

  /// The fact [WorkflowCondition.name] is exactly the value, ignoring case.
  factIs,

  /// The time is between [WorkflowCondition.fromMinute] and
  /// [WorkflowCondition.toMinute]; past midnight is fine.
  timeBetween,

  /// Today is one of [WorkflowCondition.days].
  dayIs,
}

/// Something that must also be true for a workflow to run.
class WorkflowCondition {
  const WorkflowCondition._(
    this.type, {
    this.name = '',
    this.value = '',
    this.fromMinute = 0,
    this.toMinute = 0,
    this.days = const {},
    this.not = false,
  });

  const WorkflowCondition.textContains(String value, {bool not = false})
    : this._(ConditionType.textContains, value: value, not: not);
  const WorkflowCondition.factIs(String name, String value, {bool not = false})
    : this._(ConditionType.factIs, name: name, value: value, not: not);
  const WorkflowCondition.timeBetween(int fromMinute, int toMinute, {bool not = false})
    : this._(ConditionType.timeBetween, fromMinute: fromMinute, toMinute: toMinute, not: not);
  const WorkflowCondition.dayIs(Set<int> days, {bool not = false})
    : this._(ConditionType.dayIs, days: days, not: not);

  final ConditionType type;
  final String name, value;
  final int fromMinute, toMinute;
  final Set<int> days;

  /// Turns it round: must not be true.
  final bool not;

  bool holds(Observation? o, DateTime now) {
    final minute = now.hour * 60 + now.minute;
    final yes = switch (type) {
      ConditionType.textContains => (o?.text ?? '').toLowerCase().contains(value.toLowerCase()),
      ConditionType.factIs => o?.facts[name]?.trim().toLowerCase() == value.trim().toLowerCase(),
      ConditionType.timeBetween =>
        fromMinute <= toMinute
            ? minute >= fromMinute && minute < toMinute
            : minute >= fromMinute || minute < toMinute,
      ConditionType.dayIs => days.contains(now.weekday),
    };
    return yes != not;
  }

  Map<String, Object?> toJson() => {
    'type': type.name,
    if (name.isNotEmpty) 'name': name,
    if (value.isNotEmpty) 'value': value,
    if (type == ConditionType.timeBetween) ...{'from': fromMinute, 'to': toMinute},
    if (type == ConditionType.dayIs) 'days': days.toList()..sort(),
    if (not) 'not': true,
  };

  static WorkflowCondition fromJson(Object? raw) {
    final j = _map(raw), type = _named(ConditionType.values, j['type']);
    final time = type == ConditionType.timeBetween;
    return WorkflowCondition._(
      type,
      name: _optional(j['name']),
      value: _optional(j['value']),
      fromMinute: time ? _minute(j['from']) : 0,
      toMinute: time ? _minute(j['to']) : 0,
      days: type == ConditionType.dayIs ? _days(j['days']) : const {},
      not: j['not'] == true,
    );
  }
}

/// Something the user set up to happen by itself: a trigger, conditions,
/// then steps in order.
class Workflow {
  const Workflow({
    required this.id,
    required this.name,
    required this.trigger,
    required this.steps,
    this.conditions = const [],
    this.enabled = true,
    this.maxPerHour = 12,
    this.changedAt,
  });

  final String id, name;
  final WorkflowTrigger trigger;
  final List<WorkflowCondition> conditions;
  final List<WorkflowStep> steps;
  final bool enabled;

  /// How often it may start by itself in an hour.
  final int maxPerHour;

  /// Set when it is saved: a time that had already passed then is not made up.
  final DateTime? changedAt;

  static const maxSteps = 10, maxConditions = 10, mostPerHour = 60;

  Workflow copyWith({
    String? id,
    String? name,
    WorkflowTrigger? trigger,
    List<WorkflowCondition>? conditions,
    List<WorkflowStep>? steps,
    bool? enabled,
    int? maxPerHour,
    DateTime? changedAt,
  }) => Workflow(
    id: id ?? this.id,
    name: name ?? this.name,
    trigger: trigger ?? this.trigger,
    conditions: conditions ?? this.conditions,
    steps: steps ?? this.steps,
    enabled: enabled ?? this.enabled,
    maxPerHour: maxPerHour ?? this.maxPerHour,
    changedAt: changedAt ?? this.changedAt,
  );

  /// What stops this workflow from being saved, in plain words; null when
  /// nothing does. [actionFor] finds a registered action.
  String? problem(WorkflowAction? Function(String id) actionFor) {
    if (id.isEmpty || oneLine(name, 80).isEmpty) return 'Give the workflow a name.';
    if (looksLikeSecret(name)) return 'The name looks like a password or key.';
    if (steps.isEmpty) return 'Add at least one step.';
    if (steps.length > maxSteps) return 'A workflow can have at most $maxSteps steps.';
    if (conditions.length > maxConditions) return 'A workflow can have at most $maxConditions conditions.';
    if (maxPerHour < 1 || maxPerHour > mostPerHour) return 'Runs per hour must be 1 to $mostPerHour.';
    var parts = const <String>[];
    bool badDay(Set<int> days) => days.any((d) => d < 1 || d > 7);
    bool badMinute(int m) => m < 0 || m >= 24 * 60;
    switch (trigger) {
      case ManualTrigger():
        break;
      case TimeTrigger(:final minute, :final days):
        if (badMinute(minute) || badDay(days)) return 'Pick a time and days.';
      case final SeenTrigger seen:
        if (seen.isEmpty) return 'Say what should start the workflow.';
        if ([seen.source, seen.kind, seen.contains, seen.pattern].any(looksLikeSecret)) {
          return 'The trigger looks like a password or key.';
        }
        if (seen.pattern.isNotEmpty) {
          try {
            parts = SafePattern(seen.pattern).names;
          } on LearnException catch (e) {
            return e.message;
          }
        }
    }
    for (final c in conditions) {
      final empty = switch (c.type) {
        ConditionType.textContains => c.value.isEmpty,
        ConditionType.factIs => c.name.isEmpty,
        ConditionType.timeBetween => badMinute(c.fromMinute) || badMinute(c.toMinute),
        ConditionType.dayIs => c.days.isEmpty || badDay(c.days),
      };
      if (empty) return 'Finish or remove the empty condition.';
      if (looksLikeSecret(c.value) || looksLikeSecret('${c.name}: ${c.value}')) {
        return 'A condition looks like a password or key.';
      }
    }
    for (final step in steps) {
      final action = actionFor(step.actionId);
      if (action == null) return 'A step uses something no app offers any more.';
      if (action.problem case final wrong?) return wrong;
      for (final id in step.values.keys) {
        if (!action.params.any((p) => p.id == id)) return '"${action.label}" does not take "$id".';
      }
      for (final p in action.params) {
        final value = step.values[p.id];
        if (value == null) {
          if (p.required) return '"${action.label}" needs ${p.label}.';
          continue;
        }
        switch (value.from) {
          case ValueFrom.fixed:
            try {
              p.check(value.name);
            } on LearnException catch (e) {
              return e.message;
            }
          case ValueFrom.match:
            if (!parts.contains(value.name)) return 'The pattern has no part called "${value.name}".';
          case ValueFrom.text || ValueFrom.fact:
            if (trigger is! SeenTrigger) {
              return '${p.label} needs a workflow that starts from something seen.';
            }
            if (value.from == ValueFrom.fact && value.name.isEmpty) {
              return 'Pick where ${p.label} comes from.';
            }
        }
      }
    }
    return null;
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'trigger': trigger.toJson(),
    'conditions': [for (final c in conditions) c.toJson()],
    'steps': [for (final s in steps) s.toJson()],
    'enabled': enabled,
    'maxPerHour': maxPerHour,
    if (changedAt != null) 'changedAt': changedAt!.toUtc().toIso8601String(),
  };

  /// Null when any part is damaged: a workflow missing a condition or a step
  /// would do something the user never set up.
  static Workflow? fromJson(Object? raw) {
    try {
      final j = _map(raw);
      if (j['enabled'] is! bool) return null;
      final w = Workflow(
        id: _text(j['id']),
        name: _text(j['name']),
        trigger: WorkflowTrigger.fromJson(j['trigger']),
        conditions: [for (final c in _list(j['conditions'])) WorkflowCondition.fromJson(c)],
        steps: [for (final s in _list(j['steps'])) WorkflowStep.fromJson(s)],
        enabled: j['enabled'] as bool,
        maxPerHour: _whole(j['maxPerHour']).clamp(1, mostPerHour),
        changedAt: DateTime.tryParse(_optional(j['changedAt']))?.toLocal(),
      );
      return w.steps.isEmpty ? null : w;
    } on FormatException {
      return null;
    }
  }
}

// Strict readers: anything unexpected throws a FormatException.

Map<Object?, Object?> _map(Object? v) => v is Map ? v : throw const FormatException('not a map');
List<Object?> _list(Object? v) => v is List ? v : throw const FormatException('not a list');
int _whole(Object? v) => v is int ? v : throw const FormatException('not a number');
int _minute(Object? v) =>
    v is int && v >= 0 && v < 24 * 60 ? v : throw const FormatException('not a time of day');
Set<int> _days(Object? v) => {
  for (final d in _list(v)) d is int && d >= 1 && d <= 7 ? d : throw const FormatException('not a weekday'),
};
String _text(Object? v) => v is String && v.isNotEmpty ? v : throw const FormatException('not text');
String _optional(Object? v) => v == null
    ? ''
    : v is String
    ? v
    : throw const FormatException('not text');
T _named<T extends Enum>(List<T> values, Object? name) =>
    values.where((v) => v.name == name).firstOrNull ?? (throw const FormatException('unknown name'));
