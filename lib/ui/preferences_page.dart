import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../domain/ai.dart' show needsAiKey;
import '../domain/companion_book.dart';
import '../domain/preferences.dart';
import 'common.dart';

/// Settings card that opens the preferences page. Only shown while signed in
/// to the personal server (over Tailscale or at home), so what is changed
/// here reaches every device by sync.
class PreferencesCard extends ConsumerWidget {
  const PreferencesCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(syncProvider).phase == SyncPhase.signedOut) return const SizedBox.shrink();
    return SectionCard(
      title: 'My preferences',
      child: ListTile(
        key: const Key('open-preferences'),
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.tune),
        title: const Text('Update what you are looking for'),
        subtitle: const Text(
          'Udyoga asks, you answer, and your jobs, searches and the other devices follow the change.',
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () =>
            Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const PreferencesPage())),
      ),
    );
  }
}

/// Preferences: what Udyoga searches for and hides now, an interview that
/// asks one question at a time, and what each answer changed.
class PreferencesPage extends ConsumerStatefulWidget {
  const PreferencesPage({super.key});

  @override
  ConsumerState<PreferencesPage> createState() => _PreferencesPageState();
}

class _PreferencesPageState extends ConsumerState<PreferencesPage> {
  /// What the last answer changed, shown until the next one.
  List<String> changed = const [];

  /// A question picked to be asked again, ahead of the queue.
  String? again;

  @override
  Widget build(BuildContext context) {
    final answers = ref.watch(prefAnswersProvider).value ?? const <String, PrefAnswer>{};
    final profile = ref.watch(profileProvider).value;
    final aiOn = ref.watch(prefAiProvider).value ?? false;
    final next = again != null
        ? prefQuestions.where((q) => q.id == again).firstOrNull
        : nextPrefQuestion(answers, today());
    final t = profile?.targets;
    return PageScaffold(
      title: 'My preferences',
      children: [
        const Text(
          'Answer a question at a time. Each answer changes the searches and the scoring straight away and '
          'syncs to your other devices.',
        ),
        const SizedBox(height: 12),
        if (changed.isNotEmpty)
          SectionCard(
            key: const Key('prefs-changed'),
            title: 'Updated',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final c in changed) Text(c),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: ref.watch(refreshProvider).running ? null : _searchNow,
                  icon: const Icon(Icons.search),
                  label: Text(ref.watch(refreshProvider).running ? 'Searching…' : 'Search now with these'),
                ),
              ],
            ),
          ),
        SectionCard(
          title: next == null
              ? 'All answered'
              : 'Question ${answers.length + (again == null ? 1 : 0)} of ${prefQuestions.length}',
          child: next == null
              ? const Text('Every preference is up to date. Udyoga asks again after four months.')
              : _AskTile(
                  key: ValueKey('ask-${next.id}-${answers[next.id]?.on}'),
                  q: next,
                  onAnswer: (a) => _answer(next, a),
                ),
        ),
        if (t != null)
          SectionCard(
            title: 'Now',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Roles: ${t.roles.join(', ').ifEmpty('not set')}'),
                Text('Places: ${t.homeAreas.map((a) => a.line).join('; ').ifEmpty('anywhere')}'),
                Text('Work: ${t.workModes.join(', ').ifEmpty('any')}'),
                Text(
                  'Minimum pay: ${t.salaryMin == null ? 'none' : '${t.salaryCurrency} ${t.salaryMin}'.trim()}',
                ),
                Text('Never show: ${t.exclusions.join(', ').ifEmpty('nothing')}'),
                if (t.notes.isNotEmpty) Text(t.notes),
              ],
            ),
          ),
        if (answers.isNotEmpty)
          SectionCard(
            title: 'Your answers',
            child: Column(
              children: [
                for (final q in prefQuestions)
                  if (answers[q.id] case final a?)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(q.topic),
                      subtitle: Text('${a.answer.replaceAll('\n', '; ')} · ${niceDate(a.on)}'),
                      trailing: TextButton(
                        onPressed: () => setState(() => again = q.id),
                        child: const Text('Change'),
                      ),
                    ),
              ],
            ),
          ),
        SectionCard(
          title: 'AI follow-ups',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SwitchListTile(
                key: const Key('prefs-ai-switch'),
                contentPadding: EdgeInsets.zero,
                title: const Text('Let the AI ask follow-up questions'),
                subtitle: const Text(
                  'Off by default. When on, your answers and profile go to your AI provider, and its questions '
                  'appear on Today and on the Coach page.',
                ),
                value: aiOn,
                onChanged: (v) async {
                  await ref.mutate((s) => s.book.setPrefAi(v));
                },
              ),
              if (aiOn)
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: answers.isEmpty ? null : _followUps,
                    icon: const Icon(Icons.auto_awesome),
                    label: const Text('Ask me follow-ups now'),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _answer(PrefQuestion q, String a) async {
    final done = await ref.mutate((s) => s.book.answerPref(q, a, today: today()));
    if (!mounted) return;
    setState(() {
      changed = done.isEmpty ? const ['Saved. Nothing needed to change.'] : done;
      again = null;
    });
  }

  Future<void> _searchNow() async {
    try {
      final r = await ref.read(refreshProvider.notifier).run(force: true);
      if (mounted && r != null) {
        showMessage(context, 'Searched. ${r.added} new ${r.added == 1 ? 'job' : 'jobs'}.');
      }
    } on Object catch (e) {
      if (mounted) showMessage(context, describeError(e));
    }
  }

  Future<void> _followUps() async {
    final ai = await ref.read(advisorProvider.future);
    if (ai == null) {
      if (mounted) showMessage(context, needsAiKey);
      return;
    }
    try {
      final book = ref.read(sessionProvider).book;
      final answers = await book.prefAnswers();
      final drafts = await ai.preferenceFollowUps(
        await book.profile(),
        answers: [
          for (final q in prefQuestions)
            if (answers[q.id] case final a?) '${q.topic}: ${a.answer.replaceAll('\n', '; ')}',
        ],
      );
      final n = await ref.mutate((s) => s.book.addQuestions(drafts, today: today()));
      if (mounted) showMessage(context, n == 0 ? 'No follow-ups needed.' : '$n questions added to Today.');
    } on Object catch (e) {
      if (mounted) showMessage(context, describeError(e));
    }
  }
}

/// One interview question: choices as chips, or a text box, then Save.
class _AskTile extends StatefulWidget {
  const _AskTile({super.key, required this.q, required this.onAnswer});
  final PrefQuestion q;
  final Future<void> Function(String answer) onAnswer;

  @override
  State<_AskTile> createState() => _AskTileState();
}

class _AskTileState extends State<_AskTile> {
  final text = TextEditingController();
  var busy = false;

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  Future<void> _send(String a) async {
    if (a.trim().isEmpty || busy) return;
    setState(() => busy = true);
    await widget.onAnswer(a);
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final q = widget.q;
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(q.question, style: t.titleSmall),
        const SizedBox(height: 4),
        Text(q.why, style: t.bodySmall),
        const SizedBox(height: 10),
        if (q.choices.isNotEmpty)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in q.choices) ActionChip(label: Text(c), onPressed: busy ? null : () => _send(c)),
            ],
          ),
        if (q.choices.isEmpty || q.hint.isNotEmpty) ...[
          const SizedBox(height: 8),
          TextField(
            controller: text,
            minLines: 1,
            maxLines: 4,
            decoration: InputDecoration(
              labelText: q.choices.isEmpty ? 'Your answer' : 'Or type',
              helperText: q.hint,
            ),
          ),
          const SizedBox(height: 8),
          FilledButton(onPressed: busy ? null : () => _send(text.text), child: const Text('Save answer')),
        ],
      ],
    );
  }
}
