import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../domain/expiry.dart';
import '../domain/search_plans.dart';
import 'common.dart';
import 'job_page.dart';
import 'kit/kit.dart';

const _monthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// "2026-12" as "December 2026".
String monthLabel(String ym) {
  final m = int.tryParse(ym.length >= 7 ? ym.substring(5, 7) : '');
  return m == null || m < 1 || m > 12 ? ym : '${_monthNames[m - 1]} ${ym.substring(0, 4)}';
}

/// The expired-job archive: every job whose advert closed, with what was
/// done about it, filtered by plan, category and month. Nothing here is
/// deleted for expiring; Restore brings a job back to the lists.
class ArchivePage extends ConsumerStatefulWidget {
  const ArchivePage({super.key, this.category});

  /// The category to show first, or null for all.
  final ArchiveCategory? category;

  @override
  ConsumerState<ArchivePage> createState() => _ArchivePageState();
}

class _ArchivePageState extends ConsumerState<ArchivePage> {
  late ArchiveCategory? category = widget.category;
  String? plan;
  String? month;

  @override
  Widget build(BuildContext context) {
    final plans = ref.watch(searchPlansProvider).value ?? const <SearchPlan>[];
    return PageScaffold(
      title: 'Archive',
      children: [
        Text(
          'Jobs whose adverts have closed. They stay here, on all your devices, and are never deleted for '
          'closing. An application you made stays on your applications board.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        AsyncList(
          ref.watch(jobArchiveProvider),
          builder: (all) {
            final months = {for (final a in all) (a.job.expired ?? '').padRight(7).substring(0, 7)}.toList()
              ..sort((a, b) => b.compareTo(a));
            final counts = {for (final c in ArchiveCategory.values) c: 0};
            for (final a in all) {
              counts[a.category] = counts[a.category]! + 1;
            }
            final shown = all
                .where((a) => category == null || a.category == category)
                .where((a) => plan == null || planIdsOf(a.job.plans).contains(plan))
                .where((a) => month == null || (a.job.expired ?? '').startsWith(month!))
                .toList();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    ChoiceChip(
                      key: const Key('archive-all'),
                      label: Text('All (${all.length})'),
                      selected: category == null,
                      onSelected: (_) => setState(() => category = null),
                    ),
                    for (final c in ArchiveCategory.values)
                      if (counts[c]! > 0 || category == c)
                        ChoiceChip(
                          key: ValueKey('archive-${c.name}'),
                          label: Text('${c.label} (${counts[c]})'),
                          selected: category == c,
                          onSelected: (_) => setState(() => category = c),
                        ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    if (plans.length > 1)
                      SizedBox(
                        width: 240,
                        child: Choice<String>(
                          label: 'Plan',
                          value: plan ?? '',
                          options: {'': 'All plans', for (final p in plans) p.id: p.name},
                          onChanged: (v) => setState(() => plan = v.isEmpty ? null : v),
                        ),
                      ),
                    if (months.length > 1)
                      SizedBox(
                        width: 240,
                        child: Choice<String>(
                          label: 'Month closed',
                          value: month ?? '',
                          options: {'': 'Any month', for (final m in months) m: monthLabel(m)},
                          onChanged: (v) => setState(() => month = v.isEmpty ? null : v),
                        ),
                      ),
                  ],
                ),
                if (shown.isEmpty)
                  const EmptyState(
                    icon: Icons.inventory_2_outlined,
                    title: 'Nothing in the archive here',
                    message: 'When a job closes, it moves here with a note of what you did about it.',
                  )
                else
                  for (final a in shown) _ArchivedTile(a),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _ArchivedTile extends ConsumerWidget {
  const _ArchivedTile(this.archived);
  final ArchivedJob archived;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final j = archived.job;
    final t = Theme.of(context).textTheme;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Card(
      key: ValueKey('archived.${j.id}'),
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => JobPage(j.id))),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(j.title, style: t.titleMedium, maxLines: 2, overflow: TextOverflow.ellipsis),
                    Text(
                      [j.company, j.location].where((s) => s.isNotEmpty).join(' · '),
                      style: t.bodyMedium?.copyWith(color: muted),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 6),
                    StatusPill(archived.category.label),
                    const SizedBox(height: 6),
                    Text(archived.feedback, style: t.bodySmall),
                  ],
                ),
              ),
              TextButton(
                key: ValueKey('archived.${j.id}.restore'),
                onPressed: () => ref.mutate((s) => s.book.restoreJob(j.id, today: today())),
                child: const Text('Restore'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
