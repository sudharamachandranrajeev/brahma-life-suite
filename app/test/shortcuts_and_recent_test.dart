import 'package:brahma/app/app_prefs.dart';
import 'package:brahma/app/backup.dart';
import 'package:brahma/app/backup_reminder.dart';
import 'package:brahma/app/linked_releases.dart';
import 'package:brahma/app/providers.dart';
import 'package:brahma/app/recent_searches.dart';
import 'package:brahma/app/session.dart';
import 'package:brahma/ui/command_palette.dart';
import 'package:brahma/ui/home_page.dart';
import 'package:brahma/ui/shortcuts_dialog.dart';
import 'package:brahma_core/brahma_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeDb implements SyncedDatabase {
  final Map<String, String> settings = {};
  bool failWrites = false;
  int writeCount = 0;

  @override
  Future<String?> localSetting(String key) async => settings[key];

  @override
  Future<void> setLocalSetting(String key, String value) async {
    if (failWrites) throw StateError('Simulated DB write failure');
    writeCount++;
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

class _FakeSync extends SyncController {
  @override
  SyncState build() => const SyncState(SyncPhase.signedOut);
}

class _FakeAppLock extends AppLock {
  _FakeAppLock(this._state);
  final AppLockState _state;

  @override
  Future<AppLockState> build() async => _state;
}

class _FakeSuiteSession implements SuiteSession {
  _FakeSuiteSession(this.apps);

  @override
  final List<SuiteApp> apps;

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
  home: (_) => Scaffold(body: Text('$name home screen')),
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
      await container1.read(recentSearchesProvider.notifier).record('sentinel');
      expect(container1.read(recentSearchesProvider).value, ['sentinel', 'Backup']);

      // Reload in a fresh container to verify persistence.
      final container2 = ProviderContainer(overrides: [coreSessionProvider.overrideWithValue(session)]);
      addTearDown(container2.dispose);
      expect(await container2.read(recentSearchesProvider.future), ['sentinel', 'Backup']);

      final writesBefore = db.writeCount;
      await container2.read(recentSearchesProvider.notifier).remove('NotPresent');
      expect(db.writeCount, writesBefore); // No-op remove skips DB write.

      await container2.read(recentSearchesProvider.notifier).remove('BACKUP');
      expect(container2.read(recentSearchesProvider).value, ['sentinel']);

      await container2.read(recentSearchesProvider.notifier).clear();
      expect(container2.read(recentSearchesProvider).value, isEmpty);
    });

    test('handles corrupted, non-list, and oversized stored JSON safely', () async {
      for (final bad in ['{not json', '{"a":1}', '["${'x' * 9000}"]']) {
        final db = _FakeDb()..settings['suite.quick_search.recent.v1'] = bad;
        final container = ProviderContainer(
          overrides: [coreSessionProvider.overrideWithValue(_FakeSession(db))],
        );
        addTearDown(container.dispose);
        expect(await container.read(recentSearchesProvider.future), isEmpty);
      }
    });

    test('leaves state unchanged when DB write fails on record, remove, or clear', () async {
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

      await expectLater(
        container.read(recentSearchesProvider.notifier).remove('Artha'),
        throwsA(isA<StateError>()),
      );
      expect(container.read(recentSearchesProvider).value, ['Artha']);

      await expectLater(container.read(recentSearchesProvider.notifier).clear(), throwsA(isA<StateError>()));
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

  group('CommandPalette & HomePage shortcuts', () {
    testWidgets('CommandPalette records recent searches, shows/clears chips, and opens ShortcutsDialog', (
      tester,
    ) async {
      final db = _FakeDb();
      final session = _FakeSession(db);
      final artha = _dummyApp('artha', 'Artha');
      SuiteApp? opened;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            coreSessionProvider.overrideWithValue(session),
            suiteProvider.overrideWithValue(_FakeSuiteSession([artha])),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: ElevatedButton(
                  onPressed: () => showCommandPalette(context, onOpenApp: (a) => opened = a),
                  child: const Text('Open palette'),
                ),
              ),
            ),
          ),
        ),
      );

      // Open palette, search "Artha", and tap it -> records recent search.
      await tester.tap(find.text('Open palette'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Artha');
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, 'Artha'));
      await tester.pumpAndSettle();
      expect(opened?.identity.id, 'artha');

      // Reopen palette -> shows "Recent searches" chip "Artha", Clear clears it.
      await tester.tap(find.text('Open palette'));
      await tester.pumpAndSettle();
      expect(find.text('Recent searches'), findsOneWidget);
      expect(find.widgetWithText(InputChip, 'Artha'), findsOneWidget);

      await tester.tap(find.text('Clear'));
      await tester.pumpAndSettle();
      expect(find.text('Recent searches'), findsNothing);

      // Pick "Keyboard shortcuts" -> opens ShortcutsDialog.
      await tester.enterText(find.byType(TextField), 'Keyboard');
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, 'Keyboard shortcuts'));
      await tester.pumpAndSettle();
      expect(find.byType(ShortcutsDialog), findsOneWidget);
    });

    testWidgets('HomePage ? opens ShortcutsDialog when unlocked, ignored when locked', (tester) async {
      final db = _FakeDb();
      final session = _FakeSession(db);
      final artha = _dummyApp('artha', 'Artha');

      Widget buildHome({required bool locked}) => ProviderScope(
        key: ValueKey(locked),
        overrides: [
          coreSessionProvider.overrideWithValue(session),
          suiteProvider.overrideWithValue(_FakeSuiteSession([artha])),
          syncProvider.overrideWith(_FakeSync.new),
          appLockProvider.overrideWith(() => _FakeAppLock(AppLockState(enabled: locked, locked: locked))),
          sentinelProvider.overrideWithValue(const SentinelReport([], checking: false, snoozed: 0)),
          localBackupCountProvider.overrideWith((_) async => 1),
          backupStatusProvider.overrideWith(
            (_) async => BackupStatus(
              count: 1,
              latestBackupUtc: DateTime.utc(2026, 12, 16),
              daysSinceLatest: 0,
              isOverdue: false,
              intervalDays: 14,
              reminderEnabled: true,
            ),
          ),
          linkedReleaseDetailsProvider.overrideWith((_) async => const {}),
          linkedReleasesProvider.overrideWith((_) async => const <String, String>{}),
        ],
        child: const MaterialApp(home: HomePage()),
      );

      // 1. Unlocked: pressing '?' opens ShortcutsDialog.
      await tester.pumpWidget(buildHome(locked: false));
      await tester.pumpAndSettle();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.slash, character: '?');
      await tester.sendKeyUpEvent(LogicalKeyboardKey.slash);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
      expect(find.byType(ShortcutsDialog), findsOneWidget);

      // Dismiss dialog.
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.byType(ShortcutsDialog), findsNothing);

      // 2. Locked: pressing '?' does NOT open ShortcutsDialog.
      await tester.pumpWidget(buildHome(locked: true));
      await tester.pumpAndSettle();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.slash, character: '?');
      await tester.sendKeyUpEvent(LogicalKeyboardKey.slash);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
      expect(find.byType(ShortcutsDialog), findsNothing);
    });
  });
}
