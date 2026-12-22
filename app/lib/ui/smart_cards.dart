import 'dart:async';

import 'package:brahma_core/brahma_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/sight_watches.dart';
import '../app/suite_actions.dart';
import '../app/suite_events.dart';
import '../app/suite_notes.dart';
import '../app/workflow_help.dart';
import 'learned_page.dart';
import 'sight_page.dart';
import 'workflows_page.dart';

void openPage(BuildContext context, Widget page) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

/// "12 Dec, 14:05", or only the time when it was today.
String shortTime(BuildContext context, DateTime at) {
  final time = TimeOfDay.fromDateTime(at).format(context);
  return isoDate(at) == today() ? time : '${niceDate(isoDate(at))}, $time';
}

/// Shown on Home for as long as Brahma watches a window, with a way to stop.
class WatchingBar extends ConsumerWidget {
  const WatchingBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on = [
      for (final w in ref.watch(sightWatchesProvider))
        if (w.isOn) w,
    ];
    if (on.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      liveRegion: true,
      container: true,
      child: Material(
        color: scheme.tertiaryContainer,
        child: InkWell(
          onTap: () => openPage(context, const SightPage()),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
            child: Row(
              children: [
                Icon(Icons.visibility, size: 20, color: scheme.onTertiaryContainer),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Watching ${on.map((w) => w.window.title).join(', ')}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: scheme.onTertiaryContainer, fontWeight: FontWeight.w600),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: () => ref.read(sightWatchesProvider.notifier).stopAll(),
                  icon: const Icon(Icons.stop, size: 18),
                  label: const Text('Stop'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "One event" or "3 events".
String countEvents(int n) => n == 1 ? 'One event' : '$n events';

/// Asks first, then does [run], which cannot be undone.
Future<void> _sure(
  BuildContext context, {
  required String title,
  required String message,
  required String action,
  required Future<void> Function() run,
}) async {
  final ok = await confirm(context, title: title, message: message, action: action, destructive: true);
  if (ok && context.mounted) await guarded(context, run);
}

/// Says that saved data could not be read, what became of it, and what the
/// user can do.
class UnreadableCard extends StatelessWidget {
  const UnreadableCard({
    super.key,
    required this.title,
    required this.about,
    required this.notSetAside,
    this.forget,
  });
  final String title, about;

  /// The button that deletes it, what the question before that says, and the
  /// deleting itself. Without it there is no button.
  final ({String button, String message, Future<void> Function() run})? forget;

  /// Even the copy failed, so the data is lost with the next change.
  final bool notSetAside;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          leading: const Icon(Icons.warning_amber_rounded),
          title: Text(title),
          subtitle: Text(
            notSetAside
                ? 'Setting a copy aside failed too, so the next change overwrites what could not be read. To '
                      'keep it, make a backup under Settings now, before anything else. $about'
                : 'A copy was set aside on this device. $about',
          ),
        ),
        if (forget case (:final button, :final message, :final run))
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton(
                onPressed: () =>
                    _sure(context, title: '$button?', message: message, action: 'Delete', run: run),
                child: Text(button),
              ),
            ),
          ),
      ],
    ),
  );
}

/// One step that waits for the user's yes: what it does and exactly with what.
class ApprovalCard extends ConsumerStatefulWidget {
  ApprovalCard(this.ask, {this.place = 0}) : super(key: ValueKey(ask.id));
  final WaitingStep ask;

  /// Where it stands among the questions. One that goes away moves the rest.
  final int place;

  /// How long Yes stays off once the card is in its place, so the second tap
  /// of a double tap on another question cannot answer this one unread.
  static const pause = Duration(seconds: 1);

  @override
  ConsumerState<ApprovalCard> createState() => _ApprovalCardState();
}

class _ApprovalCardState extends ConsumerState<ApprovalCard> {
  var _answered = false, _settled = false, _onTop = true;
  Timer? _settling;

  @override
  void initState() {
    super.initState();
    _settle();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // A double tap that closes a page or a question over this one.
    final onTop = ModalRoute.isCurrentOf(context) ?? true;
    if (onTop && !_onTop) _settle();
    _onTop = onTop;
  }

  @override
  void didUpdateWidget(ApprovalCard old) {
    super.didUpdateWidget(old);
    if (old.place != widget.place) _settle();
  }

  @override
  void dispose() {
    _settling?.cancel();
    super.dispose();
  }

  void _settle() {
    _settling?.cancel();
    _settled = false;
    _settling = Timer(ApprovalCard.pause, () => setState(() => _settled = true));
  }

  Future<void> _answer(Future<void> Function(WorkflowEngine engine) answer) async {
    if (_answered) return;
    setState(() => _answered = true);
    // The card is gone before a long step ends, so its page tells the trouble.
    final messenger = ScaffoldMessenger.of(context);
    try {
      await answer(ref.read(workflowProvider.notifier));
    } catch (e) {
      if (messenger.mounted) messenger.showSnackBar(SnackBar(content: Text(describeError(e))));
      if (mounted) setState(() => _answered = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ask = widget.ask;
    final learned = ask.values[addLearnedLabel] == 'Yes' ? _learnedWith(ref, ask) : null;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: scheme.primary),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('${ask.action}?', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              '"${ask.workflowName}" is waiting. ${whyWords(ask.why)}, ${shortTime(context, ask.at)}.',
              style: muted,
            ),
            const SizedBox(height: 4),
            Text('It ${ask.effects.map((e) => e.label).join(', and ')}.', style: muted),
            if (ask.askedAgain case final reason?) ...[const SizedBox(height: 4), Text(reason)],
            if (ask.held > 0) ...[
              const SizedBox(height: 4),
              Text(
                ask.held == 1
                    ? 'One event has its turn after this and asks its own question. It is lost if Brahma closes.'
                    : '${ask.held} events have their turn after this, and each asks its own question. They are '
                          'lost if Brahma closes.',
              ),
            ],
            if (ask.skipped > 0) ...[
              const SizedBox(height: 4),
              Text('${countEvents(ask.skipped)} left out for good, because too many came while this waited.'),
            ],
            for (final (:label, :value) in ask.shown) ...[
              const SizedBox(height: 10),
              Text('$label (${value.length} characters)', style: theme.textTheme.labelMedium),
              const SizedBox(height: 4),
              Container(
                constraints: const BoxConstraints(maxHeight: 180),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: SingleChildScrollView(primary: false, child: SelectableText(value)),
              ),
            ],
            if (learned != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(learned.words)),
            const SizedBox(height: 12),
            OverflowBar(
              alignment: MainAxisAlignment.end,
              spacing: 8,
              overflowSpacing: 8,
              children: [
                OutlinedButton(
                  onPressed: _answered ? null : () => _answer((e) => e.decline(ask.id)),
                  child: const Text('No'),
                ),
                FilledButton(
                  onPressed: _answered || !_settled || (learned != null && learned.items == null)
                      ? null
                      : () => _answer((e) {
                          if (learned?.items case final items?) {
                            ref.read(learnedShownProvider).saidYes(ask, items);
                          }
                          return e.approve(ask.id);
                        }),
                  child: const Text('Yes'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The learned items that go to the AI together with [ask]'s question, and
/// what to say about them. Without items it is not known what would go, so
/// there is no yes.
({String words, List<KnowledgeItem>? items}) _learnedWith(WidgetRef ref, WaitingStep ask) {
  final chosen = ref.watch(helpAiProvider), learned = ref.watch(knowledgeProvider);
  if (chosen.hasError || learned.hasError) {
    return (
      words:
          '${chosen.hasError ? 'Which AI is chosen' : 'What Brahma has learned'} could not be loaded, so Yes '
          'stays off. Say No, or start Brahma again.',
      items: null,
    );
  }
  final ai = chosen.value, known = learned.value;
  if (ai == null || known == null) {
    return (words: 'Loading what Brahma has learned. Yes comes on after that.', items: null);
  }
  if (askAiLabel(ai) != ask.action) {
    return (
      words: 'The chosen AI has changed. Yes sends nothing: it asks again with the new one.',
      items: const [],
    );
  }
  final also = learnedFor(known, ai, ask.values[askQuestionLabel] ?? '', ref.read(learnClockProvider)());
  final kept = also.heldBack;
  return (
    words: [
      if (also.used.isEmpty)
        'Nothing Brahma has learned goes with it.'
      else ...[
        'Also sent, from what Brahma has learned (${also.used.length}):',
        for (final i in also.used) '• ${i.sentence}',
      ],
      if (kept > 0) '$kept more ${kept == 1 ? 'stays' : 'stay'} here, not switched on for an online AI.',
    ].join('\n'),
    items: also.used,
  );
}

/// Every step waiting for a yes; nothing when there is none.
class WaitingApprovals extends ConsumerWidget {
  const WaitingApprovals({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final waiting = ref.watch(workflowProvider).value?.waiting ?? const <WaitingStep>[];
    if (waiting.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
          child: Text('Waiting for your yes', style: Theme.of(context).textTheme.titleSmall),
        ),
        for (final (i, ask) in waiting.indexed) ApprovalCard(ask, place: i),
      ],
    );
  }
}

/// What workflows left on Home, until cleared.
class SuiteNotesCard extends ConsumerWidget {
  const SuiteNotesCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notes = ref.watch(suiteNotesProvider).value ?? const <SuiteNote>[];
    if (notes.isEmpty) return const SizedBox.shrink();
    final store = ref.read(suiteNotesProvider.notifier);
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: SectionCard(
        title: 'Notes',
        trailing: TextButton(
          onPressed: () => _sure(
            context,
            title: 'Clear all notes?',
            message: 'The notes and the answers from an AI go for good.',
            action: 'Clear all',
            run: store.clear,
          ),
          child: const Text('Clear all'),
        ),
        padding: const EdgeInsets.fromLTRB(16, 0, 8, 12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 320),
          child: SingleChildScrollView(
            primary: false,
            child: Column(
              children: [
                for (final n in notes)
                  Row(
                    key: ValueKey(n.id),
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${n.title} · ${shortTime(context, n.at)}',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                              SelectableText(n.text),
                            ],
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Clear this note',
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: () => _sure(
                          context,
                          title: 'Clear this note?',
                          message: 'It goes for good.',
                          action: 'Clear',
                          run: () => store.remove(n.id),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Settings card with the three switches and the way to each screen.
class SmartFeaturesCard extends ConsumerWidget {
  const SmartFeaturesCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sight = ref.watch(sightOnProvider).value ?? true;
    final workflows = ref.watch(workflowProvider).value;
    final learning = ref.watch(knowledgeProvider).value?.learning ?? true;
    final offers = ref.watch(suiteSuggestionsProvider).length;
    Widget feature({
      required IconData icon,
      required String title,
      required String about,
      required bool on,
      required Future<void> Function(bool on) change,
      required Widget page,
    }) => ListTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: Text(about),
      trailing: Semantics(
        label: title,
        child: Switch(value: on, onChanged: (v) => guarded(context, () => change(v))),
      ),
      onTap: () => openPage(context, page),
    );
    return SectionCard(
      title: 'Sight, workflows and learning',
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          feature(
            icon: Icons.visibility_outlined,
            title: 'Sight',
            about: 'Read text in a picture or window, and watch a window you pick',
            on: sight,
            change: ref.read(sightOnProvider.notifier).set,
            page: const SightPage(),
          ),
          feature(
            icon: Icons.account_tree_outlined,
            title: 'Workflows',
            about: offers == 0
                ? 'Things Brahma does by itself, set up by you'
                : 'Things Brahma does by itself. $offers suggested for you',
            on: !(workflows?.paused ?? false),
            change: (on) => ref.read(workflowProvider.notifier).setPaused(!on),
            page: const WorkflowsPage(),
          ),
          feature(
            icon: Icons.lightbulb_outline,
            title: 'What Brahma has learned',
            about: 'See, change and delete it. The switch pauses learning',
            on: learning,
            change: ref.read(knowledgeProvider.notifier).setLearning,
            page: const LearnedPage(),
          ),
        ],
      ),
    );
  }
}
