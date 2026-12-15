/// What a UK job advert means for someone who would need sponsorship: the
/// likely occupation code and its rules (sponsor_rules.dart), the advert's
/// own sponsorship wording (sponsorship_wording.dart), the NHS band, and
/// whether the pay it gives reaches the floors. A pure function; the app
/// shows it on the job page.
library;

import 'eligibility.dart' show sentencesOf;
import 'occupations.dart' show OccupationMatch;
import 'sponsor_rules.dart';
import 'sponsorship_wording.dart';
import 'work_rights.dart' show WorkRights;

/// The route check for one advert.
class SponsorRoute {
  const SponsorRoute({
    required this.rules,
    this.rule,
    this.soc = '',
    this.socTitle = '',
    this.otherCodes = const [],
    this.lines = const [],
    this.wording,
    this.band,
    this.hourly,
  });

  final SponsorRules rules;

  /// The rule for the code the title most likely has, or null.
  final SocRule? rule;
  final String soc, socTitle;

  /// Other codes the title could have (the employer decides).
  final List<String> otherCodes;

  /// Route, band and pay lines, most important first.
  final List<RouteLine> lines;

  /// What the advert itself says about sponsorship, or null.
  final SponsorshipLine? wording;

  /// The NHS band the advert names, or null.
  final String? band;

  /// The hourly rate the advert gives, or null.
  final double? hourly;

  bool get blocked => lines.any((l) => l.tone == RouteTone.blocked);
  bool get isEmpty => rule == null && wording == null && lines.isEmpty;
}

/// The hourly rate in [text] ("£12.90 per hour", "£13.50/hr"), or null.
double? hourlyRateIn(String text) {
  final m = RegExp(
    r'£\s?(\d{1,2}(?:\.\d{1,2})?)\s*(?:-\s*£?\s?(\d{1,2}(?:\.\d{1,2})?)\s*)?(?:per|an|a|p/?|/)\s*(?:hour|hr|h)\b',
    caseSensitive: false,
  ).firstMatch(text);
  if (m == null) return null;
  return double.tryParse(m[1]!);
}

/// The route check for an advert. [socs] are the title's likely SOC 2020
/// codes, best first (from socMatches). Yearly pay is [salaryMin] to
/// [salaryMax] in [currency].
SponsorRoute assessSponsorRoute({
  required String title,
  required String description,
  required List<OccupationMatch> socs,
  required SponsorRules rules,
  required String today,
  String salaryText = '',
  int? salaryMin,
  int? salaryMax,
  String currency = '',
}) {
  final wording = sponsorshipVerdict(sentencesOf('$title\n$description'));
  final withRule = socs.where((m) => rules.ruleFor(m.soc) != null).firstOrNull;
  final rule = withRule == null ? null : rules.ruleFor(withRule.soc);
  final band = nhsBandIn('$title $salaryText') ?? nhsBandIn(description);
  final hourly = hourlyRateIn('$salaryText $description');
  final lines = <RouteLine>[];

  if (rule != null) lines.addAll(routeLines(rule, rules, today: today));
  if (band != null) {
    if (bandLine(band, rule, rules) case final l?) lines.add(l);
  }

  if (rule != null && !rule.closed) {
    // The yearly pay the advert gives, against the floor for the code (or
    // the band's going rate when that is higher).
    final top = salaryMax ?? salaryMin;
    final bandRate = band == null ? null : rules.bandRates[band];
    final floor = [rule.yearFloor ?? 0, bandRate ?? 0].reduce((a, b) => a > b ? a : b);
    if (top != null && floor > 0 && (currency.isEmpty || currency == 'GBP')) {
      if (top < floor) {
        lines.add(
          RouteLine(
            RouteTone.blocked,
            'The advert pays up to ${pounds(top)} a year, below the ${pounds(floor)} this job needs for sponsorship.',
          ),
        );
      }
    }
    if (rule.hourFloor != null && hourly != null) {
      final now = rules.hourlyFloorOn(today);
      final next = rules.nextHourlyFloorAfter(today);
      if (now != null && hourly < now.amount) {
        lines.add(
          RouteLine(
            RouteTone.blocked,
            '${pounds(hourly)} an hour is below the ${pounds(now.amount)} minimum for sponsorship.',
          ),
        );
      } else if (next != null && hourly < next.amount) {
        lines.add(
          RouteLine(
            RouteTone.deadline,
            '${pounds(hourly)} an hour is below the ${pounds(next.amount)} needed from ${ruleDay(next.from)}: '
            'the rate would need to rise by then.',
          ),
        );
      }
    }
  }

  return SponsorRoute(
    rules: rules,
    rule: rule,
    soc: withRule?.soc ?? '',
    socTitle: withRule?.socTitle ?? '',
    otherCodes: [
      for (final m in socs)
        if (m.soc != withRule?.soc) m.soc,
    ],
    lines: lines,
    wording: wording,
    band: band,
    hourly: hourly,
  );
}

/// True when the person would need sponsorship to stay in work in the UK
/// on [today]: no right to work there, or one that ends.
bool needsUkSponsorship(WorkRights rights, String today) =>
    rights.basisIn('GB', today) == null || rights.endingIn('GB', today) != null;
