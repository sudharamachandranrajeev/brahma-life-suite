/// Career maps (plan B3): one map per objective (the whole profile, a
/// search plan or a target role), each built and refreshed on its own,
/// ranked by the person's stated priorities, with past versions kept,
/// pinned, compared and exported.
///
/// A map is a `career_map` report. Its content is the AI's map plus three
/// keys Udyoga adds: `objective` ({key, label, priority, kind}),
/// `priorities` (what the map was ranked by, as sent, highest first, such
/// as "Near home (immediate)") and `pinned` (true keeps it past the cap).
/// A map saved before objectives existed is a whole-profile map.
library;

import 'dart:convert';

import 'package:drift/drift.dart';

import '../db/database.dart';
import 'ai.dart';
import 'book.dart';
import 'insights.dart';
import 'json.dart';
import 'profile.dart';
import 'search_plans.dart';

/// The key of the whole-profile map.
const wholeMapKey = 'whole';

/// How many maps are kept per objective, not counting pinned ones.
const mapCap = 12;

/// What a career map request sends, for the screen: it must match
/// [mapCandidate] and [MapBrief.forPrompt].
const mapSentNote =
    'The AI is sent your profile without your name, email, phone, LinkedIn or website (they are also taken '
    'out of your CV text), your latest assessment, your target roles, and for each search plan that is not '
    'paused (and the plan the map is for): its name, priority, roles, places, commute limit, search radius '
    'and countries. Never a plan\'s note.';

/// The keys of the profile a career map does not need: name and contact
/// details.
const _contactKeys = ['name', 'email', 'phone', 'linkedin', 'website'];

/// The profile as a career map request sends it: [CandidateProfile.forPrompt]
/// without the name and contact details, which are also blanked out of the
/// CV text.
Json mapCandidate(CandidateProfile p) {
  final j = {...p.forPrompt()};
  final values = [
    for (final k in _contactKeys)
      if (str(j[k]).length >= 3) str(j[k]),
  ];
  for (final k in _contactKeys) {
    j.remove(k);
  }
  if (j['cvText'] case final String cv when cv.isNotEmpty) {
    var t = cv;
    for (final v in values) {
      t = t.replaceAll(RegExp(RegExp.escape(v), caseSensitive: false), '[removed]');
    }
    j['cvText'] = t;
  }
  return j;
}

/// What a map is for.
class MapObjective {
  const MapObjective({
    required this.key,
    required this.label,
    this.priority = '',
    this.kind = 'whole',
    this.removed = false,
  });

  /// [wholeMapKey], `plan:<plan id>` or `role:<role in lower case>`.
  final String key;
  final String label;

  /// A [PlanPriority] for a search plan; '' otherwise.
  final String priority;

  /// whole | plan | role
  final String kind;

  /// Only old maps name it: the plan or role was removed or renamed. Its
  /// maps can be read, pinned and exported, but not built again.
  final bool removed;

  static const whole = MapObjective(key: wholeMapKey, label: 'Whole profile');

  factory MapObjective.plan(SearchPlan p) =>
      MapObjective(key: 'plan:${p.id}', label: p.name, priority: p.priority, kind: 'plan');

  factory MapObjective.role(String role) =>
      MapObjective(key: 'role:${role.trim().toLowerCase()}', label: role.trim(), kind: 'role');

  /// The objective stored with a map; a map without one is the whole
  /// profile's.
  factory MapObjective.fromJson(Json j) {
    final key = str(j['key']);
    if (key.isEmpty || key == wholeMapKey) return whole;
    return MapObjective(
      key: key,
      label: str(j['label']).isEmpty ? key : str(j['label']),
      priority: str(j['priority']),
      kind: str(j['kind']).isEmpty ? key.split(':').first : str(j['kind']),
    );
  }

  Json toJson() => {'key': key, 'label': label, 'priority': priority, 'kind': kind};

  bool get isWhole => key == wholeMapKey;

  /// "Near home (immediate)", or the label alone.
  String get builtFor => priority.isEmpty ? label : '$label ($priority)';

  /// The name on its picker chip.
  String get chip =>
      [if (kind == 'role') '$label (target role)' else builtFor, if (removed) '(removed)'].join(' ');

  MapObjective get asRemoved =>
      MapObjective(key: key, label: label, priority: priority, kind: kind, removed: true);
}

/// The objectives to map: the whole profile, then each search plan
/// (immediate ones first, then in the person's order), then each target
/// role in the person's order. Objectives that only old maps name (a plan
/// or role since removed or renamed) come last, marked removed, so their
/// maps stay readable.
List<MapObjective> mapObjectives(
  CandidateProfile p,
  List<SearchPlan> plans, {
  Iterable<MapObjective> stored = const [],
}) {
  final out = <String, MapObjective>{wholeMapKey: MapObjective.whole};
  for (final pl in inRunOrder(plans.where((x) => !x.isDefault))) {
    out.putIfAbsent('plan:${pl.id}', () => MapObjective.plan(pl));
  }
  for (final r in p.targets.roles) {
    if (r.trim().isEmpty) continue;
    final o = MapObjective.role(r);
    out.putIfAbsent(o.key, () => o);
  }
  for (final o in stored) {
    out.putIfAbsent(o.key, () => o.asRemoved);
  }
  return out.values.toList();
}

/// What goes with a map request: the objective, the search plans that
/// rank it (immediate first, paused ones left out) and the target roles in
/// order.
class MapBrief {
  const MapBrief({
    this.objective = MapObjective.whole,
    this.plans = const [],
    this.roles = const [],
    this.objectivePlan,
  });

  /// The brief for [objective], from the profile [p] and the plans in force.
  factory MapBrief.of(MapObjective objective, CandidateProfile p, List<SearchPlan> plans) => MapBrief(
    objective: objective,
    plans: inRunOrder(plans.where((x) => !x.isDefault && !x.paused)),
    roles: [
      for (final r in p.targets.roles)
        if (r.trim().isNotEmpty) r.trim(),
    ],
    objectivePlan: plans.where((x) => 'plan:${x.id}' == objective.key).firstOrNull,
  );

  final MapObjective objective;
  final List<SearchPlan> plans;
  final List<String> roles;

  /// The plan the map is for, when it is for one (paused or not).
  final SearchPlan? objectivePlan;

  bool get hasPriorities => plans.isNotEmpty || roles.isNotEmpty;

  /// What the map is ranked by, highest first, as stored with it.
  List<String> get priorities => [
    for (final pl in plans) '${pl.name} (${pl.priority})',
    for (final r in roles) 'Target role: $r',
  ];

  /// True when the map in [content] was ranked by other priorities than
  /// these, or for its objective at another priority. A map from before
  /// priorities were recorded counts as different once there are plans.
  bool changedSince(Json content) {
    if (!content.containsKey('priorities')) return plans.isNotEmpty;
    final was = strs(content['priorities']);
    if (was.length != priorities.length) return true;
    for (final (i, s) in priorities.indexed) {
      if (was[i] != s) return true;
    }
    return objectiveOf(content).priority != objective.priority;
  }

  /// A plan as sent to the AI: its name, priority, roles, places, commute
  /// limit, search radius and countries; never its note.
  static Json _plan(SearchPlan pl, CandidateProfile p) => {
    'name': pl.name,
    'priority': pl.priority,
    'roles': pl.roles.isEmpty ? 'the profile\'s target roles' : pl.roles,
    'places': [for (final a in pl.areasFor(p)) a.place],
    if (pl.commuteMinutes != null) 'commute': 'at most ${pl.commuteMinutes} minutes door to door',
    if (pl.radiusMiles != null) 'radiusMiles': pl.radiusMiles,
    'countries': pl.countriesFor(p),
  };

  /// The priorities as sent to the AI.
  Json forPrompt(CandidateProfile p) => {
    'objective': {
      'name': objective.label,
      'kind': objective.isWhole ? 'whole profile' : objective.kind,
      if (objective.priority.isNotEmpty) 'priority': objective.priority,
      if (objectivePlan case final pl?) 'plan': _plan(pl, p),
    },
    'searchPlans': [
      for (final (i, pl) in plans.indexed) {'rank': i + 1, ..._plan(pl, p)},
    ],
    'targetRoles': roles,
  };
}

/// The objective a stored map was built for.
MapObjective objectiveOf(Json content) => MapObjective.fromJson(obj(content['objective']));

bool pinnedOf(Json content) => content['pinned'] == true;

/// The maps past the cap, from [newestFirst]: per objective, the unpinned
/// ones after the newest [cap]. Pinned maps are never dropped.
List<Report> mapsToPrune(List<Report> newestFirst, {int cap = mapCap}) {
  final kept = <String, int>{};
  final drop = <Report>[];
  for (final r in newestFirst) {
    final j = decodeObject(r.content);
    if (pinnedOf(j)) continue;
    final key = objectiveOf(j).key;
    final n = (kept[key] ?? 0) + 1;
    kept[key] = n;
    if (n > cap) drop.add(r);
  }
  return drop;
}

/// [newestFirst] grouped by objective key, each list still newest first.
Map<String, List<Report>> mapsByObjective(Iterable<Report> newestFirst) {
  final out = <String, List<Report>>{};
  for (final r in newestFirst) {
    out.putIfAbsent(objectiveOf(decodeObject(r.content)).key, () => []).add(r);
  }
  return out;
}

/// What changed between two versions of a map: plain comparison of the
/// path names as the AI gave them (ignoring case only, no fuzzy matching)
/// and of the recommended path, no AI.
class MapChange {
  const MapChange({this.added = const [], this.removed = const [], this.recommendedFrom, this.recommendedTo});

  factory MapChange.between(CareerMap now, CareerMap before) {
    String norm(String s) => s.trim().toLowerCase();
    final was = {for (final p in before.paths) norm(p.name)};
    final is_ = {for (final p in now.paths) norm(p.name)};
    final recChanged = norm(now.recommended) != norm(before.recommended);
    return MapChange(
      added: [
        for (final p in now.paths)
          if (!was.contains(norm(p.name))) p.name,
      ],
      removed: [
        for (final p in before.paths)
          if (!is_.contains(norm(p.name))) p.name,
      ],
      recommendedFrom: recChanged ? before.recommended : null,
      recommendedTo: recChanged ? now.recommended : null,
    );
  }

  final List<String> added, removed;

  /// Set only when the recommended path changed.
  final String? recommendedFrom, recommendedTo;

  bool get none => added.isEmpty && removed.isEmpty && recommendedTo == null;

  /// One plain line, such as "New path: Into management. Dropped: Agency
  /// work. Recommended path changed from Into informatics to Into
  /// management."
  String get line {
    if (none) return 'No change to the paths or the recommended path.';
    return [
      if (added.isNotEmpty) '${added.length == 1 ? 'New path' : 'New paths'}: ${added.join(', ')}.',
      if (removed.isNotEmpty) 'Dropped: ${removed.join(', ')}.',
      if (recommendedTo != null)
        (recommendedFrom ?? '').isEmpty
            ? 'Recommended path is now $recommendedTo.'
            : (recommendedTo ?? '').isEmpty
            ? 'No path recommended now (was $recommendedFrom).'
            : 'Recommended path changed from $recommendedFrom to $recommendedTo.',
    ].join(' ');
  }
}

/// A map as Markdown, for saving or sharing: what it was built for, the
/// priorities, the recommended path, each path with its steps, the trends
/// and the sources.
String careerMapMarkdown(
  CareerMap m, {
  required String created,
  MapObjective objective = MapObjective.whole,
  List<String> priorities = const [],
  List<Source> sources = const [],
}) {
  final b = StringBuffer('# Career map: ${objective.label}\n\n');
  b.writeln('Built for: ${objective.builtFor}  ');
  b.writeln('Made: $created');
  if (priorities.isNotEmpty) b.writeln('\nPriorities used, highest first: ${priorities.join('; ')}');
  if (m.current.isNotEmpty || m.currentSummary.isNotEmpty) {
    b.writeln('\n## Now: ${m.current.isEmpty ? 'your current role' : m.current}\n');
    if (m.currentSummary.isNotEmpty) b.writeln(m.currentSummary);
  }
  if (m.recommended.isNotEmpty) {
    b.writeln('\n## Recommended: ${m.recommended}\n');
    if (m.rationale.isNotEmpty) b.writeln(m.rationale);
  }
  if (m.conflicts.isNotEmpty) {
    b.writeln('\n## Where your priorities and the evidence differ\n');
    for (final c in m.conflicts) {
      b.writeln('- $c');
    }
  }
  for (final p in m.paths) {
    b.writeln('\n## ${p.name}${p.name == m.recommended ? ' (recommended)' : ''}\n');
    final tags = [p.direction, p.realism, if (p.ai.exposure.isNotEmpty) 'AI exposure ${p.ai.exposure}'];
    b.writeln('*${tags.where((t) => t.isNotEmpty).join(' · ')}*\n');
    if (p.summary.isNotEmpty) b.writeln('${p.summary}\n');
    for (final (i, s) in p.steps.indexed) {
      final facts = [
        s.timeframe,
        s.salary,
        if (s.likelihood > 0) '${s.likelihood}% likely',
      ].where((x) => x.isNotEmpty).join(' · ');
      b.writeln('${i + 1}. **${s.role}**${facts.isEmpty ? '' : ' ($facts)'}');
      for (final r in s.requirements) {
        b.writeln('   - $r');
      }
    }
    if (p.risks.isNotEmpty) b.writeln('\nRisks: ${p.risks.join('; ')}');
    if (p.firstMoves.isNotEmpty) b.writeln('\nFirst moves: ${p.firstMoves.join('; ')}');
  }
  if (m.trends.isNotEmpty) {
    b.writeln('\n## Hiring trends\n');
    for (final t in m.trends) {
      b.writeln('- $t');
    }
  }
  if (sources.isNotEmpty) {
    b.writeln('\n## Sources\n');
    for (final s in sources) {
      b.writeln('- [${s.title.isEmpty ? s.url : s.title}](${s.url})');
    }
  }
  return b.toString();
}

/// Career maps on the book.
extension CareerMapBook on CareerBook {
  /// Every kept map, newest first.
  Future<List<Report>> careerMaps() =>
      (db.select(db.careerReports)
            ..where((r) => r.kind.equals('career_map') & r.deleted.not())
            ..orderBy([(r) => OrderingTerm.desc(r.created), (r) => OrderingTerm.desc(r.id)]))
          .get();

  /// Saves a map built for [brief], with what it was built for and the
  /// priorities it was ranked by. [at] is local yyyy-MM-ddTHH:mm:ss, so two
  /// maps on one day keep their order.
  Future<String> saveCareerMap(AiResult r, MapBrief brief, {required String at}) => saveReport(
    'career_map',
    {...r.data, 'objective': brief.objective.toJson(), 'priorities': brief.priorities},
    r.sources,
    at: at,
  );

  /// Pins or unpins a map; a pinned map is never pruned, and one unpinned
  /// past the cap goes at once.
  Future<void> pinMap(Report r, {required bool pinned}) async {
    final j = {...decodeObject(r.content)};
    if (pinned) {
      j['pinned'] = true;
    } else {
      j.remove('pinned');
    }
    await save(db.careerReports, r.copyWith(content: jsonEncode(j)), r.id);
    if (!pinned) await pruneReports('career_map');
  }
}
