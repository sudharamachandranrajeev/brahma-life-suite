import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../db/database.dart';
import '../domain/employers.dart';
import '../domain/site_watch.dart';
import 'common.dart';
import 'job_page.dart';
import 'kit/status_bridge.dart';

/// The job sites Udyoga reads by itself, and the rules that pick the posts
/// the candidate wants from each. Matches are saved as jobs in every
/// refresh, and the background refresh names them in its notification.
class SiteWatchPage extends ConsumerStatefulWidget {
  const SiteWatchPage({super.key});

  @override
  ConsumerState<SiteWatchPage> createState() => _SiteWatchPageState();
}

class _SiteWatchPageState extends ConsumerState<SiteWatchPage> {
  var _checking = false;

  /// Reads the sites now and saves what the rules keep.
  Future<void> _check(List<SiteWatchRule> rules) async {
    setState(() => _checking = true);
    try {
      final s = ref.read(sessionProvider);
      final r = await SiteWatch(s.db, ref.read(httpClientProvider)).run(rules);
      final added = await s.book.importPostings(r.postings, await s.book.profile(), today: today());
      ref.read(revisionProvider.notifier).bump();
      if (!mounted) return;
      showToast(
        context,
        added.isEmpty ? 'No new posts' : '${added.length} new ${added.length == 1 ? 'post' : 'posts'} saved',
        description: ['${r.listed} listed, ${r.postings.length} fit your rules.', ...r.problems].join(' '),
        status: r.problems.isEmpty ? Status.good : Status.warning,
      );
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rules = ref.watch(siteWatchRulesProvider).value ?? const <SiteWatchRule>[];
    final jobs = ref.watch(jobsProvider).value ?? const <Job>[];
    final on = rules.where((r) => r.on).toList();
    return PageScaffold(
      title: 'Job sites you watch',
      actions: [
        IconButton(
          tooltip: 'Check now',
          icon: _checking
              ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.refresh),
          onPressed: _checking || on.isEmpty ? null : () => _check(on),
        ),
      ],
      fab: FloatingActionButton.extended(
        heroTag: null,
        onPressed: () => editSiteWatch(context, ref, null),
        icon: const Icon(Icons.add),
        label: const Text('Watch a job site'),
      ),
      children: [
        if (rules.isEmpty)
          EmptyState(
            icon: Icons.radar_outlined,
            title: 'No job sites yet',
            message:
                'Udyoga can read some job sites by itself and save the posts that fit your rules, such as '
                'Band 3 or 4 permanent posts on HSC Jobs. It reads each site at most a few times a day. The '
                'career file\'s siteWatches list adds rules too.',
            actions: [
              FilledButton.icon(
                onPressed: () => ref.mutate((s) => s.book.saveSiteWatchRule(hscStarterRule)),
                icon: const Icon(Icons.bolt),
                label: const Text('Watch HSC Jobs: Band 3–4, permanent or waiting list'),
              ),
            ],
          ),
        for (final r in rules)
          SectionCard(
            title: r.name,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Switch(
                  value: r.on,
                  onChanged: (v) => ref.mutate((s) => s.book.saveSiteWatchRule(r.copyWith(on: v))),
                ),
                TextButton(onPressed: () => editSiteWatch(context, ref, r), child: const Text('Edit')),
              ],
            ),
            child: _RuleView(
              r,
              jobs: [
                for (final j in jobs)
                  if (!j.deleted && j.source == r.site && j.description.contains(r.name)) j,
              ],
            ),
          ),
      ],
    );
  }
}

/// The starter rule offered on an empty page.
const hscStarterRule = SiteWatchRule(
  id: 'hsc-band-3-4',
  name: 'HSC Band 3–4, permanent or waiting list',
  site: 'hscni',
  bands: ['3', '4'],
  contracts: ['Permanent', 'waiting list'],
  categories: ['Administration & Clerical'],
);

class _RuleView extends StatelessWidget {
  const _RuleView(this.r, {required this.jobs});
  final SiteWatchRule r;
  final List<Job> jobs;

  @override
  Widget build(BuildContext context) {
    final small = Theme.of(context).textTheme.bodySmall;
    final open = jobs.where((j) => j.status != 'dismissed').toList()
      ..sort((a, b) => b.found.compareTo(a.found));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(watchSites[r.site]?.name ?? 'Unknown site "${r.site}"', style: small),
        Text(r.summary.isEmpty ? 'Every post' : r.summary, style: small),
        const SizedBox(height: 4),
        if (open.isEmpty)
          Text(r.on ? 'No posts saved yet.' : 'Paused.')
        else
          for (final j in open.take(5))
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: Icon(j.status == 'new' ? Icons.fiber_new_outlined : Icons.work_outline),
              title: Text(j.title),
              subtitle: Text(
                [
                  j.company,
                  if (j.closing != null) 'closes ${niceDate(j.closing!)}',
                ].where((t) => t.isNotEmpty).join(' · '),
              ),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => JobPage(j.id))),
            ),
      ],
    );
  }
}

/// Adds ([r] null) or edits a watch rule.
Future<void> editSiteWatch(BuildContext context, WidgetRef ref, SiteWatchRule? r) {
  var site = watchSites[r?.site] ?? watchSites.values.first;
  final name = TextEditingController(text: r?.name ?? '');
  final places = TextEditingController(text: r?.places.join('\n') ?? '');
  final words = TextEditingController(text: r?.words.join('\n') ?? '');
  final notWords = TextEditingController(text: r?.notWords.join('\n') ?? '');
  final bands = {...?r?.bands};
  final contracts = {...?r?.contracts};
  final categories = {...?r?.categories};

  Widget chips(String label, List<String> choices, Set<String> picked, StateSetter setState) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: Theme.of(context).textTheme.labelLarge),
      Wrap(
        spacing: 6,
        children: [
          for (final c in {...choices, ...picked})
            FilterChip(
              label: Text(c),
              selected: picked.contains(c),
              onSelected: (v) => setState(() => v ? picked.add(c) : picked.remove(c)),
            ),
        ],
      ),
      const SizedBox(height: 8),
    ],
  );

  return showFormDialog(
    context,
    title: r == null ? 'Watch a job site' : r.name,
    fields: (setState) => [
      if (r == null)
        Wrap(
          spacing: 6,
          children: [
            for (final s in watchSites.values)
              ChoiceChip(
                label: Text(s.name),
                selected: s == site,
                // A new site's choices differ: start its picks afresh.
                onSelected: (_) => setState(() {
                  site = s;
                  bands.clear();
                  contracts.clear();
                  categories.clear();
                }),
              ),
          ],
        ),
      Field(name, 'Name', hint: 'Band 3–4 admin posts', autofocus: r == null),
      if (site.bandChoices.isNotEmpty) chips('Bands (none picked: any)', site.bandChoices, bands, setState),
      chips('Contract (none picked: any)', site.contractChoices, contracts, setState),
      chips('Job area (none picked: any)', site.categoryChoices, categories, setState),
      Field(places, 'Only in these towns or areas', lines: 2, helper: 'One per line. Empty: anywhere.'),
      Field(words, 'Only titles with', lines: 2, helper: 'One per line, such as "clerical" or "project".'),
      Field(notWords, 'Never titles with', lines: 2, helper: 'One per line, such as "nursing".'),
      if (r != null)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () async {
              final ok = await confirm(
                context,
                title: 'Stop watching with "${r.name}"?',
                message: 'The posts it saved stay on the Jobs page.',
                action: 'Stop watching',
                destructive: true,
              );
              if (!ok || !context.mounted) return;
              await ref.mutate((s) => s.book.removeSiteWatchRule(r.id));
              if (context.mounted) Navigator.of(context).pop(false);
            },
            icon: const Icon(Icons.delete_outline),
            label: const Text('Stop watching'),
          ),
        ),
    ],
    onSave: () async {
      final n = name.text.trim();
      if (n.isEmpty) return 'Give the rule a name.';
      final id = r?.id ?? '${site.id}-${employerId(n)}';
      await ref.mutate(
        (s) => s.book.saveSiteWatchRule(
          SiteWatchRule(
            id: id,
            name: n,
            site: site.id,
            on: r?.on ?? true,
            bands: bands.toList(),
            contracts: contracts.toList(),
            categories: categories.toList(),
            places: linesIn(places),
            words: linesIn(words),
            notWords: linesIn(notWords),
            seed: r?.seed ?? '',
          ),
        ),
      );
      return null;
    },
  );
}
