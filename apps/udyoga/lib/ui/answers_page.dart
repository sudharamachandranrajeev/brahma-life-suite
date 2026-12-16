import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../db/database.dart';
import '../domain/interview_help.dart' show HelpPoint;
import '../domain/json.dart';
import '../domain/question_inventory.dart';
import 'common.dart';
import 'help_me.dart' show HelpMeButton;
import 'kit/kit.dart';

/// The question inventory's groups, re-read after every write.
final questionGroupsProvider = FutureProvider<List<QuestionGroup>>((ref) {
  ref.watch(revisionProvider);
  return ref.watch(sessionProvider).book.questionGroups();
});

/// The pairs of groups said not to be the same question.
final notSameQuestionsProvider = FutureProvider<Set<String>>((ref) {
  ref.watch(revisionProvider);
  return ref.watch(sessionProvider).book.notSameQuestions();
});

/// Groups whose words are alike ([maybeSameGroups]), worked out once per
/// change to the groups or the "not the same" answers, not on every redraw.
final maybeSameProvider = FutureProvider<List<SameQuestionHint>>((ref) async {
  final groups = await ref.watch(questionGroupsProvider.future);
  final dismissed = await ref.watch(notSameQuestionsProvider.future);
  return maybeSameGroups(groups, dismissed: dismissed);
});

/// How each answer wording has done, by answer id.
final wordingRecordsProvider = FutureProvider<Map<String, WordingRecord>>((ref) {
  ref.watch(revisionProvider);
  return ref.watch(sessionProvider).book.wordingRecords();
});

/// Answers (under Jobs): every question application forms asked, grouped
/// with similar ones, and the approved answers in short, medium and full.
class AnswersPage extends ConsumerWidget {
  const AnswersPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final groups = ref.watch(questionGroupsProvider);
    final records = ref.watch(wordingRecordsProvider).value ?? const <String, WordingRecord>{};
    final muted = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant);
    return PageScaffold(
      title: 'Answers',
      banner:
          'Every question an application form asked you, grouped with similar ones. Each group keeps one master '
          'answer in short, medium and full wordings. Fill from my answers picks the wording that fits the '
          'form\'s limit. Drafts stay Suggested until you approve them.',
      children: [
        ...switch (groups) {
          AsyncData(:final value) when value.isEmpty => [
            SectionCard(
              title: 'No form questions yet',
              child: Text(
                'Open an application form in Udyoga and press Fill from my answers. Each question it has no '
                'answer for lands here, with where it was asked and its word limit. Then press Draft an answer: '
                'Udyoga says what the question asks, why it matters and where to find your answer.',
                style: muted,
              ),
            ),
          ],
          AsyncData(:final value) => [
            if (value.length > 1) _SameQuestionsCard(value),
            for (final g in value) _GroupCard(g, records: records, all: value),
          ],
          AsyncError(:final error) => [
            SectionCard(title: 'Could not read your answers', child: Text('$error')),
          ],
          _ => [const SkeletonCards(count: 2)],
        },
      ],
    );
  }
}

/// "May be the same question": groups whose words are alike, and any the
/// AI suggested, for the person to group or keep apart. Nothing is grouped
/// without their say.
class _SameQuestionsCard extends ConsumerStatefulWidget {
  const _SameQuestionsCard(this.groups);
  final List<QuestionGroup> groups;

  @override
  ConsumerState<_SameQuestionsCard> createState() => _SameQuestionsCardState();
}

class _SameQuestionsCardState extends ConsumerState<_SameQuestionsCard> {
  /// The AI's suggestions, as pairs of group ids, until the page closes.
  var _ai = <(String, String)>[];
  var _asking = false;

  Future<void> _askAi() async {
    setState(() => _asking = true);
    try {
      final advisor = await requireAdvisor(ref);
      final p = await ref.read(profileProvider.future);
      final groups = widget.groups.take(60).toList();
      final pairs = await advisor.sameQuestions([for (final g in groups) g.first.question], profile: p);
      if (!mounted) return;
      setState(() => _ai = [for (final (a, b) in pairs) (groups[a].id, groups[b].id)]);
      showMessage(
        context,
        pairs.isEmpty ? 'The AI found no more questions that look the same.' : 'Check each suggestion below.',
      );
    } on Object catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _asking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dismissed = ref.watch(notSameQuestionsProvider).value ?? const <String>{};
    final byId = {for (final g in widget.groups) g.id: g};
    final hints = [...?ref.watch(maybeSameProvider).value];
    final seen = {for (final h in hints) h.key};
    for (final (a, b) in _ai) {
      final ga = byId[a], gb = byId[b];
      final key = sameQuestionKey(a, b);
      if (ga == null || gb == null || dismissed.contains(key) || !seen.add(key)) continue;
      hints.add(SameQuestionHint(ga, gb, byAi: true));
    }
    final hasAi = ref.watch(advisorProvider).value != null;
    if (hints.isEmpty && !hasAi) return const SizedBox.shrink();
    final muted = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant);
    return SectionCard(
      key: const ValueKey('inventory.same'),
      title: 'May be the same question',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            hints.isEmpty
                ? 'No questions look alike. The AI can look for ones worded differently; only the questions '
                      'are sent, with contact details taken out.'
                : 'Grouped questions share one master answer. Check each pair: nothing is grouped until you say.',
            style: muted,
          ),
          for (final h in hints)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('“${h.a.first.question}”'),
                  Text('“${h.b.first.question}”'),
                  Text(h.because, style: muted),
                  Wrap(
                    spacing: 8,
                    children: [
                      FilledButton.tonal(
                        key: ValueKey('inventory.same.yes.${h.key}'),
                        onPressed: () => ref.mutate((s) => s.book.mergeQuestionGroups(h.a.id, h.b.id)),
                        child: const Text('Same question – group them'),
                      ),
                      TextButton(
                        key: ValueKey('inventory.same.no.${h.key}'),
                        onPressed: () => ref.mutate((s) => s.book.notSameQuestion(h.a.id, h.b.id)),
                        child: const Text('Not the same'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          if (hasAi)
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.only(top: 8),
                child: OutlinedButton.icon(
                  key: const ValueKey('inventory.same.ai'),
                  onPressed: _asking ? null : _askAi,
                  icon: const Icon(Icons.auto_awesome),
                  label: const Text('Ask the AI which are the same'),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _GroupCard extends ConsumerWidget {
  const _GroupCard(this.g, {required this.records, required this.all});
  final QuestionGroup g;
  final Map<String, WordingRecord> records;
  final List<QuestionGroup> all;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final muted = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant);
    final limit = g.tightest;
    final hosts = {
      for (final q in g.questions)
        if (q.host.isNotEmpty) q.host,
    };
    return SectionCard(
      title: g.first.question.length > 140 ? '${g.first.question.substring(0, 139)}…' : g.first.question,
      trailing: StatusPill(
        g.answered ? 'Answered' : 'Needs an answer',
        status: g.answered ? Status.good : Status.warning,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            [
              g.questions.length == 1 ? 'Asked once' : 'Asked ${g.questions.length} times, in similar words',
              if (hosts.isNotEmpty) 'on ${hosts.join(', ')}',
              if (limit.words != null) 'limit ${limit.words} words',
              if (limit.chars != null) 'limit ${limit.chars} characters',
            ].join(' · '),
            style: muted,
          ),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('Where it was asked'),
            children: [
              for (final q in g.questions)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(q.question),
                  subtitle: Text(
                    [
                      if (q.employer.isNotEmpty) q.employer,
                      if (q.host.isNotEmpty) q.host,
                      'first seen ${q.firstSeen.length >= 10 ? niceDate(q.firstSeen.substring(0, 10)) : q.firstSeen}',
                      if (q.wordLimit != null) '${q.wordLimit} words',
                      if (q.charLimit != null) '${q.charLimit} characters',
                    ].join(' · '),
                  ),
                  trailing: PopupMenuButton<String>(
                    key: ValueKey('inventory.question.${q.id}'),
                    tooltip: 'Question',
                    onSelected: (v) =>
                        v == 'delete' ? _delete(context, ref, q) : _regroup(context, ref, q, v),
                    itemBuilder: (_) => [
                      if (g.questions.length > 1)
                        const PopupMenuItem(value: 'own', child: Text('Not the same question')),
                      if (all.length > 1) const PopupMenuItem(value: 'move', child: Text('Same as another…')),
                      const PopupMenuItem(value: 'delete', child: Text('Delete this question')),
                    ],
                  ),
                ),
            ],
          ),
          for (final length in answerLengths) ..._wordings(context, ref, length),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.tonalIcon(
              key: ValueKey('inventory.draft.${g.id}'),
              onPressed: () => openDraftAnswer(context, ref, g),
              icon: const Icon(Icons.edit_note),
              label: const Text('Draft an answer'),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _wordings(BuildContext context, WidgetRef ref, String length) {
    final list = wordingsInOrder(g, length, records);
    if (list.isEmpty) return const [];
    return [
      Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Text(
          '${length[0].toUpperCase()}${length.substring(1)}',
          style: Theme.of(context).textTheme.titleSmall,
        ),
      ),
      for (final a in list)
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(a.body, maxLines: 6, overflow: TextOverflow.ellipsis),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (a.master) const StatusPill('Master', status: Status.good),
                StatusPill(
                  a.status == 'approved' ? 'Approved' : 'Suggested',
                  status: a.status == 'approved' ? Status.info : Status.warning,
                ),
                Text('${RegExp(r'\S+').allMatches(a.body).length} words'),
                Text((records[a.id] ?? const WordingRecord()).summary),
              ],
            ),
          ),
          trailing: PopupMenuButton<String>(
            key: ValueKey('inventory.answer.${a.id}'),
            tooltip: 'Answer',
            onSelected: (v) => switch (v) {
              'approve' => ref.mutate((s) => s.book.approveFormAnswer(a.id)),
              'master' => ref.mutate((s) => s.book.makeMasterAnswer(a.id)),
              'edit' => openDraftAnswer(context, ref, g, editing: a),
              'copy' => copyText(context, a.body, what: 'Answer copied.'),
              'delete' => ref.mutate((s) => s.book.deleteFormAnswer(a.id)),
              _ => null,
            },
            itemBuilder: (_) => [
              if (a.status != 'approved') const PopupMenuItem(value: 'approve', child: Text('Approve')),
              if (!a.master) const PopupMenuItem(value: 'master', child: Text('Make it the master')),
              const PopupMenuItem(value: 'edit', child: Text('Edit')),
              const PopupMenuItem(value: 'copy', child: Text('Copy')),
              const PopupMenuItem(value: 'delete', child: Text('Delete this answer')),
            ],
          ),
        ),
    ];
  }

  Future<void> _delete(BuildContext context, WidgetRef ref, FormQuestion q) async {
    final last = g.questions.length == 1;
    final ok = await confirm(
      context,
      title: 'Delete this question?',
      message: last && g.answers.isNotEmpty
          ? 'It is the only question in this group, so its ${g.answers.length} saved '
                '${g.answers.length == 1 ? 'answer goes' : 'answers go'} too, on all your devices.'
          : 'It is deleted on all your devices.',
      action: 'Delete',
      destructive: true,
    );
    if (ok) await ref.mutate((s) => s.book.deleteFormQuestion(q.id));
  }

  Future<void> _regroup(BuildContext context, WidgetRef ref, FormQuestion q, String how) async {
    if (how == 'own') {
      await ref.mutate((s) => s.book.regroupQuestion(q.id, null));
      return;
    }
    final target = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('The same question as'),
        children: [
          for (final o in all.where((o) => o.id != g.id))
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, o.id),
              child: Text(o.first.question, maxLines: 2, overflow: TextOverflow.ellipsis),
            ),
        ],
      ),
    );
    if (target != null) await ref.mutate((s) => s.book.regroupQuestion(q.id, target));
  }
}

/// "Draft an answer": what the question asks, why it matters and where to
/// find the answer, then a draft to change. With an AI set up it can
/// suggest all three wordings. Whatever is kept stays Suggested until the
/// person approves it.
Future<void> openDraftAnswer(BuildContext context, WidgetRef ref, QuestionGroup g, {FormAnswer? editing}) =>
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DraftAnswerPage(group: g, editing: editing),
      ),
    );

class DraftAnswerPage extends ConsumerStatefulWidget {
  const DraftAnswerPage({super.key, required this.group, this.editing});
  final QuestionGroup group;
  final FormAnswer? editing;

  @override
  ConsumerState<DraftAnswerPage> createState() => _DraftAnswerPageState();
}

class _DraftAnswerPageState extends ConsumerState<DraftAnswerPage> {
  late final QuestionGuide _guide = guideFor(
    widget.group.first.question,
    employer: widget.group.first.employer,
  );
  late String _length = widget.editing?.length ?? 'full';
  late final _text = TextEditingController(text: widget.editing?.body ?? _guide.draft);
  var _origin = 'guide';
  var _busy = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _ai() async {
    setState(() => _busy = true);
    try {
      final advisor = await requireAdvisor(ref);
      final p = await ref.read(profileProvider.future);
      final limit = widget.group.tightest;
      // Tailored to the job it was last asked for and the employer's tone.
      final c = await ref.read(sessionProvider).book.answerContext(widget.group);
      final j = await advisor.formAnswer(
        p,
        question: widget.group.first.question,
        words: limit.words,
        chars: limit.chars,
        role: c.role,
        employer: c.employer,
        advert: c.advert,
        tone: c.tone,
      );
      final drafts = {for (final l in answerLengths) l: str(j[l]).trim()};
      // All three are kept as Suggested, so none is lost; this page shows
      // the one picked.
      await ref.mutate((s) async {
        for (final e in drafts.entries.where((e) => e.value.isNotEmpty && e.key != _length)) {
          await s.book.saveFormAnswer(groupId: widget.group.id, length: e.key, body: e.value, origin: 'ai');
        }
      });
      if (!mounted) return;
      setState(() {
        _text.text = drafts[_length] ?? _text.text;
        _origin = 'ai';
      });
      showMessage(
        context,
        'The AI drafted three wordings. Check this one; the others are kept as Suggested.',
      );
    } on Object catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save({required bool approve}) async {
    final body = _text.text.trim();
    if (body.isEmpty) return showMessage(context, 'Write the answer first.');
    await ref.mutate((s) async {
      final id = await s.book.saveFormAnswer(
        id: widget.editing?.id,
        groupId: widget.group.id,
        length: _length,
        body: body,
        origin: widget.editing?.origin ?? (_origin == 'ai' ? 'ai' : 'you'),
      );
      if (approve) await s.book.approveFormAnswer(id);
    });
    if (!mounted) return;
    showMessage(context, approve ? 'Approved. Fill from my answers can use it now.' : 'Kept as Suggested.');
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final hasAi = ref.watch(advisorProvider).value != null;
    final limit = widget.group.tightest;
    final words = RegExp(r'\S+').allMatches(_text.text).length;
    final over = !fitsLimit(_text.text, words: limit.words, chars: limit.chars);
    return PageScaffold(
      title: 'Draft an answer',
      children: [
        SectionCard(title: 'The question', child: SelectableText(widget.group.first.question)),
        SectionCard(
          title: 'Before you write',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('What it asks: ${_guide.asks}'),
              const SizedBox(height: 6),
              Text('Why it matters: ${_guide.why}'),
              const SizedBox(height: 6),
              Text('Where to find the answer: ${_guide.where}'),
              HelpMeButton(
                HelpPoint(
                  'help.form.answer',
                  asks: widget.group.first.question,
                  employer: widget.group.first.employer,
                ),
                onUse: (p) {
                  final now = _text.text.trim();
                  _text.text = now.isEmpty ? p.text : '$now\n\n${p.text}';
                  // An AI idea makes this an AI draft: kept as Suggested
                  // and marked as the AI's until approved.
                  setState(() {
                    if (p.source == 'ai') _origin = 'ai';
                  });
                },
              ),
            ],
          ),
        ),
        SectionCard(
          title: 'Your answer',
          trailing: const StatusPill('Suggested', status: Status.warning),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SegmentedButton<String>(
                segments: [
                  for (final l in answerLengths)
                    ButtonSegment(value: l, label: Text('${l[0].toUpperCase()}${l.substring(1)}')),
                ],
                selected: {_length},
                onSelectionChanged: (v) => setState(() => _length = v.first),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('draft.text'),
                controller: _text,
                minLines: 6,
                maxLines: 16,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  border: const OutlineInputBorder(),
                  helperText:
                      '$words words, ${_text.text.length} characters'
                      '${limit.words != null ? '. Limit ${limit.words} words' : ''}'
                      '${limit.chars != null ? '. Limit ${limit.chars} characters' : ''}'
                      '${over ? '. Too long for the form' : ''}',
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (hasAi)
                    OutlinedButton.icon(
                      onPressed: _busy ? null : _ai,
                      icon: const Icon(Icons.auto_awesome),
                      label: const Text('Ask the AI for drafts'),
                    ),
                  OutlinedButton(
                    onPressed: _busy ? null : () => _save(approve: false),
                    child: const Text('Keep as suggested'),
                  ),
                  FilledButton(
                    key: const ValueKey('draft.approve'),
                    onPressed: _busy ? null : () => _save(approve: true),
                    child: const Text('Approve'),
                  ),
                ],
              ),
              if (hasAi)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    'The AI gets the question, your profile, and the advert and the employer\'s values for the job '
                    'it was asked for, with contact details taken out of the advert.',
                    style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
