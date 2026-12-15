import 'dart:convert';
import 'dart:typed_data';

import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/case_checks.dart';
import '../app/navigation.dart';
import '../app/providers.dart';
import '../db/database.dart';
import '../domain/activity.dart';
import '../domain/case_study.dart';
import '../domain/search_plans.dart';
import 'activity_ui.dart';
import 'common.dart';
import 'kit/kit.dart';
import 'search_plans_view.dart' show editSearchPlan;

/// The case study as the page and Today show it, from the records.
typedef CaseView = ({CaseStudy study, List<CaseStepStatus> steps, CaseWeek week, SearchPlan? plan});

final caseViewProvider = FutureProvider<CaseView>((ref) async {
  final study = await ref.watch(caseStudyProvider.future);
  final plans = await ref.watch(searchPlansProvider.future);
  final runs = await ref.watch(planRunsProvider.future);
  final activity = await ref.watch(activityProvider.future);
  final events = await ref.watch(eventsProvider.future);
  final facts = caseFacts(
    c: study,
    plans: plans,
    planRun: runs[casePlanId],
    jobs: await ref.watch(jobsProvider.future),
    applications: await ref.watch(applicationsProvider.future),
    events: events,
    practice: await ref.watch(practiceProvider.future),
    steps: activity,
  );
  final steps = caseSteps(facts);
  return (
    study: study,
    steps: steps,
    week: caseWeek(c: study, steps: activity, events: events, status: steps, now: DateTime.now()),
    plan: facts.plan,
  );
});

/// The guided case: jobs within 60 minutes of Letchworth Garden City by
/// train and bus at peak, each step's status from the records, with Do this
/// now, the update checks, and Export.
class CaseStudyPage extends ConsumerStatefulWidget {
  const CaseStudyPage({super.key});

  @override
  ConsumerState<CaseStudyPage> createState() => _CaseStudyPageState();
}

class _CaseStudyPageState extends ConsumerState<CaseStudyPage> {
  /// Steps already offered feedback on this visit.
  final _asked = <CaseStep>{};

  @override
  Widget build(BuildContext context) {
    final view = ref.watch(caseViewProvider);
    ref.listen(caseViewProvider, (_, next) {
      if (next.value case final v?) _markFinished(v);
    });
    return PageScaffold(
      title: 'Case study',
      actions: [
        IconButton(
          key: const ValueKey('case.export'),
          tooltip: 'Export case study',
          icon: const Icon(Icons.ios_share),
          onPressed: view.value == null || view.value!.study.state == CaseState.notStarted
              ? null
              : () => _export(view.value!),
        ),
      ],
      children: [AsyncView(view, builder: (v) => _body(context, v))],
    );
  }

  Widget _body(BuildContext context, CaseView v) {
    final s = v.study;
    final check = ref.watch(caseCheckProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionCard(
          title: caseTitle,
          trailing: StatusPill(switch (s.state) {
            CaseState.active => 'Running',
            CaseState.paused => 'Paused',
            CaseState.ended => 'Ended',
            CaseState.notStarted => 'Not started',
          }, status: s.active ? Status.good : Status.info),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'One job search followed from start to finish, step by step. Each step\'s status comes from '
                'your own records, so it is always up to date. Do this now opens the page that does the step.',
              ),
              if (s.started != null) ...[
                const SizedBox(height: 8),
                Text(
                  'Started ${niceDate(s.started!)}${s.ended == null ? '' : ', ended ${niceDate(s.ended!)}'}.',
                ),
              ],
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (s.state == CaseState.notStarted || s.state == CaseState.ended)
                    FilledButton.icon(
                      key: const ValueKey('case.start'),
                      onPressed: () => ref.mutate((x) => x.book.startCase(today: today())),
                      icon: const Icon(Icons.play_arrow),
                      label: Text(s.state == CaseState.ended ? 'Start again' : 'Start the case study'),
                    ),
                  if (s.state == CaseState.paused)
                    FilledButton.icon(
                      key: const ValueKey('case.resume'),
                      onPressed: () => ref.mutate((x) => x.book.resumeCase()),
                      icon: const Icon(Icons.play_arrow),
                      label: const Text('Resume'),
                    ),
                  if (s.active)
                    OutlinedButton.icon(
                      key: const ValueKey('case.pause'),
                      onPressed: () => ref.mutate((x) => x.book.pauseCase()),
                      icon: const Icon(Icons.pause),
                      label: const Text('Pause'),
                    ),
                  if (s.active || s.state == CaseState.paused)
                    TextButton.icon(
                      key: const ValueKey('case.end'),
                      onPressed: () async {
                        final ok = await confirm(
                          context,
                          title: 'End the case study?',
                          message:
                              'Its search plan is paused and the morning and evening checks stop. Your jobs, '
                              'applications and journal stay, and you can still export the case study.',
                          action: 'End it',
                        );
                        if (ok) await ref.mutate((x) => x.book.endCase(today: today()));
                      },
                      icon: const Icon(Icons.stop_circle_outlined),
                      label: const Text('End'),
                    ),
                ],
              ),
              if (s.state == CaseState.paused)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                    'Paused: the case\'s search plan and its morning and evening checks do not run. Mail is '
                    'still checked hourly, as it is without the case.',
                  ),
                ),
            ],
          ),
        ),
        const SectionCard(title: 'What the search plan can and cannot do', child: Text(casePlanLimits)),
        SectionCard(
          title: 'Employer update checks',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Mail is checked every hour while Udyoga is open. Job sites, the employers you watch and the '
                'pages you watch are checked twice a day, at 08:00 and 18:00 (or as soon as Udyoga opens after '
                'that). Sign-in portals are not read automatically: open them from the application. Each check '
                'is added to the Journal with counts only.',
              ),
              const SizedBox(height: 8),
              Text(_checkLine(ref.watch(caseLastCheckProvider).value, s.active)),
              if (check.status.isNotEmpty) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    if (check.running)
                      const Padding(
                        padding: EdgeInsets.only(right: 12),
                        child: SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                    Expanded(
                      child: Text(
                        check.status,
                        style: check.failed ? TextStyle(color: Theme.of(context).colorScheme.error) : null,
                      ),
                    ),
                    if (check.failed)
                      TextButton(
                        onPressed: () => ref.read(caseCheckProvider.notifier).checkNow(),
                        child: const Text('Retry'),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.tonalIcon(
                  key: const ValueKey('case.checkNow'),
                  onPressed: s.active && !check.running
                      ? () => ref.read(caseCheckProvider.notifier).checkNow()
                      : null,
                  icon: const Icon(Icons.sync),
                  label: const Text('Check now'),
                ),
              ),
            ],
          ),
        ),
        if (s.state != CaseState.notStarted) SectionCard(title: 'This week', child: CaseWeekSummary(v.week)),
        for (final (n, st) in v.steps.indexed) _stepCard(context, n + 1, st, v),
      ],
    );
  }

  String _checkLine(DateTime? last, bool active) {
    final now = DateTime.now();
    final next = nextCheckSlot(now);
    return [
      last == null
          ? 'No morning or evening check yet on this device.'
          : 'Last check ${niceDateTime(last.toIso8601String())}.',
      if (active)
        'Next check ${next.day == now.day ? 'today' : 'tomorrow'} at ${next.hour.toString().padLeft(2, '0')}:00.'
      else
        'The checks run only while the case study runs.',
    ].join(' ');
  }

  Widget _stepCard(BuildContext context, int n, CaseStepStatus st, CaseView v) {
    final (label, status) = switch (st.state) {
      CaseStepState.done => ('Done', Status.good),
      CaseStepState.underway => ('Under way', Status.warning),
      CaseStepState.notStarted => ('Not started', Status.info),
    };
    return SectionCard(
      title: '$n. ${st.step.title}',
      trailing: StatusPill(label, status: status),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(st.summary, key: ValueKey('case.step.${st.step.name}')),
          const SizedBox(height: 4),
          Text(
            '${st.step.what} ${st.step.why}',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
          if (st.state != CaseStepState.done || st.step == CaseStep.checks) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.tonal(
                key: ValueKey('case.do.${st.step.name}'),
                onPressed: v.study.active || st.step == CaseStep.plan ? () => _doNow(st.step, v) : null,
                child: const Text('Do this now'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _doNow(CaseStep step, CaseView v) async {
    switch (step) {
      case CaseStep.plan:
        if (!v.study.active) await ref.mutate((x) => x.book.startCase(today: today()));
        final plan = (await ref.read(sessionProvider).book.searchPlans())
            .where((p) => p.id == casePlanId)
            .firstOrNull;
        if (mounted) await editSearchPlan(context, ref, plan ?? caseSearchPlan());
      case CaseStep.find:
        goToPage(ref, 'jobs');
      case CaseStep.apply || CaseStep.followUp || CaseStep.placement:
        goToPage(ref, 'applications');
      case CaseStep.practice:
        goToPage(ref, 'interview');
      case CaseStep.feedback:
        goToPage(ref, 'journal');
      case CaseStep.checks:
        await ref.read(caseCheckProvider.notifier).checkNow();
    }
  }

  /// Logs a step of the case once it is done, and asks how it went.
  Future<void> _markFinished(CaseView v) async {
    if (!v.study.active) return;
    final logged = {for (final s in ref.read(activityProvider).value ?? const <ActivityStep>[]) s.id};
    for (final st in v.steps) {
      if (st.state != CaseStepState.done || _asked.contains(st.step)) continue;
      final id = 'case.done.${v.study.started}.${st.step.name}';
      _asked.add(st.step);
      if (logged.contains(id)) continue;
      await ref.mutate(
        (x) => x.book.addStep(
          ActivityKind.other,
          'Case study: ${st.step.title} done',
          detail: st.summary,
          id: id,
        ),
      );
      if (mounted) askFeedback(context, id, question: 'How did "${st.step.title}" go?');
      return;
    }
  }

  Future<void> _export(CaseView v) async {
    final steps = await ref.read(activityProvider.future);
    final apps = {for (final a in await ref.read(applicationsProvider.future)) a.id: applicationLabel(a)};
    if (!mounted) return;
    await shareBytes(
      context,
      'udyoga-case-study-${today()}.md',
      Uint8List.fromList(
        utf8.encode(
          caseStudyMarkdown(c: v.study, status: v.steps, week: v.week, steps: steps, applications: apps),
        ),
      ),
      mime: 'text/markdown',
    );
  }
}

/// The week's steps, replies, interviews and next best action.
class CaseWeekSummary extends StatelessWidget {
  const CaseWeekSummary(this.week, {super.key});
  final CaseWeek week;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          StatusPill('${week.steps} ${week.steps == 1 ? 'step' : 'steps'} done', status: Status.info),
          StatusPill('${week.replies} ${week.replies == 1 ? 'reply' : 'replies'}', status: Status.info),
          StatusPill(
            '${week.interviews} ${week.interviews == 1 ? 'interview' : 'interviews'}',
            status: week.interviews > 0 ? Status.good : Status.info,
          ),
        ],
      ),
      const SizedBox(height: 8),
      Text('Next: ${week.next}', key: const ValueKey('case.next')),
    ],
  );
}

/// The case study's week on Today, while it runs.
class CaseWeekCard extends ConsumerWidget {
  const CaseWeekCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ref.watch(caseViewProvider).value;
    if (v == null || !v.study.active) return const SizedBox.shrink();
    return SectionCard(
      title: 'Case study this week',
      trailing: TextButton(onPressed: () => goToPage(ref, 'case-study'), child: const Text('Open')),
      child: CaseWeekSummary(v.week),
    );
  }
}
