import 'package:brahma_core/brahma_core.dart';

import 'suite_events.dart';

/// An event the workflow editor offers by name, with the details it carries.
class KnownEvent {
  const KnownEvent(this.label, this.source, this.kind, this.details);
  final String label, source, kind;

  /// Fact names, with the words the editor shows for them.
  final Map<String, String> details;

  SeenTrigger get trigger => SeenTrigger(source: source, kind: kind);
}

const knownEvents = [
  KnownEvent('a window I watch shows new text', SuiteEvents.sight, SuiteEvents.windowChanged, {
    'window': 'the window\'s title',
    'new': 'the new text on one line',
    'gone': 'the text that has gone',
  }),
  KnownEvent('a window I watch looks different', SuiteEvents.sight, SuiteEvents.pictureChanged, {
    'window': 'the window\'s title',
  }),
  KnownEvent('I send text from Sight', SuiteEvents.sight, SuiteEvents.textSent, {}),
  KnownEvent('I open an app in Brahma', SuiteEvents.brahma, ObservationKinds.action, {
    'app': 'the app\'s name',
  }),
];

KnownEvent? knownEventOf(SeenTrigger trigger) =>
    knownEvents.where((e) => e.source == trigger.source && e.kind == trigger.kind).firstOrNull;

const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
String dayName(int day) => _days[day - 1];

String clockTime(int minute) => '${'${minute ~/ 60}'.padLeft(2, '0')}:${'${minute % 60}'.padLeft(2, '0')}';

/// [trigger] in the user's words: "When I open an app in Brahma".
String triggerWords(WorkflowTrigger trigger) {
  if (trigger is SeenTrigger) {
    if (knownEventOf(trigger) case final event?) {
      return [
        'When ${event.label}',
        if (trigger.contains.isNotEmpty) 'with the words "${trigger.contains}"',
        if (trigger.pattern.isNotEmpty) 'matching a pattern',
      ].join(' ');
    }
  }
  return trigger.label;
}

/// Why a run started, as the engine noted it, in the same words.
String whyWords(String why) {
  for (final event in knownEvents) {
    final noted = event.trigger.label;
    if (why == noted || why.startsWith('$noted ')) return 'When ${event.label}${why.substring(noted.length)}';
  }
  return why;
}

String conditionWords(WorkflowCondition c) => switch (c.type) {
  ConditionType.textContains => 'the text ${c.not ? 'does not have' : 'has'} "${c.value}"',
  ConditionType.factIs => '"${c.name}" is ${c.not ? 'not ' : ''}"${c.value}"',
  ConditionType.timeBetween =>
    'it is ${c.not ? 'not ' : ''}between ${clockTime(c.fromMinute)} and ${clockTime(c.toMinute)}',
  ConditionType.dayIs =>
    'it is ${c.not ? 'not ' : ''}${[for (final d in c.days.toList()..sort()) dayName(d)].join(', ')}',
};

/// "When…, and…, then…" for the list of workflows.
String workflowWords(Workflow w, List<WorkflowAction> actions) => [
  triggerWords(w.trigger),
  for (final c in w.conditions) 'and ${conditionWords(c)}',
  'then ${[for (final s in w.steps) actions.where((a) => a.id == s.actionId).firstOrNull?.label ?? 'something no app offers any more'].join(', then ')}',
].join(', ');

/// Whether a step takes a value from what was seen, so the workflow cannot
/// run on its own.
bool needsSomethingSeen(Workflow w) =>
    w.steps.any((s) => s.values.values.any((v) => v.from != ValueFrom.fixed));

/// One step as it would run.
typedef PreviewStep = ({String label, Map<String, String> values, String? problem, bool asks});

/// What a test found. Nothing was run.
class WorkflowPreview {
  const WorkflowPreview({this.stoppedBy, this.steps = const []});

  /// Why it would not start, or null when it would.
  final String? stoppedBy;
  final List<PreviewStep> steps;

  /// Why not even the first step would run, or null. The engine works out the
  /// values of every step before it starts any.
  String? get nothingRuns {
    for (final (i, s) in steps.indexed) {
      if (s.problem case final problem?) return 'Nothing would run, because of step ${i + 1}: $problem';
    }
    return null;
  }
}

/// Works out what [w] would do with [text] and [facts], by the same rules the
/// engine uses, without doing any of it.
WorkflowPreview previewWorkflow(
  Workflow w,
  List<WorkflowAction> actions, {
  required DateTime now,
  String text = '',
  Map<String, String> facts = const {},
}) {
  final trigger = w.trigger;
  Observation? seen;
  var parts = const <String, String>{};
  if (trigger is SeenTrigger) {
    seen = Observation(source: trigger.source, kind: trigger.kind, at: now, text: text, facts: facts);
    try {
      final match = trigger.match(seen);
      if (match == null) return const WorkflowPreview(stoppedBy: 'This text does not start it.');
      parts = match;
    } on LearnException catch (e) {
      return WorkflowPreview(stoppedBy: e.message);
    }
  }
  for (final c in w.conditions) {
    if (!c.holds(seen, now)) {
      return WorkflowPreview(stoppedBy: 'It would not run now, because it needs: ${conditionWords(c)}.');
    }
  }
  return WorkflowPreview(steps: [for (final s in w.steps) _previewStep(s, actions, seen, parts)]);
}

PreviewStep _previewStep(
  WorkflowStep step,
  List<WorkflowAction> actions,
  Observation? seen,
  Map<String, String> parts,
) {
  final action = actions.where((a) => a.id == step.actionId).firstOrNull;
  if (action == null) {
    return (label: 'A step', values: const {}, problem: 'No app offers this any more.', asks: false);
  }
  if (action.problem case final problem?) {
    return (label: action.label, values: const {}, problem: problem, asks: action.asksFirst);
  }
  final values = <String, String>{};
  String? problem;
  for (final p in action.params) {
    final from = step.values[p.id];
    final name = from?.name ?? '';
    // The raw value and what it was called.
    final (raw, called) = switch (from?.from) {
      null => (null, ''),
      ValueFrom.fixed => (name, ''),
      ValueFrom.text => (seen?.text, ''),
      ValueFrom.fact => (seen?.facts[name], name),
      ValueFrom.match => (parts[name], name),
    };
    final secret =
        seen != null &&
        switch (from?.from) {
          ValueFrom.text || ValueFrom.match => p.refusesText(seen, raw),
          ValueFrom.fact => p.refusesFact(seen, name),
          _ => false,
        };
    try {
      if (secret) throw LearnException('${p.label} looks like a password or key, so it was not used.');
      if (p.check(raw, from: called) case final value?) values[p.label] = value;
    } on LearnException catch (e) {
      problem ??= e.message;
    }
  }
  return (label: action.label, values: values, problem: problem, asks: action.asksFirst);
}
