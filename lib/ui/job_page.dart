import 'dart:async';

import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../db/database.dart';
import '../domain/countries.dart';
import '../domain/insights.dart';
import '../domain/interview_help.dart' show HelpPoint;
import '../domain/expiry.dart';
import '../domain/json.dart';
import '../domain/listing_check.dart';
import '../domain/matching.dart';
import '../domain/n8n.dart';
import '../domain/pipeline.dart';
import '../domain/resume.dart';
import '../domain/skip_reasons.dart';
import '../domain/vidya_link.dart';
import 'applications_page.dart';
import 'area_profile_card.dart';
import 'common.dart';
import 'employer_notes_ui.dart';
import 'contacts_page.dart';
import 'eligibility_view.dart';
import 'help_me.dart';
import 'sponsor_route_view.dart';
import 'care_finder_page.dart' show JobStanceLine;
import 'employer_cards.dart';
import 'interview_page.dart';
import 'jobs_page.dart';
import 'kit/kit.dart';
import 'look.dart';
import 'resume_page.dart';
import 'site_page.dart';
import 'skip_reasons_ui.dart';
import 'vidya_practice_ui.dart' show JobReadinessCard;

const _verdicts = {
  'strong': ('Strong fit', Status.good),
  'good': ('Good fit', Status.good),
  'stretch': ('A stretch', Status.warning),
  'long_shot': ('Long shot', Status.serious),
  'unsuitable': ('Not suitable', Status.critical),
};

const _severity = {
  'blocker': ('Blocker', Status.critical),
  'major': ('Major gap', Status.serious),
  'minor': ('Minor gap', Status.warning),
};

/// Jobs whose application is starting ("Apply for this job" or "Already
/// applied?" pressed and not yet done), so a double press opens one set of
/// pages.
final _starting = <String>{};

/// Notes that the job page was opened, once a day, for the archive's
/// "viewed only" (domain/expiry.dart).
class _NoteView extends ConsumerStatefulWidget {
  const _NoteView(this.id, {required this.child});
  final String id;
  final Widget child;

  @override
  ConsumerState<_NoteView> createState() => _NoteViewState();
}

class _NoteViewState extends ConsumerState<_NoteView> {
  @override
  void initState() {
    super.initState();
    // Not a visible change, so no screens are rebuilt for it.
    ref.read(sessionProvider).book.noteViewed(widget.id, today: today()).catchError((_) {});
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class JobPage extends ConsumerWidget {
  const JobPage(this.id, {super.key, this.heroTag});
  final String id;

  /// The tag of the logo the page was opened from, to fly it in.
  final String? heroTag;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(jobsProvider);
    final j = all.value?.where((j) => j.id == id).firstOrNull;
    if (j == null) {
      return Scaffold(
        appBar: AppBar(),
        body: all.isLoading
            ? const Padding(padding: EdgeInsets.all(16), child: SkeletonCards(count: 2))
            : Gone(icon: Icons.work_outline, title: 'This job was removed'),
      );
    }
    final hasAi = ref.watch(advisorProvider).value != null;
    final n8n = ref.watch(n8nLinkProvider).value ?? const N8nLink();
    final fit = j.assessment.isEmpty ? null : FitAssessment(decodeObject(j.assessment));
    final cvs = (ref.watch(resumesProvider).value ?? const <Resume>[]).where((r) => r.jobId == id).toList();
    final leads = (ref.watch(leadsProvider).value ?? const <Lead>[]).where((l) => l.jobId == id).toList();
    final application = (ref.watch(applicationsProvider).value ?? const <JobApplication>[])
        .where((a) => a.jobId == id)
        .firstOrNull;
    return PageScaffold(
      title: j.title,
      actions: [
        if (j.url.isNotEmpty)
          IconButton(
            icon: const Icon(Icons.open_in_new),
            tooltip: 'Open the advert',
            onPressed: () => openSite(context, url: j.url, title: j.title),
          ),
        PopupMenuButton<String>(
          onSelected: (v) => switch (v) {
            'notes' => _editNotes(context, ref, j),
            'archive' => ref.mutate((s) => s.book.archiveJob(id, today: today())),
            'duplicate' => ref.mutate(
              (s) => s.book.archiveJob(id, today: today(), why: ExpiredWhy.duplicate),
            ),
            'restore' => ref.mutate((s) => s.book.restoreJob(id, today: today())),
            'delete' => _delete(context, ref, j),
            _ => null,
          },
          itemBuilder: (_) => [
            const PopupMenuItem(value: 'notes', child: Text('Notes')),
            if (j.expired == null) ...const [
              PopupMenuItem(value: 'archive', child: Text('Move to archive')),
              PopupMenuItem(value: 'duplicate', child: Text('Archive as a duplicate')),
            ] else
              const PopupMenuItem(value: 'restore', child: Text('Restore from archive')),
            const PopupMenuItem(value: 'delete', child: Text('Delete')),
          ],
        ),
      ],
      fabLocation: FloatingActionButtonLocation.centerFloat,
      fab: SizedBox(
        width: (MediaQuery.sizeOf(context).width - 48).clamp(200, 420).toDouble(),
        child: application != null
            ? FloatingActionButton.extended(
                heroTag: null,
                onPressed: () =>
                    Navigator.of(context)
                        .push(MaterialPageRoute(builder: (_) => ApplicationPage(application.id))),
                icon: const Icon(Icons.send),
                label: Text('Application: ${Stage.of(application.stage).label}'),
              )
            : FloatingActionButton.extended(
                heroTag: null,
                onPressed: () => _apply(context, ref, j),
                icon: const Icon(Icons.send_outlined),
                label: const Text('Apply for this job'),
              ),
      ),
      children: [
        _NoteView(
          id,
          child: _Header(j, fit: fit, heroTag: heroTag),
        ),
        if (j.expired != null)
          SectionCard(
            key: const Key('job-archived'),
            title: 'In the archive',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                StatusLabel(Status.info, ArchivedJob(j, application).feedback),
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: () => ref.mutate((s) => s.book.restoreJob(id, today: today())),
                  icon: const Icon(Icons.unarchive_outlined),
                  label: const Text('Restore'),
                ),
              ],
            ),
          ),
        if (checkListing(j, today: today()) case final check when !check.clear)
          SectionCard(
            title: check.problems.isEmpty ? 'Check before applying' : 'This job has closed',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final p in check.problems)
                  Padding(padding: const EdgeInsets.only(bottom: 6), child: StatusLabel(Status.serious, p)),
                for (final c in check.cautions)
                  Padding(padding: const EdgeInsets.only(bottom: 6), child: StatusLabel(Status.warning, c)),
              ],
            ),
          ),
        EligibilityCard(j),
        AdvertMapCard(j),
        SponsorRouteCard(j),
        JobStanceLine(j),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (j.status == 'new')
              OutlinedButton.icon(
                onPressed: () => ref.mutate((s) => s.book.setJobStatus(id, 'saved')),
                icon: const Icon(Icons.bookmark_outline),
                label: const Text('Save'),
              ),
            if (j.status == 'new' || j.status == 'saved') ...[
              OutlinedButton.icon(
                key: const Key('job-not-for-me'),
                onPressed: () => markJobsAndAsk(context, ref, [j], SkipKind.notForMe),
                icon: const Icon(Icons.thumb_down_outlined),
                label: const Text('Not for me'),
              ),
              Tooltip(
                message: 'Mark that you did not apply, and say why if you like',
                child: OutlinedButton.icon(
                  key: const Key('job-didnt-apply'),
                  onPressed: () => markJobsAndAsk(context, ref, [j], SkipKind.didntApply),
                  icon: const Icon(Icons.do_not_disturb_on_outlined),
                  label: const Text("Didn't apply"),
                ),
              ),
            ],
            if (j.status == 'dismissed')
              OutlinedButton.icon(
                key: const Key('job-restore'),
                onPressed: () => ref.mutate((s) => s.book.undoMarking(id)),
                icon: const Icon(Icons.undo),
                label: const Text('Restore'),
              ),
            if (application == null)
              Tooltip(
                message: 'Record an application you sent or started outside Udyoga',
                child: TextButton(
                  key: const Key('job-already-applied'),
                  onPressed: () => _alreadyApplied(context, ref, j),
                  child: const Text('Already applied?'),
                ),
              ),
            if (j.status == 'saved' || application != null)
              OutlinedButton.icon(
                key: const Key('job-prepare'),
                onPressed: () async {
                  await ref.mutate(
                    (s) => s.book.sendJobToVidya(j, now: DateTime.now().toUtc().toIso8601String()),
                  );
                  if (!context.mounted) return;
                  showMessage(
                    context,
                    ref.read(syncProvider).phase == SyncPhase.signedOut
                        ? 'Kept for Vidya. It goes there once both apps sync with your account.'
                        : 'Sent to Vidya. It offers a journey for this job, from deciding to apply to your '
                              'first months, the next time it opens.',
                  );
                },
                icon: const Icon(Icons.route_outlined),
                label: const Text('Prepare this job'),
              ),
          ],
        ),
        const SizedBox(height: 16),
        SkipReasonsCard(j),
        JobReadinessCard(id),
        if (j.notes.isNotEmpty) SectionCard(title: 'Notes', child: SelectableText(j.notes)),
        SectionCard(
          title: 'Fit assessment',
          hint: 'job.assess',
          trailing: hasAi
              ? TextButton(
                  onPressed: () => _assess(context, ref, j),
                  child: Text(fit == null ? 'Assess' : 'Redo'),
                )
              : null,
          child: !hasAi
              ? const NeedsKey(what: 'The fit assessment')
              : fit == null
              ? const Text(
                  'The AI reads the advert, researches the employer and the pay, and tells you honestly how '
                  'you match: what you meet, the gaps, your real chances and how to apply.',
                )
              : FitView(fit, job: j),
        ),
        if (ref.watch(profileProvider).value case final p? when fit == null && j.fitBy == 'local')
          SectionCard(title: 'Why ${j.fit ?? 0}%', child: QuickMatchView(fitOf(j, p))),
        PayChangeCard(j),
        EmployerCard(j),
        if (j.company.isNotEmpty) EmployerNotesCard(j.company, jobId: j.id),
        AreaProfileCard(j),
        SectionCard(
          title: 'Tailored CV',
          hint: 'job.tailor',
          trailing: hasAi
              ? TextButton(onPressed: () => _tailor(context, ref, j, fit), child: const Text('Tailor'))
              : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!hasAi) const NeedsKey(what: 'Tailoring'),
              if (cvs.isEmpty)
                const Text(
                  'A CV and cover letter for this job, worded to its description and responsibilities, from '
                  'your real experience only.',
                ),
              for (final r in cvs)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.description_outlined),
                  title: Text(r.name),
                  subtitle: Text('Made ${niceDate(r.created)}'),
                  onTap: () =>
                      Navigator.of(context).push(MaterialPageRoute(builder: (_) => ResumePage(r.id))),
                ),
            ],
          ),
        ),
        SectionCard(
          title: 'Contacts',
          hint: 'job.leads',
          trailing: hasAi
              ? TextButton(onPressed: () => _findLeads(context, ref, j), child: const Text('Find'))
              : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final l in leads) LeadTile(l),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (n8n.isSet)
                    Hint(
                      'job.n8n',
                      child: OutlinedButton.icon(
                        onPressed: () => _findLeadsN8n(context, ref, j, n8n),
                        icon: const Icon(Icons.account_tree_outlined),
                        label: const Text('Ask my n8n workflow'),
                      ),
                    ),
                  if (j.company.isNotEmpty) ...[
                    OutlinedButton.icon(
                      onPressed: () => openUri(context, linkedInPeople('recruiter ${j.company}')),
                      icon: const Icon(Icons.person_search_outlined),
                      label: const Text('Recruiters on LinkedIn'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => openUri(context, linkedInPeople('${j.title} ${j.company}')),
                      icon: const Icon(Icons.groups_outlined),
                      label: const Text('People in this team'),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
        SectionCard(
          title: 'Interview practice',
          trailing: hasAi
              ? TextButton(
                  onPressed: () => startPractice(context, ref, role: j.title, job: j),
                  child: const Text('Practise'),
                )
              : null,
          child: Text(
            hasAi
                ? 'Questions this employer is likely to ask for this role, with each answer scored.'
                : 'Add a free Gemini key or a Claude API key in Settings to practise for this interview.',
          ),
        ),
        if (j.description.isNotEmpty) SectionCard(title: 'The advert', child: SelectableText(j.description)),
      ],
    );
  }

  Future<void> _assess(BuildContext context, WidgetRef ref, Job j) async {
    final p = await ref.read(profileProvider.future);
    if (!context.mounted) return;
    final r = await runAi(
      context,
      title: 'Assessing your fit',
      task: (progress) async => (await requireAdvisor(ref)).assessJob(p, j, onProgress: progress),
    );
    if (r == null) return;
    await ref.mutate((s) => s.book.saveAssessment(j.id, FitAssessment(r.withSources)));
  }

  Future<void> _tailor(BuildContext context, WidgetRef ref, Job j, FitAssessment? fit) async {
    final p = await ref.read(profileProvider.future);
    if (!context.mounted) return;
    if (p.isEmpty) return showMessage(context, 'Import your CV on the Profile page first.');
    final r = await runAi(
      context,
      title: 'Tailoring your CV',
      task: (progress) async => (await requireAdvisor(ref)).tailor(p, j, fit: fit, onProgress: progress),
    );
    if (r == null || !context.mounted) return;
    final id = await ref.mutate(
      (s) => s.book.saveResume(
        name: 'CV for ${j.title}${j.company.isEmpty ? '' : ', ${j.company}'}',
        doc: ResumeDoc.fromJson(obj(r.data['resume'])),
        jobId: j.id,
        tailoring: obj(r.data['notes']),
        today: today(),
      ),
    );
    if (context.mounted) await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ResumePage(id)));
  }

  Future<void> _findLeadsN8n(BuildContext context, WidgetRef ref, Job j, N8nLink link) async {
    final p = await ref.read(profileProvider.future);
    if (!context.mounted) return;
    final leads = await runAi(
      context,
      title: 'Asking your n8n workflow',
      task: (progress) {
        progress('Waiting for n8n…');
        return n8nLeads(ref.read(httpClientProvider), link, p, j);
      },
    );
    if (leads == null) return;
    final n = await ref.mutate((s) => s.book.importLeads(leads, jobId: j.id, today: today()));
    if (context.mounted) showMessage(context, n == 0 ? 'No new contacts found.' : 'Added $n contacts.');
  }

  Future<void> _findLeads(BuildContext context, WidgetRef ref, Job j) async {
    final p = await ref.read(profileProvider.future);
    if (!context.mounted) return;
    final r = await runAi(
      context,
      title: 'Finding contacts',
      task: (progress) async => (await requireAdvisor(ref)).findLeads(p, job: j, onProgress: progress),
    );
    if (r == null) return;
    final n = await ref.mutate(
      (s) => s.book.importLeads(
        objs(r.data['leads']).map(LeadSuggestion.new).toList(),
        jobId: j.id,
        today: today(),
      ),
    );
    if (context.mounted) showMessage(context, n == 0 ? 'No new contacts found.' : 'Added $n contacts.');
  }

  /// "Apply for this job": starts the application as Preparing and opens
  /// the job's site in Udyoga with the side panel beside it. The site page
  /// notices the confirmation page and asks "Application sent?". Closing
  /// the site lands on the application.
  Future<void> _apply(BuildContext context, WidgetRef ref, Job j) async {
    // A second press while the first is still starting opens nothing more.
    if (!_starting.add(j.id)) return;
    try {
      final appId = await ref.mutate((s) => s.book.applyFor(j, today: today()));
      if (!context.mounted) return;
      final nav = Navigator.of(context);
      unawaited(nav.push(MaterialPageRoute(builder: (_) => ApplicationPage(appId))));
      if (j.url.isEmpty) {
        showMessage(
          context,
          'This job has no web address. Your answers are on the application, ready to copy.',
        );
        return;
      }
      unawaited(openSite(context, url: j.url, title: j.title, applicationId: appId));
    } finally {
      _starting.remove(j.id);
    }
  }

  /// "Already applied?": the application was sent, or started, outside
  /// Udyoga.
  Future<void> _alreadyApplied(BuildContext context, WidgetRef ref, Job j) async {
    final sent = await showDialog<bool>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Already applied?'),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, true),
            child: const ListTile(
              leading: Icon(Icons.check_circle_outline),
              title: Text('I have sent my application'),
              subtitle: Text('Starts the follow-up clock'),
            ),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, false),
            child: const ListTile(
              leading: Icon(Icons.edit_note),
              title: Text('I am preparing it'),
              subtitle: Text('Tracks it as Preparing'),
            ),
          ),
        ],
      ),
    );
    if (sent == null || !context.mounted || !_starting.add(j.id)) return;
    try {
      final appId = await ref.mutate((s) => s.book.applyFor(j, today: today(), sent: sent));
      if (!context.mounted) return;
      final nav = Navigator.of(context);
      unawaited(nav.push(MaterialPageRoute(builder: (_) => ApplicationPage(appId))));
      // Preparing: the site opens in Udyoga with the answers beside it, and
      // closing it lands on the application.
      if (j.url.isNotEmpty && !sent) {
        unawaited(openSite(context, url: j.url, title: j.title, applicationId: appId));
      }
    } finally {
      _starting.remove(j.id);
    }
  }

  Future<void> _editNotes(BuildContext context, WidgetRef ref, Job j) {
    final notes = TextEditingController(text: j.notes);
    return showFormDialog(
      context,
      title: 'Notes',
      fields: (_) => [Field(notes, 'Notes', lines: 4, autofocus: true)],
      onSave: () async {
        await ref.mutate((s) => s.book.save(s.db.jobListings, j.copyWith(notes: notes.text.trim()), j.id));
        return null;
      },
    );
  }

  Future<void> _delete(BuildContext context, WidgetRef ref, Job j) async {
    if (!await confirm(
      context,
      title: 'Delete this job?',
      message:
          'It is removed from every device. A refresh may find it again; "Not for me" hides it for good.',
      action: 'Delete',
      destructive: true,
    )) {
      return;
    }
    await ref.mutate((s) async {
      await s.book.deleteSkipsOf(j.id);
      await s.book.remove(s.db.jobListings, j.id);
    });
    if (context.mounted) Navigator.of(context).maybePop();
  }
}

/// The job at a glance: the employer's mark (carried over from the list),
/// the title and the facts as pills.
class _Header extends StatelessWidget {
  const _Header(this.j, {required this.fit, this.heroTag});
  final Job j;
  final FitAssessment? fit;
  final String? heroTag;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final now = today();
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Hero(tag: heroTag ?? 'logo-${j.id}', child: OrgLogo(j.company.ifEmpty(j.title), size: 64)),
              const Spacer(),
              FitBadge(j.fit, ai: fit != null),
            ],
          ),
          const SizedBox(height: 16),
          SelectableText(j.title, style: t.headlineMedium),
          const SizedBox(height: 4),
          Text(
            [j.company, j.location].where((s) => s.isNotEmpty).join(' · '),
            style: t.titleMedium?.copyWith(color: muted, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (j.salaryText.isNotEmpty || shortSalary(j).isNotEmpty)
                StatusPill(j.salaryText.ifEmpty(shortSalary(j)), icon: Icons.payments_outlined),
              if (j.remote) const StatusPill('Remote', icon: Icons.public),
              if (j.country.isNotEmpty) StatusPill(Country.nameOf(j.country), icon: Icons.place_outlined),
              if (j.posted != null) StatusPill('Posted ${niceDate(j.posted!)}'),
              if (checkListing(j, today: now).official)
                const StatusPill('Official site', status: Status.good, icon: Icons.verified_outlined),
              if (j.closing != null)
                StatusPill(
                  'Closes ${niceDate(j.closing!)} (${relativeDay(j.closing!, now)})',
                  status: j.closing!.compareTo(addDays(now, 7)) <= 0 ? Status.serious : null,
                  icon: Icons.event_outlined,
                ),
              StatusPill('Found ${niceDate(j.found)} via ${sourceName(j.source)}'),
              if (SourceCredit.needed(j.source)) SourceCredit(j.source),
              SponsorBadge(j.company, country: j.country),
              EmployerChecksPills(j),
            ],
          ),
        ],
      ),
    );
  }
}

/// The offline match's factors, one line each.
class QuickMatchView extends StatelessWidget {
  const QuickMatchView(this.result, {super.key});
  final FitResult result;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final f in result.factors)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 92,
                  child: Text(f.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                ),
                SizedBox(
                  width: 44,
                  child: Text(f.known ? '${(f.score! * 100).round()}%' : '–', style: TextStyle(color: muted)),
                ),
                Expanded(
                  child: Text(f.why, style: TextStyle(color: muted)),
                ),
              ],
            ),
          ),
        Text(
          'A quick offline match. Unknown parts are left out; an eligibility blocker caps the score at '
          '$blockedCap%. Assess it with the AI for a full judgement.',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: muted),
        ),
      ],
    );
  }
}

/// A fit assessment, laid out to read top-down.
class FitView extends StatelessWidget {
  const FitView(this.fit, {super.key, this.job});
  final FitAssessment fit;

  /// The job assessed, for "Help me" on each gap.
  final Job? job;

  @override
  Widget build(BuildContext context) {
    final v = _verdicts[fit.verdict] ?? ('Assessed', Status.info);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StatusLabel(v.$2, '${v.$1}: ${fit.fit}%'),
        const SizedBox(height: 8),
        SelectableText(fit.summary),
        if (fit.odds.isNotEmpty) ...[const Subhead('Your chances'), SelectableText(fit.odds)],
        if (fit.matched.isNotEmpty) ...[
          const Subhead('What you meet'),
          Bullets(
            [for (final m in fit.matched) '${str(m['requirement'])}: ${str(m['evidence'])}'],
            icon: Icons.check,
            color: Status.good.color,
          ),
        ],
        if (fit.gaps.isNotEmpty) ...[
          const Subhead('Gaps'),
          for (final g in fit.gaps)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  StatusLabel(
                    (_severity[str(g['severity'])] ?? ('Gap', Status.warning)).$2,
                    '${(_severity[str(g['severity'])] ?? ('Gap', Status.warning)).$1}: ${str(g['requirement'])}',
                  ),
                  if (str(g['mitigation']).isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(left: 20, top: 2),
                      child: SelectableText(str(g['mitigation'])),
                    ),
                  Padding(
                    padding: const EdgeInsets.only(left: 12),
                    child: HelpMeButton(
                      HelpPoint(
                        'help.fit.gap',
                        asks: str(g['requirement']),
                        detail: str(g['mitigation']),
                        jobTitle: job?.title ?? '',
                        employer: job?.company ?? '',
                        advert: job?.description ?? '',
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
        if (fit.redFlags.isNotEmpty) ...[
          const Subhead('Red flags'),
          Bullets(fit.redFlags, icon: Icons.flag_outlined, color: Status.serious.color),
        ],
        if (fit.responsibilities.isNotEmpty) ...[
          const Subhead('Key responsibilities'),
          Bullets(fit.responsibilities),
        ],
        if (fit.salary.isNotEmpty) ...[const Subhead('Pay'), SelectableText(fit.salary)],
        if (fit.employer.isNotEmpty) ...[const Subhead('The employer'), SelectableText(fit.employer)],
        if (fit.keywords.isNotEmpty) ...[
          const Subhead('Keywords your CV needs'),
          Wrap(spacing: 6, runSpacing: 6, children: [for (final k in fit.keywords) StatusPill(k)]),
        ],
        if (fit.tips.isNotEmpty) ...[
          const Subhead('How to apply'),
          Bullets(fit.tips, icon: Icons.lightbulb_outline),
        ],
        if (fit.interviewFocus.isNotEmpty) ...[
          const Subhead('What the interview will probe'),
          Bullets(fit.interviewFocus, icon: Icons.record_voice_over_outlined),
        ],
        SourcesList(SourcesList.of(fit.j['sources'])),
      ],
    );
  }
}
