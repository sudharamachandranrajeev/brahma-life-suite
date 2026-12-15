import 'dart:convert';

import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:flutter_test/flutter_test.dart';
import 'package:udyoga/domain/advisor.dart';
import 'package:udyoga/domain/ai.dart';
import 'package:udyoga/domain/book.dart';
import 'package:udyoga/domain/career_file.dart' show unknownKeysLine;
import 'package:udyoga/domain/career_maps.dart';
import 'package:udyoga/domain/companion_service.dart';
import 'package:udyoga/domain/insights.dart';
import 'package:udyoga/domain/json.dart';
import 'package:udyoga/domain/profile.dart';
import 'package:udyoga/domain/refresh.dart';
import 'package:udyoga/domain/search_plans.dart';

import 'support.dart';

const today = '2026-11-19';

/// Records each request and answers with a made-up map.
class _Recorder implements Ai {
  final requests = <List<Json>>[];

  @override
  String get model => 'test';

  @override
  Future<AiResult> ask({
    required String system,
    required List<Json> content,
    required Json schema,
    bool web = false,
    int searches = 8,
    String effort = 'high',
    int maxTokens = 32000,
    void Function(String status)? onProgress,
  }) async {
    requests.add(content);
    return AiResult({
      'jobs': <Json>[],
      ...map(['Into informatics'], recommended: 'Into informatics'),
    });
  }
}

/// A made-up map with [paths] by name.
Json map(List<String> paths, {String recommended = ''}) => {
  'current': {'role': 'Staff Nurse', 'level': 'Band 5', 'summary': 'Ward nurse.'},
  'paths': [
    for (final p in paths)
      {
        'name': p,
        'direction': 'specialist',
        'realism': 'likely',
        'summary': 'A made-up path.',
        'aiOutlook': {'exposure': 'low'},
        'steps': [
          {
            'role': '$p step',
            'timeframe': '1-2 years',
            'salaryRange': '£30k-£35k',
            'likelihood': 60,
            'requirements': ['A made-up requirement'],
          },
        ],
        'risks': <String>[],
        'firstMoves': <String>[],
      },
  ],
  'recommended': recommended,
  'rationale': 'Made up.',
  'marketTrends': <String>[],
};

const near = SearchPlan(
  id: 'near-home',
  name: 'Near home',
  priority: PlanPriority.immediate,
  places: [HomeArea(place: 'Exampletown')],
  commuteMinutes: 45,
  countries: ['GB'],
  roles: ['Ward Clerk'],
  note: 'Call 07700 900000 about the Exampletown post',
);

const abroad = SearchPlan(id: 'abroad', name: 'Abroad', countries: ['IE']);

String text(List<Json> content) => content.map((c) => str(c['text'])).join('\n');

Json priorities(List<Json> content) {
  final t = text(content);
  final m = RegExp(r'<priorities>\n(.*)\n</priorities>', dotAll: true).firstMatch(t);
  return m == null ? const {} : obj(jsonDecode(m[1]!));
}

void main() {
  group('the map prompt', () {
    test('sends the plans in priority order, the roles in order, and the ranking instruction', () async {
      final ai = _Recorder();
      // Backup first and immediate second: the brief puts immediate first.
      final brief = MapBrief.of(MapObjective.whole, sampleProfile, [abroad, near]);
      await Advisor(ai, today: today).careerMap(sampleProfile, brief: brief);
      final content = ai.requests.single;
      final pr = priorities(content);
      expect(objs(pr['searchPlans']).map((p) => (p['rank'], p['name'], p['priority'])), [
        (1, 'Near home', 'immediate'),
        (2, 'Abroad', 'backup'),
      ]);
      expect(pr['targetRoles'], ['Clinical Informatics Nurse', 'Digital Nurse Specialist']);
      final first = objs(pr['searchPlans']).first;
      expect(first['places'], ['Exampletown']);
      expect(first['roles'], ['Ward Clerk']);
      expect(first['countries'], ['GB']);
      expect(first['commute'], 'at most 45 minutes door to door');
      expect(objs(pr['searchPlans']).last['roles'], "the profile's target roles");
      expect(objs(pr['searchPlans']).last['countries'], ['IE']);
      // The plan's own note (here with a phone number) is never sent.
      expect(text(content), isNot(contains('07700')));
      expect(jsonEncode(pr), isNot(contains('note')));
      final instruction = text(content);
      expect(instruction, contains('Rank the paths by these priorities, immediate ones first'));
      expect(instruction, contains('Where a priority conflicts with the evidence'));
      expect(instruction, contains('honestly and kindly'));
      expect(instruction, contains('Map every realistic career progression'));
      expect(brief.priorities, [
        'Near home (immediate)',
        'Abroad (backup)',
        ...sampleProfile.targets.roles.map((r) => 'Target role: $r'),
      ]);
    });

    test('a map for one plan says which objective it serves', () async {
      final ai = _Recorder();
      final brief = MapBrief.of(MapObjective.plan(near), sampleProfile, [near, abroad]);
      await Advisor(ai, today: today).careerMap(sampleProfile, brief: brief);
      final t = text(ai.requests.single);
      expect(t, contains('This map is for one objective: "Near home (immediate)"'));
      expect(obj(priorities(ai.requests.single)['objective']), {
        'name': 'Near home',
        'kind': 'plan',
        'priority': 'immediate',
      });
    });

    test('without plans or target roles the whole-profile map works as before', () async {
      final ai = _Recorder();
      final p = sampleProfile.copyWith(targets: sampleProfile.targets.copyWith(roles: const []));
      await Advisor(ai, today: today).careerMap(p);
      final t = text(ai.requests.single);
      expect(t, isNot(contains('<priorities>')));
      expect(t, contains('Map every realistic career progression'));
      expect(t, contains('Recommend one path and say why'));
      expect(MapBrief.of(MapObjective.whole, p, const [SearchPlan.byDefault]).hasPriorities, isFalse);
    });
  });

  test('objectives: whole profile, then plans immediate first, then target roles, then old ones', () {
    final os = mapObjectives(
      sampleProfile,
      [abroad, near, SearchPlan.byDefault],
      stored: [
        const MapObjective(key: 'plan:gone', label: 'Old plan', kind: 'plan'),
        MapObjective.whole,
      ],
    );
    expect(os.map((o) => o.key), [
      wholeMapKey,
      'plan:near-home',
      'plan:abroad',
      'role:clinical informatics nurse',
      'role:digital nurse specialist',
      'plan:gone',
    ]);
    expect(os[1].builtFor, 'Near home (immediate)');
    expect(os.first.builtFor, 'Whole profile');
  });

  group('stored maps', () {
    late CareerBook book;
    setUp(() async {
      book = CareerBook(await Store.open(memoryDatabase()));
    });

    Future<String> save(MapObjective o, String at, {List<String> paths = const ['A']}) => book.saveCareerMap(
      AiResult(map(paths)),
      MapBrief(objective: o, plans: const [near]),
      at: at,
    );

    test('each objective keeps its own maps; the newest of each is its latest', () async {
      await book.saveReport('career_map', map(['Old']), const [], at: '2026-10-01');
      await save(MapObjective.whole, '2026-11-01T09:00:00', paths: ['W1']);
      await save(MapObjective.plan(near), '2026-11-02T09:00:00', paths: ['N1']);
      await save(MapObjective.whole, '2026-11-02T10:00:00', paths: ['W2']);
      await save(MapObjective.whole, '2026-11-02T11:00:00', paths: ['W3']);
      final by = mapsByObjective(await book.careerMaps());
      expect(by.keys, [wholeMapKey, 'plan:near-home']);
      List<String> names(String key) => [
        for (final r in by[key]!) CareerMap(decodeObject(r.content)).paths.first.name,
      ];
      // The map from before objectives counts as the whole profile's.
      expect(names(wholeMapKey), ['W3', 'W2', 'W1', 'Old']);
      expect(names('plan:near-home'), ['N1']);
      final j = decodeObject(by['plan:near-home']!.first.content);
      expect(objectiveOf(j).builtFor, 'Near home (immediate)');
      expect(strs(j['priorities']), ['Near home (immediate)']);
    });

    test('pruning keeps 12 unpinned per objective and every pinned one', () async {
      await save(MapObjective.whole, '2026-01-01T00:00:00', paths: ['Pinned']);
      final pinned = (await book.careerMaps()).single;
      await book.pinMap(pinned, pinned: true);
      for (var i = 1; i <= 14; i++) {
        final d = '2026-02-${i.toString().padLeft(2, '0')}T00:00:00';
        await save(MapObjective.whole, d);
        await save(MapObjective.plan(near), d);
      }
      final by = mapsByObjective(await book.careerMaps());
      expect(by[wholeMapKey]!.length, 13);
      expect(by[wholeMapKey]!.last.id, pinned.id, reason: 'the pinned map outlives the cap');
      expect(by['plan:near-home']!.length, 12);
      expect(by['plan:near-home']!.last.created, '2026-02-03T00:00:00');

      // Unpinned, it goes at the next prune.
      await book.pinMap((await book.careerMaps()).firstWhere((r) => r.id == pinned.id), pinned: false);
      expect(await book.pruneReports('career_map'), 1);
      expect(mapsByObjective(await book.careerMaps())[wholeMapKey]!.length, 12);
    });

    test('the monthly routine refreshes the whole profile and immediate plans that have a map', () async {
      await book.saveProfile(sampleProfile);
      await book.setPref(PrefKeys.aiRoutine, 'weekly');
      await book.savePlan(near);
      await book.savePlan(abroad);
      const old = '2026-09-01T08:00:00';
      await save(MapObjective.plan(near), old);
      await save(MapObjective.plan(abroad), old);
      final ai = _Recorder();
      final r = await Refresher(book, quietClient(), advisor: Advisor(ai, today: today)).run(today: today);
      expect(r.mapRefreshed, isTrue, reason: '${r.problems}');
      final by = mapsByObjective(await book.careerMaps());
      expect(by[wholeMapKey]!.length, 1, reason: 'built, as there was none');
      expect(by['plan:near-home']!.length, 2, reason: 'immediate and over 30 days old');
      expect(by['plan:abroad']!.length, 1, reason: 'backup maps are refreshed by hand');
      expect(by['plan:near-home']!.first.created, startsWith(today));
    });
  });

  group('what changed', () {
    test('names paths added and dropped and a new recommendation', () {
      final before = CareerMap(map(['Into informatics', 'Agency work'], recommended: 'Into informatics'));
      final now = CareerMap(map(['Into informatics', 'Into management'], recommended: 'Into management'));
      final c = MapChange.between(now, before);
      expect(c.added, ['Into management']);
      expect(c.removed, ['Agency work']);
      expect(
        c.line,
        'New path: Into management. Dropped: Agency work. Recommended path changed from Into informatics to '
        'Into management.',
      );
    });

    test('says so when nothing changed, ignoring case', () {
      final c = MapChange.between(
        CareerMap(map(['into informatics'], recommended: 'Into Informatics')),
        CareerMap(map(['Into informatics'], recommended: 'Into informatics')),
      );
      expect(c.none, isTrue);
      expect(c.line, 'No change to the paths or the recommended path.');
    });
  });

  test('the Markdown export has what it was built for, the priorities, the paths and sources', () {
    final md = careerMapMarkdown(
      CareerMap({
        ...map(['Into informatics', 'Agency work'], recommended: 'Into informatics'),
        'conflicts': ['Near home has few informatics posts within 45 minutes.'],
      }),
      created: '2 Nov 2026, 10:00',
      objective: MapObjective.plan(near),
      priorities: const ['Near home (immediate)', 'Abroad (backup)'],
      sources: const [(title: 'Example pay scales', url: 'https://example.com/pay')],
    );
    expect(md, startsWith('# Career map: Near home\n'));
    expect(md, contains('Built for: Near home (immediate)'));
    expect(md, contains('Made: 2 Nov 2026, 10:00'));
    expect(md, contains('Priorities used, highest first: Near home (immediate); Abroad (backup)'));
    expect(md, contains('## Recommended: Into informatics'));
    expect(md, contains('- Near home has few informatics posts within 45 minutes.'));
    expect(md, contains('## Into informatics (recommended)'));
    expect(md, contains('## Agency work\n'));
    expect(md, contains('1. **Into informatics step** (1-2 years · £30k-£35k · 60% likely)'));
    expect(md, contains('- [Example pay scales](https://example.com/pay)'));
  });

  test('a read of the folders names career-file keys Udyoga does not use', () {
    const r = ScanReport(found: 2, unknownKeys: ['priorities']);
    expect(r.summary, '2 documents found. ${unknownKeysLine(const ['priorities'])}');
    expect(const ScanReport(found: 2).summary, '2 documents found');
  });
}
