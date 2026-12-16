import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../db/database.dart';
import '../domain/employer_notes.dart';
import '../domain/learn_browsing.dart';
import 'company_profile_page.dart';

/// Whether Udyoga learns from the employer pages opened in its browser, on
/// this device. On unless the person turns it off.
final learnBrowsingProvider = FutureProvider<bool>((ref) async {
  ref.watch(revisionProvider);
  return learnBrowsingOn(await ref.watch(sessionProvider).db.localSetting(learnBrowsingKey));
});

/// Turns learning from employer pages on or off, on this device. Off
/// stops it at once: a page being read is left part way, and nothing from
/// it is kept.
Future<void> setLearnBrowsing(WidgetRef ref, bool on) async {
  await ref.read(sessionProvider).db.setLocalSetting(learnBrowsingKey, on ? 'on' : 'off');
  ref.invalidate(learnBrowsingProvider);
}

/// The notes about an employer kept from one page.
final pageNotesProvider = FutureProvider.family<List<EmployerNote>, ({String employer, String url})>((
  ref,
  at,
) {
  ref.watch(revisionProvider);
  return ref.watch(sessionProvider).book.employerNotesFrom(employer: at.employer, url: at.url);
});

/// The bar under the browser's tools while Udyoga learns from a page:
/// what it is doing, how far it has got, and when it is done, what it
/// learned and what is still missing. Tap it to see the items.
class LearnStatusBar extends StatelessWidget {
  const LearnStatusBar(this.progress, {super.key, this.onTap});
  final LearnProgress progress;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final p = progress;
    final done = p.stage == LearnStage.done;
    return Material(
      key: const ValueKey('learn.status'),
      color: p.busy ? scheme.secondaryContainer : scheme.surfaceContainerHigh,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  if (p.busy)
                    const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  else
                    Icon(
                      done ? Icons.check_circle_outline : Icons.info_outline,
                      size: 22,
                      color: done ? scheme.primary : scheme.onSurfaceVariant,
                    ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(p.headline, key: const ValueKey('learn.headline'), style: text.titleSmall),
                  ),
                  if (onTap != null && !p.busy) ...[
                    const SizedBox(width: 8),
                    Text(
                      done ? 'See what it learned' : 'Link to an application',
                      style: text.labelLarge?.copyWith(color: scheme.primary),
                    ),
                    Icon(Icons.chevron_right, color: scheme.primary),
                  ],
                ],
              ),
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.only(left: 32),
                child: Text(p.detail, key: const ValueKey('learn.detail'), style: text.bodyMedium),
              ),
              if (p.busy) ...[
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.only(left: 32),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      key: const ValueKey('learn.progress'),
                      value: p.fraction,
                      minHeight: 6,
                    ),
                  ),
                ),
              ],
              if (done && p.suggestions.isNotEmpty) ...[
                const SizedBox(height: 4),
                Padding(
                  padding: const EdgeInsets.only(left: 32),
                  child: Text(
                    'Pages here that may fill the gaps: '
                    '${p.suggestions.map((s) => '"${s.link.text}" (${s.area.label})').join(', ')}. '
                    'Open one yourself if you like.',
                    key: const ValueKey('learn.suggestions'),
                    style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// What Udyoga learned from the page in [progress], each item with
/// Remove, the employer's coverage, the pages that may fill the gaps (with
/// Open, which the person presses) and the company profile.
Future<void> showLearnedFromPage(
  BuildContext context,
  LearnProgress progress, {
  void Function(String url, String title)? onOpen,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (context) => FractionallySizedBox(heightFactor: 0.8, child: _Learned(progress, onOpen: onOpen)),
);

class _Learned extends ConsumerWidget {
  const _Learned(this.progress, {this.onOpen});
  final LearnProgress progress;
  final void Function(String url, String title)? onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = progress;
    final notes =
        ref.watch(pageNotesProvider((employer: p.employer, url: p.url))).value ?? const <EmployerNote>[];
    final muted = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      children: [
        Text('Learned from this page about ${p.employer}', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 4),
        Text(p.coverage.sentence(p.employer), style: muted),
        const SizedBox(height: 12),
        if (notes.isEmpty)
          Text(
            'Nothing from this page is kept. What it says may already be known from another page.',
            style: muted,
          ),
        for (final n in notes)
          ListTile(
            key: ValueKey('learn.item.${n.id}'),
            contentPadding: EdgeInsets.zero,
            title: Text(n.body, maxLines: 6, overflow: TextOverflow.ellipsis),
            subtitle: Text(NoteKind.of(n.kind).label),
            trailing: TextButton(
              key: ValueKey('learn.remove.${n.id}'),
              onPressed: () => ref.mutate((s) => s.book.deleteEmployerNote(n.id)),
              child: const Text('Remove'),
            ),
          ),
        if (p.suggestions.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text('Pages here that may fill the gaps', style: Theme.of(context).textTheme.titleSmall),
          Text('Udyoga does not open them. Open one if you like, and it learns from that too.', style: muted),
          for (final s in p.suggestions)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.link),
              title: Text(s.link.text),
              subtitle: Text('May tell you: ${s.area.label}'),
              trailing: onOpen == null
                  ? null
                  : TextButton(
                      onPressed: () {
                        Navigator.of(context).pop();
                        onOpen!(s.link.url, s.link.text);
                      },
                      child: const Text('Open'),
                    ),
            ),
        ],
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            key: const ValueKey('learn.profile'),
            onPressed: () {
              Navigator.of(context).pop();
              openCompanyProfile(context, p.employer);
            },
            icon: const Icon(Icons.domain_outlined),
            label: const Text('Company profile'),
          ),
        ),
      ],
    );
  }
}
