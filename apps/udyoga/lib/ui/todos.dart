import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/modules.dart';
import '../app/navigation.dart';
import '../app/providers.dart';
import '../db/database.dart';
import '../domain/json.dart';
import '../domain/todos.dart';
import 'common.dart';

/// The to-dos among the Growth rows, in [compareTodos] order.
List<GrowthItem> todosIn(List<GrowthItem> growth) =>
    growth.where((g) => g.kind == todoKind).toList()..sort(compareTodos);

/// Open, and due on or before [day].
bool isDue(GrowthItem t, String day) => !todoClosed(t) && t.target != null && t.target!.compareTo(day) <= 0;

/// One to-do: a tick box, its title, and when it is due.
class TodoTile extends ConsumerWidget {
  const TodoTile(this.t, {super.key});
  final GrowthItem t;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = today();
    final done = todoClosed(t);
    final overdue = !done && t.target != null && t.target!.compareTo(now) < 0;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final due = t.target;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Checkbox(
        value: done,
        semanticLabel: done ? 'Mark "${t.title}" not done' : 'Mark "${t.title}" done',
        onChanged: (v) => ref.mutate((s) => s.book.setTodoDone(t, v ?? false, today: now)),
      ),
      title: Text(
        t.title,
        style: done ? TextStyle(decoration: TextDecoration.lineThrough, color: muted) : null,
      ),
      subtitle: due == null && t.why.isEmpty
          ? null
          : Text(
              [
                if (due != null)
                  done
                      ? '${todoStatuses[t.status]}: was due ${niceDate(due)}'
                      : overdue
                      ? 'Overdue: was due ${niceDate(due)} (${relativeDay(due, now)})'
                      : 'Due ${niceDate(due)} (${relativeDay(due, now)})',
                if (t.why.isNotEmpty) t.why,
              ].join('\n'),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: overdue ? TextStyle(color: Status.serious.color) : null,
            ),
      onTap: () => editTodo(context, ref, t),
    );
  }
}

/// Adds a to-do (no [t]) or edits one.
Future<void> editTodo(BuildContext context, WidgetRef ref, [GrowthItem? t]) {
  final title = TextEditingController(text: t?.title ?? '');
  final notes = TextEditingController(text: t?.why ?? '');
  final due = TextEditingController(text: t?.target ?? '');
  var status = t?.status ?? 'planned';
  final now = today();
  final pointers = todoPointers('${t?.title ?? ''}\n${t?.why ?? ''}');
  final places = [
    for (final p in pointers.places)
      ?allPages.where((g) => g.label.toLowerCase() == p.toLowerCase()).firstOrNull,
  ];
  return showFormDialog(
    context,
    title: t == null ? 'Add a to-do' : 'To-do',
    fields: (setState) => [
      if (t != null) ...[
        SegmentedButton<String>(
          key: const Key('todo-status'),
          segments: [for (final s in todoStatuses.entries) ButtonSegment(value: s.key, label: Text(s.value))],
          selected: {todoStatuses.containsKey(status) ? status : 'planned'},
          onSelectionChanged: (v) => setState(() => status = v.single),
        ),
        const SizedBox(height: 12),
      ],
      if (places.isNotEmpty || pointers.links.isNotEmpty) ...[
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final p in places)
              FilledButton.tonalIcon(
                onPressed: () {
                  Navigator.of(context, rootNavigator: true).pop(false);
                  goToPage(ref, p.id);
                },
                icon: Icon(p.icon, size: 18),
                label: Text('Go to ${p.label}'),
              ),
            for (final l in pointers.links)
              OutlinedButton.icon(
                onPressed: () => openLink(context, l),
                icon: const Icon(Icons.open_in_new, size: 18),
                label: Text('Open ${Uri.tryParse(l)?.host ?? l}'),
              ),
          ],
        ),
        const SizedBox(height: 12),
      ],
      Field(title, 'What to do', autofocus: t == null),
      Field(due, 'Due', hint: '2026-12-01', helper: 'yyyy-mm-dd; empty for no date'),
      Wrap(
        spacing: 8,
        children: [
          for (final (label, days) in [('Today', 0), ('Tomorrow', 1), ('Next week', 7)])
            ActionChip(label: Text(label), onPressed: () => setState(() => due.text = addDays(now, days))),
          ActionChip(label: const Text('No date'), onPressed: () => setState(due.clear)),
        ],
      ),
      const SizedBox(height: 8),
      Field(notes, 'Notes', lines: 3),
      if (t != null)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
            onPressed: () async {
              await ref.mutate((s) => s.book.remove(s.db.careerGrowth, t.id));
              if (context.mounted) Navigator.of(context, rootNavigator: true).pop(false);
            },
            icon: const Icon(Icons.delete_outline),
            label: const Text('Delete'),
          ),
        ),
    ],
    onSave: () async {
      if (title.text.trim().isEmpty) return 'Say what to do.';
      final d = due.text.trim();
      if (d.isNotEmpty && !isDay(d)) {
        return 'Write the due date as yyyy-mm-dd.';
      }
      await ref.mutate(
        (s) => s.book.saveTodo(
          id: t?.id,
          title: title.text,
          notes: notes.text,
          due: d.isEmpty ? null : d,
          status: t == null ? null : status,
          today: now,
        ),
      );
      return null;
    },
  );
}

/// Every open to-do on its own page: Today's "See all" opens it, so the
/// count on the button is the count on the page.
class OpenTodosPage extends ConsumerWidget {
  const OpenTodosPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final open = todosIn(ref.watch(growthProvider).value ?? const <GrowthItem>[])
        .where((t) => !todoClosed(t));
    return PageScaffold(title: 'To-do (${open.length})', children: [TodoCard(open.toList())]);
  }
}

/// The to-do list as a card: open ones first (due and overdue at the top),
/// [limit] at most, and an Add button. With [showDone], the done ones follow.
class TodoCard extends ConsumerWidget {
  const TodoCard(this.todos, {super.key, this.limit, this.showDone = false, this.onMore});
  final List<GrowthItem> todos;
  final int? limit;
  final bool showDone;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shown = todos.where((t) => showDone || !todoClosed(t)).toList();
    final cut = limit == null ? shown : shown.take(limit!).toList();
    return SectionCard(
      title: 'To-do',
      hint: 'todos',
      trailing: TextButton(onPressed: () => editTodo(context, ref), child: const Text('Add to-do')),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (shown.isEmpty) const Text('Nothing to do. Add anything you need to remember, with a date.'),
          for (final t in cut) TodoTile(t, key: ValueKey(t.id)),
          if (cut.length < shown.length && onMore != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: onMore,
                icon: const Icon(Icons.arrow_forward, size: 18),
                label: Text('See all ${shown.length}'),
              ),
            ),
        ],
      ),
    );
  }
}
