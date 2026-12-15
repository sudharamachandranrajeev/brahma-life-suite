import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../db/database.dart';
import '../domain/occupations.dart';
import '../domain/sponsor_route.dart';
import '../domain/sponsor_rules.dart';
import '../domain/sponsorship_wording.dart';
import '../domain/switch_path.dart';
import 'common.dart';
import 'kit/kit.dart';
import 'switch_path_page.dart';

Status routeStatus(RouteTone t) => switch (t) {
  RouteTone.blocked => Status.serious,
  RouteTone.deadline => Status.warning,
  RouteTone.condition => Status.info,
  RouteTone.info => Status.info,
};

/// "Rules checked on 8 Dec 2026", amber once the rules are over 90 days old.
class RulesCheckedPill extends StatelessWidget {
  const RulesCheckedPill(this.rules, {super.key});
  final SponsorRules rules;

  @override
  Widget build(BuildContext context) {
    final stale = rules.staleOn(today());
    return Tooltip(
      message: stale
          ? 'These rules were checked more than ${rules.reviewAfterDays} days ago and may have changed. '
                'Check GOV.UK, or update Udyoga.'
          : 'Checked against the Immigration Rules and GOV.UK guidance on that day. Not legal advice.',
      child: StatusPill(
        stale
            ? 'Rules checked on ${ruleDay(rules.checkedOn)}: may be out of date'
            : 'Rules checked on ${ruleDay(rules.checkedOn)}',
        status: stale ? Status.warning : Status.info,
        icon: stale ? Icons.history : Icons.fact_check_outlined,
      ),
    );
  }
}

/// The sponsorship route for a UK job, for someone who would need a visa:
/// the likely occupation code and its rules, what the advert says, the
/// NHS band and the pay floors. Nothing for people with a lasting right
/// to work in the UK, or for jobs elsewhere.
class SponsorRouteCard extends ConsumerWidget {
  const SponsorRouteCard(this.job, {super.key});
  final Job job;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (job.country.isNotEmpty && job.country != 'GB') return const SizedBox.shrink();
    final p = ref.watch(profileProvider).value;
    final rules = ref.watch(sponsorRulesProvider).value;
    if (p == null || rules == null) return const SizedBox.shrink();
    final now = today();
    if (!needsUkSponsorship(p.rights, now)) return const SizedBox.shrink();
    final r = assessSponsorRoute(
      title: job.title,
      description: job.description,
      socs: socMatches(job.title),
      rules: rules,
      today: now,
      salaryText: job.salaryText,
      salaryMin: job.salaryMin,
      salaryMax: job.salaryMax,
      currency: job.currency,
    );
    if (r.isEmpty) return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final rule = r.rule;
    return SectionCard(
      title: r.blocked ? 'Sponsorship: this job may not qualify' : 'Sponsorship route',
      hint: 'job.sponsorRoute',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(spacing: 8, runSpacing: 4, children: [RulesCheckedPill(rules)]),
          const SizedBox(height: 8),
          if (rule != null)
            Text(
              'Likely occupation code: ${r.soc} ${r.socTitle.isEmpty ? rule.title : r.socTitle}'
              '${r.otherCodes.isEmpty ? '' : ' (could also be ${r.otherCodes.join(', ')})'}. '
              'The employer decides the code.',
              style: t.bodyMedium,
            ),
          if (r.wording case final w?) ...[
            const SizedBox(height: 8),
            StatusLabel(_wordingStatus(w.wording), w.wording.label),
            SelectableText('"${w.quote}"', style: t.bodyMedium?.copyWith(fontStyle: FontStyle.italic)),
            Text(sponsorshipMeaning(w.wording), style: t.bodySmall?.copyWith(color: muted)),
          ],
          if (r.lines.isNotEmpty) const SizedBox(height: 8),
          for (final l in r.lines)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: StatusLabel(routeStatus(l.tone), l.text),
            ),
          if (rule != null)
            for (final u in rule.unconfirmed)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text('Not settled yet: $u.', style: t.bodySmall?.copyWith(color: muted)),
              ),
          if (r.soc == '6135' || r.soc == '6136') ...[
            Text(switchPrompt(rules), style: t.bodyMedium),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const ValueKey('job.trackSwitch'),
                onPressed: () => editSwitchPath(
                  context,
                  ref,
                  null,
                  from: SwitchPath(
                    id: '',
                    employer: job.company,
                    jobTitle: job.title,
                    soc: r.soc,
                    hourlyRate: hourlyRateIn('${job.salaryText} ${job.description}'),
                  ),
                ),
                icon: const Icon(Icons.swap_horiz),
                label: const Text('Track a switch with this job'),
              ),
            ),
          ],
          if (rule != null && rule.sourceUrl.isNotEmpty)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => openLink(context, rule.sourceUrl),
                icon: const Icon(Icons.open_in_new, size: 18),
                label: Text(rule.sourceTitle.isEmpty ? 'The rule on GOV.UK' : rule.sourceTitle),
              ),
            ),
          Text(
            'A guide from the published rules, not legal advice. For your own case, ask a regulated '
            'immigration adviser (OISC) or solicitor.',
            style: t.bodySmall?.copyWith(color: muted),
          ),
        ],
      ),
    );
  }
}

Status _wordingStatus(SponsorshipWording w) => switch (w) {
  SponsorshipWording.refusal => Status.serious,
  SponsorshipWording.conditional || SponsorshipWording.maybeNot => Status.warning,
  SponsorshipWording.ukBasedOnly || SponsorshipWording.offer => Status.good,
  SponsorshipWording.boilerplate || SponsorshipWording.none => Status.info,
};
