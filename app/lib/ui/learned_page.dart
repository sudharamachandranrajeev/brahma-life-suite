import 'dart:convert';

import 'package:brahma_core/brahma_core.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MaxLengthEnforcement;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'smart_cards.dart';

/// Saves [text] where the user chooses; false when they cancel. Tests
/// override it.
final textSaverProvider = Provider<Future<bool> Function(String name, String text)>(
  (ref) =>
      (name, text) async =>
          await FilePicker.saveFile(
            dialogTitle: 'Save what Brahma has learned',
            fileName: name,
            bytes: utf8.encode(text),
            mimeType: 'application/json',
          ) !=
          null,
);

/// Asks for one sentence and what sort of thing it is.
Future<({KnowledgeKind kind, String sentence})?> showSentenceDialog(
  BuildContext context, {
  required String title,
  required KnowledgeKind kind,
  required String action,
  String sentence = '',
  String about = '',
}) => showDialog(
  context: context,
  builder: (_) => _SentenceDialog(title: title, kind: kind, action: action, sentence: sentence, about: about),
);

class _SentenceDialog extends StatefulWidget {
  const _SentenceDialog({
    required this.title,
    required this.kind,
    required this.action,
    required this.sentence,
    required this.about,
  });
  final String title, action, sentence, about;
  final KnowledgeKind kind;

  @override
  State<_SentenceDialog> createState() => _SentenceDialogState();
}

class _SentenceDialogState extends State<_SentenceDialog> {
  late final _sentence = TextEditingController(text: widget.sentence);
  late var _kind = widget.kind;

  @override
  void dispose() {
    _sentence.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = _sentence.text.trim();
    return AlertDialog(
      title: Text(widget.title),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.about.isNotEmpty) ...[Text(widget.about), const SizedBox(height: 12)],
          TextField(
            controller: _sentence,
            autofocus: true,
            minLines: 1,
            maxLines: 5,
            maxLength: KnowledgeItem.maxSentence,
            // Too long text is shown as too long, never cut unseen.
            maxLengthEnforcement: MaxLengthEnforcement.none,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Sentence',
              hintText: 'I prefer morning appointments',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<KnowledgeKind>(
            initialValue: _kind,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Sort', border: OutlineInputBorder()),
            items: [for (final k in KnowledgeKind.values) DropdownMenuItem(value: k, child: Text(k.label))],
            onChanged: (k) => setState(() => _kind = k ?? _kind),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: text.isEmpty || text.length > KnowledgeItem.maxSentence
              ? null
              : () => Navigator.pop(context, (kind: _kind, sentence: text)),
          child: Text(widget.action),
        ),
      ],
    );
  }
}

/// Everything Brahma knows about the user, to see, change and delete.
class LearnedPage extends ConsumerStatefulWidget {
  const LearnedPage({super.key});

  @override
  ConsumerState<LearnedPage> createState() => _LearnedPageState();
}

class _LearnedPageState extends ConsumerState<LearnedPage> {
  final _search = TextEditingController();

  KnowledgeStore get _store => ref.read(knowledgeProvider.notifier);

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final said = await showSentenceDialog(
      context,
      title: 'Tell Brahma something',
      kind: KnowledgeKind.fact,
      action: 'Add',
    );
    if (said != null && mounted) await guarded(context, () => _store.remember(said.kind, said.sentence));
  }

  Future<void> _edit(KnowledgeItem item) async {
    final said = await showSentenceDialog(
      context,
      title: 'Change this',
      about: 'Your wording replaces the old one, and guesses can no longer change it.',
      kind: item.kind,
      sentence: item.sentence,
      action: 'Save',
    );
    if (said != null && mounted) {
      await guarded(context, () => _store.edit(item.id, said.sentence, kind: said.kind));
    }
  }

  Future<void> _delete(KnowledgeItem item) async {
    final ok = await confirm(
      context,
      title: 'Delete this?',
      message: '"${item.sentence}" goes for good, and the same signs will not bring it back.',
      action: 'Delete',
      destructive: true,
    );
    if (ok && mounted) await guarded(context, () => _store.delete(item.id));
  }

  Future<void> _deleteAll() async {
    final ok = await confirm(
      context,
      title: 'Delete everything Brahma has learned?',
      message:
          'This removes every item, also the ones you wrote, and the habits being counted. It cannot be '
          'undone. Your workflows stay, and so does which suggestions you answered, so those do not come back.',
      action: 'Delete all',
      destructive: true,
    );
    if (ok && mounted) await guarded(context, _store.deleteAll);
  }

  Future<void> _export() async {
    final ok = await confirm(
      context,
      title: 'Save a copy?',
      message: 'The file is plain text, not locked. Keep it somewhere private.',
      action: 'Choose where',
    );
    if (!ok || !mounted) return;
    await guarded(context, () async {
      final text = await _store.export();
      final saved = await ref.read(textSaverProvider)('brahma-learned-${today()}.json', text);
      if (saved && mounted) showMessage(context, 'Saved.');
    });
  }

  @override
  Widget build(BuildContext context) => PageScaffold(
    title: 'What Brahma has learned',
    children: [
      AsyncView(
        ref.watch(knowledgeProvider),
        onRetry: () => ref.invalidate(knowledgeProvider),
        builder: (state) => _content(context, state),
      ),
    ],
  );

  Widget _content(BuildContext context, KnowledgeState state) {
    final theme = Theme.of(context);
    final query = _search.text.trim();
    // Searching finds faded items too, so everything kept can be found.
    final items = query.isEmpty ? state.items : state.knowledge.search(query);
    final faded = state.faded, kept = state.knowledge.items;
    final habits = ref.watch(workflowHabitsProvider).value ?? const WorkflowHabits();
    final counting = habits.counting;
    final actions = {for (final a in ref.watch(workflowActionsProvider)) a.id: a.label};
    final anything = kept.isNotEmpty || state.damaged || counting.isNotEmpty || habits.damaged;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          margin: const EdgeInsets.only(bottom: 16),
          child: SwitchListTile(
            title: const Text('Learn from what I do'),
            subtitle: const Text(
              'Only your own taps and choices teach Brahma, never text on a screen. Off: nothing new is '
              'learned, and what is here stays.',
            ),
            value: state.learning,
            onChanged: (v) => guarded(context, () => _store.setLearning(v)),
          ),
        ),
        if (state.damaged)
          UnreadableCard(
            title: 'Some of what Brahma learned could not be read',
            about: state.notSetAside
                ? 'What is missing below you can add again.'
                : 'What is missing below you can add again. "Delete all" removes that copy too.',
            notSetAside: state.notSetAside,
          ),
        _OnlineCard(state),
        SectionCard(
          title: 'Learned (${state.items.length})',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: _add,
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Add'),
                  ),
                  OutlinedButton.icon(
                    onPressed: kept.isEmpty ? null : _export,
                    icon: const Icon(Icons.upload_file_outlined, size: 18),
                    label: const Text('Save a copy'),
                  ),
                  OutlinedButton.icon(
                    onPressed: anything ? _deleteAll : null,
                    icon: const Icon(Icons.delete_outline, size: 18),
                    label: const Text('Delete all'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Search',
                  prefixIcon: Icon(Icons.search),
                  border: OutlineInputBorder(),
                ),
              ),
              if (items.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Text(
                    query.isNotEmpty
                        ? 'Nothing matches "$query".'
                        : faded.isNotEmpty
                        ? 'Nothing in use now. What has faded is below.'
                        : 'Nothing yet. Brahma learns as you use it, or you can add something yourself.',
                    style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                  ),
                ),
              for (final item in items) _item(context, item),
            ],
          ),
        ),
        if (query.isEmpty && faded.isNotEmpty)
          Card(
            margin: const EdgeInsets.only(bottom: 16),
            clipBehavior: Clip.antiAlias,
            child: ExpansionTile(
              key: const ValueKey('learned.faded'),
              title: Text('Faded (${faded.length})'),
              subtitle: const Text(
                'Old or unsure guesses. Brahma no longer uses them, but keeps them in case it sees them again.',
              ),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              children: [for (final item in faded) _item(context, item)],
            ),
          ),
        if (query.isEmpty)
          Card(
            margin: const EdgeInsets.only(bottom: 16),
            clipBehavior: Clip.antiAlias,
            child: ExpansionTile(
              key: const ValueKey('learned.counting'),
              title: Text('Repeated actions (${counting.length})'),
              subtitle: const Text(
                'Brahma counts what you do again and again, to suggest workflows. The counts stay on this '
                'device, and "Delete all" deletes them too.',
              ),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (habits.damaged)
                  const Text('Some counts could not be read. "Delete all" deletes those too.'),
                if (counting.isEmpty) const Text('Nothing is counted now.'),
                for (final h in counting)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      '${actions[h.actionId] ?? 'Something no app offers any more'}: '
                      '${h.count == 1 ? 'once' : '${h.count} times'}. ${h.trigger.label}.',
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _item(BuildContext context, KnowledgeItem item) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final now = ref.read(learnClockProvider)();
    return Padding(
      key: ValueKey(item.id),
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Divider(height: 1),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.sentence, style: theme.textTheme.bodyLarge),
                    Text('${item.isFaded(now) ? 'Faded · ' : ''}${whereFrom(item, now)}', style: muted),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Change',
                icon: const Icon(Icons.edit_outlined, size: 20),
                onPressed: () => _edit(item),
              ),
              IconButton(
                tooltip: 'Delete',
                icon: const Icon(Icons.delete_outline, size: 20),
                onPressed: () => _delete(item),
              ),
            ],
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: const Text('May be sent to an online AI'),
            value: item.allowOnline,
            onChanged: (v) => guarded(context, () => _store.setOnline(item.id, v)),
          ),
        ],
      ),
    );
  }
}

/// Where [item] came from and how sure it is.
String whereFrom(KnowledgeItem item, DateTime now) {
  final last = niceDate(isoDate(item.lastSeen));
  if (item.stated) return '${item.kind.label} · In your own words, $last';
  final times = item.confirmed == 1 ? 'seen once' : 'seen ${item.confirmed} times';
  final sure = (item.confidenceAt(now) * 100).round();
  return '${item.kind.label} · From ${item.source}, $times, last on $last · $sure% sure';
}

/// Which AI is chosen, what it may be told, and the question whether a local
/// one keeps questions at home.
class _OnlineCard extends ConsumerWidget {
  const _OnlineCard(this.state);
  final KnowledgeState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final setup = ref.watch(helpAiProvider).value ?? const HelpAiSetup();
    final question = ref.watch(localAiQuestionProvider);
    final confirmed = state.confirmedAi;
    final store = ref.read(knowledgeProvider.notifier);
    final online = isOnlineAi(setup, confirmed: confirmed);
    return SectionCard(
      title: 'What an AI may be told',
      trailing: TextButton(onPressed: () => showAskAiSetup(context), child: const Text('Change AI')),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Learned items stay on this device unless you ask an AI and choose to add them. An online AI then '
            'gets only the items you switch on below. Every switch starts off.\n\n'
            'Your AI now: ${setup.via.label}. '
            '${online ? 'It counts as online, so it gets only the items you switched on.' : 'It does not count as online, so it can be given any item.'}',
          ),
          if (question != null) ...[
            const SizedBox(height: 16),
            Text(
              'Does this AI keep your questions on this computer or your home network?',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 4),
            _LocalAiLines(question),
            const SizedBox(height: 4),
            const Text(
              'Some servers pass questions on to an online service, and Brahma cannot see that. If you are not '
              'sure, leave it: it then counts as online.',
            ),
            const SizedBox(height: 8),
            FilledButton.tonal(
              onPressed: () => guarded(context, () => store.confirmLocalAi(question)),
              child: const Text('Yes, it keeps them'),
            ),
          ],
          if (confirmed != null) ...[
            const SizedBox(height: 16),
            const Text('You said that this AI keeps your questions on this computer or your home network:'),
            const SizedBox(height: 4),
            _LocalAiLines(confirmed),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () => guarded(context, store.forgetLocalAi),
              child: const Text('Take this back'),
            ),
          ],
        ],
      ),
    );
  }
}

class _LocalAiLines extends StatelessWidget {
  const _LocalAiLines(this.ai);
  final LocalAi ai;

  @override
  Widget build(BuildContext context) =>
      SelectableText('Address: ${ai.address}\nModel: ${ai.model.isEmpty ? 'none chosen' : ai.model}');
}
