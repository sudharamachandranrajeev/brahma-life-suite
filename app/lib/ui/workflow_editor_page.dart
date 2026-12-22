import 'package:brahma_core/brahma_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/workflow_help.dart';

const _border = OutlineInputBorder();

/// What can start a workflow, as the editor offers it. [event] is set for the
/// events the suite knows by name.
enum _When { manual, time, event, other }

typedef _WhenChoice = ({_When when, KnownEvent? event});

/// A row being edited; the key keeps its fields when rows move.
class _CondRow {
  _CondRow(this.value);
  final key = UniqueKey();
  WorkflowCondition value;
}

class _StepRow {
  _StepRow(this.actionId, this.values);
  final key = UniqueKey();
  String actionId;
  Map<String, StepValue> values;
}

/// Makes or changes a workflow: When… and… then….
class WorkflowEditorPage extends ConsumerStatefulWidget {
  const WorkflowEditorPage({super.key, this.workflow, this.suggestion, this.trigger, this.sample = ''});

  /// The one to change, or null for a new one.
  final Workflow? workflow;

  /// Saving turns this suggestion on.
  final WorkflowSuggestion? suggestion;

  /// What a new one starts with.
  final WorkflowTrigger? trigger;

  /// Text to test it with.
  final String sample;

  @override
  ConsumerState<WorkflowEditorPage> createState() => _WorkflowEditorPageState();
}

class _WorkflowEditorPageState extends ConsumerState<WorkflowEditorPage> {
  late final Workflow? _from = widget.workflow ?? widget.suggestion?.workflow;
  late final String _id = _from?.id ?? 'w${DateTime.now().microsecondsSinceEpoch}';
  late final _name = TextEditingController(text: _from?.name ?? '');
  late WorkflowTrigger _trigger = _from?.trigger ?? widget.trigger ?? knownEvents.first.trigger;

  /// Set by hand, so a half-typed name of an event is not taken for a known one.
  late var _other = _trigger is SeenTrigger && knownEventOf(_trigger as SeenTrigger) == null;
  late final _conditions = [for (final c in _from?.conditions ?? const <WorkflowCondition>[]) _CondRow(c)];
  late final _steps = [
    for (final s in _from?.steps ?? const <WorkflowStep>[]) _StepRow(s.actionId, {...s.values}),
  ];
  var _changed = false, _saving = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _edit(VoidCallback change) => setState(() {
    change();
    _changed = true;
  });

  Workflow get _draft => Workflow(
    id: _id,
    name: _name.text.trim(),
    trigger: _trigger,
    conditions: [for (final c in _conditions) c.value],
    steps: [for (final s in _steps) WorkflowStep(s.actionId, s.values)],
    enabled: _from == null || widget.suggestion != null || _from.enabled,
    maxPerHour: _from?.maxPerHour ?? 12,
  );

  List<WorkflowAction> get _actions => ref.read(workflowActionsProvider);
  WorkflowAction? _action(String id) => _actions.where((a) => a.id == id).firstOrNull;

  Future<void> _save(Workflow draft) async {
    setState(() => _saving = true);
    final ok = await guarded(context, () async {
      if (widget.suggestion case final offer?) {
        await ref.read(workflowHabitsProvider.notifier).accept(offer, edited: draft);
      } else {
        await ref.read(workflowProvider.notifier).save(draft);
      }
    });
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (ok) _changed = false;
    });
    if (ok) Navigator.of(context).pop();
  }

  Future<void> _leave() async {
    final ok = await confirm(
      context,
      title: 'Leave without saving?',
      message: 'Your changes to this workflow will be lost.',
      action: 'Leave',
      destructive: true,
    );
    if (!ok || !mounted) return;
    setState(() => _changed = false);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(workflowActionsProvider);
    final draft = _draft;
    final problem = draft.problem(_action);
    final scheme = Theme.of(context).colorScheme;
    return PopScope(
      canPop: !_changed,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && !_saving) _leave();
      },
      child: PageScaffold(
        title: _from == null ? 'New workflow' : 'Edit workflow',
        children: [
          TextField(
            key: const ValueKey('workflow.name'),
            controller: _name,
            onChanged: (_) => _edit(() {}),
            decoration: const InputDecoration(labelText: 'Name', border: _border),
          ),
          const SizedBox(height: 16),
          SectionCard(title: 'When', child: _when(context)),
          SectionCard(title: 'And', child: _and(context)),
          SectionCard(title: 'Then', child: _then(context)),
          if (problem != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline, size: 20, color: scheme.primary),
                  const SizedBox(width: 8),
                  Expanded(child: Text(problem, key: const ValueKey('workflow.problem'))),
                ],
              ),
            ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton(
                onPressed: problem != null || _saving ? null : () => _save(draft),
                child: Text(widget.suggestion == null ? 'Save' : 'Turn on'),
              ),
              OutlinedButton(
                onPressed: problem != null
                    ? null
                    : () => showWorkflowTest(context, draft, sample: widget.sample),
                child: const Text('Test'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // When.

  _WhenChoice get _choice => switch (_trigger) {
    ManualTrigger() => (when: _When.manual, event: null),
    TimeTrigger() => (when: _When.time, event: null),
    final SeenTrigger t =>
      _other ? (when: _When.other, event: null) : (when: _When.event, event: knownEventOf(t)),
  };

  void _pickWhen(_WhenChoice choice) => _edit(() {
    final before = _trigger;
    final seen = before is SeenTrigger ? before : const SeenTrigger();
    _other = choice.when == _When.other;
    _trigger = switch (choice.when) {
      _When.manual => const ManualTrigger(),
      _When.time => const TimeTrigger(minute: 9 * 60),
      _When.event => SeenTrigger(
        source: choice.event!.source,
        kind: choice.event!.kind,
        contains: seen.contains,
        pattern: seen.pattern,
      ),
      _When.other => SeenTrigger(contains: seen.contains, pattern: seen.pattern),
    };
  });

  void _editSeen({String? source, String? kind, String? contains, String? pattern}) => _edit(() {
    final t = _trigger as SeenTrigger;
    _trigger = SeenTrigger(
      source: source ?? t.source,
      kind: kind ?? t.kind,
      contains: contains ?? t.contains,
      pattern: pattern ?? t.pattern,
    );
  });

  Widget _when(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _Pick<_WhenChoice>(
        key: const ValueKey('workflow.when'),
        label: 'What starts it',
        value: _choice,
        choices: {
          for (final e in knownEvents) (when: _When.event, event: e): e.label,
          (when: _When.time, event: null): 'it is a time of day',
          (when: _When.manual, event: null): 'I press Run',
          (when: _When.other, event: null): 'something else happens in an app',
        },
        onChanged: _pickWhen,
      ),
      ...switch (_trigger) {
        ManualTrigger() => const [],
        TimeTrigger(:final minute, :final days) => [
          const SizedBox(height: 12),
          _TimeButton(
            label: 'Time',
            minute: minute,
            onChanged: (m) => _edit(() => _trigger = TimeTrigger(minute: m, days: days)),
          ),
          const SizedBox(height: 8),
          _Days(
            days: days,
            onChanged: (d) => _edit(() => _trigger = TimeTrigger(minute: minute, days: d)),
          ),
          Text(
            days.isEmpty ? 'Every day, while Brahma is open.' : 'On these days, while Brahma is open.',
            style: _muted(context),
          ),
        ],
        final SeenTrigger t => [
          if (_other) ...[
            const SizedBox(height: 12),
            _Field(
              label: 'From which app',
              value: t.source,
              onChanged: (v) => _editSeen(source: v.trim()),
            ),
            const SizedBox(height: 12),
            _Field(
              label: 'What happens, by its exact name',
              value: t.kind,
              onChanged: (v) => _editSeen(kind: v.trim()),
            ),
          ],
          const SizedBox(height: 12),
          _Field(
            key: const ValueKey('workflow.contains'),
            label: 'Only with these words (optional)',
            value: t.contains,
            onChanged: (v) => _editSeen(contains: v.trim()),
          ),
          const SizedBox(height: 12),
          _pattern(context, t.pattern),
        ],
      },
    ],
  );

  Widget _pattern(BuildContext context, String pattern) {
    String? error, fine;
    if (pattern.isNotEmpty) {
      try {
        final names = SafePattern(pattern).names;
        fine = names.isEmpty ? 'This pattern works.' : 'This pattern works. Its parts: ${names.join(', ')}.';
      } on LearnException catch (e) {
        error = e.message;
      }
    }
    return _Field(
      key: const ValueKey('workflow.pattern'),
      label: 'Only matching this pattern (optional)',
      value: pattern,
      helper:
          fine ??
          r'For picking out a part, such as total £(?<amount>\d+\.\d\d). A step can then use "amount".',
      error: error,
      onChanged: (v) => _editSeen(pattern: v),
    );
  }

  // And.

  Widget _and(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (_conditions.isEmpty) Text('No extra conditions.', style: _muted(context)),
      for (final c in _conditions) _condition(context, c),
      const SizedBox(height: 4),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          onPressed: _conditions.length >= Workflow.maxConditions
              ? null
              : () => _edit(() => _conditions.add(_CondRow(_newCondition(ConditionType.timeBetween)))),
          icon: const Icon(Icons.add, size: 18),
          label: const Text('Add a condition'),
        ),
      ),
    ],
  );

  static WorkflowCondition _newCondition(ConditionType type, {bool not = false}) => switch (type) {
    ConditionType.textContains => WorkflowCondition.textContains('', not: not),
    ConditionType.factIs => WorkflowCondition.factIs('', '', not: not),
    ConditionType.timeBetween => WorkflowCondition.timeBetween(9 * 60, 17 * 60, not: not),
    ConditionType.dayIs => WorkflowCondition.dayIs(const {1, 2, 3, 4, 5}, not: not),
  };

  Widget _condition(BuildContext context, _CondRow row) {
    final c = row.value;
    void set(WorkflowCondition value) => _edit(() => row.value = value);
    return Padding(
      key: row.key,
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: _Pick<ConditionType>(
                  label: 'Condition',
                  value: c.type,
                  choices: const {
                    ConditionType.timeBetween: 'the time is between',
                    ConditionType.dayIs: 'the day is',
                    ConditionType.textContains: 'the text has',
                    ConditionType.factIs: 'a detail is',
                  },
                  onChanged: (t) => set(_newCondition(t, not: c.not)),
                ),
              ),
              IconButton(
                tooltip: 'Remove this condition',
                icon: const Icon(Icons.close),
                onPressed: () => _edit(() => _conditions.remove(row)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          switch (c.type) {
            ConditionType.textContains => _Field(
              key: const ValueKey('text'),
              label: 'Words',
              value: c.value,
              onChanged: (v) => set(WorkflowCondition.textContains(v.trim(), not: row.value.not)),
            ),
            ConditionType.factIs => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _factName(
                  c.name,
                  (v) => set(WorkflowCondition.factIs(v, row.value.value, not: row.value.not)),
                ),
                const SizedBox(height: 8),
                _Field(
                  key: const ValueKey('fact value'),
                  label: 'Is exactly',
                  value: c.value,
                  onChanged: (v) =>
                      set(WorkflowCondition.factIs(row.value.name, v.trim(), not: row.value.not)),
                ),
              ],
            ),
            ConditionType.timeBetween => Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _TimeButton(
                  label: 'From',
                  minute: c.fromMinute,
                  onChanged: (m) => set(WorkflowCondition.timeBetween(m, c.toMinute, not: c.not)),
                ),
                _TimeButton(
                  label: 'To',
                  minute: c.toMinute,
                  onChanged: (m) => set(WorkflowCondition.timeBetween(c.fromMinute, m, not: c.not)),
                ),
              ],
            ),
            ConditionType.dayIs => _Days(
              days: c.days,
              onChanged: (d) => set(WorkflowCondition.dayIs(d, not: c.not)),
            ),
          },
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            dense: true,
            title: const Text('Must not be so'),
            value: c.not,
            onChanged: (v) => set(switch (c.type) {
              ConditionType.textContains => WorkflowCondition.textContains(c.value, not: v!),
              ConditionType.factIs => WorkflowCondition.factIs(c.name, c.value, not: v!),
              ConditionType.timeBetween => WorkflowCondition.timeBetween(c.fromMinute, c.toMinute, not: v!),
              ConditionType.dayIs => WorkflowCondition.dayIs(c.days, not: v!),
            }),
          ),
        ],
      ),
    );
  }

  /// The details the chosen event carries, or null when they are not known.
  Map<String, String>? get _details {
    final t = _trigger;
    if (t is! SeenTrigger || _other) return null;
    final details = knownEventOf(t)?.details;
    return details == null || details.isEmpty ? null : details;
  }

  Widget _factName(String name, ValueChanged<String> onChanged) {
    final known = _details;
    if (known != null && (name.isEmpty || known.containsKey(name))) {
      return _Pick<String>(
        label: 'Detail',
        value: name.isEmpty ? null : name,
        choices: known,
        onChanged: onChanged,
      );
    }
    return _Field(
      key: const ValueKey('fact name'),
      label: 'Name of the detail',
      value: name,
      onChanged: (v) => onChanged(v.trim()),
    );
  }

  // Then.

  Widget _then(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, s) in _steps.indexed) _step(context, i, s),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          onPressed: _steps.length >= Workflow.maxSteps || _actions.isEmpty
              ? null
              : () => _edit(() => _steps.add(_newStep(_actions.first))),
          icon: const Icon(Icons.add, size: 18),
          label: const Text('Add a step'),
        ),
      ),
    ],
  );

  /// Something seen usually has a text to pass on.
  Map<String, StepValue> _firstValues(WorkflowAction action) => {
    for (final p in action.params)
      if (p.required)
        p.id: p.id == 'text' && _trigger is SeenTrigger
            ? const StepValue.text()
            : StepValue.fixed(p.type == ParamType.choice ? (p.choices.firstOrNull ?? '') : ''),
  };

  _StepRow _newStep(WorkflowAction action) => _StepRow(action.id, _firstValues(action));

  Widget _step(BuildContext context, int i, _StepRow row) {
    final action = _action(row.actionId);
    return Padding(
      key: row.key,
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: _Pick<String>(
                  key: ValueKey('workflow.step.$i'),
                  label: 'Step ${i + 1}',
                  value: action == null ? null : row.actionId,
                  choices: {for (final a in _actions) a.id: a.label},
                  onChanged: (id) => _edit(() {
                    if (id == row.actionId) return;
                    row.actionId = id;
                    row.values = _firstValues(_action(id)!);
                  }),
                ),
              ),
              if (i > 0)
                IconButton(
                  tooltip: 'Move up',
                  icon: const Icon(Icons.arrow_upward),
                  onPressed: () => _edit(() => _steps.insert(i - 1, _steps.removeAt(i))),
                ),
              IconButton(
                tooltip: 'Remove this step',
                icon: const Icon(Icons.close),
                onPressed: () => _edit(() => _steps.removeAt(i)),
              ),
            ],
          ),
          if (action == null)
            Text('No app offers this step any more. Pick another.', style: _muted(context))
          else ...[
            const SizedBox(height: 4),
            Text(
              [
                if (action.about.isNotEmpty) action.about,
                action.asksFirst
                    ? 'Asks for your yes every time, because it '
                          '${action.effects.map((e) => e.label).join(', and ')}.'
                    : 'Runs without asking.',
              ].join(' '),
              style: _muted(context),
            ),
            for (final p in action.params)
              Padding(
                key: ValueKey('${action.id} ${p.id}'),
                padding: const EdgeInsets.only(top: 12),
                child: _param(context, row, p),
              ),
          ],
        ],
      ),
    );
  }

  Widget _param(BuildContext context, _StepRow row, ActionParam p) {
    // One that must be filled in and is not yet: ready to type.
    final value = row.values[p.id] ?? (p.required ? const StepValue.fixed('') : null);
    final trigger = _trigger;
    final sources = <StepValue?, String>{const StepValue.fixed(''): 'what I type here'};
    if (!p.required) sources[null] = 'nothing';
    if (trigger is SeenTrigger) {
      sources[const StepValue.text()] = 'the whole text';
      for (final MapEntry(:key, value: words) in (_details ?? const <String, String>{}).entries) {
        sources[StepValue.fact(key)] = words;
      }
      try {
        if (trigger.pattern.isNotEmpty) {
          for (final n in SafePattern(trigger.pattern).names) {
            sources[StepValue.match(n)] = '"$n" from the pattern';
          }
        }
      } on LearnException {
        // Shown at the pattern itself.
      }
    }
    // Text typed in shares one choice; the rest are looked up by name.
    final fixed = value?.from == ValueFrom.fixed;
    final chosen = fixed ? const StepValue.fixed('') : value;
    // Kept visible even when what it names is gone, so nothing changes unseen.
    if (chosen != null) {
      sources.putIfAbsent(chosen, () => '"${chosen.name.isEmpty ? 'the text' : chosen.name}"');
    }
    void set(StepValue? v) => _edit(() => v == null ? row.values.remove(p.id) : row.values[p.id] = v);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Pick<StepValue?>(
          label: '${p.label} is',
          value: chosen,
          choices: sources,
          onChanged: (v) {
            if (v != chosen) set(v);
          },
        ),
        if (fixed) ...[
          const SizedBox(height: 8),
          if (p.type == ParamType.choice)
            _Pick<String>(
              label: p.label,
              value: p.choices.contains(value!.name) ? value.name : null,
              choices: {for (final c in p.choices) c: c},
              onChanged: (v) => set(StepValue.fixed(v)),
            )
          else
            _Field(
              key: ValueKey('workflow.value.${p.id}'),
              label: p.label,
              value: value!.name,
              helper: switch (p.type) {
                ParamType.number => 'A number',
                ParamType.date => 'A date like 2026-01-31',
                _ => null,
              },
              onChanged: (v) => set(StepValue.fixed(v)),
            ),
        ],
      ],
    );
  }
}

TextStyle? _muted(BuildContext context) {
  final theme = Theme.of(context);
  return theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
}

/// A drop-down that wraps long choices instead of overflowing.
class _Pick<T> extends StatelessWidget {
  const _Pick({
    super.key,
    required this.label,
    required this.value,
    required this.choices,
    required this.onChanged,
  });
  final String label;
  final T? value;
  final Map<T, String> choices;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => InputDecorator(
    decoration: InputDecoration(labelText: label, border: _border),
    child: DropdownButtonHideUnderline(
      child: DropdownButton<T>(
        isExpanded: true,
        isDense: true,
        itemHeight: null,
        value: value,
        hint: const Text('Choose'),
        selectedItemBuilder: (_) => [
          for (final words in choices.values)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(words, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
        ],
        items: [
          for (final MapEntry(:key, value: words) in choices.entries)
            DropdownMenuItem(value: key, child: Text(words)),
        ],
        onChanged: (v) => onChanged(v as T),
      ),
    ),
  );
}

class _Field extends StatefulWidget {
  const _Field({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.helper,
    this.error,
  });
  final String label, value;
  final String? helper, error;
  final ValueChanged<String> onChanged;

  @override
  State<_Field> createState() => _FieldState();
}

class _FieldState extends State<_Field> {
  late final _text = TextEditingController(text: widget.value);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: _text,
    minLines: 1,
    maxLines: 4,
    onChanged: widget.onChanged,
    decoration: InputDecoration(
      labelText: widget.label,
      helperText: widget.helper,
      helperMaxLines: 4,
      errorText: widget.error,
      errorMaxLines: 4,
      border: _border,
    ),
  );
}

class _TimeButton extends StatelessWidget {
  const _TimeButton({required this.label, required this.minute, required this.onChanged});
  final String label;
  final int minute;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: () async {
      final picked = await showTimePicker(
        context: context,
        initialTime: TimeOfDay(hour: minute ~/ 60, minute: minute % 60),
      );
      if (picked != null && context.mounted) onChanged(picked.hour * 60 + picked.minute);
    },
    icon: const Icon(Icons.schedule, size: 18),
    label: Text('$label ${clockTime(minute)}'),
  );
}

class _Days extends StatelessWidget {
  const _Days({required this.days, required this.onChanged});
  final Set<int> days;
  final ValueChanged<Set<int>> onChanged;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 6,
    runSpacing: 6,
    children: [
      for (var d = 1; d <= 7; d++)
        FilterChip(
          label: Text(dayName(d)),
          selected: days.contains(d),
          onSelected: (on) => onChanged(on ? {...days, d} : ({...days}..remove(d))),
        ),
    ],
  );
}

/// Shows what [workflow] would do with a text the user types. Runs nothing.
Future<void> showWorkflowTest(BuildContext context, Workflow workflow, {String sample = ''}) =>
    showDialog<void>(context: context, builder: (_) => _TestDialog(workflow, sample));

class _TestDialog extends ConsumerStatefulWidget {
  const _TestDialog(this.workflow, this.sample);
  final Workflow workflow;
  final String sample;

  @override
  ConsumerState<_TestDialog> createState() => _TestDialogState();
}

class _TestDialogState extends ConsumerState<_TestDialog> {
  late var _text = widget.sample;
  final _facts = <String, String>{};

  @override
  Widget build(BuildContext context) {
    final w = widget.workflow, trigger = w.trigger;
    final details = trigger is SeenTrigger
        ? {
            ...?knownEventOf(trigger)?.details,
            // Details of other apps' events, as far as this workflow uses them.
            for (final s in w.steps)
              for (final v in s.values.values)
                if (v.from == ValueFrom.fact) v.name: v.name,
            for (final c in w.conditions)
              if (c.type == ConditionType.factIs) c.name: c.name,
            ...?knownEventOf(trigger)?.details,
          }
        : const <String, String>{};
    final preview = previewWorkflow(
      w,
      ref.watch(workflowActionsProvider),
      now: ref.read(learnClockProvider)(),
      text: _text,
      facts: _facts,
    );
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: const Text('Test this workflow'),
      scrollable: true,
      content: SizedBox(
        width: 480,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('This only shows what would happen. Nothing is done.'),
            if (trigger is SeenTrigger) ...[
              const SizedBox(height: 12),
              _Field(
                key: const ValueKey('test.text'),
                label: 'Text to try',
                value: _text,
                onChanged: (v) => setState(() => _text = v),
              ),
              for (final MapEntry(:key, value: words) in details.entries) ...[
                const SizedBox(height: 8),
                _Field(
                  key: ValueKey('test.$key'),
                  label: 'Try with: $words',
                  value: '',
                  onChanged: (v) => setState(() => _facts[key] = v),
                ),
              ],
            ],
            const SizedBox(height: 16),
            if (preview.stoppedBy case final why?)
              Text(why, style: TextStyle(color: scheme.error))
            else ...[
              if (preview.nothingRuns case final why?)
                Text(why, style: TextStyle(color: scheme.error))
              else
                const Text('It would start, and then:'),
              for (final (i, s) in preview.steps.indexed) ...[
                const SizedBox(height: 8),
                Text(
                  '${i + 1}. ${s.label}${s.asks ? ', after your yes' : ''}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                for (final MapEntry(:key, :value) in s.values.entries) SelectableText('$key: $value'),
              ],
            ],
          ],
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))],
    );
  }
}
