import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../domain/json.dart';
import '../domain/sponsor_rules.dart';
import '../domain/switch_path.dart';
import 'common.dart';
import 'sponsor_route_view.dart' show RulesCheckedPill;

Status _status(SwitchTone t) => switch (t) {
  SwitchTone.ok => Status.good,
  SwitchTone.warning => Status.warning,
  SwitchTone.blocked => Status.serious,
  SwitchTone.unknown => Status.info,
};

/// The care worker switch plans, each with its dates, checks and checklist.
class SwitchPathPage extends ConsumerWidget {
  const SwitchPathPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plans = ref.watch(switchPlansProvider);
    final rules = ref.watch(sponsorRulesProvider).value;
    return Scaffold(
      appBar: AppBar(title: const Text('Care worker switch')),
      floatingActionButton: FloatingActionButton.extended(
        key: const ValueKey('switch.add'),
        onPressed: () => editSwitchPath(context, ref, null),
        icon: const Icon(Icons.add),
        label: const Text('Add a care job'),
      ),
      body: SafeArea(
        child: AsyncView(
          plans,
          builder: (list) => ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            children: [
              const Text(
                'Already in the UK and working in care? After three months with the same employer, it can '
                'sponsor you to switch to a Health and Care visa as a care worker (6135) or senior care '
                'worker (6136). Add the job to see the dates and what to check.',
              ),
              if (rules != null) ...[
                const SizedBox(height: 8),
                Wrap(children: [RulesCheckedPill(rules)]),
              ],
              const SizedBox(height: 12),
              if (list.isEmpty)
                const Text('No care job added yet.')
              else
                for (final p in list) SwitchPlanCard(p),
            ],
          ),
        ),
      ),
    );
  }
}

/// One plan: dates, live checks, checklist and the settlement note.
class SwitchPlanCard extends ConsumerWidget {
  const SwitchPlanCard(this.plan, {super.key});
  final SwitchPlan plan;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = plan.path;
    final t = Theme.of(context).textTheme;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return SectionCard(
      title: p.jobTitle.isEmpty ? p.employer : '${p.jobTitle} · ${p.employer}',
      hint: 'switch.plan',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Edit',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => editSwitchPath(context, ref, p),
          ),
          IconButton(
            tooltip: 'Remove',
            icon: const Icon(Icons.delete_outline),
            onPressed: () => ref.mutate((s) => s.book.removeSwitchPath(p.id)),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Dates', style: t.titleSmall),
          _DateLine('Job started', p.started == null ? 'not yet' : niceDate(p.started!)),
          if (plan.cosFrom case final c?) _DateLine('Certificate possible from', niceDate(c)),
          if (p.started == null) _DateLine('Latest start that still works', niceDate(plan.latestStart)),
          _DateLine('Apply by', '${niceDate(plan.applyBy)} (${plan.applyByWhy})'),
          const SizedBox(height: 8),
          Text('Checks', style: t.titleSmall),
          for (final c in plan.checks)
            Padding(padding: const EdgeInsets.only(bottom: 4), child: StatusLabel(_status(c.tone), c.text)),
          const SizedBox(height: 8),
          Text('Checklist', style: t.titleSmall),
          for (final i in switchChecklist)
            CheckboxListTile(
              key: ValueKey('switch.${p.id}.${i.id}'),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: p.done.containsKey(i.id),
              title: Text(i.title),
              subtitle: Text([i.detail, if (p.done[i.id] case final d?) 'Done ${niceDate(d)}.'].join(' ')),
              onChanged: (v) =>
                  ref.mutate((s) => s.book.markSwitchItem(p.id, i.id, v == true ? today() : null)),
            ),
          const SizedBox(height: 8),
          Text(switchSettlementNote, style: t.bodySmall?.copyWith(color: muted)),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => openLink(context, switchAdviceUrl),
              icon: const Icon(Icons.open_in_new, size: 18),
              label: const Text('Find a regulated immigration adviser'),
            ),
          ),
        ],
      ),
    );
  }
}

class _DateLine extends StatelessWidget {
  const _DateLine(this.label, this.value);
  final String label, value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 2),
    child: Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '$label: ',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          TextSpan(text: value),
        ],
      ),
    ),
  );
}

String _num(double? n) => n == null ? '' : (n == n.roundToDouble() ? '${n.round()}' : '$n');

/// Adds a plan, or edits [p]. [from] fills a new one (a job's employer,
/// title, rate and hours).
Future<void> editSwitchPath(BuildContext context, WidgetRef ref, SwitchPath? p, {SwitchPath? from}) async {
  final base = p ?? from ?? const SwitchPath(id: '', employer: '');
  final employer = TextEditingController(text: base.employer);
  final title = TextEditingController(text: base.jobTitle);
  final started = TextEditingController(text: base.started ?? '');
  final hours = TextEditingController(text: _num(base.weeklyHours));
  final rate = TextEditingController(text: _num(base.hourlyRate));
  var soc = base.soc == '6136' ? '6136' : '6135';
  var contract = base.contract;
  await showFormDialog(
    context,
    title: p == null ? 'Add a care job' : 'Edit the care job',
    fields: (setState) => [
      Field(employer, 'Employer', autofocus: p == null),
      Field(title, 'Job title', hint: 'Care Assistant'),
      Choice<String>(
        label: 'Occupation code',
        value: soc,
        options: const {'6135': '6135 Care worker or home carer', '6136': '6136 Senior care worker'},
        onChanged: (v) => setState(() => soc = v),
      ),
      Field(started, 'Start date', hint: 'yyyy-mm-dd', helper: 'Leave empty while the job is only planned'),
      Choice<String>(
        label: 'Contract',
        value: contract,
        options: SwitchContract.labels,
        onChanged: (v) => setState(() => contract = v),
      ),
      Field(hours, 'Guaranteed hours a week', number: true),
      Field(rate, 'Hourly rate', number: true, prefix: '£'),
    ],
    onSave: () async {
      if (employer.text.trim().isEmpty) return 'Add the employer.';
      final day = started.text.trim();
      if (day.isNotEmpty && !isDay(day)) return 'Write the start date as yyyy-mm-dd.';
      final h = double.tryParse(hours.text.trim()), r = double.tryParse(rate.text.trim().replaceAll('£', ''));
      if (hours.text.trim().isNotEmpty && (h == null || h <= 0)) return 'Hours must be a number.';
      if (rate.text.trim().isNotEmpty && (r == null || r <= 0)) return 'The rate must be a number.';
      await ref.mutate(
        (s) => s.book.saveSwitchPath(
          SwitchPath(
            id: p?.id ?? '',
            employer: employer.text,
            jobTitle: title.text,
            soc: soc,
            started: day.isEmpty ? null : day,
            weeklyHours: h,
            hourlyRate: r,
            contract: contract,
            done: p?.done ?? const {},
            notes: p?.notes ?? '',
            created: p?.created ?? '',
          ),
        ),
      );
      return null;
    },
  );
}

/// Today's line for the plans: the nearest date and any problem.
class SwitchTodayCard extends ConsumerWidget {
  const SwitchTodayCard(this.plans, {super.key});
  final List<SwitchPlan> plans;

  @override
  Widget build(BuildContext context, WidgetRef ref) => SectionCard(
    title: 'Care worker switch',
    hint: 'today.switch',
    child: Column(
      children: [
        for (final plan in plans)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              plan.blocked ? Icons.report_outlined : Icons.swap_horiz,
              color: plan.blocked ? Theme.of(context).colorScheme.error : null,
            ),
            title: Text(plan.path.employer),
            subtitle: Text(
              [
                if (plan.cosFrom case final c?) 'Certificate possible from ${niceDate(c)}',
                'apply by ${niceDate(plan.applyBy)}',
                if (plan.blocked) plan.checks.firstWhere((c) => c.tone == SwitchTone.blocked).text,
                if (!plan.blocked && plan.todo.isNotEmpty)
                  '${plan.todo.length} of ${switchChecklist.length} checklist items to do',
              ].join(' · '),
            ),
            onTap: () =>
                Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SwitchPathPage())),
          ),
      ],
    ),
  );
}

/// A one-line pointer for job pages of care jobs: track this job as a
/// switch.
String switchPrompt(SponsorRules rules) =>
    'Working here already, or about to? Track the three months and the '
    '${ruleDay(rules.careSwitchLastDay)} deadline as a switch plan.';
