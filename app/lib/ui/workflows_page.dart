import 'package:brahma_core/brahma_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/suite_events.dart';
import '../app/workflow_help.dart';
import 'smart_cards.dart';
import 'workflow_editor_page.dart';

/// The user's workflows: what waits for a yes, what is offered, what is set
/// up, and what happened.
class WorkflowsPage extends ConsumerWidget {
  const WorkflowsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => PageScaffold(
    title: 'Workflows',
    children: [
      AsyncView(
        ref.watch(workflowProvider),
        onRetry: () => ref.invalidate(workflowProvider),
        builder: (state) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              margin: const EdgeInsets.only(bottom: 16),
              child: SwitchListTile(
                title: const Text('Pause all'),
                subtitle: const Text(
                  'Nothing starts while this is on, a running workflow stops before its next step, and '
                  'questions and events that wait are dropped.',
                ),
                value: state.paused,
                onChanged: (v) => guarded(context, () => ref.read(workflowProvider.notifier).setPaused(v)),
              ),
            ),
            if (state.damaged)
              UnreadableCard(
                title: state.logDamaged
                    ? 'Some of the workflow history could not be read'
                    : 'Some workflows could not be read',
                about: state.logDamaged
                    ? 'Workflows may be missing too. Please look through yours below, and set up again what is '
                          'not there.'
                    : 'They are not running. Please set them up again.',
                notSetAside: state.notSetAside,
                forget: (
                  // There may be no copy to speak of.
                  button: state.notSetAside ? 'Delete what could not be read' : 'Delete the set-aside copy',
                  message:
                      'What could not be read, and any copy of it, is then gone for good. Everything Brahma '
                      'could read stays.',
                  run: () => ref.read(workflowProvider.notifier).forgetDamaged(),
                ),
              ),
            if (ref.watch(workflowHabitsProvider).value case final habits? when habits.damaged)
              UnreadableCard(
                title: 'Some habits behind the suggestions could not be read',
                about:
                    'Counting goes on by itself. A suggestion may take longer to come, and one you turned down '
                    'may come back: just turn it down again.',
                notSetAside: habits.notSetAside,
                forget: (
                  button: 'Delete the counts',
                  message:
                      'All counts of repeated actions are deleted, and counting starts again. Answers to '
                      'suggestions that could be read stay. Any copy of counts or answers that could not be '
                      'read is deleted too.',
                  run: () => ref.read(workflowHabitsProvider.notifier).forget(),
                ),
              ),
            const WaitingApprovals(),
            const _Suggestions(),
            _Mine(state),
            _Log(state.log),
          ],
        ),
      ),
    ],
  );
}

class _Suggestions extends ConsumerWidget {
  const _Suggestions();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final offers = ref.watch(suiteSuggestionsProvider);
    if (offers.isEmpty) return const SizedBox.shrink();
    final actions = ref.watch(workflowActionsProvider);
    final habits = ref.read(workflowHabitsProvider.notifier);
    return SectionCard(
      title: 'Suggested for you',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final s in offers)
            Padding(
              key: ValueKey(s.id),
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(s.workflow.name, style: Theme.of(context).textTheme.titleSmall),
                  Text(workflowWords(s.workflow, actions)),
                  Text(s.why, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                  if (s.missing.isNotEmpty) Text('You fill in first: ${s.missing.join(', ')}.'),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.tonal(
                        onPressed: () => s.missing.isEmpty
                            ? guarded(context, () => habits.accept(s))
                            : openPage(context, WorkflowEditorPage(suggestion: s)),
                        child: const Text('Turn on'),
                      ),
                      TextButton(
                        onPressed: () => guarded(context, () => habits.decline(s)),
                        child: const Text('No thanks'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Mine extends ConsumerWidget {
  const _Mine(this.state);
  final WorkflowState state;

  Future<void> _delete(BuildContext context, WidgetRef ref, Workflow w) async {
    final ok = await confirm(
      context,
      title: 'Delete "${w.name}"?',
      message: 'It stops for good. To keep it for later, turn it off instead.',
      action: 'Delete',
      destructive: true,
    );
    if (ok && context.mounted) {
      await guarded(context, () => ref.read(workflowProvider.notifier).remove(w.id));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final actions = ref.watch(workflowActionsProvider);
    final engine = ref.read(workflowProvider.notifier);
    final theme = Theme.of(context);
    final muted = TextStyle(color: theme.colorScheme.onSurfaceVariant);
    final waiting = {for (final a in state.waiting) a.workflowId};
    return SectionCard(
      title: 'Your workflows',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: FilledButton.icon(
              onPressed: () => openPage(context, const WorkflowEditorPage()),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('New workflow'),
            ),
          ),
          if (state.workflows.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                'None yet. For example: when a window I watch shows "delivered", then show a note.',
                style: muted,
              ),
            ),
          for (final w in state.workflows)
            Padding(
              key: ValueKey(w.id),
              padding: const EdgeInsets.only(top: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Divider(height: 1),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(child: Text(w.name, style: theme.textTheme.titleSmall)),
                      Semantics(
                        label: w.name,
                        child: Switch(
                          value: w.enabled,
                          onChanged: (v) => guarded(context, () => engine.setEnabled(w.id, v)),
                        ),
                      ),
                    ],
                  ),
                  Text(workflowWords(w, actions), style: muted),
                  if (waiting.contains(w.id)) const Text('Waiting for your yes.'),
                  if (state.held[w.id] case final n?)
                    Text(
                      '${countEvents(n)} waiting for a turn. Closing Brahma, "Pause all", or changing this '
                      'workflow drops ${n == 1 ? 'it' : 'them'}. Window changes also go when you stop watching '
                      'that window or turn Sight off.',
                    ),
                  if (state.missed[w.id] case final n?)
                    Text(
                      '${countEvents(n)} left out, or lost when Brahma last closed. "What happened" says why. Nothing makes '
                      '${n == 1 ? 'it' : 'them'} up later.',
                    ),
                  Wrap(
                    spacing: 4,
                    children: [
                      TextButton(
                        onPressed: () => openPage(context, WorkflowEditorPage(workflow: w)),
                        child: const Text('Edit'),
                      ),
                      TextButton(onPressed: () => showWorkflowTest(context, w), child: const Text('Test')),
                      if (!needsSomethingSeen(w))
                        TextButton(
                          onPressed: w.enabled && !state.paused
                              ? () => guarded(context, () => engine.run(w.id))
                              : null,
                          child: const Text('Run now'),
                        ),
                      TextButton(onPressed: () => _delete(context, ref, w), child: const Text('Delete')),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Log extends ConsumerWidget {
  const _Log(this.log);
  final List<WorkflowLogEntry> log;

  static const _shown = 50;

  Future<void> _clear(BuildContext context, WidgetRef ref) async {
    final ok = await confirm(
      context,
      title: 'Clear what happened?',
      message:
          'The list is emptied for good, and so is any set-aside copy of history that could not be read. Your '
          'workflows stay.',
      action: 'Clear',
      destructive: true,
    );
    if (ok && context.mounted) await guarded(context, () => ref.read(workflowProvider.notifier).clearLog());
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return SectionCard(
      title: 'What happened',
      trailing: log.isEmpty
          ? null
          : TextButton(onPressed: () => _clear(context, ref), child: const Text('Clear')),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (log.isEmpty) Text('Nothing has run yet.', style: muted),
          for (final e in log.take(_shown))
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${e.name}: ${e.status.label}', style: theme.textTheme.titleSmall),
                  Text('${shortTime(context, e.at)} · ${whyWords(e.why)}', style: muted),
                  for (final line in e.lines) Text(line),
                ],
              ),
            ),
          if (log.length > _shown) Text('And ${log.length - _shown} older.', style: muted),
        ],
      ),
    );
  }
}
