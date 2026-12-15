/// "Didn't apply" and "Not for me" with optional reasons (plan B2): the one
/// tap that marks a job, the reason sheet, the job page's "Why you didn't
/// apply" card and Today's "What happened with these?" card.
library;

import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../db/database.dart';
import '../domain/skip_reasons.dart';
import 'common.dart';
import 'job_page.dart';
import 'kit/kit.dart';

/// What the reason sheet gave back.
typedef SkipChoice = ({List<String> reasons, String note, String? laterOn});

/// Why reasons are asked for, in plain words.
const skipReasonsHelp =
    'Why ask? Coming later: Udyoga will learn your patterns from your reasons, on this device, to '
    'improve its suggestions. It does not do this yet. Nothing here judges you: every reason is fine. '
    "Your reasons stay with your jobs, and you can change or delete any of them on the job's page.";

/// Marks [jobs] "Didn't apply" or "Not for me" in one tap, then offers the
/// optional reason sheet once for all of them. Skipping the sheet keeps
/// the marking.
Future<void> markJobsAndAsk(BuildContext context, WidgetRef ref, List<Job> jobs, SkipKind kind) async {
  if (jobs.isEmpty) return;
  final marked = await ref.mutate((s) => s.book.markJobs(jobs, kind));
  if (!context.mounted) return;
  final choice = await showSkipSheet(
    context,
    kind: kind,
    count: jobs.length,
    closing: jobs.length == 1 ? jobs.single.closing : null,
  );
  if (choice == null) return;
  final on = today();
  await ref.mutate((s) async {
    for (final m in marked.values) {
      await s.book.editSkip(
        m.id,
        reasons: choice.reasons,
        note: choice.note,
        laterOn: choice.laterOn,
        stepId: m.stepId,
        today: on,
      );
    }
  });
  if (context.mounted && choice.reasons.contains(applyLaterCode)) {
    showMessage(
      context,
      jobs.length == 1
          ? 'Added a to-do to apply. The job stays on your saved list.'
          : 'Added a to-do for each job. They stay on your saved list.',
    );
  }
}

/// The reason sheet: reasons in groups, a note and why it helps. Returns
/// null when skipped. [reasons] limits the chips (for "Gave up on the
/// form"); [count] says how many jobs it is for.
Future<SkipChoice?> showSkipSheet(
  BuildContext context, {
  required SkipKind kind,
  int count = 1,
  List<String> initial = const [],
  String note = '',
  String? closing,
  String? laterOn,
  bool edit = false,
}) {
  final picked = {...initial};
  final noteBox = TextEditingController(text: note);
  final now = today();
  var later = laterOn ?? laterDefault(closing: closing, today: now);
  return showModalBottomSheet<SkipChoice>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) {
        final t = Theme.of(context).textTheme;
        final muted = Theme.of(context).colorScheme.onSurfaceVariant;
        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.9),
          child: Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
            // Every row built at once (not lazily), so the help at the end
            // is there for screen readers too.
            child: SingleChildScrollView(
              key: const Key('skip-sheet'),
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(switch (kind) {
                    SkipKind.notForMe => 'Why is it not for you?',
                    SkipKind.gaveUp => 'Why did you give up on the form?',
                    SkipKind.didntApply => "Why didn't you apply?",
                  }, style: t.titleLarge),
                  const SizedBox(height: 4),
                  Text(
                    [
                      if (!edit)
                        count == 1
                            ? 'Marked ${kind.label}. Reasons are optional.'
                            : 'Marked $count jobs ${kind.label}. The reasons you pick go on all of them.',
                      'Pick any that fit, or press Skip.',
                    ].join(' '),
                    style: t.bodyMedium?.copyWith(color: muted),
                  ),
                  for (final g in kind == SkipKind.gaveUp ? const [SkipGroup.cantApply] : SkipGroup.values)
                    if (skipReasons.where((r) => r.group == g).toList() case final rs when rs.isNotEmpty) ...[
                      Subhead(g.label),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final r in rs)
                            FilterChip(
                              key: ValueKey('reason-${r.code}'),
                              label: Text(r.label),
                              selected: picked.contains(r.code),
                              onSelected: (on) =>
                                  setState(() => on ? picked.add(r.code) : picked.remove(r.code)),
                            ),
                        ],
                      ),
                    ],
                  if (picked.contains(applyLaterCode)) ...[
                    const SizedBox(height: 16),
                    if (count == 1)
                      DateField(
                        key: const Key('skip-later-date'),
                        value: later,
                        label: 'Remind me to apply on',
                        onChanged: (v) => setState(() => later = v),
                      )
                    else
                      Text(
                        'Each job gets a to-do to apply, two days before it closes (or tomorrow).',
                        style: t.bodyMedium,
                      ),
                  ],
                  const SizedBox(height: 16),
                  TextField(
                    key: const Key('skip-note'),
                    controller: noteBox,
                    minLines: 1,
                    maxLines: 4,
                    decoration: InputDecoration(
                      labelText: picked.contains(otherReasonCode)
                          ? 'What else? (optional)'
                          : 'Note (optional)',
                      helperText: 'Kept with the job. Never added to the Journal.',
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.info_outline, size: 18, color: muted),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(skipReasonsHelp, style: t.bodySmall?.copyWith(color: muted)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      TextButton(
                        key: const Key('skip-sheet-skip'),
                        onPressed: () => Navigator.pop(context),
                        child: Text(edit ? 'Cancel' : 'Skip'),
                      ),
                      FilledButton(
                        key: const Key('skip-sheet-save'),
                        onPressed: () => Navigator.pop(context, (
                          reasons: [
                            for (final r in skipReasons)
                              if (picked.contains(r.code)) r.code,
                            // Codes from a newer version, kept as they were.
                            for (final c in picked)
                              if (!skipReasons.any((r) => r.code == c)) c,
                          ],
                          note: noteBox.text.trim(),
                          laterOn: picked.contains(applyLaterCode) && count == 1 ? later : null,
                        )),
                        child: const Text('Save reasons'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}

/// The reasons of "Gave up on the form" (the "Can't apply" group) as chips,
/// for the "Log what happened" form.
class GaveUpChips extends StatelessWidget {
  const GaveUpChips({super.key, required this.picked, required this.onChanged});
  final Set<String> picked;
  final ValueChanged<Set<String>> onChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Subhead(SkipGroup.cantApply.label),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final r in gaveUpReasons)
            FilterChip(
              key: ValueKey('reason-${r.code}'),
              label: Text(r.label),
              selected: picked.contains(r.code),
              onSelected: (on) => onChanged(on ? {...picked, r.code} : ({...picked}..remove(r.code))),
            ),
        ],
      ),
      const SizedBox(height: 12),
    ],
  );
}

/// "Why you didn't apply" on the job page: each marking of the job with its
/// reasons and note, with Edit and Remove.
class SkipReasonsCard extends ConsumerWidget {
  const SkipReasonsCard(this.job, {super.key});
  final Job job;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rows = (ref.watch(skipsProvider).value ?? const <SkipRow>[])
        .where((s) => s.jobId == job.id)
        .toList();
    if (rows.isEmpty) return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return SectionCard(
      key: const Key('job-skip-reasons'),
      title: "Why you didn't apply",
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final r in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${SkipKind.of(r.kind).label}, ${niceDate(r.created.substring(0, 10))}',
                    style: t.titleSmall,
                  ),
                  const SizedBox(height: 6),
                  if (reasonCodes(r).isEmpty)
                    Text('No reasons given.', style: t.bodyMedium?.copyWith(color: muted))
                  else
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [for (final c in reasonCodes(r)) StatusPill(reasonLabel(c))],
                    ),
                  if (r.laterOn != null) ...[
                    const SizedBox(height: 6),
                    Text('To-do to apply on ${niceDate(r.laterOn!)}.'),
                  ],
                  if (r.note.isNotEmpty) ...[const SizedBox(height: 6), SelectableText(r.note)],
                  Wrap(
                    spacing: 8,
                    children: [
                      TextButton.icon(
                        key: ValueKey('skip-edit-${r.id}'),
                        onPressed: () => _edit(context, ref, r),
                        icon: const Icon(Icons.edit_outlined),
                        label: const Text('Edit'),
                      ),
                      TextButton.icon(
                        key: ValueKey('skip-remove-${r.id}'),
                        onPressed: () => _remove(context, ref, r),
                        icon: const Icon(Icons.delete_outline),
                        label: const Text('Remove'),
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

  Future<void> _edit(BuildContext context, WidgetRef ref, SkipRow r) async {
    final choice = await showSkipSheet(
      context,
      kind: SkipKind.of(r.kind),
      initial: reasonCodes(r),
      note: r.note,
      closing: job.closing,
      laterOn: r.laterOn,
      edit: true,
    );
    if (choice == null) return;
    await ref.mutate(
      (s) => s.book.editSkip(
        r.id,
        reasons: choice.reasons,
        note: choice.note,
        laterOn: choice.laterOn,
        today: today(),
      ),
    );
  }

  Future<void> _remove(BuildContext context, WidgetRef ref, SkipRow r) async {
    if (!await confirm(
      context,
      title: 'Remove these reasons?',
      message: 'They are deleted from every device. The job stays where it is.',
      action: 'Remove',
      destructive: true,
    )) {
      return;
    }
    await ref.mutate((s) => s.book.removeSkip(r.id));
  }
}

/// One job on Today's "What happened with these?" card, with quick marks.
/// Once marked it says so, so the "See all" page stays truthful.
class TriageTile extends ConsumerWidget {
  const TriageTile(this.job, {super.key});
  final Job job;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final j = job;
    final now = today();
    final marked = (ref.watch(skipsProvider).value ?? const <SkipRow>[])
        .where((s) => s.jobId == j.id && s.kind != SkipKind.gaveUp.code)
        .firstOrNull;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Padding(
      key: ValueKey('triage-${j.id}'),
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event_busy_outlined),
            title: Text(j.title),
            subtitle: Text(
              [
                if (j.company.isNotEmpty) j.company,
                'Closed ${niceDate(j.closing!)} (${relativeDay(j.closing!, now)})',
                if (j.status == 'saved') 'You saved it',
              ].join(' · '),
            ),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => JobPage(j.id))),
          ),
          if (marked != null)
            Text('Marked: ${SkipKind.of(marked.kind).label}.', style: TextStyle(color: muted))
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  key: ValueKey('triage-didnt-${j.id}'),
                  onPressed: () => markJobsAndAsk(context, ref, [j], SkipKind.didntApply),
                  child: const Text("Didn't apply"),
                ),
                OutlinedButton(
                  key: ValueKey('triage-not-${j.id}'),
                  onPressed: () => markJobsAndAsk(context, ref, [j], SkipKind.notForMe),
                  child: const Text('Not for me'),
                ),
                TextButton(
                  key: ValueKey('triage-applied-${j.id}'),
                  onPressed: () => ref.mutate((s) => s.book.applyFor(j, today: now, sent: true)),
                  child: const Text('I applied'),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

/// "Mark all: Didn't look at it" for [jobs] on Today.
Future<void> markAllNotLooked(BuildContext context, WidgetRef ref, List<Job> jobs) async {
  await ref.mutate((s) => s.book.markJobs(jobs, SkipKind.didntApply, reasons: const [notLookedCode]));
  if (context.mounted) {
    showMessage(
      context,
      jobs.length == 1
          ? 'Marked 1 job: Didn\'t look at it.'
          : 'Marked ${jobs.length} jobs: Didn\'t look at it.',
    );
  }
}
