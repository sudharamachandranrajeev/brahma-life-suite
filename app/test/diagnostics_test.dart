import 'dart:convert';

import 'package:brahma/app/app_prefs.dart';
import 'package:brahma/app/backup_reminder.dart';
import 'package:brahma/app/diagnostics.dart';
import 'package:brahma/app/providers.dart';
import 'package:brahma/app/release_notes.dart';
import 'package:brahma/app/session.dart';
import 'package:brahma/app/storage.dart';
import 'package:brahma/ui/diagnostics_card.dart';
import 'package:brahma_core/brahma_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeDb implements SyncedDatabase {
  final Map<String, String> settings = {};

  @override
  Future<String?> localSetting(String key) async => settings[key];

  @override
  Future<void> setLocalSetting(String key, String value) async => settings[key] = value;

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
  _FakeAppLock(this._enabled);
  final bool _enabled;

  @override
  Future<AppLockState> build() async => AppLockState(enabled: _enabled, locked: false);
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
  home: (_) => const SizedBox.shrink(),
  summary: (_) => const SizedBox.shrink(),
);

void main() {
  group('DiagnosticsBundle', () {
    test('toJson, encodeJsonBytes, and toMarkdown emit clean non-sensitive diagnostics', () {
      const bundle = DiagnosticsBundle(
        generatedAtUtc: '2026-12-16T03:00:00.000Z',
        appVersion: latestReleaseVersion,
        platform: 'windows',
        themeMode: ThemeMode.dark,
        activeAppCount: 6,
        pinnedAppCount: 2,
        hiddenAppCount: 1,
        databaseCount: 7,
        totalDatabaseBytes: 2048 * 1024,
        cacheBytes: 512 * 1024,
        backupCount: 3,
        backupDaysSinceLatest: 1,
        backupOverdue: false,
        backupReminderEnabled: true,
        backupReminderIntervalDays: 14,
        sentinelStatus: Status.good,
        sentinelFindingCount: 0,
        sentinelSnoozedCount: 1,
        sentinelDigestEnabled: true,
        sentinelDigestCadence: SentinelDigestCadence.weekly,
        appLockEnabled: true,
        syncConfigured: false,
      );

      final decoded = jsonDecode(utf8.decode(bundle.encodeJsonBytes())) as Map<String, Object?>;
      expect(decoded['schema'], diagnosticsBundleSchema);
      expect(decoded['appVersion'], latestReleaseVersion);
      expect(decoded['platform'], 'windows');
      expect(decoded['themeMode'], 'dark');
      expect((decoded['storage'] as Map)['databaseCount'], 7);
      expect((decoded['backups'] as Map)['count'], 3);
      expect((decoded['sentinel'] as Map)['snoozedCount'], 1);
      expect((decoded['security'] as Map)['appLockEnabled'], isTrue);

      final md = bundle.toMarkdown();
      expect(md, contains('# Brahma Suite Diagnostics Summary'));
      expect(md, contains('v$latestReleaseVersion'));
      expect(md, contains('1 day ago'));
      expect(md, contains('7 databases (2.0 MB)'));
      expect(md, isNot(contains('C:\\')));
      expect(md, isNot(contains('Bearer ')));
      expect(md, isNot(contains('ghp_')));
    });

    test('collectDiagnosticsBundle gathers live provider metrics and falls back cleanly on errors', () async {
      final db = _FakeDb();
      final session = _FakeSession(db);
      final container = ProviderContainer(
        overrides: [
          coreSessionProvider.overrideWithValue(session),
          suiteProvider.overrideWithValue(
            _FakeSuiteSession([_dummyApp('artha', 'Artha'), _dummyApp('vidya', 'Vidya')]),
          ),
          syncProvider.overrideWith(_FakeSync.new),
          appLockProvider.overrideWith(() => _FakeAppLock(true)),
          sentinelProvider.overrideWithValue(
            const SentinelReport(
              [Finding(id: 'test.warn', status: Status.warning, title: 'Check sync', why: 'Out of date')],
              checking: false,
              snoozed: 2,
            ),
          ),
          storageSummaryProvider.overrideWith(
            (_) async => const StorageSummary(
              databases: [AppStorageEntry(id: 'brahma', name: 'Brahma', bytes: 4096)],
              cacheBytes: 1024,
              cacheFileCount: 2,
            ),
          ),
          backupStatusProvider.overrideWith(
            (_) async => BackupStatus(
              count: 2,
              latestBackupUtc: DateTime.utc(2026, 12, 16),
              daysSinceLatest: 0,
              isOverdue: false,
              intervalDays: 7,
              reminderEnabled: true,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      await container.read(appPrefsProvider.notifier).togglePinned('artha');

      final bundle = await collectDiagnosticsBundle(
        container,
        now: DateTime.utc(2026, 12, 16, 3, 15),
        platformOverride: 'linux',
      );
      expect(bundle.platform, 'linux');
      expect(bundle.activeAppCount, 2);
      expect(bundle.pinnedAppCount, 1);
      expect(bundle.databaseCount, 1);
      expect(bundle.totalDatabaseBytes, 4096);
      expect(bundle.cacheBytes, 1024);
      expect(bundle.backupCount, 2);
      expect(bundle.backupDaysSinceLatest, 0);
      expect(bundle.sentinelStatus, Status.warning);
      expect(bundle.sentinelFindingCount, 1);
      expect(bundle.sentinelSnoozedCount, 2);
      expect(bundle.appLockEnabled, isTrue);
      expect(bundle.syncConfigured, isFalse);

      // Even if storage/backup providers throw, collectDiagnosticsBundle returns safe defaults without crashing.
      final failingContainer = ProviderContainer(
        overrides: [
          coreSessionProvider.overrideWithValue(session),
          suiteProvider.overrideWithValue(_FakeSuiteSession(const [])),
          syncProvider.overrideWith(_FakeSync.new),
          appLockProvider.overrideWith(() => _FakeAppLock(false)),
          sentinelProvider.overrideWithValue(const SentinelReport([], checking: false, snoozed: 0)),
          storageSummaryProvider.overrideWith((_) => Future.error(StateError('disk error'))),
          backupStatusProvider.overrideWith((_) => Future.error(StateError('backup error'))),
        ],
      );
      addTearDown(failingContainer.dispose);
      final fallback = await collectDiagnosticsBundle(failingContainer, platformOverride: 'android');
      expect(fallback.platform, 'android');
      expect(fallback.databaseCount, 0);
      expect(fallback.backupCount, 0);
    });
  });

  testWidgets('DiagnosticsCard opens Preview dialog showing redacted summary', (tester) async {
    final db = _FakeDb();
    final session = _FakeSession(db);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          coreSessionProvider.overrideWithValue(session),
          suiteProvider.overrideWithValue(_FakeSuiteSession([_dummyApp('artha', 'Artha')])),
          syncProvider.overrideWith(_FakeSync.new),
          appLockProvider.overrideWith(() => _FakeAppLock(false)),
          sentinelProvider.overrideWithValue(const SentinelReport([], checking: false, snoozed: 0)),
          storageSummaryProvider.overrideWith(
            (_) async => const StorageSummary(databases: [], cacheBytes: 0, cacheFileCount: 0),
          ),
          backupStatusProvider.overrideWith(
            (_) async => const BackupStatus(
              count: 0,
              latestBackupUtc: null,
              daysSinceLatest: null,
              isOverdue: false,
              intervalDays: 14,
              reminderEnabled: true,
            ),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: DiagnosticsCard())),
        ),
      ),
    );

    expect(find.text('Diagnostics & support bundle'), findsOneWidget);
    expect(find.text('Preview'), findsOneWidget);
    expect(find.text('Copy summary'), findsOneWidget);
    expect(find.text('Save JSON…'), findsOneWidget);

    await tester.tap(find.text('Preview'));
    await tester.pumpAndSettle();
    expect(find.textContaining('# Brahma Suite Diagnostics Summary'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
  });
}
