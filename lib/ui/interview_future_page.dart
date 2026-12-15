// Future and progress (profile interview plan, Release 3): the gap analysis
// for each target role with what to do about each gap, routes that lead to
// a role whose essentials are not shown yet, the learning gaps the person
// approves for Vidya, and progress views: strength by layer, evidence per
// target role and before-and-after wording. Counts only, never a score on
// the person. Works without an AI.
import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../domain/activity.dart' show activityTime;
import '../domain/interview_future.dart';
import '../domain/interview_help.dart';
import '../domain/profile_interview.dart';
import 'common.dart';
import 'help_me.dart';
import 'kit/kit.dart';
import 'profile_interview_page.dart';

void openInterviewFuture(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const InterviewFuturePage()));

/// Each target role mapped to the person's own evidence.
final targetGapsProvider = FutureProvider<List<TargetGap>>((ref) async {
  final targets = await ref.watch(interviewTargetsProvider.future);
  final own = await ref.watch(ownEvidenceProvider.future);
  return [for (final t in targets) analyseTarget(t, own)];
});

/// The learning gaps to offer for Vidya (with those approved earlier for
/// gaps no longer listed), and what was last sent.
final vidyaGapsProvider = FutureProvider<({List<VidyaGap> gaps, ({String updated, String plan})? sent})>((
  ref,
) async {
  ref.watch(revisionProvider);
  final gaps = await ref.watch(targetGapsProvider.future);
  final book = ref.watch(sessionProvider).book;
  final keys = {
    for (final g in gaps)
      for (final m in g.missing) vidyaGapKey(g.target.key, m.criterion.text),
  };
  final current = vidyaGaps(gaps, await book.vidyaGapStates(keys));
  return (
    gaps: [
      ...current,
      ...await book.orphanVidyaGaps({for (final g in current) g.key}),
    ],
    sent: await book.vidyaGapsSent(),
  );
});

class InterviewFuturePage extends ConsumerWidget {
  const InterviewFuturePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => PageScaffold(
    title: 'Future and progress',
    children: [
      SectionCard(
        title: 'Where you are heading',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'The Future questions ask where you would like to be in two years, what each target role asks '
              'for that you have not shown yet, routes you have not considered, and what to ask people in '
              'those roles. These answers are plans, not evidence. Your gaps are never sent to the AI; they '
              'are synced only like your other records.',
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                key: const ValueKey('future.answer'),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const ProfileInterviewPage(layer: InterviewLayer.future),
                  ),
                ),
                icon: const Icon(Icons.quiz_outlined),
                label: const Text('Answer the Future questions'),
              ),
            ),
          ],
        ),
      ),
      const _StrengthCard(),
      const _TargetGapsCard(),
      const _VidyaGapsCard(),
      const _BeforeAfterCard(),
    ],
  );
}

// ---- Progress ----

class _StrengthCard extends ConsumerWidget {
  const _StrengthCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final answers = ref.watch(interviewAnswersProvider).value;
    final lines = ref.watch(evidenceLinesProvider).value;
    final gaps = ref.watch(targetGapsProvider).value;
    if (answers == null || lines == null || gaps == null) return const SizedBox.shrink();
    final keys = {for (final g in gaps) g.target.key};
    final strength = strengthByLayer(answers.values, lines, targetKeys: keys);
    final orphans = orphanTargetAnswers(answers.values, keys);
    String n(int k, String one, String many) => '$k ${k == 1 ? one : many}';
    return SectionCard(
      key: const ValueKey('future.strength'),
      title: 'Profile strength by layer',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'What you have written down so far. These are counts of your records, never a score on you.',
          ),
          const SizedBox(height: 8),
          for (final l in InterviewLayer.values)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                '${l.label}: ${n(strength[l]!.answered, 'answer', 'answers')}'
                '${l == InterviewLayer.future ? '' : ', ${n(strength[l]!.lines, 'line', 'lines')} kept, '
                          '${strength[l]!.ready} ready for a CV or form'}',
                key: ValueKey('future.strength.${l.name}'),
              ),
            ),
          if (gaps.isNotEmpty) ...[
            const Subhead('Evidence for each target role'),
            for (final g in gaps)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  g.target.criteria.isEmpty
                      ? '${g.target.label}: no criteria yet.'
                      : '${g.target.label}: ${g.shown} of ${g.map.length} criteria have written evidence that '
                            'may fit (${n(g.evidence, 'piece', 'pieces')} of your evidence).',
                  key: ValueKey('future.count.${g.target.key}'),
                ),
              ),
          ],
          if (orphans.isNotEmpty) ...[
            const Subhead('Answers about roles no longer in your targets'),
            const Text(
              'Kept, but not counted: the role was renamed or removed. Add it back in My preferences or a search '
              'plan, under the same name, to count them again.',
            ),
            for (final a in orphans)
              Padding(
                key: ValueKey('future.orphan.${a.id}'),
                padding: const EdgeInsets.only(top: 4),
                child: Text('${a.subjectLabel}: ${a.answer}'),
              ),
          ],
        ],
      ),
    );
  }
}

class _BeforeAfterCard extends ConsumerStatefulWidget {
  const _BeforeAfterCard();

  @override
  ConsumerState<_BeforeAfterCard> createState() => _BeforeAfterCardState();
}

class _BeforeAfterCardState extends ConsumerState<_BeforeAfterCard> {
  var _all = false;

  @override
  Widget build(BuildContext context) {
    final answers = ref.watch(interviewAnswersProvider).value;
    final lines = ref.watch(evidenceLinesProvider).value;
    final library = ref.watch(interviewLibraryProvider).value;
    if (answers == null || lines == null || library == null) return const SizedBox.shrink();
    final pairs = beforeAfter(answers.values, lines);
    if (pairs.isEmpty) return const SizedBox.shrink();
    final shown = _all ? pairs : pairs.take(5).toList();
    final t = Theme.of(context).textTheme;
    return SectionCard(
      key: const ValueKey('future.beforeAfter'),
      title: 'Before and after',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('What you first said, and the line you kept from it.'),
          for (final p in shown)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(askedQuestion(library, p.questionId, p.subjectLabel), style: t.titleSmall),
                  const SizedBox(height: 4),
                  Text('Before: ${p.before}'),
                  Text('After: ${p.after}', style: const TextStyle(fontWeight: FontWeight.w600)),
                  if (!p.ready)
                    Text(
                      '${RedLine.unconfirmedSuggestion.rule}: confirm it in Your evidence first.',
                      style: t.bodySmall,
                    ),
                ],
              ),
            ),
          if (pairs.length > 5)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => setState(() => _all = !_all),
                child: Text(_all ? 'Show fewer' : 'Show all ${pairs.length}'),
              ),
            ),
        ],
      ),
    );
  }
}

// ---- Gap analysis ----

class _TargetGapsCard extends ConsumerWidget {
  const _TargetGapsCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gaps = ref.watch(targetGapsProvider).value;
    if (gaps == null || gaps.isEmpty) return const SizedBox.shrink();
    return SectionCard(
      key: const ValueKey('future.gaps'),
      title: 'Gaps for your target roles',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Each target role\'s criteria, with your own written evidence that may fit. Built-in roles use '
            'typical criteria; a role you saved uses the criteria of an advert you checked for it, if there '
            'is one. For each gap: dig for evidence you have not written down, build it at work, learn it in '
            'Vidya, or look at a route that leads there.',
          ),
          const SizedBox(height: 8),
          for (final g in gaps) _TargetTile(g, key: ValueKey('future.target.${g.target.key}')),
        ],
      ),
    );
  }
}

class _TargetTile extends ConsumerWidget {
  const _TargetTile(this.gap, {super.key});
  final TargetGap gap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = gap.target;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final unmet = unmetStatement(gap);
    final said = ref.watch(interviewAnswersProvider).value?[interviewAnswerId('future.gap', t.key)];
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: 12),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      title: Text(t.label),
      subtitle: Text(
        [
          t.origin.label,
          if (t.covers.isNotEmpty) 'covers ${t.covers.join(', ')}',
          if (t.criteria.isEmpty) 'no criteria yet' else '${gap.shown} of ${gap.map.length} criteria shown',
          if (gap.unmet.isNotEmpty) '${gap.unmet.length} essential not shown yet',
        ].join(' · '),
      ),
      children: [
        if (t.criteria.isEmpty)
          const Text(
            'Udyoga has no criteria for this role yet. Save a real advert for it, then check its criteria on '
            'the Interview page, and they appear here.',
          ),
        if (unmet != null) ...[
          StatusLabel(Status.serious, unmet),
          const SizedBox(height: 4),
          Text(
            '${RedLine.unmetEssential.rule}. ${RedLine.unmetEssential.detail}',
            key: ValueKey('future.rule.${t.key}'),
            style: theme.textTheme.bodySmall?.copyWith(color: muted),
          ),
          const SizedBox(height: 8),
          _Routes(gap),
        ],
        if (t.family != null && !t.fromAdvert) ...[
          const SizedBox(height: 4),
          Text(t.family!.about, style: theme.textTheme.bodySmall),
          Text('Evidence: ${t.family!.evidence.label}.', style: theme.textTheme.bodySmall),
        ],
        if (said != null && !said.deleted && said.answer.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text('What you said about your gaps here (never sent to the AI): ${said.answer}'),
        ],
        for (final m in gap.map) _CriterionRow(gap, m),
        if (t.family != null && !t.fromAdvert && t.family!.sources.isNotEmpty) ...[
          const Subhead('Where these criteria come from'),
          for (final s in t.family!.sources)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                style: TextButton.styleFrom(padding: EdgeInsets.zero),
                onPressed: () => openLink(context, s.url),
                child: Text(s.title),
              ),
            ),
        ],
      ],
    );
  }
}

/// Routes that lead to a role, and the rule behind them.
class _Routes extends StatelessWidget {
  const _Routes(this.gap);
  final TargetGap gap;

  @override
  Widget build(BuildContext context) => Column(
    key: ValueKey('future.routes.${gap.target.key}'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Routes that lead to ${gap.target.label}:', style: Theme.of(context).textTheme.titleSmall),
      for (final r in gap.routes) Text('• ${r.role}. ${r.why}'),
    ],
  );
}

class _CriterionRow extends ConsumerWidget {
  const _CriterionRow(this.gap, this.match);
  final TargetGap gap;
  final CriterionMatch match;

  Future<void> _dig(BuildContext context, WidgetRef ref) => openHelpMe(
    context,
    ref,
    HelpPoint(
      'help.advert.criterion',
      asks: match.criterion.text,
      detail: '${match.criterion.essential ? 'Essential' : 'Desirable'} criterion for ${gap.target.label}.',
      jobTitle: gap.target.label,
      style: guessEmployerStyle(title: gap.target.label),
    ),
  );

  Future<void> _build(BuildContext context, WidgetRef ref) async {
    final now = today();
    await ref.mutate(
      (s) => s.book.buildAtWork(gap.target, match.criterion, today: now, due: addDays(now, 30)),
    );
    if (context.mounted) {
      showMessage(context, 'Added to your to-dos, due in 30 days: ${buildTip(gap.target, match.criterion)}');
    }
  }

  Future<void> _learn(BuildContext context, WidgetRef ref) async {
    final key = vidyaGapKey(gap.target.key, match.criterion.text);
    final states = await ref.read(sessionProvider).book.vidyaGapStates([key]);
    if (states[key] != VidyaGapState.approved) {
      await ref.mutate(
        (s) => s.book.setVidyaGapState(
          key,
          VidyaGapState.suggested,
          target: gap.target.label,
          criterion: match.criterion.text,
          essential: match.criterion.essential,
        ),
      );
    }
    if (context.mounted) {
      showMessage(context, 'Added to your learning gaps. It goes to Vidya only once you approve it there.');
    }
  }

  Future<void> _route(BuildContext context) => showDialog<void>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text('Another route to ${gap.target.label}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Routes(gap),
            const SizedBox(height: 8),
            Text('${RedLine.unmetEssential.rule}. ${RedLine.unmetEssential.detail}'),
          ],
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.of(d).pop(), child: const Text('Close'))],
    ),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = match.criterion;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final shown = match.status == CriterionStatus.written;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              StatusPill(
                c.essential ? 'Essential' : 'Desirable',
                status: c.essential ? Status.warning : Status.info,
              ),
              Text(c.text, style: const TextStyle(fontWeight: FontWeight.w600)),
            ],
          ),
          for (final e in match.usable)
            Padding(
              padding: const EdgeInsets.only(left: 12, top: 2),
              child: Text('May fit (${e.tag.label}): ${e.text}'),
            ),
          if (!shown) ...[
            Padding(
              padding: const EdgeInsets.only(left: 12, top: 2),
              child: Text(
                match.status.label,
                style: theme.textTheme.bodySmall?.copyWith(color: c.essential ? Status.serious.color : muted),
              ),
            ),
            Wrap(
              spacing: 4,
              children: [
                TextButton(
                  key: ValueKey('future.dig.${gap.target.key}.${c.id}'),
                  onPressed: () => _dig(context, ref),
                  child: Text(GapAction.dig.label),
                ),
                TextButton(
                  key: ValueKey('future.build.${gap.target.key}.${c.id}'),
                  onPressed: () => _build(context, ref),
                  child: Text(GapAction.build.label),
                ),
                TextButton(
                  key: ValueKey('future.learn.${gap.target.key}.${c.id}'),
                  onPressed: () => _learn(context, ref),
                  child: Text(GapAction.learn.label),
                ),
                TextButton(
                  key: ValueKey('future.route.${gap.target.key}.${c.id}'),
                  onPressed: () => _route(context),
                  child: Text(GapAction.route.label),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

// ---- Learning gaps for Vidya ----

class _VidyaGapsCard extends ConsumerWidget {
  const _VidyaGapsCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(vidyaGapsProvider).value;
    if (data == null) return const SizedBox.shrink();
    final approved = data.gaps.where((g) => g.approved).length;
    final sent = data.sent;
    final changed = vidyaPlanChanged(data.gaps, sent?.plan);
    final stale = staleVidyaTopics(data.gaps, sent?.plan);
    Future<void> set(VidyaGap g, VidyaGapState state) => ref.mutate(
      (s) => s.book.setVidyaGapState(
        g.key,
        state,
        target: g.target,
        criterion: g.criterion,
        essential: g.essential,
      ),
    );
    return SectionCard(
      key: const ValueKey('future.vidya'),
      title: 'Learning gaps for Vidya',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Gaps a course could help with. Nothing goes to Vidya until you approve it, one at a time. Vidya '
            'gets only the role names and these criteria, never your answers. It arrives when Udyoga and Vidya '
            'sync with the same account; without sync, copy the list into Vidya.',
          ),
          if (sent != null) ...[
            const SizedBox(height: 4),
            Text('Last sent to Vidya: ${sent.updated}.', key: const ValueKey('future.vidya.sent')),
            if (changed)
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: StatusLabel(Status.warning, 'Changed since last sent: press Send to update Vidya.'),
              ),
            if (stale.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                'Still in Vidya, no longer approved here: '
                '${[for (final t in stale) '${t.topic} (${t.course})'].join('; ')}.',
                key: const ValueKey('future.vidya.stale'),
              ),
            ],
          ],
          const SizedBox(height: 8),
          if (data.gaps.isEmpty)
            const Text(
              'No learning gaps just now. Press "Suggest a Vidya course" on a gap above to add one.',
            ),
          for (final g in data.gaps)
            CheckboxListTile(
              key: ValueKey('future.vidya.${g.key}'),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: g.approved,
              onChanged: (v) => set(g, v ?? false ? VidyaGapState.approved : VidyaGapState.suggested),
              title: Text(g.criterion),
              subtitle: Text(
                [
                  g.target,
                  g.essential ? 'essential' : 'desirable',
                  g.approved ? 'approved' : 'not approved',
                  if (g.orphan)
                    'no longer listed as a gap: the role was renamed or removed, or you now have evidence',
                ].join(' · '),
              ),
              secondary: IconButton(
                tooltip: 'Not for me',
                onPressed: () => set(g, VidyaGapState.declined),
                icon: const Icon(Icons.close),
              ),
            ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                key: const ValueKey('future.vidya.send'),
                onPressed: !changed
                    ? null
                    : () async {
                        final n = await ref.mutate(
                          (s) => s.book.sendGapsToVidya(data.gaps, now: activityTime(DateTime.now())),
                        );
                        if (context.mounted) {
                          showMessage(
                            context,
                            n == 0
                                ? 'Taken back from Vidya: no gaps are approved.'
                                : 'Sent ${n == 1 ? '1 approved gap' : '$n approved gaps'} to Vidya.',
                          );
                        }
                      },
                icon: const Icon(Icons.school_outlined),
                label: Text(
                  approved == 0 && sent != null ? 'Take back from Vidya' : 'Send $approved approved to Vidya',
                ),
              ),
              OutlinedButton.icon(
                onPressed: approved == 0
                    ? null
                    : () => copyText(context, vidyaGapsText(data.gaps), what: 'Copied the approved gaps.'),
                icon: const Icon(Icons.copy_outlined),
                label: const Text('Copy the approved list'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
