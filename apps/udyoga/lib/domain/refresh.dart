import 'dart:math' as math;

import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:drift/drift.dart' show BooleanExpressionOperators;
import 'package:http/http.dart' as http;

import 'activity.dart';
import 'advisor.dart';
import 'ats.dart';
import 'book.dart';
import 'career_file_sync.dart';
import 'career_maps.dart';
import 'cqc.dart';
import 'employers.dart';
import 'feeds.dart';
import 'insights.dart';
import 'licence_watch.dart';
import 'json.dart';
import 'profile.dart';
import 'recipes.dart';
import 'role_search.dart';
import 'route_refresh.dart';
import 'polite.dart';
import 'saved_searches.dart';
import 'search_plans.dart';
import 'site_watch.dart';
import 'sponsors.dart';
import 'expiry.dart';

/// A new post the site watch found, for the report and the notification.
typedef SiteHit = ({String title, String employer, String? closing, List<String> rules});

/// What a refresh did.
class RefreshReport {
  int found = 0;
  int added = 0;
  int ghosted = 0;
  bool aiSearched = false;
  bool mapRefreshed = false;

  /// The live route tables (GOV.UK, IRCC) were read this run.
  bool routesRead = false;

  /// The feeds were due and at least one answered (or none applied).
  bool feedsChecked = false;

  /// Another device holds the AI routine, so this one left it.
  bool aiElsewhere = false;
  final problems = <String>[];

  /// The new posts the site watch found (also counted in [added]).
  final siteHits = <SiteHit>[];

  /// The search plans searched this run, by name.
  final plansRun = <String>[];

  /// The new jobs each plan found (also counted in [added]).
  final planHits = <({SearchPlan plan, List<String> ids})>[];

  /// The new jobs on immediate plans, for the notification.
  int get immediateNew => {
    for (final h in planHits)
      if (h.plan.immediate) ...h.ids,
  }.length;

  /// Boards read in full this run, for the archive (domain/expiry.dart).
  final complete = <CompleteList>[];

  /// Jobs moved to the archive this run.
  int expired = 0;

  String get summary => [
    if (added > 0) '$added new ${added == 1 ? 'job' : 'jobs'}' else 'No new jobs',
    if (siteHits.isNotEmpty) '${siteHits.length} from your site watch',
    if (aiSearched) 'AI search done',
    if (mapRefreshed) 'career map updated',
    if (routesRead) 'route tables updated',
    if (ghosted > 0) '$ghosted marked no reply',
    if (expired > 0) '$expired closed and archived',
    if (problems.isNotEmpty) 'problems: ${problems.join('; ')}',
  ].join(' · ');
}

/// Which device runs the AI routine. Kept in a synced pref: the holder
/// renews it on each run, and when it lapses (the device was not opened)
/// another device takes over, so the AI spend is not doubled.
class AiLease {
  const AiLease({this.device = '', this.until, this.ran});
  final String device;
  final DateTime? until;

  /// The last successful AI run on any device.
  final DateTime? ran;

  /// Held by a device other than [me], and not lapsed at [now].
  bool heldElsewhere(String me, DateTime now) =>
      device.isNotEmpty && device != me && until != null && until!.isAfter(now);

  factory AiLease.fromJson(Json j) => AiLease(
    device: str(j['device']),
    until: DateTime.tryParse(str(j['until'])),
    ran: DateTime.tryParse(str(j['ran'])),
  );

  Json toJson() => {'device': device, 'until': until?.toIso8601String(), 'ran': ran?.toIso8601String()};
}

/// How long past its interval a device's claim on the AI routine lasts.
const leaseGrace = Duration(hours: 12);

/// Feeds are checked at most this often (Remotive asks for a few calls a day).
const feedInterval = Duration(hours: 6);

/// The career map is redone this often while the AI routine is on.
const mapAgeDays = 30;

/// The routine refresh: job feeds for every target country, then (when the
/// user turned the AI routine on and it is due) an AI web search, quick AI
/// scores for the new jobs and a fresh career map.
class Refresher {
  Refresher(
    this.book,
    this.client, {
    this.advisor,
    this.sponsors,
    this.cqc,
    this.secrets,
    this.watch,
    this.siteWatch,
    this.recipes,
    this.routes,
    this.leaseOnly = false,
    this.feeds,
    this.goneProbe,
  });
  final CareerBook book;
  final http.Client client;
  final Advisor? advisor;

  /// Checks a few saved jobs' advert pages for the archive each refresh
  /// (domain/expiry.dart); null checks none. The closing-date, age and
  /// dropped-from-board signals run either way.
  final GoneProbe? goneProbe;

  /// This device's keychain, for the USAJOBS and Jooble keys; null: none.
  final SecretStore? secrets;

  /// The employer watch, run with the feeds; null leaves it out.
  final EmployerWatch? watch;

  /// The site watch (job portals read by Udyoga itself), run with the
  /// feeds; null leaves it out.
  final SiteWatch? siteWatch;

  /// The user's fetch recipes, run with the feeds; null leaves them out.
  final Future<RecipeFetch?> Function()? recipes;

  /// The UK sponsor register, refreshed when the UK is a target; null
  /// leaves it alone.
  final SponsorStore? sponsors;

  /// CQC's monthly file, where this device may fetch it during a refresh
  /// (desktops; phones fetch it on Wi-Fi only, from their own task).
  final CqcStore? cqc;

  /// The live route tables, re-read when a week old; null leaves them.
  final RouteRefresh? routes;

  /// A background run: the AI routine runs only when this device already
  /// holds the lease. It never takes the lease over, so a phone in a
  /// drawer does not start spending while the laptop is the one in use.
  final bool leaseOnly;

  /// The job feeds to ask; null: every feed, with the person's keys.
  final List<JobFeed>? feeds;

  /// Runs what is due; [force] runs the feeds (and, with [ai], the AI
  /// search) now regardless. A check that failed everywhere is not counted
  /// as done, so the next tick tries again.
  ///
  /// The job sites are asked once per search plan that is due (see
  /// search_plans.dart), immediate plans first; [onlyPlans] runs just those
  /// plans now ("Search now"), and nothing else on the feeds' side.
  /// [watchNow] runs the employer and site watches and the recipes now,
  /// without forcing the feeds (the case study's morning and evening check).
  Future<RefreshReport> run({
    required String today,
    bool force = false,
    bool watchNow = false,
    bool ai = false,
    Set<String>? onlyPlans,
    Progress? onProgress,
  }) async {
    final report = RefreshReport();
    try {
      await runCareerFile(book, await book.documentFolders(), today: today);
    } on Object catch (e) {
      report.problems.add('Career file: ${describeError(e)}');
    }
    final p = await book.profile();
    report.ghosted = await book.markGhosted(today);
    await book.migrateSavedSearches();
    final searches = await book.savedSearches();
    if (p.searchTerms.isEmpty && searches.isEmpty) {
      report.problems.add('add a current role or target roles to your profile first');
      return report;
    }
    final now = DateTime.now();
    final db = book.db;

    final checked = DateTime.tryParse(await db.localSetting(LocalKeys.feedsChecked) ?? '');
    final plans = await book.searchPlans();
    // The plans due now, immediate ones first. The default plan's first
    // turn after an upgrade follows the old six-hourly check.
    final due = <SearchPlan>[];
    for (final pl in plans) {
      if (onlyPlans != null) {
        if (onlyPlans.contains(pl.id)) due.add(pl);
        continue;
      }
      if (pl.paused) continue;
      if (force) {
        due.add(pl);
        continue;
      }
      final last = (await book.planRun(pl.id)).ran ?? (pl.isDefault ? checked : null);
      if (PlanRun(ran: last).dueFor(pl, now, background: leaseOnly)) due.add(pl);
    }
    // The employer and site watches and the recipes: on their own clock.
    final extrasChecked = DateTime.tryParse(await db.localSetting(LocalKeys.extrasChecked) ?? '') ?? checked;
    final extrasDue =
        onlyPlans == null &&
        (force || watchNow || extrasChecked == null || now.difference(extrasChecked) >= extrasEvery(plans));
    if (due.isNotEmpty || extrasDue) {
      onProgress?.call('Checking job sites…');
      final added = <String>[];
      var answered = false;
      for (final pl in inRunOrder(due)) {
        if (due.length > 1) onProgress?.call('Searching: ${pl.name}…');
        final r = await _plan(
          pl,
          p,
          report,
          today,
          searches: searches,
          now: now,
          force: force || onlyPlans != null,
        );
        added.addAll(r.added);
        if (r.answered) answered = true;
      }
      if (extrasDue) {
        final before = added.length;
        var asked = 0, failed = 0;
        if (watch != null) {
          final watched = await book.watchedEmployers();
          if (watched.isNotEmpty) {
            onProgress?.call('Checking the employers you watch…');
            final w = await watch!.run(p, watched);
            report
              ..found += w.postings.length
              ..problems.addAll(w.problems);
            added.addAll(await book.importPostings(w.postings, p, today: today));
            report.complete.addAll(w.complete);
            asked += w.asked;
            failed += w.failed;
          }
        }
        if (siteWatch != null) {
          final rules = [
            for (final r in await book.siteWatchRules())
              if (r.on) r,
          ];
          if (rules.isNotEmpty) {
            onProgress?.call('Checking the job sites you watch…');
            final s = await siteWatch!.run(rules);
            report
              ..found += s.postings.length
              ..problems.addAll(s.problems);
            // Site names and technical errors only; the rules' names are the person's own.
            for (final problem in s.problems) {
              await book.reportProblem(
                'siteWatch',
                'A watched job site could not be read',
                problem,
                personal: [for (final r in rules) r.name],
              );
            }
            final fresh = await book.importPostings(s.postings, p, today: today);
            for (final id in fresh) {
              final j = await book.job(id);
              report.siteHits.add((
                title: j.title,
                employer: j.company,
                closing: j.closing,
                rules: s.rulesFor['${j.source}:${j.sourceId}'] ?? const [],
              ));
            }
            added.addAll(fresh);
            asked += s.asked;
            failed += s.failed;
          }
        }
        final fetch = await recipes?.call();
        if (fetch != null && fetch.recipes.any((r) => r.mode == RecipeMode.fetch)) {
          final r = await fetch.run(p, onProgress: onProgress);
          report
            ..found += r.postings.length
            ..problems.addAll(r.problems);
          added.addAll(await book.importPostings(r.postings, p, today: today));
          asked += r.asked;
          failed += r.failed;
        }
        // The feeds count as checked when either part answered.
        if (asked > failed) answered = true;
        if (asked == 0 || asked > failed) {
          await db.setLocalSetting(LocalKeys.extrasChecked, now.toIso8601String());
          if (due.isEmpty) answered = true;
        }
        await _tagFound(added.sublist(before), plans, p, report);
      }
      report.added += added.length;
      if (answered) {
        report.feedsChecked = true;
        await db.setLocalSetting(LocalKeys.feedsChecked, now.toIso8601String());
      }
      if (added.isNotEmpty && advisor != null && await _routine() != 'off') {
        await _triage(p, added, report);
      }
    }

    try {
      report.expired = (await book.expireJobs(
        today: today,
        complete: report.complete,
        probe: goneProbe,
        now: now,
      )).expired;
    } on Object catch (e) {
      report.problems.add('Archive: ${describeError(e)}');
    }

    if (sponsors != null && [...p.searchCountries, for (final pl in plans) ...pl.countries].contains('GB')) {
      try {
        if (await sponsors!.refreshIfDue(now: now)) {
          final changes = sponsors!.lastChanges;
          if (changes != null) await book.noteLicenceChanges(changes, today: today);
        }
      } on Object catch (e) {
        report.problems.add('Sponsor register: ${describeError(e)}');
      }
      if (cqc != null) {
        try {
          await cqc!.refreshIfDue(now: now);
        } on Object catch (e) {
          report.problems.add('CQC data: ${describeError(e)}');
        }
      }
    }

    if (routes != null) await _routes(report, now);

    final routine = await _routine();
    if (advisor != null && (ai || routine != 'off')) {
      final me = book.store.deviceId;
      final lease = AiLease.fromJson(await book.pref<Map<String, Object?>>(PrefKeys.aiLease, const {}));
      if (!ai && (lease.heldElsewhere(me, now) || (leaseOnly && lease.device != me))) {
        report.aiElsewhere = true;
        return report;
      }
      final local = DateTime.tryParse(await db.localSetting(LocalKeys.aiChecked) ?? '');
      final last = [
        local,
        lease.ran,
      ].whereType<DateTime>().fold<DateTime?>(null, (a, b) => a == null || b.isAfter(a) ? b : a);
      final every = routine == 'daily' ? const Duration(hours: 20) : const Duration(days: 6);
      if (ai || last == null || now.difference(last) >= every) {
        // Claim the routine first, so another device opened meanwhile waits.
        await book.setPref(
          PrefKeys.aiLease,
          AiLease(device: me, until: now.add(every + leaseGrace), ran: lease.ran).toJson(),
        );
        if (await _aiSearch(p, report, today, onProgress)) {
          await db.setLocalSetting(LocalKeys.aiChecked, now.toIso8601String());
          await book.setPref(
            PrefKeys.aiLease,
            AiLease(device: me, until: now.add(every + leaseGrace), ran: now).toJson(),
          );
          if (!ai) await _map(p, report, today, onProgress);
        }
      }
    }
    return report;
  }

  /// The UK appendix and Canada's rounds; each is read at most weekly, and
  /// a failure keeps the last good copy.
  Future<void> _routes(RefreshReport report, DateTime now) async {
    Future<List<String?>> cached() async => [
      await book.db.localSetting(RouteRefresh.ukKey),
      await book.db.localSetting(RouteRefresh.roundsKey),
    ];
    final before = await cached();
    for (final (name, read) in [
      ('GOV.UK route table', () => routes!.refreshUk(now: now)),
      ('Express Entry rounds', () => routes!.refreshRounds(now: now)),
    ]) {
      try {
        await read();
      } on Object catch (e) {
        report.problems.add('$name: ${feedProblem(e)}');
      }
    }
    final after = await cached();
    report.routesRead = before[0] != after[0] || before[1] != after[1];
  }

  Future<String> _routine() => book.pref<String>(PrefKeys.aiRoutine, 'off');

  /// One query per target country, or one per home area in it (each with
  /// its radius); then one not tied to a country, for remote work and the
  /// UN jobs. The profile's search terms, unless [terms] (and [keep], see
  /// [FeedQuery.keep]) are given, as a role search does; the profile's home
  /// areas, unless [areas] are given, as a saved search may.
  static List<FeedQuery> queries(
    CandidateProfile p, {
    List<String>? terms,
    List<String>? keep,
    List<HomeArea>? areas,
  }) {
    final t = terms ?? p.searchTerms;
    FeedQuery q(String country, {String place = '', int? radiusMiles}) => FeedQuery(
      terms: t,
      country: country,
      place: place,
      radiusMiles: radiusMiles,
      remote: p.targets.remote,
      keep: keep,
    );
    return [
      for (final c in p.searchCountries)
        ...switch ([
          for (final a in areas ?? p.targets.homeAreas)
            if ((a.country.isEmpty ? p.country : a.country) == c) a,
        ]) {
          final areas when areas.isNotEmpty => [
            for (final a in areas) q(c, place: a.place, radiusMiles: a.radiusMiles),
          ],
          _ => [q(c)],
        },
      q(''),
    ];
  }

  /// The most search terms a routine refresh sends to one feed.
  static const refreshTerms = 4;

  /// [q] with at most [most] terms, or fewer when [f] takes fewer. A feed
  /// that filters one download here ([JobFeed.maxTerms] null) gets them all.
  static FeedQuery capped(FeedQuery q, JobFeed f, int most) {
    final n = f.maxTerms;
    if (n == null) return q;
    final cap = math.min(n, most);
    return q.terms.length <= cap ? q : q.withTerms(q.terms.take(cap).toList(), keep: q.keep);
  }

  /// One feed's request in a refresh: the query, and the saved search it
  /// is for (null: the profile's search terms).
  static ({FeedQuery query, SavedSearch? search}) _ask(FeedQuery q, [SavedSearch? s]) =>
      (query: q, search: s);

  /// What a refresh asks each feed. With no saved searches, one query per
  /// place with the profile's search terms, [capped] at [refreshTerms] as
  /// always. With saved searches, each one's titles (closest first, the
  /// typed role always first), NOT words and places; a feed that caps its
  /// terms gets no more per place than before ([refreshTerms], or fewer when
  /// the feed takes fewer), shared out among the searches in turns (each
  /// search's role first), so more searches never means more requests to
  /// one site. [turn] picks which
  /// search goes first, so with more searches than room each gets its turn
  /// over the day. A feed that does not search by town is asked once per
  /// country.
  static Map<JobFeed, List<({FeedQuery query, SavedSearch? search})>> plan(
    CandidateProfile p,
    List<JobFeed> feeds,
    List<SavedSearch> searches, {
    int turn = 0,
  }) {
    final out = <JobFeed, List<({FeedQuery query, SavedSearch? search})>>{};
    if (searches.isEmpty) {
      final once = <String>{};
      for (final q in queries(p)) {
        for (final f in feeds.where((f) => f.covers(q))) {
          if (!f.usesPlace && !once.add('${f.id}:${q.country}')) continue;
          out.putIfAbsent(f, () => []).add(_ask(capped(q, f, refreshTerms)));
        }
      }
      return out;
    }
    final start = turn % searches.length;
    final ordered = [...searches.skip(start), ...searches.take(start)];
    // Per feed and place: each search's query and the terms it wants.
    final wants = <JobFeed, Map<String, List<(SavedSearch, FeedQuery, List<String>)>>>{};
    for (final s in ordered) {
      final q = s.query;
      final once = <String>{};
      for (final fq in queries(
        p,
        terms: q.termsFor(null),
        keep: q.keep,
        areas: s.places.isEmpty ? null : s.places,
      )) {
        for (final f in feeds.where((f) => f.covers(fq))) {
          if (!f.usesPlace && !once.add('${f.id}:${fq.country}')) continue;
          final cap = f.maxTerms == null ? null : math.min(f.maxTerms!, refreshTerms);
          final where = f.usesPlace ? '${fq.country}|${fq.place}|${fq.radiusMiles}' : fq.country;
          wants.putIfAbsent(f, () => {}).putIfAbsent(where, () => []).add((s, fq, q.termsFor(cap)));
        }
      }
    }
    for (final MapEntry(key: f, value: places) in wants.entries) {
      final room = f.maxTerms == null ? null : math.min(f.maxTerms!, refreshTerms);
      for (final each in places.values) {
        final taken = [for (final _ in each) <String>[]];
        var used = 0;
        for (var round = 0; ; round++) {
          var more = false;
          for (final (i, (_, _, terms)) in each.indexed) {
            if (round >= terms.length) continue;
            if (room != null && used >= room) break;
            taken[i].add(terms[round]);
            used++;
            more = true;
          }
          if (!more || (room != null && used >= room)) break;
        }
        for (final (i, (s, fq, _)) in each.indexed) {
          if (taken[i].isEmpty) continue;
          out.putIfAbsent(f, () => []).add(_ask(fq.withTerms(taken[i], keep: s.query.keep), s));
        }
      }
    }
    return out;
  }

  /// The longest wait between two runs of the employer and site watches
  /// and the recipes: the feeds' six hours, or as often as the most frequent
  /// plan (an hour at the most often), so a busy plan also hears about new
  /// jobs on the employers' own boards in good time.
  static Duration extrasEvery(List<SearchPlan> plans) {
    var every = feedInterval;
    for (final pl in plans) {
      if (pl.paused || pl.isDefault) continue;
      final m = Duration(minutes: math.max(pl.everyMinutes, 60));
      if (m < every) every = m;
    }
    return every;
  }

  /// The shortest gap between two asks of one feed for one plan, beyond the
  /// plan's own timing, for feeds that ask for few calls or have a daily
  /// quota (a "Search now" is not held back).
  static const feedGaps = <String, Duration>{
    'adzuna': Duration(hours: 1),
    'jooble': Duration(hours: 1),
    'usajobs': Duration(hours: 1),
    'jobtech': Duration(hours: 1),
    'nav': Duration(hours: 1),
    'remotive': Duration(hours: 6),
    'jobicy': Duration(hours: 6),
    'arbeitnow': Duration(hours: 6),
    'unvacancies': Duration(hours: 6),
  };

  /// Runs search plan [plan]: asks every feed in its [plan] of requests
  /// (its own places, countries and titles; the profile's saved searches
  /// when it searches the profile's roles), drops what is beyond its
  /// commute limit and what a saved search's NOT words and employers rule
  /// out, tags what is left with the plan, and records the run. Requests
  /// go through a [ConditionalClient], so a site with nothing new answers
  /// 304. [answered] is false only when feeds were asked and every one
  /// failed.
  Future<({List<String> added, bool answered})> _plan(
    SearchPlan plan,
    CandidateProfile p,
    RefreshReport report,
    String today, {
    required List<SavedSearch> searches,
    required DateTime now,
    bool force = false,
  }) async {
    final pp = plan.profileFor(p);
    // The plan says where; a saved search says what.
    final ss = plan.roles.isNotEmpty
        ? const <SavedSearch>[]
        : plan.places.isEmpty
        ? searches
        : [for (final s in searches) s.copyWith(places: const [])];
    final scope = '${plan.id}|${plan.fingerprint}|${pp.searchTerms.join(',')}';
    final all =
        feeds ??
        allFeeds(
          ConditionalClient(client, book.db, scope: scope),
          await (await book.feedKeys()).withSecrets(secrets),
        );
    final turn = now.millisecondsSinceEpoch ~/ feedInterval.inMilliseconds;
    // The remote and worldwide search belongs to plans not tied to countries.
    final wide = plan.isDefault || plan.countries.isEmpty;
    final postings = <Posting>[];
    final problems = <String>[];
    var asked = 0, failed = 0;
    for (final MapEntry(key: f, value: asks) in Refresher.plan(pp, all, ss, turn: turn).entries) {
      final gapKey = 'udyoga.plan.feed.${plan.id}.${f.id}';
      final gap = feedGaps[f.id];
      if (!force && !plan.isDefault && gap != null) {
        final last = DateTime.tryParse(await book.db.localSetting(gapKey) ?? '');
        if (last != null && now.difference(last) < gap) continue;
      }
      var touched = false;
      for (final (:query, :search) in asks) {
        if (!wide && query.country.isEmpty) continue;
        asked++;
        touched = true;
        try {
          final got = await f.search(query);
          final q = search?.query;
          postings.addAll(
            got
                .where((x) => plan.withinCommute(x.location))
                .where((x) => q == null || !RoleSearch.excluded(x.title, x.company, p, q)),
          );
        } on NotModified {
          // Nothing new since the last read: an answer all the same.
        } on Object catch (e) {
          failed++;
          problems.add('${f.name}: ${feedProblem(e)}');
        }
      }
      if (touched && gap != null) await book.db.setLocalSetting(gapKey, now.toIso8601String());
    }
    report
      ..found += postings.length
      ..problems.addAll([for (final x in problems) plan.isDefault ? x : '${plan.name}, $x'])
      ..plansRun.add(plan.name);
    final added = await book.importPostings(postings, p, today: today, plan: plan.id);
    final answered = asked == 0 || failed < asked;
    final before = await book.planRun(plan.id);
    await book.recordPlanRun(
      plan.id,
      PlanRun(
        ran: answered ? now.toUtc() : before.ran,
        tried: now.toUtc(),
        found: postings.length,
        added: added.length,
        problems: problems,
      ),
    );
    if (added.isNotEmpty) report.planHits.add((plan: plan, ids: added));
    return (added: added, answered: answered);
  }

  /// Tags jobs found other than by a plan's own search (the watches, the
  /// recipes) with each plan that covers them: its countries, and a place
  /// within its reach.
  Future<void> _tagFound(
    List<String> ids,
    List<SearchPlan> plans,
    CandidateProfile p,
    RefreshReport r,
  ) async {
    if (ids.isEmpty) return;
    final hits = <String, List<String>>{};
    for (final id in ids) {
      final j = await book.job(id);
      for (final pl in plans) {
        if (pl.paused || !pl.covers(country: j.country, location: j.location, p: p)) continue;
        await book.tagJobs([id], pl.id);
        hits.putIfAbsent(pl.id, () => []).add(id);
      }
    }
    for (final pl in plans) {
      final got = hits[pl.id];
      if (got == null) continue;
      final had = r.planHits.indexWhere((h) => h.plan.id == pl.id);
      if (had < 0) {
        r.planHits.add((plan: pl, ids: got));
      } else {
        r.planHits[had] = (plan: pl, ids: [...r.planHits[had].ids, ...got]);
      }
    }
  }

  Future<void> _triage(CandidateProfile p, List<String> ids, RefreshReport report) async {
    try {
      final jobs = [for (final id in ids.take(40)) await book.job(id)];
      await book.saveTriage(await advisor!.triage(p, jobs));
    } on Object catch (e) {
      report.problems.add('AI scoring: ${describeError(e)}');
    }
  }

  /// The AI web search; false when it failed.
  Future<bool> _aiSearch(CandidateProfile p, RefreshReport report, String today, Progress? onProgress) async {
    try {
      final known = await (book.db.select(
        book.db.jobListings,
      )..where((j) => j.deleted.not())).map((j) => j.url).get();
      final r = await advisor!.findJobs(
        p,
        countries: p.searchCountries,
        known: known.where((u) => u.isNotEmpty).toList(),
        onProgress: onProgress,
      );
      final found = objs(r.data['jobs']);
      final postings = [
        for (final j in found)
          Posting(
            source: 'ai',
            sourceId: str(j['url']),
            title: str(j['title']),
            company: str(j['company']),
            location: str(j['location']),
            country: str(j['country']).toUpperCase(),
            remote: j['remote'] == true,
            salaryText: str(j['salaryText']),
            url: str(j['url']),
            description: [
              str(j['description']),
              if (str(j['site']).isNotEmpty) 'Advertised on ${str(j['site'])}.',
            ].join('\n\n'),
            posted: str(j['posted']).length == 10 ? str(j['posted']) : null,
            closing: str(j['closing']).length == 10 ? str(j['closing']) : null,
          ),
      ];
      final added = await book.importPostings(postings, p, today: today);
      // The search scored its own finds; keep those scores for the new ones.
      final scores = <String, ({int fit, String why})>{};
      for (final id in added) {
        final job = await book.job(id);
        final match = found.where((j) => str(j['url']) == job.url).firstOrNull;
        if (match != null) {
          scores[id] = (fit: (intOf(match['fit']) ?? 0).clamp(0, 100), why: str(match['why']));
        }
      }
      await book.saveTriage(scores);
      report
        ..found += postings.length
        ..added += added.length
        ..aiSearched = true;
      return true;
    } on Object catch (e) {
      report.problems.add('AI search: ${describeError(e)}');
      return false;
    }
  }

  /// The monthly map refresh: the whole-profile map (built when there is
  /// none) and the maps of immediate search plans that already have one,
  /// each when its newest version is [mapAgeDays] days old or more (by
  /// date, not time of day). The whole-profile map is also rebuilt when the
  /// priorities changed since it was made, at most once a week. Paused
  /// plans, backup plans' and target roles' maps are refreshed by hand
  /// only, to keep the AI cost down.
  Future<void> _map(CandidateProfile p, RefreshReport report, String today, Progress? onProgress) async {
    final plans = await book.searchPlans();
    final paused = {for (final pl in plans) 'plan:${pl.id}': pl.paused};
    final latest = {for (final e in mapsByObjective(await book.careerMaps()).entries) e.key: e.value.first};
    bool olderThan(String created, int days) =>
        created.substring(0, 10).compareTo(addDays(today, -days)) <= 0;
    final due = [
      for (final o in mapObjectives(p, plans))
        if (o.isWhole ||
            (o.kind == 'plan' &&
                o.priority == PlanPriority.immediate &&
                paused[o.key] != true &&
                latest.containsKey(o.key)))
          if (latest[o.key] case final last
              when last == null ||
                  olderThan(last.created, mapAgeDays) ||
                  (o.isWhole &&
                      olderThan(last.created, 7) &&
                      MapBrief.of(o, p, plans).changedSince(decodeObject(last.content))))
            o,
    ];
    if (due.isEmpty) return;
    final a = await book.latestReport('assessment');
    for (final o in due) {
      try {
        final brief = MapBrief.of(o, p, plans);
        final r = await advisor!.careerMap(
          p,
          assessment: a == null ? null : Assessment(decodeObject(a.content)),
          brief: brief,
          onProgress: onProgress,
        );
        await book.saveCareerMap(r, brief, at: '${today}T${_clock()}');
        report.mapRefreshed = true;
      } on Object catch (e) {
        report.problems.add('Career map (${o.label}): ${describeError(e)}');
      }
    }
  }

  /// Local HH:mm:ss now.
  static String _clock() => DateTime.now().toIso8601String().substring(11, 19);
}
