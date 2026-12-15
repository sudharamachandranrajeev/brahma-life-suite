import 'dart:convert';
import 'dart:typed_data';

import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../db/database.dart';
import '../domain/ai.dart';
import '../domain/career_maps.dart';
import '../domain/countries.dart';
import '../domain/insights.dart';
import '../domain/json.dart';
import '../domain/profile.dart';
import '../domain/search_plans.dart';
import 'common.dart';
import 'look.dart';
import 'role_insight_page.dart';

const _directions = {
  'vertical': ('Up', Icons.north),
  'lateral': ('Sideways', Icons.east),
  'specialist': ('Specialist', Icons.center_focus_strong_outlined),
  'management': ('Management', Icons.groups_outlined),
  'pivot': ('Change of field', Icons.alt_route),
  'independent': ('Independent', Icons.storefront_outlined),
};

const _realism = {
  'likely': ('Likely', Status.good),
  'possible': ('Possible', Status.info),
  'ambitious': ('Ambitious', Status.warning),
};

const _exposure = {
  'low': ('Low AI exposure', Status.good),
  'medium': ('Medium AI exposure', Status.warning),
  'high': ('High AI exposure', Status.serious),
};

class CareerPage extends ConsumerWidget {
  const CareerPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasAi = ref.watch(advisorProvider).value != null;
    final assessment = ref.watch(latestReportProvider('assessment')).value;
    final p = ref.watch(profileProvider).value ?? const CandidateProfile();
    return PageScaffold(
      title: 'Career',
      banner: 'page.career',
      children: [
        if (!hasAi) const NeedsKey(what: 'The career map and assessment'),
        if (p.isEmpty) const StatusLabel(Status.info, 'Import your CV on the Profile page first.'),
        _MapCard(p, canBuild: hasAi && !p.isEmpty),
        SectionCard(
          title: 'Approach a role',
          trailing: TextButton(
            key: const ValueKey('career.approach'),
            onPressed: () => openRoleInsights(context, roles: p.targets.roles.take(1).toList()),
            child: const Text('Open'),
          ),
          child: const Text(
            'Pick up to three roles to see what each is, how you fit and your gaps, the ways in, stepping-stone '
            'roles, pay, how others got in, your first moves for the next 30 days and a path with timeframes. '
            'The titles and skills come from public data with no AI; the AI fills in the rest, labelled AI.',
          ),
        ),
        SectionCard(
          title: 'Where you stand',
          hint: 'career.assess',
          trailing: hasAi && !p.isEmpty
              ? TextButton(
                  onPressed: () => _assess(context, ref, p),
                  child: Text(assessment == null ? 'Assess' : 'Redo'),
                )
              : null,
          child: assessment == null
              ? const Text(
                  'A candid assessment of your CV against today\'s market: your level and competitiveness, '
                  'strengths and weaknesses, the toughest obstacles and how to prepare for them, how AI affects '
                  'your field, the roles to target, other countries worth considering, and what to learn.',
                )
              : AssessmentView(
                  Assessment(decodeObject(assessment.content)),
                  created: assessment.created,
                  sources: SourcesList.fromJson(assessment.sources),
                ),
        ),
      ],
    );
  }

  Future<void> _assess(BuildContext context, WidgetRef ref, CandidateProfile p) async {
    final r = await runAi(
      context,
      title: 'Assessing your profile',
      task: (progress) async => (await requireAdvisor(ref)).assess(p, onProgress: progress),
    );
    if (r == null) return;
    await ref.mutate((s) => s.book.saveReport('assessment', r.data, r.sources, at: today()));
  }
}

/// Local yyyy-MM-ddTHH:mm:ss now: a map's date, so two maps made on one
/// day keep their order.
String _stamp() => DateTime.now().toIso8601String().substring(0, 19);

/// The Career map card: a picker of objectives (the whole profile, each
/// search plan, each target role) and the newest map for the one picked,
/// built and refreshed on its own.
class _MapCard extends ConsumerStatefulWidget {
  const _MapCard(this.p, {required this.canBuild});
  final CandidateProfile p;
  final bool canBuild;

  @override
  ConsumerState<_MapCard> createState() => _MapCardState();
}

class _MapCardState extends ConsumerState<_MapCard> {
  String _key = wholeMapKey;

  @override
  Widget build(BuildContext context) {
    final maps = ref.watch(careerMapsProvider).value ?? const <Report>[];
    final plans = ref.watch(searchPlansProvider).value ?? const <SearchPlan>[];
    final byObjective = mapsByObjective(maps);
    final objectives = mapObjectives(
      widget.p,
      plans,
      stored: [for (final v in byObjective.values) objectiveOf(decodeObject(v.first.content))],
    );
    final o = objectives.where((x) => x.key == _key).firstOrNull ?? MapObjective.whole;
    final versions = byObjective[o.key] ?? const <Report>[];
    final latest = versions.firstOrNull;
    final stale =
        latest != null &&
        !o.removed &&
        MapBrief.of(o, widget.p, plans).changedSince(decodeObject(latest.content));
    return SectionCard(
      title: 'Career map',
      hint: 'career.map',
      trailing: widget.canBuild && !o.removed
          ? TextButton(
              key: const ValueKey('career.map.build'),
              onPressed: () => _build(o),
              child: Text(latest == null ? 'Build' : 'Refresh'),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (objectives.length > 1) ...[
            Text('Map for', style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final x in objectives)
                  ChoiceChip(
                    key: ValueKey('career.map.objective.${x.key}'),
                    label: Text(x.chip),
                    selected: x.key == o.key,
                    onSelected: (_) => setState(() => _key = x.key),
                  ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          if (o.removed)
            Text(
              'This ${o.kind == 'plan' ? 'search plan' : 'target role'} was removed or renamed, so its map is not '
              'built any more. Its past maps are kept to read, pin and export.',
              key: const ValueKey('career.map.removed'),
              style: TextStyle(color: Status.warning.color),
            )
          else if (stale)
            Text(
              'Your priorities changed since this map was made — press Refresh.',
              key: const ValueKey('career.map.stale'),
              style: TextStyle(color: Status.warning.color),
            ),
          if (latest == null)
            Text(_intro(o))
          else
            MapView(
              latest,
              previous: versions.elementAtOrNull(1),
              versions: versions.length,
              onPast: () => _past(o),
              readOnly: o.removed,
            ),
        ],
      ),
    );
  }

  static String _intro(MapObjective o) {
    const sent = ' $mapSentNote';
    if (o.isWhole) {
      return 'Every realistic way on from your current role (up, sideways, specialist, management, a change of '
          'field or going independent) with the steps, timeframes, pay, requirements, the odds and how AI is '
          'changing each path. Paths are ranked by your priorities: your immediate search plans first, then '
          'backup ones, then your target roles. Refreshed monthly when the AI routine is on.$sent';
    }
    final what = o.kind == 'plan' ? 'your search plan "${o.label}" (${o.priority})' : 'the role "${o.label}"';
    final monthly = o.kind == 'plan' && o.priority == PlanPriority.immediate
        ? ' Once built, it is refreshed monthly when the AI routine is on.'
        : ' Press Build again whenever you want a fresh one.';
    return 'A map aimed at $what: the realistic routes from your current role towards it, ranked by your '
        'priorities, and where your priorities and the evidence differ.$monthly$sent';
  }

  Future<void> _build(MapObjective o) async {
    final a = await ref.read(latestReportProvider('assessment').future);
    final plans = await ref.read(searchPlansProvider.future);
    if (!mounted) return;
    final brief = MapBrief.of(o, widget.p, plans);
    final r = await runAi(
      context,
      title: o.isWhole ? 'Mapping your career paths' : 'Mapping your paths towards ${o.label}',
      task: (progress) async => (await requireAdvisor(ref)).careerMap(
        widget.p,
        assessment: a == null ? null : Assessment(decodeObject(a.content)),
        brief: brief,
        onProgress: progress,
      ),
    );
    if (r == null) return;
    await ref.mutate((s) => s.book.saveCareerMap(r, brief, at: _stamp()));
  }

  /// The kept versions of [o]'s map, newest first; each opens read-only.
  Future<void> _past(MapObjective o) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheet) => Consumer(
      builder: (context, ref, _) {
        final versions =
            mapsByObjective(ref.watch(careerMapsProvider).value ?? const <Report>[])[o.key] ?? [];
        return ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            Text('Past maps: ${o.label}', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
              'Up to $mapCap are kept for each map, newest first. Pinned ones are kept as well, however old.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            for (final (i, r) in versions.indexed)
              Builder(
                builder: (context) {
                  final j = decodeObject(r.content);
                  final pinned = pinnedOf(j);
                  final rec = CareerMap(j).recommended;
                  return ListTile(
                    key: ValueKey('career.map.version.${r.id}'),
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(i == 0 ? Icons.map : Icons.history),
                    title: Text('${niceDateTime(r.created)}${i == 0 ? ' (newest)' : ''}'),
                    subtitle: Text(
                      [if (rec.isNotEmpty) 'Recommended: $rec', if (pinned) 'Pinned'].join(' · '),
                    ),
                    trailing: IconButton(
                      tooltip: pinned ? 'Unpin' : 'Pin (keep it)',
                      icon: Icon(pinned ? Icons.push_pin : Icons.push_pin_outlined),
                      onPressed: () => ref.mutate((s) => s.book.pinMap(r, pinned: !pinned)),
                    ),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => _PastMapPage(r.id, previous: versions.elementAtOrNull(i + 1)),
                      ),
                    ),
                  );
                },
              ),
          ],
        );
      },
    ),
  );
}

/// One kept version of a map, read only: no Refresh and no "Target this
/// path"; it can still be pinned and exported.
class _PastMapPage extends ConsumerWidget {
  const _PastMapPage(this.id, {this.previous});
  final String id;
  final Report? previous;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = (ref.watch(careerMapsProvider).value ?? const <Report>[]).where((x) => x.id == id).firstOrNull;
    return Scaffold(
      appBar: AppBar(title: Text(r == null ? 'Past map' : 'Map of ${niceDateTime(r.created)}')),
      body: r == null
          ? const Center(child: Text('This map is no longer kept.'))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [MapView(r, previous: previous, readOnly: true)],
            ),
    );
  }
}

/// A map as a tree: the current role at the root, a branch per path and
/// its roles in order down each branch. Above it, what the map was built
/// for, the priorities it was ranked by and what changed since the
/// version before; Pin, Export and Past maps below that.
class MapView extends ConsumerWidget {
  const MapView(
    this.report, {
    super.key,
    this.previous,
    this.versions = 1,
    this.onPast,
    this.readOnly = false,
  });
  final Report report;

  /// The version before, for the "What changed" line.
  final Report? previous;
  final int versions;
  final VoidCallback? onPast;

  /// A past version: no "Target this path".
  final bool readOnly;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final small = Theme.of(context).textTheme.bodySmall;
    final j = decodeObject(report.content);
    final map = CareerMap(j);
    final objective = objectiveOf(j);
    final priorities = strs(j['priorities']);
    final pinned = pinnedOf(j);
    final sources = SourcesList.fromJson(report.sources);
    final before = previous;
    final paths = map.paths;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Built for: ${objective.builtFor}',
          key: const ValueKey('career.map.builtFor'),
          style: Theme.of(context).textTheme.titleSmall,
        ),
        if (priorities.isNotEmpty)
          Text(
            'Priorities used, highest first: ${priorities.join('; ')}',
            key: const ValueKey('career.map.priorities'),
          ),
        Text('Updated ${niceDateTime(report.created)}${pinned ? ' · Pinned' : ''}', style: small),
        if (before != null)
          Text(
            'What changed since ${niceDateTime(before.created)} (path names as the AI gave them): '
            '${MapChange.between(map, CareerMap(decodeObject(before.content))).line}',
            key: const ValueKey('career.map.changed'),
            style: small,
          ),
        Wrap(
          spacing: 4,
          children: [
            if (onPast != null)
              TextButton.icon(
                key: const ValueKey('career.map.past'),
                onPressed: onPast,
                icon: const Icon(Icons.history),
                label: Text('Past maps ($versions)'),
              ),
            TextButton.icon(
              key: const ValueKey('career.map.pin'),
              onPressed: () => ref.mutate((s) => s.book.pinMap(report, pinned: !pinned)),
              icon: Icon(pinned ? Icons.push_pin : Icons.push_pin_outlined),
              label: Text(pinned ? 'Unpin' : 'Pin'),
            ),
            TextButton.icon(
              key: const ValueKey('career.map.export'),
              onPressed: () => _export(context, map, objective, priorities, sources),
              icon: const Icon(Icons.ios_share),
              label: const Text('Export'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Center(
          child: MapNode(
            title: map.current.ifEmpty('You now'),
            subtitle: 'Now',
            color: scheme.primaryContainer,
            onColor: scheme.onPrimaryContainer,
          ),
        ),
        MapLine(color: scheme.outlineVariant),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final path in paths)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: SizedBox(
                    width: 220,
                    child: _Branch(path, recommended: path.name == map.recommended, readOnly: readOnly),
                  ),
                ),
            ],
          ),
        ),
        if (map.recommended.isNotEmpty) ...[
          const Subhead('Recommended'),
          SelectableText('${map.recommended}. ${map.rationale}'),
        ],
        if (map.conflicts.isNotEmpty) ...[
          const Subhead('Where your priorities and the evidence differ'),
          Bullets(map.conflicts, icon: Icons.balance, color: Status.warning.color),
        ],
        if (map.currentSummary.isNotEmpty) ...[
          const Subhead('Your current role'),
          SelectableText(map.currentSummary),
        ],
        if (map.trends.isNotEmpty) ...[
          const Subhead('Hiring trends'),
          Bullets(map.trends, icon: Icons.trending_up),
        ],
        SourcesList(sources),
      ],
    );
  }

  /// Saves the map as Markdown (shared on Android).
  Future<void> _export(
    BuildContext context,
    CareerMap map,
    MapObjective objective,
    List<String> priorities,
    List<Source> sources,
  ) {
    final name = objective.label
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-|-$'), '');
    return shareBytes(
      context,
      'udyoga-career-map-$name-${report.created.substring(0, 10)}.md',
      Uint8List.fromList(
        utf8.encode(
          careerMapMarkdown(
            map,
            created: niceDateTime(report.created),
            objective: objective,
            priorities: priorities,
            sources: sources,
          ),
        ),
      ),
      mime: 'text/markdown',
    );
  }
}

/// The short line joining two stops on a path drawing.
class MapLine extends StatelessWidget {
  const MapLine({super.key, required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) => Center(child: Container(width: 2, height: 16, color: color));
}

/// One stop on a path drawing: a role with a line under it.
class MapNode extends StatelessWidget {
  const MapNode({
    super.key,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.onColor,
    this.onTap,
  });
  final String title, subtitle;
  final Color color, onColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: color,
    borderRadius: BorderRadius.circular(12),
    child: InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(color: onColor),
            ),
            if (subtitle.isNotEmpty)
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: onColor),
              ),
          ],
        ),
      ),
    ),
  );
}

class _Branch extends ConsumerWidget {
  const _Branch(this.path, {required this.recommended, this.readOnly = false});
  final CareerPath path;
  final bool recommended;

  /// A past map: no "Target this path".
  final bool readOnly;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final dir = _directions[path.direction] ?? ('Path', Icons.route);
    final real = _realism[path.realism] ?? ('', Status.info);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.sm),
            side: BorderSide(
              color: recommended ? scheme.primary : scheme.outlineVariant,
              width: recommended ? 2 : 1,
            ),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(Radii.sm),
            onTap: () => _details(context, ref),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(dir.$2, size: 18, color: scheme.primary),
                      const SizedBox(width: 6),
                      Expanded(child: Text(dir.$1, style: Theme.of(context).textTheme.labelMedium)),
                      if (recommended)
                        Icon(Icons.star, size: 18, color: scheme.primary, semanticLabel: 'Recommended'),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(path.name, style: Theme.of(context).textTheme.titleSmall),
                  if (real.$1.isNotEmpty) StatusLabel(real.$2, real.$1),
                  if (path.ai.exposure.isNotEmpty)
                    StatusLabel(
                      (_exposure[path.ai.exposure] ?? ('', Status.info)).$2,
                      (_exposure[path.ai.exposure] ?? ('AI: ${path.ai.exposure}', Status.info)).$1,
                    ),
                ],
              ),
            ),
          ),
        ),
        for (final step in path.steps) ...[
          MapLine(color: scheme.outlineVariant),
          MapNode(
            title: step.role,
            subtitle: [step.timeframe, if (step.likelihood > 0) '${step.likelihood}% likely'].join(' · '),
            color: scheme.surfaceContainerHighest,
            onColor: scheme.onSurface,
            onTap: () => _details(context, ref),
          ),
        ],
      ],
    );
  }

  Future<void> _details(BuildContext context, WidgetRef ref) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheet) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      builder: (_, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          Text(path.name, style: Theme.of(sheet).textTheme.titleLarge),
          const SizedBox(height: 8),
          SelectableText(path.summary),
          for (final (i, step) in path.steps.indexed) ...[
            Subhead('${i + 1}. ${step.role}'),
            Text(
              [
                step.timeframe,
                step.salary,
                if (step.likelihood > 0) '${step.likelihood}% likely on this path',
              ].where((s) => s.isNotEmpty).join(' · '),
            ),
            if (step.requirements.isNotEmpty) Bullets(step.requirements),
            if (step.certifications.isNotEmpty) Bullets(step.certifications, icon: Icons.verified_outlined),
            if (step.employers.isNotEmpty) Text('Employers: ${step.employers.join(', ')}'),
          ],
          const Subhead('AI and this path'),
          AiOutlookView(path.ai),
          if (path.risks.isNotEmpty) ...[
            const Subhead('Risks'),
            Bullets(path.risks, icon: Icons.warning_amber_rounded, color: Status.warning.color),
          ],
          if (path.firstMoves.isNotEmpty) ...[
            const Subhead('First moves (next three months)'),
            Bullets(path.firstMoves, icon: Icons.directions_run),
          ],
          if (!readOnly) ...[
            const SizedBox(height: 16),
            Hint(
              'career.target',
              child: FilledButton.icon(
                onPressed: () async {
                  final n = await ref.mutate((s) => s.book.targetPath(path, today: today()));
                  if (sheet.mounted) Navigator.pop(sheet);
                  if (context.mounted) showMessage(context, 'Added $n goals and certifications to Growth.');
                },
                icon: const Icon(Icons.flag),
                label: const Text('Target this path'),
              ),
            ),
          ],
        ],
      ),
    ),
  );
}

class AiOutlookView extends StatelessWidget {
  const AiOutlookView(this.ai, {super.key});
  final AiOutlook ai;

  @override
  Widget build(BuildContext context) {
    final e = _exposure[ai.exposure];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (e != null) StatusLabel(e.$2, e.$1),
        if (ai.summary.isNotEmpty)
          Padding(padding: const EdgeInsets.only(top: 4), child: SelectableText(ai.summary)),
        if (ai.atRisk.isNotEmpty) ...[
          const SizedBox(height: 6),
          const Text('Being automated:'),
          Bullets(ai.atRisk, icon: Icons.south_east, color: Status.warning.color),
        ],
        if (ai.growing.isNotEmpty) ...[
          const Text('Growing in value:'),
          Bullets(ai.growing, icon: Icons.north_east, color: Status.good.color),
        ],
        if (ai.skills.isNotEmpty) ...[
          const Text('Skills that keep you ahead:'),
          Bullets(ai.skills, icon: Icons.bolt),
        ],
      ],
    );
  }
}

class AssessmentView extends ConsumerWidget {
  const AssessmentView(this.a, {super.key, required this.created, required this.sources});
  final Assessment a;
  final String created;
  final List<Source> sources;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const comp = {'strong': Status.good, 'average': Status.info, 'weak': Status.warning};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Assessed ${niceDate(created)}', style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 8),
        SelectableText(a.verdict, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        StatusLabel(comp[a.competitiveness] ?? Status.info, '${a.level} · ${a.competitiveness} candidate'),
        if (a.position.isNotEmpty)
          Padding(padding: const EdgeInsets.only(top: 4), child: SelectableText(a.position)),
        if (a.strengths.isNotEmpty) ...[
          const Subhead('Strengths'),
          Bullets(
            [
              for (final s in a.strengths)
                '${str(s['point'])}${str(s['evidence']).isEmpty ? '' : ' (${str(s['evidence'])})'}',
            ],
            icon: Icons.check,
            color: Status.good.color,
          ),
        ],
        if (a.weaknesses.isNotEmpty) ...[
          const Subhead('Weaknesses and fixes'),
          Bullets(
            [
              for (final w in a.weaknesses)
                '${str(w['point'])}${str(w['fix']).isEmpty ? '' : '. Fix: ${str(w['fix'])}'}',
            ],
            icon: Icons.build_outlined,
            color: Status.warning.color,
          ),
        ],
        if (a.challenges.isNotEmpty) ...[
          const Subhead('The toughest challenges'),
          for (final c in a.challenges)
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              leading: Icon(Icons.terrain, color: Status.serious.color),
              title: Text(str(c['challenge'])),
              children: [
                Align(alignment: Alignment.centerLeft, child: SelectableText(str(c['why']))),
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerLeft,
                  child: SelectableText('How to prepare: ${str(c['prepare'])}'),
                ),
                const SizedBox(height: 8),
              ],
            ),
        ],
        const Subhead('AI in your field'),
        AiOutlookView(a.ai),
        if (a.targetRoles.isNotEmpty) ...[
          Row(
            children: [
              const Expanded(child: Subhead('Roles to target')),
              TextButton(onPressed: () => _useTargets(context, ref), child: const Text('Search for these')),
            ],
          ),
          for (final r in a.targetRoles)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(str(r['title'])),
              subtitle: Text([str(r['salaryRange']), str(r['why'])].where((s) => s.isNotEmpty).join('\n')),
              trailing: FitBadge(intOf(r['fit']), ai: true),
            ),
        ],
        if (a.countries.isNotEmpty) ...[
          const Subhead('Countries'),
          for (final c in a.countries)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.public),
              title: Text('${Country.nameOf(str(c['country']).toUpperCase())}: ${str(c['demand'])} demand'),
              subtitle: Text(
                [
                  str(c['salaryRange']),
                  str(c['rightToWork']),
                  str(c['verdict']),
                ].where((s) => s.isNotEmpty).join('\n'),
              ),
            ),
        ],
        if (a.learning.isNotEmpty) ...[
          Row(
            children: [
              const Expanded(child: Subhead('Learning and certifications')),
              TextButton(
                onPressed: () async {
                  final n = await ref.mutate((s) => s.book.suggestLearning(a.learning, today: today()));
                  if (context.mounted) {
                    showMessage(context, n == 0 ? 'Already in Growth.' : 'Added $n to Growth.');
                  }
                },
                child: const Text('Add to Growth'),
              ),
            ],
          ),
          for (final l in a.learning)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(l.priority == 'essential' ? Icons.priority_high : Icons.school_outlined),
              title: Text(l.title),
              subtitle: Text(
                [
                  [l.provider, l.cost, l.duration].where((s) => s.isNotEmpty).join(' · '),
                  l.why,
                ].where((s) => s.isNotEmpty).join('\n'),
              ),
              onTap: l.url.isEmpty ? null : () => openLink(context, l.url),
            ),
        ],
        if (a.quickWins.isNotEmpty) ...[const Subhead('This week'), Bullets(a.quickWins, icon: Icons.bolt)],
        SourcesList(sources),
      ],
    );
  }

  /// Puts the assessment's roles and search terms into the profile's targets.
  Future<void> _useTargets(BuildContext context, WidgetRef ref) async {
    final p = await ref.read(profileProvider.future);
    final roles = {
      ...p.targets.roles,
      for (final r in a.targetRoles) str(r['title']),
    }.where((s) => s.isNotEmpty);
    final terms = {...p.targets.keywords, ...a.searchTerms}.where((s) => s.isNotEmpty);
    await ref.mutate(
      (s) => s.book.saveProfile(
        p.copyWith(
          targets: p.targets.copyWith(roles: roles.toList(), keywords: terms.take(12).toList()),
        ),
      ),
    );
    if (context.mounted) {
      showMessage(context, 'Your target roles and search terms are updated. Refresh Jobs to search.');
    }
  }
}
