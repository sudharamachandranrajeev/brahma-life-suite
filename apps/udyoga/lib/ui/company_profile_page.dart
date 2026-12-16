import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../db/database.dart';
import '../domain/company_patterns.dart';
import '../domain/employer_notes.dart';
import '../domain/employers.dart';
import '../domain/learn_browsing.dart';
import '../domain/learn_use.dart';
import '../domain/pipeline.dart';
import 'applications_page.dart';
import 'common.dart';
import 'kit/kit.dart';
import 'employer_notes_ui.dart';
import 'job_page.dart';
import 'learn_use_ui.dart';

/// Opens the company profile of [employer].
Future<void> openCompanyProfile(BuildContext context, String employer) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => CompanyProfilePage(employer)));

/// Every employer Udyoga has notes about, most recently read first.
final companiesProvider = FutureProvider<List<CompanySummary>>((ref) {
  ref.watch(revisionProvider);
  return ref.watch(sessionProvider).book.companies();
});

/// The patterns across every employer Udyoga has notes about (plan L4).
final companyPatternsProvider = FutureProvider<CompanyPatterns>((ref) async {
  ref.watch(revisionProvider);
  final book = ref.watch(sessionProvider).book;
  final apps = await ref.watch(applicationsProvider.future);
  return companyPatterns(notes: await book.employerNotes(), applications: apps);
});

/// "Companies": the employers Udyoga has learned about, each with how much
/// it knows. Tap one for its company profile.
class CompaniesPage extends ConsumerWidget {
  const CompaniesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final companies = ref.watch(companiesProvider);
    final list = companies.value ?? const <CompanySummary>[];
    final watched = ref.watch(watchedEmployersProvider).value ?? const <WatchedEmployer>[];
    final patterns = ref.watch(companyPatternsProvider).value;
    return PageScaffold(
      title: 'Companies',
      banner: 'page.companies',
      children: [
        if (companies.isLoading && list.isEmpty)
          const SkeletonCards()
        else if (list.isEmpty)
          const EmptyState(
            icon: Icons.domain_outlined,
            title: 'No companies yet',
            message:
                'Open an employer\'s careers or job pages in Udyoga\'s browser. Udyoga learns how they hire, '
                'their tests, interviews, values, tips, benefits and role facts, and lists them here.',
          ),
        if (patterns != null && !patterns.isEmpty && list.isNotEmpty) _PatternsCard(patterns),
        for (final c in list)
          Card(
            child: ListTile(
              key: ValueKey('companies.${employerKeyOf(c.name)}'),
              contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              leading: const Icon(Icons.domain_outlined),
              title: Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(c.name),
                  if (watched.any((w) => w.matches(c.name)))
                    StatusPill(
                      'Watching',
                      key: ValueKey('companies.watching.${employerKeyOf(c.name)}'),
                      status: Status.good,
                      icon: Icons.visibility_outlined,
                    ),
                ],
              ),
              subtitle: Text(
                'Knows ${c.coverage.count} of ${Coverage.total} things · ${c.notes} '
                '${c.notes == 1 ? 'item' : 'items'} · last read ${niceDate(c.last.substring(0, 10))}',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => openCompanyProfile(context, c.name),
            ),
          ),
      ],
    );
  }
}

/// The company profile: what Udyoga knows about one employer, from the
/// pages the person opened. How it hires as an ordered timeline, its
/// tests, interview format, values, tips, benefits, facts about its roles,
/// what staff and candidates say and red flags. Each item says who said it,
/// with its link and date. Then the jobs seen from the employer and the
/// person's applications to it.
class CompanyProfilePage extends ConsumerWidget {
  const CompanyProfilePage(this.employer, {super.key});
  final String employer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notes = ref.watch(employerNotesProvider(employer)).value ?? const <EmployerNote>[];
    // Oldest first, so steps and routes read in the order they were learned.
    final ordered = notes.reversed.toList();
    final jobs = [
      for (final j in ref.watch(jobsProvider).value ?? const <Job>[])
        if (sameEmployer(j.company, employer)) j,
    ];
    final apps = [
      for (final a in ref.watch(applicationsProvider).value ?? const <JobApplication>[])
        if (sameEmployer(a.company, employer)) a,
    ];
    final watched = (ref.watch(watchedEmployersProvider).value ?? const <WatchedEmployer>[])
        .where((e) => e.matches(employer))
        .firstOrNull;
    // The employer's newest jobs from the watch: new ones the daily check
    // or the feeds found under its watched names.
    final watchJobs = watched == null
        ? const <Job>[]
        : ([
            for (final w in watchedNewJobs(ref.watch(jobsProvider).value ?? const <Job>[], [watched])) w.job,
          ]..sort((a, b) => b.found.compareTo(a.found)));
    final coverage = coverageOf(notes.map((n) => n.kind));
    List<EmployerNote> of(List<NoteKind> kinds) => [
      for (final n in ordered)
        if (kinds.any((k) => k.name == n.kind)) n,
    ];
    final muted = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant);
    final sections = <(String, List<NoteKind>)>[
      for (final a in LearnArea.values.skip(1)) (a.title, a.kinds),
      ('What staff and candidates say', [NoteKind.staff, NoteKind.candidate]),
      ('Red flags', [NoteKind.redFlag]),
      ('Other facts', [NoteKind.fact]),
      ('Your research notes', [NoteKind.capture]),
    ];
    return PageScaffold(
      title: employer,
      banner: 'page.company',
      children: [
        SectionCard(
          title: 'What Udyoga knows',
          hint: 'company.coverage',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(coverage.sentence(employer), key: const ValueKey('company.coverage')),
              if (coverage.missing.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  'To fill the gaps, open their careers, "how we recruit", values or benefits pages in Udyoga\'s '
                  'browser. Udyoga reads each page while you look at it.',
                  style: muted,
                ),
              ],
              const SizedBox(height: 12),
              _WatchButton(
                employer: employer,
                watched: watched,
                notes: notes,
                linkedUrls: [for (final k in trustAnchors(applications: apps, jobs: jobs)) k.url],
              ),
            ],
          ),
        ),
        if (watched != null)
          SectionCard(
            title: 'New jobs from your watch',
            hint: 'company.watchJobs',
            child: watchJobs.isEmpty
                ? Text(
                    watched.urls.isEmpty
                        ? 'None yet. Udyoga looks for ${watched.name} in your job feeds.'
                        : 'None yet. Udyoga checks ${watched.urls.map(sourceHost).join(', ')} once a day.',
                    style: muted,
                    key: const ValueKey('company.watchJobs.none'),
                  )
                : Column(
                    children: [
                      for (final j in watchJobs.take(8))
                        ListTile(
                          key: ValueKey('company.watchJob.${j.id}'),
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.fiber_new_outlined),
                          title: Text(j.title),
                          subtitle: Text(
                            [j.location, 'found ${niceDate(j.found)}'].where((t) => t.isNotEmpty).join(' · '),
                          ),
                          onTap: () =>
                              Navigator.of(context).push(MaterialPageRoute(builder: (_) => JobPage(j.id))),
                        ),
                    ],
                  ),
          ),
        EmployerPracticeCard(employer, ordered),
        SectionCard(title: LearnArea.hiring.title, child: _HiringTimeline(of(LearnArea.hiring.kinds))),
        for (final (title, kinds) in sections)
          if (of(kinds) case final items when items.isNotEmpty)
            SectionCard(
              title: title,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [for (final n in items) _SaidTile(n)],
              ),
            ),
        SectionCard(
          title: 'Jobs seen from $employer',
          child: jobs.isEmpty
              ? Text('No saved jobs from $employer yet.', style: muted)
              : Column(
                  children: [
                    for (final j in jobs.take(20))
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.work_outline),
                        title: Text(j.title),
                        subtitle: Text(
                          [j.location, 'found ${niceDate(j.found)}'].where((t) => t.isNotEmpty).join(' · '),
                        ),
                        onTap: () =>
                            Navigator.of(context).push(MaterialPageRoute(builder: (_) => JobPage(j.id))),
                      ),
                  ],
                ),
        ),
        SectionCard(
          title: 'Your applications',
          child: apps.isEmpty
              ? Text('You have not applied to $employer yet.', style: muted)
              : Column(
                  children: [
                    for (final a in apps)
                      ListTile(
                        key: ValueKey('company.app.${a.id}'),
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.assignment_outlined),
                        title: Text(a.title),
                        subtitle: Text(_standing(a)),
                        onTap: () =>
                            Navigator.of(context)
                                .push(MaterialPageRoute(builder: (_) => ApplicationPage(a.id))),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

/// "Interview, since 3 Dec" for an open application; "Outcome: Rejected"
/// for one that has ended.
String _standing(JobApplication a) {
  final s = Stage.of(a.stage);
  final since = a.updated.length >= 10 ? niceDate(a.updated.substring(0, 10)) : a.updated;
  return s.open ? '${s.label}, since $since' : 'Outcome: ${s.label}, $since';
}

/// Where an item came from and when: "careers.example.com · dated 3 Dec".
String _whereWhen(EmployerNote n) {
  final host = Uri.tryParse(n.sourceUrl)?.host ?? '';
  final date = n.sourceDate.isNotEmpty
      ? 'dated ${niceDate(n.sourceDate)}'
      : 'seen ${n.seen.length >= 10 ? niceDate(n.seen.substring(0, 10)) : n.seen}';
  return [if (host.isNotEmpty) host, date].join(' · ');
}

/// How the employer hires: each route's steps in order, numbered, then the
/// timings it gives.
class _HiringTimeline extends ConsumerWidget {
  const _HiringTimeline(this.notes);
  final List<EmployerNote> notes;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final muted = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant);
    if (notes.isEmpty) {
      return Text(
        'Not known yet. Open their "application process" or "how we recruit" page in Udyoga\'s browser.',
        style: muted,
      );
    }
    final routes = notes.where((n) => n.body.contains('\n')).toList();
    final said = notes.where((n) => !n.body.contains('\n')).toList();
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final r in routes) ...[
          Row(
            children: [
              Expanded(
                child: Text(
                  '${saidBy(r)}: ${r.body.split('\n').first.startsWith('1.') ? 'the steps' : r.body.split('\n').first}',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              _Remove(r),
            ],
          ),
          for (final step in r.body.split('\n').where((l) => RegExp(r'^\d+\. ').hasMatch(l)))
            Padding(
              padding: const EdgeInsets.only(left: 4, top: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 12,
                    backgroundColor: scheme.primaryContainer,
                    child: Text(step.split('.').first, style: Theme.of(context).textTheme.labelSmall),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Text(step.substring(step.indexOf('.') + 1).trim())),
                ],
              ),
            ),
          InkWell(
            onTap: r.sourceUrl.isEmpty ? null : () => openLink(context, r.sourceUrl),
            child: Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 12),
              child: Text(_whereWhen(r), style: muted),
            ),
          ),
        ],
        for (final n in said) _SaidTile(n),
      ],
    );
  }
}

/// One item, as said by its source ("Example Health says: …"), with its
/// link, date and Remove.
class _SaidTile extends StatelessWidget {
  const _SaidTile(this.n);
  final EmployerNote n;

  @override
  Widget build(BuildContext context) => ListTile(
    key: ValueKey('company.note.${n.id}'),
    contentPadding: EdgeInsets.zero,
    title: Text('${saidBy(n)}: ${n.body}', maxLines: 6, overflow: TextOverflow.ellipsis),
    subtitle: Text(_whereWhen(n)),
    onTap: n.sourceUrl.isEmpty ? null : () => openLink(context, n.sourceUrl),
    trailing: _Remove(n),
  );
}

class _Remove extends ConsumerWidget {
  const _Remove(this.n);
  final EmployerNote n;

  @override
  Widget build(BuildContext context, WidgetRef ref) => TextButton(
    key: ValueKey('company.remove.${n.id}'),
    onPressed: () => ref.mutate((s) => s.book.deleteEmployerNote(n.id)),
    child: const Text('Remove'),
  );
}

/// "Watch this employer": adds it to the employers whose new jobs Udyoga
/// checks, with the careers site its notes came from.
class _WatchButton extends ConsumerWidget {
  const _WatchButton({
    required this.employer,
    required this.watched,
    required this.notes,
    required this.linkedUrls,
  });
  final String employer;
  final WatchedEmployer? watched;
  final List<EmployerNote> notes;

  /// The addresses of the employer's saved jobs and applications.
  final List<String> linkedUrls;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final site = careersAddressOf(notes, linkedUrls: linkedUrls);
    if (watched case final w?) {
      final label = StatusLabel(Status.good, 'You watch ${w.name}: its new jobs show on Today.');
      if (w.urls.isNotEmpty || site.isEmpty) return label;
      // Watched by name only, and its notes came from its careers site.
      return Wrap(
        spacing: 12,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          label,
          OutlinedButton.icon(
            key: const ValueKey('company.watchSite'),
            onPressed: () async {
              final added = await ref.mutate(
                (s) => s.book.giveWatchCareersPage(employer, linkedUrls: linkedUrls),
              );
              if (context.mounted && added.isNotEmpty) {
                showMessage(context, 'Udyoga now checks $added for new ${w.name} jobs once a day.');
              }
            },
            icon: const Icon(Icons.travel_explore_outlined),
            label: const Text('Check its careers page'),
          ),
        ],
      );
    }
    return FilledButton.tonalIcon(
      key: const ValueKey('company.watch'),
      onPressed: () async {
        final id = employerId(employer);
        if (id.isEmpty) return;
        await ref.mutate(
          (s) => s.book.saveWatchedEmployer(
            WatchedEmployer(id: id, name: employer, sources: [if (site.isNotEmpty) site]),
          ),
        );
        if (!context.mounted) return;
        showMessage(
          context,
          site.isEmpty
              ? 'Watching $employer by name in your job feeds. Add its careers page on Employers you watch.'
              : 'Watching $employer. Udyoga checks $site for new jobs once a day. Change it on Employers you watch.',
        );
      },
      icon: const Icon(Icons.visibility_outlined),
      label: const Text('Watch this employer'),
    );
  }
}

/// "Patterns": what is most common across the employers Udyoga has learned
/// about, the person's results by kind of process, and suggestions. Each
/// count opens to its employers and their pages.
class _PatternsCard extends StatelessWidget {
  const _PatternsCard(this.p);
  final CompanyPatterns p;

  @override
  Widget build(BuildContext context) {
    final muted = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant);
    final groups = [
      ('Hiring stages', p.stages),
      ('Tests', p.tests),
      ('Interview formats', p.formats),
      ('Values', p.values),
    ];
    return SectionCard(
      title: 'Patterns',
      hint: 'companies.patterns',
      child: Column(
        key: const ValueKey('companies.patterns'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'What ${p.employers} ${p.employers == 1 ? 'employer says' : 'employers say'} on their own pages. Tap a '
            'line to see which employers and where.',
            style: muted,
          ),
          for (final (i, s) in p.suggestions.indexed)
            Padding(
              key: ValueKey('companies.suggestion.$i'),
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.lightbulb_outline, size: 20),
                  const SizedBox(width: 8),
                  Expanded(child: Text(s)),
                ],
              ),
            ),
          for (final (title, counts) in groups)
            if (counts.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(title, style: Theme.of(context).textTheme.titleSmall),
              for (final c in counts)
                ExpansionTile(
                  key: ValueKey('companies.pattern.$title.${c.label}'),
                  tilePadding: EdgeInsets.zero,
                  childrenPadding: const EdgeInsets.only(left: 12, bottom: 8),
                  expandedCrossAxisAlignment: CrossAxisAlignment.start,
                  title: Text(c.label),
                  subtitle: Text(
                    '${c.employers} ${c.employers == 1 ? 'employer' : 'employers'}',
                    style: muted,
                  ),
                  children: [
                    for (final s in c.sources)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [Text(s.employer), SourceLink(s.url)],
                        ),
                      ),
                  ],
                ),
            ],
          if (p.outcomes.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('Your results by kind of process', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 4),
            for (final o in p.outcomes)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text('${o.label}: ${o.summary}.', key: ValueKey('companies.outcome.${o.label}')),
              ),
            Text('Shown for kinds with at least ${CompanyPatterns.minGroup} applications.', style: muted),
          ],
        ],
      ),
    );
  }
}
