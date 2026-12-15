/// Whether an employer can sponsor a care worker, from three public
/// sources: the Home Office register (licensed, A or B rated), CQC
/// (registered for a regulated care activity) and, with the person's own
/// key, Companies House (active, when incorporated). A care worker visa
/// needs all of them: since 22 July 2025 a sponsor in England must be
/// registered with CQC and carrying on a regulated activity.
library;

import 'companies_house.dart';
import 'cqc.dart';
import 'occupations.dart' show OccupationMatch;
import 'sponsors.dart';

/// Care worker and senior care worker codes, the ones that need CQC.
const careWorkerCodes = {'6135', '6136'};

final _careTitle = RegExp(
  r'\b(?:care|support)\s+(?:worker|assistant)\b|\bhome\s+carer\b|\bcarers?\b|\bdomiciliary\b|\bcare\s+giver\b',
  caseSensitive: false,
);

/// True for a care worker job: the title codes as 6135/6136 or reads as one.
bool isCareJob(String title, List<OccupationMatch> socs) =>
    socs.take(2).any((m) => careWorkerCodes.contains(m.soc)) || (socs.isEmpty && _careTitle.hasMatch(title));

/// Can this employer sponsor a care worker?
enum CanSponsorCare {
  yes('Can sponsor care workers: yes'),
  no('Can sponsor care workers: no'),
  unclear('Can sponsor care workers: unclear');

  const CanSponsorCare(this.label);
  final String label;
}

/// What the three sources say about one employer.
class EmployerCheck {
  const EmployerCheck({this.sponsor, this.cqc, this.company, this.careJob = false});

  /// On the sponsor register, or null.
  final Sponsor? sponsor;

  /// The CQC match, or null when the CQC data is not on this device.
  final CqcMatch? cqc;

  /// Companies House, or null (no key, or not found).
  final CompanyFacts? company;
  final bool careJob;

  bool get licensed => sponsor != null;

  /// A sponsor with no CQC registration found for a care job: it cannot
  /// sponsor a care worker in England.
  bool get redFlag => careJob && sponsor != null && cqc != null && !cqc!.found;

  CanSponsorCare get canSponsorCare {
    final s = sponsor;
    if (s == null || s.bRated || !s.skilledWorker) return CanSponsorCare.no;
    if (company != null && !company!.active) return CanSponsorCare.no;
    final c = cqc;
    if (c == null) return CanSponsorCare.unclear;
    if (!c.found) return CanSponsorCare.no;
    if (!c.kind.confirmed) return CanSponsorCare.unclear;
    return c.careActivity ? CanSponsorCare.yes : CanSponsorCare.no;
  }

  /// Plain reasons for [canSponsorCare], most important first.
  List<String> get reasons {
    final s = sponsor;
    final c = cqc;
    return [
      if (s == null) 'Not on the Home Office register of licensed sponsors.',
      if (s != null && !s.skilledWorker)
        'Licensed, but not for Skilled Worker (which covers Health and Care).',
      if (s != null && s.bRated) 'B-rated: a sponsor on an action plan cannot assign new certificates.',
      if (company != null && !company!.active) 'Companies House lists the company as ${company!.status}.',
      if (c == null) 'Download the CQC data in Settings to check its CQC registration.',
      if (c != null && !c.found)
        'No CQC registration found under this name. In England a care worker sponsor must be registered '
            'with CQC for a regulated activity.',
      if (c != null && c.found && !c.kind.confirmed)
        '${c.kind.label} ("${c.providerName}"): check it is the same organisation.',
      if (c != null && c.found && c.kind.confirmed && !c.careActivity)
        'Registered with CQC, but not for personal care, care-home accommodation or nursing care.',
      if (c != null && c.found && c.active.isEmpty) 'Every CQC location under this provider is dormant.',
    ];
  }
}

/// The employer's check from the three sources. [area] holds the local
/// authorities for the CQC match.
Future<EmployerCheck> checkEmployer({
  required String employer,
  required SponsorRegister? register,
  required CqcStore? cqc,
  required Set<String> area,
  CompaniesHouse? companiesHouse,
  bool careJob = false,
}) async {
  final sponsor = register?.lookup(employer);
  CqcMatch? match;
  if (cqc != null && (await cqc.status()).ready) {
    match = await matchCqc(cqc, sponsor?.name ?? employer, area);
  }
  CompanyFacts? company;
  if (companiesHouse != null) {
    try {
      // Only a confirmed match's number is surely this employer's.
      final number = match != null && match.kind.confirmed ? match.companiesHouse : '';
      company = number.isNotEmpty
          ? await companiesHouse.company(number)
          : await companiesHouse.find(sponsor?.name ?? employer, reduce: cqcKey);
    } on Object {
      // Companies House is optional; the badge shows what it has.
    }
  }
  return EmployerCheck(sponsor: sponsor, cqc: match, company: company, careJob: careJob);
}
