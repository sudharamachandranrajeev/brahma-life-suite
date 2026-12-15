import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:udyoga/app/providers.dart';
import 'package:udyoga/domain/advisor.dart';
import 'package:udyoga/domain/ai.dart';
import 'package:udyoga/domain/book.dart';
import 'package:udyoga/domain/career_maps.dart';
import 'package:udyoga/domain/json.dart';
import 'package:udyoga/domain/profile.dart';
import 'package:udyoga/domain/search_plans.dart';
import 'package:udyoga/ui/career_page.dart';

import 'app_harness.dart';
import 'support.dart';

/// A made-up map with [paths] by name.
Json map(List<String> paths, {String recommended = '', List<String> conflicts = const []}) => {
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
          {'role': '$p step', 'timeframe': '1-2 years', 'likelihood': 60},
        ],
      },
  ],
  'recommended': recommended,
  'rationale': 'Made up.',
  'conflicts': conflicts,
};

/// Answers every map request with a made-up map and counts the requests.
class _FakeAi implements Ai {
  var asked = 0;

  @override
  String get model => 'fake-model';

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
    asked++;
    return AiResult(map(['Fresh path $asked'], recommended: 'Fresh path $asked'));
  }
}

const near = SearchPlan(
  id: 'near-home',
  name: 'Near home',
  priority: PlanPriority.immediate,
  places: [HomeArea(place: 'Exampletown')],
);

Future<void> seed(CareerBook book) async {
  await book.saveProfile(sampleProfile);
  await book.savePlan(near);
  final brief = MapBrief.of(MapObjective.whole, sampleProfile, const [near]);
  await book.saveCareerMap(
    AiResult(map(['Into informatics', 'Agency work'], recommended: 'Into informatics')),
    brief,
    at: '2026-11-01T09:00:00',
  );
  await book.saveCareerMap(
    AiResult(
      map(
        ['Into informatics', 'Into management'],
        recommended: 'Into management',
        conflicts: ['Few management posts near Exampletown.'],
      ),
    ),
    brief,
    at: '2026-12-01T09:00:00',
  );
}

void main() {
  testWidgets('the map shows what it was built for, the priorities and what changed', (tester) async {
    final app = AppHarness(tester)..desktop();
    await app.open(seed: seed);
    await app.run(home: const CareerPage());

    // The picker: the whole profile, the plan, then each target role.
    expect(find.byKey(const ValueKey('career.map.objective.whole')), findsOneWidget);
    expect(find.text('Near home (immediate)'), findsOneWidget);
    expect(find.text('Clinical Informatics Nurse (target role)'), findsOneWidget);

    expect(find.text('Built for: Whole profile'), findsOneWidget);
    expect(
      find.text(
        'Priorities used, highest first: Near home (immediate); Target role: Clinical Informatics Nurse; '
        'Target role: Digital Nurse Specialist',
      ),
      findsOneWidget,
    );
    final changed = tester.widget<Text>(find.byKey(const ValueKey('career.map.changed'))).data!;
    expect(changed, startsWith('What changed since 1 Nov 2026, 09:00 (path names as the AI gave them): '));
    expect(changed, contains('New path: Into management. Dropped: Agency work.'));
    expect(changed, contains('Recommended path changed from Into informatics to Into management.'));
    expect(find.text('Few management posts near Exampletown.'), findsOneWidget);
    expect(find.text('Past maps (2)'), findsOneWidget);
    expect(find.byKey(const ValueKey('career.map.export')), findsOneWidget);

    // A plan with no map yet says what its map would be.
    await app.tap(find.byKey(const ValueKey('career.map.objective.plan:near-home')));
    expect(find.text('Built for: Whole profile'), findsNothing);
    expect(find.textContaining('A map aimed at your search plan "Near home" (immediate)'), findsOneWidget);
    await app.close();
  });

  testWidgets('Pin keeps a map; Past maps opens an old version read only', (tester) async {
    final app = AppHarness(tester)..desktop();
    await app.open(seed: seed);
    await app.run(home: const CareerPage());

    await app.tap(find.byKey(const ValueKey('career.map.pin')));
    expect(find.text('Unpin'), findsOneWidget);
    expect(find.textContaining('· Pinned'), findsOneWidget);
    await tester.runAsync(() async {
      final newest = (await app.book.careerMaps()).first;
      expect(pinnedOf(decodeObject(newest.content)), isTrue);
    });

    await app.tap(find.byKey(const ValueKey('career.map.past')));
    expect(find.text('Past maps: Whole profile'), findsOneWidget);
    expect(find.text('1 Dec 2026, 09:00 (newest)'), findsOneWidget);
    expect(find.text('Recommended: Into management · Pinned'), findsOneWidget);
    await app.tapText('1 Nov 2026, 09:00');

    // The old version, read only: no Refresh, no "Target this path", and no
    // "What changed" line, as it is the oldest kept.
    expect(find.text('Map of 1 Nov 2026, 09:00'), findsOneWidget);
    expect(find.text('Built for: Whole profile'), findsOneWidget);
    expect(find.byKey(const ValueKey('career.map.changed')), findsNothing);
    expect(find.byKey(const ValueKey('career.map.past')), findsNothing);
    await app.tapText('Agency work');
    expect(find.text('Target this path'), findsNothing);
    await app.close();
  });

  testWidgets('Build and Refresh ask the AI and show the new map; a priority change is flagged', (
    tester,
  ) async {
    final app = AppHarness(tester)..desktop();
    await app.open(seed: seed);
    final ai = _FakeAi();
    await app.run(
      home: const CareerPage(),
      overrides: [advisorProvider.overrideWith((ref) async => Advisor(ai, today: '2026-12-02'))],
    );
    expect(find.byKey(const ValueKey('career.map.stale')), findsNothing);

    // Build the plan's first map.
    await app.tap(find.byKey(const ValueKey('career.map.objective.plan:near-home')));
    expect(find.text('Build'), findsOneWidget);
    await app.tap(find.byKey(const ValueKey('career.map.build')));
    await app.settle();
    expect(ai.asked, 1);
    expect(find.text('Built for: Near home (immediate)'), findsOneWidget);
    expect(find.text('Refresh'), findsOneWidget);

    // Near home becomes a backup plan: the whole-profile map is out of date.
    await tester.runAsync(() async {
      await app.book.savePlan(near.copyWith(priority: PlanPriority.backup, order: 0));
    });
    // Opened afresh, as after a restart.
    await tester.pumpWidget(const SizedBox());
    await app.run(
      home: const CareerPage(),
      overrides: [advisorProvider.overrideWith((ref) async => Advisor(ai, today: '2026-12-02'))],
    );
    expect(find.text('Your priorities changed since this map was made — press Refresh.'), findsOneWidget);
    await app.tap(find.byKey(const ValueKey('career.map.build')));
    await app.settle();
    expect(ai.asked, 2);
    expect(find.byKey(const ValueKey('career.map.stale')), findsNothing);
    expect(find.textContaining('Near home (backup)'), findsWidgets);
    expect(find.text('Past maps (3)'), findsOneWidget);
    await app.close();
  });

  testWidgets('a removed plan keeps its past maps but has no Build or Refresh', (tester) async {
    final app = AppHarness(tester)..desktop();
    await app.open(
      seed: (b) async {
        await seed(b);
        const gone = MapObjective(key: 'plan:gone', label: 'Old plan', priority: 'backup', kind: 'plan');
        await b.saveCareerMap(
          AiResult(map(['Old path'], recommended: 'Old path')),
          const MapBrief(objective: gone),
          at: '2026-10-01T09:00:00',
        );
      },
    );
    await app.run(
      home: const CareerPage(),
      overrides: [advisorProvider.overrideWith((ref) async => Advisor(_FakeAi(), today: '2026-12-02'))],
    );
    expect(find.byKey(const ValueKey('career.map.build')), findsOneWidget);
    await app.tap(find.byKey(const ValueKey('career.map.objective.plan:gone')));
    expect(find.text('Old plan (backup) (removed)'), findsOneWidget);
    expect(find.byKey(const ValueKey('career.map.removed')), findsOneWidget);
    expect(find.byKey(const ValueKey('career.map.build')), findsNothing);
    expect(find.text('Built for: Old plan (backup)'), findsOneWidget);
    expect(find.byKey(const ValueKey('career.map.past')), findsOneWidget);
    await app.tapText('Old path');
    expect(find.text('Target this path'), findsNothing);
    await app.close();
  });
}
