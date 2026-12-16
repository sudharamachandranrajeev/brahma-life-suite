import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../db/database.dart';
import '../domain/countries.dart';
import '../domain/profile.dart';
import '../domain/search_plans.dart';
import 'common.dart';
import 'kit/kit.dart';

/// "every 30 minutes", "every 3 hours".
String everyText(int minutes) {
  if (minutes < 60 || minutes % 60 != 0) return 'every $minutes minutes';
  final h = minutes ~/ 60;
  return h == 1 ? 'every hour' : 'every $h hours';
}

/// "12:40" today, else "3 Dec, 12:40", in local time.
String whenText(DateTime at, DateTime now) {
  final l = at.toLocal();
  final hm = '${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
  final n = now.toLocal();
  if (l.year == n.year && l.month == n.month && l.day == n.day) return hm;
  return '${niceDate(l.toIso8601String().substring(0, 10))}, $hm';
}

/// How many of [jobs] are new matches on [plan]: tagged with it, still
/// marked new and not expired.
int newOnPlan(SearchPlan plan, Iterable<Job> jobs) =>
    jobs.where((j) => j.status == 'new' && j.expired == null && planIdsOf(j.plans).contains(plan.id)).length;

/// The search plans on the Jobs page: each with its priority, when it last
/// ran and runs next, and how many new matches it has. Tap plans to pick
/// one or more: the list shows their jobs, and the job-site search and
/// "Search job sites" links use their places. A plan's menu searches now,
/// edits, pauses or removes it.
class SearchPlansSection extends ConsumerWidget {
  const SearchPlansSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plans = ref.watch(searchPlansProvider).value ?? const <SearchPlan>[];
    final picked = pickedOf(plans, ref.watch(pickedPlansProvider));
    final pickedIds = {for (final p in picked) p.id};
    final pick = ref.read(pickedPlansProvider.notifier);
    final runs = ref.watch(planRunsProvider).value ?? const <String, PlanRun>{};
    final jobs = ref.watch(jobsProvider).value ?? const <Job>[];
    final running = ref.watch(refreshProvider).running;
    final now = DateTime.now();
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              const Subhead('Search plans'),
              TextButton.icon(
                key: const Key('plans-search-all'),
                onPressed: running ? null : () => _search(context, ref, picked.isEmpty ? null : pickedIds),
                icon: const Icon(Icons.refresh, size: 18),
                label: Text(switch (picked.length) {
                  0 => 'Search all now',
                  1 => 'Search this plan now',
                  _ => 'Search ${picked.length} plans now',
                }),
              ),
              TextButton.icon(
                key: const Key('plans-add'),
                onPressed: () => editSearchPlan(context, ref, null),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Add plan'),
              ),
            ],
          ),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (plans.length > 1 || picked.isNotEmpty)
                ChoiceChip(
                  key: const Key('plan-all'),
                  label: const Text('All plans'),
                  selected: picked.isEmpty,
                  onSelected: (_) => pick.set(const {}),
                ),
              for (final p in plans)
                _PlanChip(
                  p,
                  run: runs[p.id] ?? const PlanRun(),
                  fresh: newOnPlan(p, jobs),
                  now: now,
                  selected: pickedIds.contains(p.id),
                  onTap: () => pick.toggle(p.id),
                  onMenu: () => _menu(context, ref, p),
                ),
            ],
          ),
          const SizedBox(height: 4),
          if (picked.isNotEmpty)
            Text(
              'Showing jobs from ${picked.map((p) => p.name).join(', ')}. '
              'Searches use ${picked.length == 1 ? 'its' : 'their'} places: '
              '${areasOfPlans(picked, ref.watch(profileProvider).value ?? const CandidateProfile()).map((a) => a.place).join(', ')}.',
              key: const Key('plans-picked-line'),
              style: t.bodySmall,
            ),
          Text(
            'While Udyoga is open, plans are searched on their own timing (5 minutes at the shortest). '
            'In the background, phones allow 15 minutes at the shortest, and often wait longer.',
            style: t.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  /// Searches [plans] now (every plan when null).
  Future<void> _search(BuildContext context, WidgetRef ref, Set<String>? plans) async {
    try {
      final r = await ref.read(refreshProvider.notifier).run(force: plans == null, plans: plans);
      if (r != null && context.mounted) showMessage(context, r.summary);
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  Future<void> _menu(BuildContext context, WidgetRef ref, SearchPlan p) async {
    final choice = await showSheet<String>(
      context,
      builder: (context) => Material(
        type: MaterialType.transparency,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(p.name, style: Theme.of(context).textTheme.titleMedium, maxLines: 2),
            const SizedBox(height: 8),
            for (final (id, icon, label) in [
              ('now', Icons.search, 'Search now'),
              ('edit', Icons.edit_outlined, 'Edit'),
              if (!p.isDefault)
                p.paused
                    ? ('resume', Icons.play_arrow_outlined, 'Resume')
                    : ('pause', Icons.pause_outlined, 'Pause'),
              if (!p.isDefault) ('delete', Icons.delete_outline, 'Remove'),
            ])
              ListTile(
                key: ValueKey('plan-menu.$id'),
                contentPadding: EdgeInsets.zero,
                leading: Icon(icon),
                title: Text(label),
                onTap: () => Navigator.pop(context, id),
              ),
          ],
        ),
      ),
    );
    if (!context.mounted) return;
    switch (choice) {
      case 'now':
        await _search(context, ref, {p.id});
      case 'edit':
        await editSearchPlan(context, ref, p);
      case 'pause' || 'resume':
        await ref.mutate((x) => x.book.savePlan(p.copyWith(paused: choice == 'pause')));
      case 'delete':
        if (await confirm(
          context,
          title: 'Remove "${p.name}"?',
          message: 'It is no longer searched, on any of your devices. Jobs it found stay on your list.',
          action: 'Remove',
          destructive: true,
        )) {
          await ref.mutate((x) => x.book.removePlan(p.id));
        }
    }
  }
}

class _PlanChip extends StatelessWidget {
  const _PlanChip(
    this.plan, {
    required this.run,
    required this.fresh,
    required this.now,
    required this.selected,
    required this.onTap,
    required this.onMenu,
  });
  final SearchPlan plan;
  final PlanRun run;
  final int fresh;
  final DateTime now;
  final bool selected;
  final VoidCallback onTap, onMenu;

  @override
  Widget build(BuildContext context) {
    final p = plan;
    final last = run.ran == null ? 'Not searched yet' : 'Last searched ${whenText(run.ran!, now)}';
    final next = p.paused
        ? 'Paused'
        : run.dueFor(p, now)
        ? 'Due now'
        : 'Next ${whenText(run.nextFor(p, now), now)}';
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 360),
      child: InputChip(
        key: ValueKey('plan.${p.id}'),
        selected: selected,
        avatar: Icon(
          p.paused
              ? Icons.pause_circle_outline
              : p.immediate
              ? Icons.bolt
              : Icons.schedule,
          size: 18,
        ),
        label: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(child: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis)),
            if (fresh > 0) Text(' · $fresh new', key: ValueKey('plan.${p.id}.new'), softWrap: false),
          ],
        ),
        tooltip:
            '${p.immediate ? 'Immediate' : 'Backup'}, ${everyText(p.everyMinutes)}. $last. $next.'
            '${run.problems.isEmpty ? '' : ' Last time: ${run.problems.first}'}',
        onPressed: onTap,
        deleteIcon: const Icon(Icons.more_vert, size: 18),
        deleteButtonTooltipMessage: 'Search now, edit or pause',
        onDeleted: onMenu,
      ),
    );
  }
}

/// Adds a plan ([plan] null) or edits [plan].
Future<void> editSearchPlan(BuildContext context, WidgetRef ref, SearchPlan? plan) async {
  final p = plan ?? ref.read(sessionProvider).book.newPlan('');
  final name = TextEditingController(text: p.name);
  final every = TextEditingController(text: '${p.everyMinutes}');
  final countries = TextEditingController(text: p.countries.join(', '));
  final places = TextEditingController(text: p.places.map((a) => a.line).join('\n'));
  final radius = TextEditingController(text: p.radiusMiles?.toString() ?? '');
  final limit = TextEditingController(text: p.commuteMinutes?.toString() ?? '');
  final commute = TextEditingController(text: p.commute.map((c) => '${c.place} = ${c.minutes}').join('\n'));
  final roles = TextEditingController(text: p.roles.join(', '));
  final note = TextEditingController(text: p.note);
  var priority = p.priority;
  var needsSponsorship = p.needsSponsorship;
  var flagSponsors = p.flagSponsors;
  await showFormDialog(
    context,
    title: plan == null ? 'Add search plan' : 'Edit search plan',
    fields: (setState) => [
      Field(name, 'Name', autofocus: plan == null, hint: 'Near home'),
      Choice<String>(
        label: 'Priority',
        value: priority,
        options: const {
          PlanPriority.immediate: 'Immediate: searched first, new matches announced',
          PlanPriority.backup: 'Backup: searched when due',
        },
        onChanged: (v) => setState(() => priority = v),
      ),
      Field(every, 'Search every (minutes)', number: true, helper: 'At least 15 in the background.'),
      Field(
        roles,
        'Job titles',
        helper: 'Comma-separated. Leave empty to use your profile roles and keywords, best fit first.',
      ),
      Field(
        countries,
        'Countries',
        hint: 'GB, IE',
        helper: 'Two-letter codes. Empty: your profile countries.',
      ),
      Field(
        places,
        'Places',
        lines: 2,
        helper: 'One per line: place | miles | commute towns. Empty: your profile home areas.',
      ),
      Field(radius, 'Miles around each place', number: true),
      Field(limit, 'Longest commute (minutes, door to door)', number: true),
      Field(
        commute,
        'Commute table',
        lines: 3,
        helper:
            'One per line: town or station = minutes from home. Jobs in a town over the limit are left '
            'out; towns not in the table fall back to the miles.',
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Needs visa sponsorship'),
        subtitle: const Text('In the UK, show only jobs at employers on the register of licensed sponsors.'),
        value: needsSponsorship,
        onChanged: (v) => setState(() => needsSponsorship = v),
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Show the sponsor badge'),
        subtitle: const Text('Mark licensed sponsors without hiding other jobs.'),
        value: flagSponsors,
        onChanged: (v) => setState(() => flagSponsors = v),
      ),
      Field(note, 'Note', lines: 2),
    ],
    onSave: () async {
      if (name.text.trim().isEmpty) return 'Give it a name.';
      final stops = [
        for (final l in commute.text.split('\n'))
          if (l.trim().isNotEmpty) CommuteStop.parse(l.trim()),
      ];
      if (stops.contains(null)) return 'Write each commute line as "Town = 25".';
      final codes = linesIn(countries).map((c) => c.toUpperCase()).toList();
      final unknown = codes.where((c) => Country.of(c) == null).toList();
      if (unknown.isNotEmpty) return 'Unknown country code: ${unknown.join(', ')}.';
      await ref.mutate(
        (x) => x.book.savePlan(
          p.copyWith(
            name: name.text.trim(),
            priority: priority,
            everyMinutes: (intIn(every) ?? p.everyMinutes).clamp(foregroundPlanFloor, 7 * 24 * 60),
            roles: linesIn(roles),
            countries: codes,
            places: [for (final l in places.text.split('\n')) ?HomeArea.parse(l.trim())],
            radiusMiles: intIn(radius),
            clearRadius: intIn(radius) == null,
            commuteMinutes: intIn(limit),
            clearCommute: intIn(limit) == null,
            commute: stops.nonNulls.toList(),
            needsSponsorship: needsSponsorship,
            flagSponsors: flagSponsors,
            note: note.text.trim(),
            origin: p.isDefault ? PlanOrigin.byDefault : PlanOrigin.user,
          ),
        ),
      );
      return null;
    },
  );
}
