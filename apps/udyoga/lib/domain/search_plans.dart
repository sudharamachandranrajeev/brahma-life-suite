/// Search plans: several searches, each with its own places, countries,
/// commute limit, visa needs and timing, kept in step on every device.
///
/// A plan comes from the career file (`targets.plans`, see [SearchPlan] for
/// the shape) or is added in the app. With no plans at all, the old single
/// search (the profile's places and countries, every six hours) is the
/// default plan, so a career file without plans works as before.
///
/// Plans are stored one synced pref each (`udyoga.plan.<id>`), like the
/// watched employers, and the record of each plan's last run in another
/// (`udyoga.plan.run.<id>`), so a plan searched on one device is not
/// searched again on the next until it is due.
library;

import 'dart:convert';
import 'dart:math' as math;

import 'package:brahma_core/brahma_core.dart' show newId;
import 'package:drift/drift.dart';

import '../db/database.dart';
import 'book.dart';
import 'employers.dart' show employerId;
import 'json.dart';
import 'profile.dart';
import 'work_rights.dart' show countryCode;

/// How urgent a plan is.
abstract final class PlanPriority {
  /// Searched first, and new matches are announced.
  static const immediate = 'immediate';

  /// Searched when due, after the immediate ones.
  static const backup = 'backup';
}

/// Where a stored plan came from.
abstract final class PlanOrigin {
  /// `targets.plans` in the career file.
  static const file = 'file';

  /// Added in the app.
  static const user = 'user';

  /// The profile's own search, standing in while there are no other plans.
  static const byDefault = 'default';
}

/// The id of the default plan.
const defaultPlanId = 'default';

/// The default plan's timing: the feeds' old six-hourly check.
const defaultPlanMinutes = 360;

/// The shortest gap between two runs of one plan while Udyoga runs in the
/// background. Android's WorkManager will not run more often anyway.
const backgroundPlanFloor = 15;

/// The shortest gap while the app is open.
const foregroundPlanFloor = 5;

/// One row of a plan's commute table: a town or station and the door-to-door
/// minutes from home.
class CommuteStop {
  const CommuteStop(this.place, this.minutes);
  final String place;
  final int minutes;

  factory CommuteStop.fromJson(Json j) =>
      CommuteStop(str(j['place']).isNotEmpty ? str(j['place']) : str(j['town']), intOf(j['minutes']) ?? 0);

  Json toJson() => {'place': place, 'minutes': minutes};

  /// "Sampleby = 25" or "Sampleby: 25"; null for a line that is not one.
  static CommuteStop? parse(String line) {
    final m = RegExp(r'^\s*(.+?)\s*[:=|,]\s*(\d{1,3})\s*(?:min(?:ute)?s?)?\s*$').firstMatch(line);
    if (m == null) return null;
    return CommuteStop(m[1]!, int.parse(m[2]!));
  }

  /// The line [parse] reads back.
  String get line => '$place = $minutes';
}

/// A search plan. The career file's shape:
///
/// ```json
/// {"id": "near-home", "name": "Near home", "priority": "immediate",
///  "places": ["Exampleton"], "commuteMinutes": 60, "radiusMiles": 25,
///  "commute": [{"place": "Sampleby", "minutes": 25}],
///  "countries": ["GB"], "needsSponsorship": false, "flagSponsors": true,
///  "roles": "profile", "everyMinutes": 30, "note": ""}
/// ```
///
/// `roles` is "profile" (the profile's roles and keywords, ranked by fit)
/// or a list of titles. `commute` is optional; `places` may be objects
/// like the profile's home areas ({"place", "radiusMiles", "country"}).
class SearchPlan {
  const SearchPlan({
    required this.id,
    required this.name,
    this.priority = PlanPriority.backup,
    this.places = const [],
    this.commuteMinutes,
    this.radiusMiles,
    this.commute = const [],
    this.countries = const [],
    this.needsSponsorship = false,
    this.flagSponsors = true,
    this.roles = const [],
    this.everyMinutes = defaultPlanMinutes,
    this.note = '',
    this.paused = false,
    this.origin = PlanOrigin.user,
    this.seed = '',
    this.order,
  });

  /// The profile's own search, as the default plan.
  static const byDefault = SearchPlan(id: defaultPlanId, name: 'My search', origin: PlanOrigin.byDefault);

  final String id, name;

  /// A [PlanPriority].
  final String priority;

  /// Where to search; empty: the profile's home areas.
  final List<HomeArea> places;

  /// The most door-to-door minutes a job may be from home; null: no limit
  /// beyond the radius.
  final int? commuteMinutes;

  /// How far around each place to search when the place does not say.
  final int? radiusMiles;

  /// Door-to-door minutes to towns and stations around home.
  final List<CommuteStop> commute;

  /// ISO alpha-2 codes; empty: the profile's countries.
  final List<String> countries;

  /// Only jobs at employers that can sponsor a visa.
  final bool needsSponsorship;

  /// Show the sponsor-register badge on the plan's jobs (without filtering).
  final bool flagSponsors;

  /// Titles to search; empty: the profile's roles and keywords.
  final List<String> roles;

  /// How often to search, in minutes.
  final int everyMinutes;
  final String note;
  final bool paused;

  /// A [PlanOrigin].
  final String origin;

  /// The career file's version of it, so the file only overwrites it when
  /// the file changes.
  final String seed;

  /// Where the plan sits among plans of the same priority: its place in
  /// the career file's list, or after them for one added in the app
  /// ([userPlanOrder] on). Null for a plan stored before plans had an
  /// order; those come last, by name.
  final int? order;

  bool get immediate => priority == PlanPriority.immediate;
  bool get isDefault => id == defaultPlanId;

  /// How long to wait between runs; never under the floor for where it runs.
  Duration every({bool background = false}) =>
      Duration(minutes: math.max(everyMinutes, background ? backgroundPlanFloor : foregroundPlanFloor));

  factory SearchPlan.fromJson(Json j, {String origin = PlanOrigin.user}) {
    final name = str(j['name']);
    final rawId = str(j['id']).isNotEmpty ? str(j['id']) : name;
    final radius = switch (intOf(j['radiusMiles'])) {
      final v? when v > 0 => v,
      _ => null,
    };
    final rawPlaces = j['places'] ?? j['locations'];
    final rawCommute = j['commute'] ?? j['commuteTable'];
    final rawRoles = j['roles'];
    return SearchPlan(
      id: rawId == defaultPlanId ? defaultPlanId : employerId(rawId),
      name: name.isNotEmpty ? name : rawId,
      priority: str(j['priority']).toLowerCase() == PlanPriority.immediate
          ? PlanPriority.immediate
          : PlanPriority.backup,
      places: rawPlaces is List
          ? [
              for (final p in rawPlaces)
                if (p is Map) HomeArea.fromJson(obj(p)) else HomeArea(place: str(p)),
            ].where((a) => a.place.isNotEmpty).toList()
          : const [],
      commuteMinutes: switch (intOf(j['commuteMinutes'])) {
        final v? when v > 0 => v,
        _ => null,
      },
      radiusMiles: radius,
      commute: switch (rawCommute) {
        final List<Object?> v => [
          for (final o in objs(v))
            if (CommuteStop.fromJson(o) case final s when s.place.isNotEmpty && s.minutes > 0) s,
        ],
        final Map<Object?, Object?> m => [
          for (final e in m.entries)
            if (intOf(e.value) case final v? when v > 0 && str(e.key).isNotEmpty) CommuteStop(str(e.key), v),
        ],
        _ => const [],
      },
      countries: strs(j['countries']).map(countryCode).where((c) => c.isNotEmpty).toList(),
      needsSponsorship: j['needsSponsorship'] == true,
      flagSponsors: j['flagSponsors'] != false,
      roles: rawRoles is List ? strs(rawRoles) : const [],
      everyMinutes: switch (intOf(j['everyMinutes'])) {
        final v? when v > 0 => v,
        _ => defaultPlanMinutes,
      },
      note: str(j['note']),
      paused: j['paused'] == true,
      origin: str(j['origin']).isNotEmpty ? str(j['origin']) : origin,
      seed: str(j['seed']),
      order: intOf(j['order']),
    );
  }

  Json toJson() => {
    'id': id,
    'name': name,
    'priority': priority,
    'places': [for (final a in places) a.toJson()],
    'commuteMinutes': commuteMinutes,
    'radiusMiles': radiusMiles,
    'commute': [for (final c in commute) c.toJson()],
    'countries': countries,
    'needsSponsorship': needsSponsorship,
    'flagSponsors': flagSponsors,
    'roles': roles.isEmpty ? 'profile' : roles,
    'everyMinutes': everyMinutes,
    'note': note,
    'paused': paused,
    'origin': origin,
    'seed': seed,
    if (order != null) 'order': order,
  };

  /// What the career file said, as a short fingerprint.
  String get fingerprint {
    final j = toJson()
      ..remove('seed')
      ..remove('origin')
      ..remove('order');
    return 'seed:${_fnv(jsonEncode(j))}';
  }

  SearchPlan copyWith({
    String? name,
    String? priority,
    List<HomeArea>? places,
    int? commuteMinutes,
    bool clearCommute = false,
    int? radiusMiles,
    bool clearRadius = false,
    List<CommuteStop>? commute,
    List<String>? countries,
    bool? needsSponsorship,
    bool? flagSponsors,
    List<String>? roles,
    int? everyMinutes,
    String? note,
    bool? paused,
    String? origin,
    String? seed,
    int? order,
  }) => SearchPlan(
    id: id,
    name: name ?? this.name,
    priority: priority ?? this.priority,
    places: places ?? this.places,
    commuteMinutes: clearCommute ? null : commuteMinutes ?? this.commuteMinutes,
    radiusMiles: clearRadius ? null : radiusMiles ?? this.radiusMiles,
    commute: commute ?? this.commute,
    countries: countries ?? this.countries,
    needsSponsorship: needsSponsorship ?? this.needsSponsorship,
    flagSponsors: flagSponsors ?? this.flagSponsors,
    roles: roles ?? this.roles,
    everyMinutes: everyMinutes ?? this.everyMinutes,
    note: note ?? this.note,
    paused: paused ?? this.paused,
    origin: origin ?? this.origin,
    seed: seed ?? this.seed,
    order: order ?? this.order,
  );

  /// The countries searched, given the profile [p].
  List<String> countriesFor(CandidateProfile p) => countries.isNotEmpty ? countries : p.searchCountries;

  /// The areas searched, given the profile [p]: the plan's places, each with
  /// the plan's radius when it gives none, and the plan's country when it
  /// has just one; else the profile's home areas.
  List<HomeArea> areasFor(CandidateProfile p) {
    if (places.isEmpty) return p.targets.homeAreas;
    final only = countries.length == 1 ? countries.first : '';
    return [
      for (final a in places)
        HomeArea(
          place: a.place,
          radiusMiles: a.radiusMiles ?? radiusMiles ?? p.targets.radiusMiles,
          commuteTowns: a.commuteTowns,
          country: a.country.isNotEmpty ? a.country : only,
        ),
    ];
  }

  /// The profile as this plan searches: its countries and places in place of
  /// the profile's own, and its titles when it lists any.
  CandidateProfile profileFor(CandidateProfile p) {
    if (isDefault && places.isEmpty && countries.isEmpty && roles.isEmpty) return p;
    final t = p.targets;
    final areas = areasFor(p);
    final only = countries.length == 1 ? countries.first : '';
    return p.copyWith(
      // A place without its own country is in the plan's one country.
      country: only.isNotEmpty ? only : null,
      targets: t.copyWith(
        countries: countriesFor(p),
        areas: areas,
        locations: [for (final a in areas) a.place],
        keywords: roles.isNotEmpty ? roles : null,
      ),
    );
  }

  /// The door-to-door minutes to the job at [location]: 0 when it names one
  /// of the plan's places, else the quickest commute-table row it names;
  /// null when it names none of them.
  int? minutesTo(String location) {
    int? best;
    for (final a in places) {
      for (final town in a.towns) {
        if (_names(location, town)) return 0;
      }
    }
    for (final c in commute) {
      if (_names(location, c.place) && (best == null || c.minutes < best)) best = c.minutes;
    }
    return best;
  }

  /// False only when the job at [location] is known to be beyond the
  /// commute limit: it names a commute-table town further than the limit
  /// and no place nearer. A place the table does not know falls back to the
  /// job site's radius, which already chose it.
  bool withinCommute(String location) {
    final limit = commuteMinutes;
    if (limit == null) return true;
    final m = minutesTo(location);
    return m == null || m <= limit;
  }

  /// True when a job found some other way (an employer or site watch, a
  /// recipe, the AI search) belongs to this plan: it is in one of the plan's
  /// countries and, when the plan has places, it names one of them or a
  /// commute-table town within the limit.
  bool covers({required String country, required String location, required CandidateProfile p}) {
    final cs = countriesFor(p);
    if (country.isNotEmpty && cs.isNotEmpty && !cs.contains(country)) return false;
    final areas = areasFor(p);
    if (areas.isEmpty) return country.isNotEmpty || cs.isEmpty;
    final m = minutesTo(location) ?? _areaMinutes(location, areas);
    if (m == null) return false;
    return commuteMinutes == null || m <= commuteMinutes!;
  }

  static int? _areaMinutes(String location, List<HomeArea> areas) {
    for (final a in areas) {
      for (final t in a.towns) {
        if (_names(location, t)) return 0;
      }
    }
    return null;
  }

  /// True when [text] holds [place] as whole words, ignoring case.
  static bool _names(String text, String place) {
    final p = place.trim();
    if (p.isEmpty) return false;
    return RegExp(
      '(?<![A-Za-z0-9])${RegExp.escape(p).replaceAll(r'\ ', r'\s+')}(?![A-Za-z0-9])',
      caseSensitive: false,
    ).hasMatch(text);
  }
}

String _fnv(String s) {
  var h = 0x811c9dc5;
  for (final c in utf8.encode(s)) {
    h ^= c;
    h = (h * 0x01000193) & 0xffffffff;
  }
  return h.toRadixString(16).padLeft(8, '0');
}

/// What a plan's last run did.
class PlanRun {
  const PlanRun({this.ran, this.tried, this.found = 0, this.added = 0, this.problems = const []});

  /// The last run in which a job site answered (or none applied).
  final DateTime? ran;

  /// The last attempt, whether or not anything answered.
  final DateTime? tried;

  /// Jobs the sites returned, and how many were new, in the last run.
  final int found, added;
  final List<String> problems;

  factory PlanRun.fromJson(Json j) => PlanRun(
    ran: DateTime.tryParse(str(j['ran'])),
    tried: DateTime.tryParse(str(j['tried'])),
    found: intOf(j['found']) ?? 0,
    added: intOf(j['added']) ?? 0,
    problems: strs(j['problems']),
  );

  Json toJson() => {
    'ran': ran?.toIso8601String(),
    'tried': tried?.toIso8601String(),
    'found': found,
    'added': added,
    'problems': problems,
  };

  /// When [plan] is next due; now when it never ran.
  DateTime nextFor(SearchPlan plan, DateTime now, {bool background = false}) =>
      ran == null ? now : ran!.add(plan.every(background: background));

  /// True when [plan] should run at [now].
  bool dueFor(SearchPlan plan, DateTime now, {bool background = false}) =>
      !plan.paused && !nextFor(plan, now, background: background).isAfter(now);
}

/// The order of the first plan added in the app: after any career-file
/// plan (those are numbered from 0 in file order).
const userPlanOrder = 1000;

/// The plans in run order: immediate ones first, then in the person's order
/// (the career file's, then plans added in the app as they were added),
/// then by name for plans stored before plans had an order.
List<SearchPlan> inRunOrder(Iterable<SearchPlan> plans) => [...plans]
  ..sort((a, b) {
    if (a.immediate != b.immediate) return a.immediate ? -1 : 1;
    final (x, y) = (a.order, b.order);
    if (x != y) {
      if (x == null) return 1;
      if (y == null) return -1;
      return x.compareTo(y);
    }
    return a.name.toLowerCase().compareTo(b.name.toLowerCase());
  });

/// The plan ids in a job's `plans` column.
List<String> planIdsOf(String column) => strs(decodeList(column));

/// [column] with [id] added, or null when it already has it.
String? withPlan(String column, String id) {
  final ids = planIdsOf(column);
  if (ids.contains(id)) return null;
  return jsonEncode([...ids, id]);
}

/// Search plans on the book.
extension PlanBook on CareerBook {
  static const prefix = 'udyoga.plan.';
  static const runPrefix = 'udyoga.plan.run.';

  /// Every stored plan, the deleted ones marked, by id.
  Future<Map<String, ({SearchPlan plan, bool deleted})>> _stored() async {
    final rows = await (db.select(db.prefs)..where((p) => p.id.like('$prefix%'))).get();
    return {
      for (final r in rows)
        if (!r.id.startsWith(runPrefix))
          r.id.substring(prefix.length): (
            plan: SearchPlan.fromJson(decodeObject(r.value)),
            deleted: r.deleted,
          ),
    };
  }

  /// The plans in force, in run order: the stored ones, or the default plan
  /// while there are none (paused ones included).
  Future<List<SearchPlan>> searchPlans() async {
    final stored = await _stored();
    final live = [
      for (final s in stored.values)
        if (!s.deleted && !s.plan.isDefault) s.plan,
    ];
    if (live.isNotEmpty) return inRunOrder(live);
    final d = stored[defaultPlanId];
    return [d != null && !d.deleted ? d.plan : SearchPlan.byDefault];
  }

  /// Saves [plan] (a new one from the app, or an edit). A career-file plan
  /// keeps its seed, so the file overwrites it only when the file changes.
  Future<void> savePlan(SearchPlan plan) async {
    final key = '$prefix${plan.id}';
    if (plan.order == null && plan.origin == PlanOrigin.user) {
      // A plan made in the app goes after the others.
      final stored = await _stored();
      final known = stored[plan.id]?.plan.order;
      final last = stored.values.map((s) => s.plan.order ?? -1).fold(userPlanOrder - 1, math.max);
      plan = plan.copyWith(order: known ?? last + 1);
    }
    await save(
      db.prefs,
      PrefsCompanion.insert(id: key, value: jsonEncode(plan.toJson()), deleted: const Value(false)),
      key,
    );
  }

  /// A new plan from the app, with a fresh id.
  SearchPlan newPlan(String name) =>
      SearchPlan(id: 'plan-${newId().substring(0, 8).toLowerCase()}', name: name, everyMinutes: 180);

  /// Removes plan [id] from every device. The default plan cannot be
  /// removed (pause it instead).
  Future<void> removePlan(String id) async {
    if (id == defaultPlanId) return;
    await remove(db.prefs, '$prefix$id');
  }

  /// Brings in the career file's plans: a new one is added; a known one
  /// takes the file's version only when the file's version changed (its
  /// pause stays as the person set it); one the person removed is not
  /// brought back; and a file plan no longer in the file is removed.
  /// Returns how many it wrote.
  Future<int> importPlans(List<SearchPlan> seeds) => db.transaction(() async {
    var wrote = 0;
    final stored = await _stored();
    final ids = <String>{};
    for (final s in seeds) {
      if (s.id.isEmpty || s.isDefault || !ids.add(s.id)) continue;
      final mark = s.fingerprint;
      final known = stored[s.id];
      final order = ids.length - 1;
      if (known != null && !known.deleted && known.plan.seed == mark) {
        // Same plan, moved in the file: only its place changes.
        if (known.plan.order != order) {
          await savePlan(known.plan.copyWith(order: order));
          wrote++;
        }
        continue;
      }
      if (known != null && known.deleted) continue;
      await savePlan(
        s.copyWith(origin: PlanOrigin.file, seed: mark, paused: known?.plan.paused ?? s.paused, order: order),
      );
      wrote++;
    }
    for (final MapEntry(key: id, value: s) in stored.entries) {
      if (s.deleted || s.plan.origin != PlanOrigin.file || ids.contains(id)) continue;
      await remove(db.prefs, '$prefix$id');
      wrote++;
    }
    return wrote;
  });

  /// The record of plan [id]'s last run.
  Future<PlanRun> planRun(String id) async =>
      PlanRun.fromJson(await pref<Map<String, Object?>>('$runPrefix$id', const {}));

  Future<void> recordPlanRun(String id, PlanRun run) => setPref('$runPrefix$id', run.toJson());

  /// Adds [planId] to the plans of the jobs [ids]; writes only the ones
  /// that did not have it.
  Future<int> tagJobs(Iterable<String> ids, String planId) => db.transaction(() async {
    var n = 0;
    for (final id in ids.toSet()) {
      final j = await (db.select(db.jobListings)..where((t) => t.id.equals(id))).getSingleOrNull();
      if (j == null) continue;
      final next = withPlan(j.plans, planId);
      if (next == null) continue;
      await save(db.jobListings, j.copyWith(plans: next), id);
      n++;
    }
    return n;
  });
}

/// A job's plans, given the plans in force: its stored ids that still name
/// a plan.
List<String> livePlansOf(Job j, Iterable<SearchPlan> plans) {
  final known = {for (final p in plans) p.id};
  return [
    for (final id in planIdsOf(j.plans))
      if (known.contains(id)) id,
  ];
}

/// The plans picked by [ids], in [plans]' order; ids of plans that are
/// gone are left out. Empty means none is picked.
List<SearchPlan> pickedOf(List<SearchPlan> plans, Set<String> ids) => [
  for (final p in plans)
    if (ids.contains(p.id)) p,
];

/// The plans a search on the job sites uses: the [picked] ones, else every
/// plan that is not paused (all of them when every plan is paused).
List<SearchPlan> plansToSearch(List<SearchPlan> plans, List<SearchPlan> picked) {
  if (picked.isNotEmpty) return picked;
  final live = plans.where((p) => !p.paused).toList();
  return live.isEmpty ? plans : live;
}

/// The areas of [plans] together, for the profile [p]: each place once
/// (the first plan's radius and country win).
List<HomeArea> areasOfPlans(Iterable<SearchPlan> plans, CandidateProfile p) {
  final seen = <String>{};
  return [
    for (final pl in plans)
      for (final a in pl.areasFor(p))
        if (seen.add('${a.place.trim().toLowerCase()}|${a.country}')) a,
  ];
}
