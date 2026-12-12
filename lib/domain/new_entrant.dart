/// The new-entrant track (sponsorship plan S4): professional jobs a new
/// entrant could be sponsored for, at the new-entrant floor (£33,400 a
/// year, or 70% of the code's going rate when that is higher) in a code
/// that is still open. The conditions of being a new entrant (under 26, a
/// recent Student or Graduate visa, or working towards a professional
/// qualification, registration or chartered status) are the person's to
/// meet; Udyoga only checks the job.
library;

import 'occupations.dart';
import 'routes.dart';
import 'sponsor_rules.dart';

/// Whether one job fits the new-entrant track, and why.
class NewEntrantFit {
  const NewEntrantFit({required this.fits, required this.why, this.soc = '', this.floor});
  final bool fits;
  final String why, soc;

  /// The floor a year the job's pay was held against.
  final int? floor;
}

/// The fit of a job with [title] and yearly pay [salaryMin] to [salaryMax]
/// (the top of a range counts) in [country]. [rules] defaults to the
/// shipped sponsorship rules once loaded; [uk] to the shipped UK rates.
NewEntrantFit newEntrantFit({
  required String title,
  int? salaryMin,
  int? salaryMax,
  String currency = '',
  String country = '',
  SponsorRules? rules,
  UkRules? uk,
}) {
  if (country.isNotEmpty && country != 'GB') {
    return const NewEntrantFit(fits: false, why: 'Not a UK job.');
  }
  if (currency.isNotEmpty && currency.toUpperCase() != 'GBP') {
    return const NewEntrantFit(fits: false, why: 'Pay is not in pounds.');
  }
  final pay = salaryMax ?? salaryMin;
  if (pay == null) return const NewEntrantFit(fits: false, why: 'The advert gives no yearly pay.');
  final soc = socMatches(title, limit: 1).firstOrNull?.soc ?? '';
  if (soc.isEmpty) return const NewEntrantFit(fits: false, why: 'No occupation code found for the title.');
  final r = rules ?? loadedSponsorRules;
  final rule = r?.ruleFor(soc);
  if (rule != null && rule.closed) {
    return NewEntrantFit(fits: false, soc: soc, why: '$soc is closed to new applicants.');
  }
  if (rule != null && rule.switchOnly) {
    return NewEntrantFit(fits: false, soc: soc, why: '$soc is only open as a switch from inside the UK.');
  }
  final t = ukThreshold(soc, uk ?? shippedUkRules);
  if (t != null && t.newEntrantFloor == null) {
    return NewEntrantFit(fits: false, soc: soc, why: '$soc is not eligible for Skilled Worker.');
  }
  if (t == null && rule == null) {
    return NewEntrantFit(fits: false, soc: soc, why: 'Udyoga has no pay rates for $soc.');
  }
  final base = r?.newEntrantFloor ?? 33400;
  final floor = [base, ?t?.newEntrantFloor].reduce((a, b) => a > b ? a : b);
  return pay >= floor
      ? NewEntrantFit(
          fits: true,
          soc: soc,
          floor: floor,
          why: '$soc, pay reaches the new-entrant floor of £$floor.',
        )
      : NewEntrantFit(
          fits: false,
          soc: soc,
          floor: floor,
          why: '$soc, pay is below the new-entrant floor of £$floor.',
        );
}
