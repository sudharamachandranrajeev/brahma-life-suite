import 'package:brahma/app/app_prefs.dart';
import 'package:brahma/app/recent_searches.dart';
import 'package:brahma/ui/shortcuts_dialog.dart';
import 'package:brahma_core/brahma_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeDb implements SyncedDatabase {
  final Map<String, String> settings = {};
  bool failWrites = false;

  @override
  Future<String?> localSetting(String key) async => settings[key];

  @override
  Future<void> setLocalSetting(String key, String value) async {
    if (failWrites) throw StateError('Simulated DB write failure');
    settings[key] = value;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSession implements CoreSession {
  _FakeSession(this.db);

  @override
  final _FakeDb db;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

SuiteApp _dummyApp(String id, String name) => SuiteApp(
  identity: AppIdentity(id: id, name: name, androidPackage: 'com.brahma.$id'),
  tagline: '$name tagline',
  icon: Icons.apps,
  open: (_) => throw UnimplementedError(),
  overrides: (_) => const [],
  hints: const {},
  theme: (_, _) => ThemeData.light(),
  home: (_) => const SizedBox.shrink(),
  summary: (_) => const SizedBox.shrink(),
);

void main() {
  group('sanitizeRecentSearches & RecentSearchesNotifier', () {
    test('sanitizes non-strings, control chars, length, duplicates, and caps at maxRecentSearches', () {
      final result = sanitizeRecentSearches([
        '  Sentinel  ',
        'sentinel',
        '',
        '   ',
        123,
        null,
        'bad\nquery',
        'a' * 65,
        'Backup',
        'Help',
        'Settings',
        'Artha',
        'Vidya',
        'ExtraBeyondCap',
      ]);
      expect(result, ['Sentinel', 'Backup', 'Help', 'Settings', 'Artha', 'Vidya']);
      expect(result.length, maxRecentSearches);
    });

    test('records, deduplicates to front, removes, clears, and persists across containers', () async {
      final db = _FakeDb();
      final session = _FakeSession(db);
      final container1 = ProviderContainer(overrides: [coreSessionProvider.overrideWithValue(session)]);
      addTearDown(container1.dispose);

      expect(await container1.read(recentSearchesProvider.future), isEmpty);

      await container1.read(recentSearchesProvider.notifier).record('Sentinel');
      await container1.read(recentSearchesProvider.notifier).record('Backup');
      await container1.read(recentSearchesProvider.notifier).record('sentinel'); // moves to front
      expect(container1.read(recentSearchesProvider).value, ['sentinel', 'Backup']);

      // Reload in a fresh container to verify persistence.
      final container2 = ProviderContainer(overrides: [coreSessionProvider.overrideWithValue(session)]);
      addTearDown(container2.dispose);
      expect(await container2.read(recentSearchesProvider.future), ['sentinel', 'Backup']);

      await container2.read(recentSearchesProvider.notifier).remove('BACKUP');
      expect(container2.read(recentSearchesProvider).value, ['sentinel']);

      await container2.read(recentSearchesProvider.notifier).clear();
      expect(container2.read(recentSearchesProvider).value, isEmpty);
    });

    test('leaves state unchanged when DB write fails', () async {
      final db = _FakeDb();
      final session = _FakeSession(db);
      final container = ProviderContainer(overrides: [coreSessionProvider.overrideWithValue(session)]);
      addTearDown(container.dispose);

      await container.read(recentSearchesProvider.notifier).record('Artha');
      db.failWrites = true;

      await expectLater(
        container.read(recentSearchesProvider.notifier).record('Vidya'),
        throwsA(isA<StateError>()),
      );
      expect(container.read(recentSearchesProvider).value, ['Artha']);
    });
  });

  group('pinnedAppsForShortcuts & ShortcutsDialog', () {
    test('returns only visible pinned apps in order capped at 9', () {
      final apps = [for (var i = 1; i <= 11; i++) _dummyApp('app$i', 'App $i')];
      final prefs = AppPrefs(pinned: {for (var i = 1; i <= 11; i++) 'app$i'}, hidden: const {'app2'});
      final visible = prefs.visibleSuiteApps(apps);
      final shortcuts = pinnedAppsForShortcuts(visible, prefs);

      expect(shortcuts.length, 9);
      expect(shortcuts.map((a) => a.identity.id), [
        'app1',
        'app3',
        'app4',
        'app5',
        'app6',
        'app7',
        'app8',
        'app9',
        'app10',
      ]);
    });

    testWidgets('ShortcutsDialog renders empty hint when no apps are pinned', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: ShortcutsDialog())));
      expect(find.text('Keyboard shortcuts'), findsOneWidget);
      expect(find.text('Open Quick Search'), findsOneWidget);
      expect(find.textContaining('Pin apps from Manage apps'), findsOneWidget);
    });

    testWidgets('ShortcutsDialog renders pinned app launch rows', (tester) async {
      final pinned = [_dummyApp('artha', 'Artha'), _dummyApp('vidya', 'Vidya')];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: ShortcutsDialog(pinnedApps: pinned)),
        ),
      );
      expect(find.text('Open Artha'), findsOneWidget);
      expect(find.text('Open Vidya'), findsOneWidget);
    });
  });
}
