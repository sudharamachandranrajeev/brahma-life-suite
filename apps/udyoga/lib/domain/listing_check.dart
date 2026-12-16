import 'package:brahma_core/brahma_core.dart' show daysBetween;

import '../db/database.dart';

/// What to know about a listing before applying: whether it comes from an
/// official NHS or HSC site, and anything that says it is closed, stale or
/// not what it claims.
class ListingCheck {
  const ListingCheck({this.official = false, this.problems = const [], this.cautions = const []});

  /// From NHS Jobs, HSC Jobs, a trust's own site or its recruitment system.
  final bool official;

  /// Reasons not to apply (closed).
  final List<String> problems;

  /// Reasons to check before applying.
  final List<String> cautions;

  bool get clear => problems.isEmpty && cautions.isEmpty;
}

/// Sites NHS and HSC employers advertise and take applications on.
const _officialHosts = [
  'jobs.nhs.uk',
  'nhs.uk',
  'jobs.hscni.net',
  'hscni.net',
  'healthjobsuk.com',
  'trac.jobs',
  'jobtrain.co.uk',
];

bool officialSite(String url) {
  final host = Uri.tryParse(url)?.host.toLowerCase() ?? '';
  return host.isNotEmpty && _officialHosts.any((h) => host == h || host.endsWith('.$h'));
}

/// Whether [url] is a single job advert (NHS Jobs, Trac, LinkedIn, Indeed,
/// a trust's vacancy page…), not a search or a careers home page. The same
/// rule as Vidya's, which leaves adverts out of courses.
bool isJobAdvert(String url) {
  final u = Uri.tryParse(url.trim());
  if (u == null || u.host.isEmpty) return false;
  final host = u.host.toLowerCase();
  final path = u.path.toLowerCase();
  final query = u.query.toLowerCase();
  bool on(String h) => host == h || host.endsWith('.$h');
  if (on('jobs.nhs.uk')) return path.contains('/jobadvert/') || path.contains('/vacancy/');
  if (on('linkedin.com')) return path.startsWith('/jobs/view/');
  if (host.contains('indeed.')) return path.startsWith('/viewjob') || RegExp(r'(^|&)jk=').hasMatch(query);
  if (on('trac.jobs')) return path.contains('/job-advert/') || path.contains('/job/');
  if (on('healthjobsuk.com')) return path.startsWith('/job/');
  if (on('findajob.dwp.gov.uk')) return path.startsWith('/details/');
  if (on('civilservicejobs.service.gov.uk')) return RegExp(r'(^|&)jcode=').hasMatch(query);
  if (RegExp(r'(^|&)(jobid|vacancyid|vacancy_id|job_id)=\w').hasMatch(query)) return true;
  // ".../job/12345", ".../vacancy/abc-12345", ".../job/jobdetail"
  return RegExp(r'/(job|jobs|vacancy|vacancies)/(jobdetail|job-detail|details?/|view/|[^/?#]*\d{4,})')
      .hasMatch(path);
}

/// Signs from job-scam warnings: paying to apply, talking on a messaging app,
/// handing over bank details, a personal email address.
final _signs = <(RegExp, String)>[
  (
    RegExp(
      r'\b(upfront|registration|training|admin(istration)?|processing|application) (fee|payment|charge)\b'
      r'|\bpay (a |an |the |your )?(fee|deposit)\b',
      caseSensitive: false,
    ),
    'It mentions a fee. Genuine employers do not ask you to pay to apply, or for training up front.',
  ),
  (
    RegExp(r'\b(whats ?app|telegram)\b', caseSensitive: false),
    'It asks you to talk on a messaging app. NHS and HSC employers use their own sites and work email.',
  ),
  (
    RegExp(r'\bbank (details|account)\b|\bsort code\b|\bnational insurance number\b', caseSensitive: false),
    'It asks for bank or National Insurance details. Give them only after a written offer from an employer you have checked.',
  ),
  (
    RegExp(r'@(gmail|googlemail|hotmail|yahoo|outlook|live|aol)\.', caseSensitive: false),
    'The contact is a personal email address, not the employer\'s.',
  ),
];

ListingCheck checkListing(Job j, {required String today}) {
  final official = j.source == 'nhs' || officialSite(j.url);
  final problems = <String>[];
  final cautions = <String>[];
  final closing = j.closing;
  if (closing != null && closing.compareTo(today) < 0) {
    problems.add('Closed on $closing.');
  }
  final since = j.posted ?? j.found;
  if (closing == null && since.length >= 10 && daysBetween(since.substring(0, 10), today) > 30) {
    cautions.add(
      'Listed over a month ago with no closing date, so it may be filled. NHS adverts can close early once '
      'enough people apply.',
    );
  }
  if (!official) {
    final text = '${j.title}\n${j.company}\n${j.description}';
    for (final (re, warning) in _signs) {
      if (re.hasMatch(text)) cautions.add(warning);
    }
    if (RegExp(r'\b(NHS|HSC)\b').hasMatch(text)) {
      cautions.add(
        'It names the NHS or HSC but is not on their sites. Find the same job on NHS Jobs, HSC Jobs or the '
        'trust\'s own site and apply there.',
      );
    }
  }
  return ListingCheck(official: official, problems: problems, cautions: cautions);
}
