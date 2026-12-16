import 'dart:convert';

import 'package:brahma/app/app_prefs.dart';
import 'package:brahma/app/backup_reminder.dart';
import 'package:brahma/app/diagnostics.dart';
import 'package:brahma/app/providers.dart';
import 'package:brahma/app/release_notes.dart';
import 'package:brahma/app/session.dart';
import 'package:brahma/app/storage.dart';
import 'package:brahma/ui/command_palette.dart';
import 'package:brahma/ui/diagnostics_card.dart';
import 'package:brahma_core/brahma_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
  _FakeSync([this._state = const SyncState(SyncPhase.signedOut)]);
  final SyncState _state;

  @override
  SyncState build() => _state;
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
        databaseCount: 1,
        totalDatabaseBytes: 2048 * 1024,
        cacheBytes: 512 * 1024,
        backupCount: 3,
        backupDaysSinceLatest: 1,
        backupOverdue: true,
        backupReminderEnabled: false,
        backupReminderIntervalDays: 14,
        sentinelStatus: Status.good,
        sentinelChecking: true,
        sentinelFindingCount: 0,
        sentinelSnoozedCount: 1,
        sentinelDigestEnabled: false,
        sentinelDigestCadence: SentinelDigestCadence.weekly,
        appLockEnabled: true,
        syncConfigured: false,
      );

      final decoded = jsonDecode(utf8.decode(bundle.encodeJsonBytes())) as Map<String, Object?>;
      expect(decoded['schema'], diagnosticsBundleSchema);
      expect(decoded['appVersion'], latestReleaseVersion);
      expect(decoded['platform'], 'windows');
      expect(decoded['themeMode'], 'dark');
      expect((decoded['storage'] as Map)['databaseCount'], 1);
      expect((decoded['backups'] as Map)['count'], 3);
      expect((decoded['backups'] as Map)['overdue'], isTrue);
      expect((decoded['backups'] as Map)['reminderEnabled'], isFalse);
      expect((decoded['sentinel'] as Map)['checking'], isTrue);
      expect((decoded['sentinel'] as Map)['snoozedCount'], 1);
      expect((decoded['sentinel'] as Map)['digestEnabled'], isFalse);
      expect((decoded['security'] as Map)['appLockEnabled'], isTrue);

      final md = bundle.toMarkdown();
      expect(md, contains('# Brahma Suite Diagnostics Summary'));
      expect(md, contains('v$latestReleaseVersion'));
      expect(md, contains('1 day ago; reminder off, overdue'));
      expect(md, contains('1 database (2.0 MB)'));
      expect(md, contains('good, checking…'));
      expect(md, contains('digest off'));
      expect(md, isNot(contains('C:\\')));
      expect(md, isNot(contains('Bearer ')));
      expect(md, isNot(contains('ghp_')));
    });

    test(
      'collectDiagnosticsBundle gathers live metrics, redacts sync state, and uses reminder fallback',
      () async {
        final db = _FakeDb();
        final session = _FakeSession(db);
        final container = ProviderContainer(
          overrides: [
            coreSessionProvider.overrideWithValue(session),
            suiteProvider.overrideWithValue(
              _FakeSuiteSession([_dummyApp('artha', 'Artha'), _dummyApp('vidya', 'Vidya')]),
            ),
            syncProvider.overrideWith(
              () => _FakeSync(
                const SyncState(
                  SyncPhase.idle,
                  email: 'private.user@example.com',
                  server: 'https://sync.private.example',
                ),
              ),
            ),
            appLockProvider.overrideWith(() => _FakeAppLock(true)),
            sentinelProvider.overrideWithValue(
              const SentinelReport(
                [Finding(id: 'test.warn', status: Status.warning, title: 'Check sync', why: 'Out of date')],
                checking: true,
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
        await container.read(appPrefsProvider.notifier).setEnabled('vidya', false);

        final bundle = await collectDiagnosticsBundle(
          container,
          now: DateTime.utc(2026, 12, 16, 3, 15),
          platformOverride: 'linux',
        );
        expect(bundle.platform, 'linux');
        expect(bundle.activeAppCount, 1);
        expect(bundle.pinnedAppCount, 1);
        expect(bundle.hiddenAppCount, 1);
        expect(bundle.databaseCount, 1);
        expect(bundle.totalDatabaseBytes, 4096);
        expect(bundle.cacheBytes, 1024);
        expect(bundle.backupCount, 2);
        expect(bundle.backupDaysSinceLatest, 0);
        expect(bundle.sentinelStatus, Status.warning);
        expect(bundle.sentinelChecking, isTrue);
        expect(bundle.sentinelFindingCount, 1);
        expect(bundle.sentinelSnoozedCount, 2);
        expect(bundle.appLockEnabled, isTrue);
        expect(bundle.syncConfigured, isTrue);

        // Verify signed-in email and server URL are never leaked in JSON or Markdown.
        final jsonStr = utf8.decode(bundle.encodeJsonBytes());
        final mdStr = bundle.toMarkdown();
        expect(jsonStr, isNot(contains('private.user@example.com')));
        expect(jsonStr, isNot(contains('sync.private.example')));
        expect(mdStr, isNot(contains('private.user@example.com')));
        expect(mdStr, isNot(contains('sync.private.example')));

        // When backupStatusProvider fails, backupReminderPrefsProvider is preserved as fallback.
        final fallbackDb = _FakeDb();
        final fallbackContainer = ProviderContainer(
          overrides: [
            coreSessionProvider.overrideWithValue(_FakeSession(fallbackDb)),
            suiteProvider.overrideWithValue(_FakeSuiteSession(const [])),
            syncProvider.overrideWith(_FakeSync.new),
            appLockProvider.overrideWith(() => _FakeAppLock(false)),
            sentinelProvider.overrideWithValue(const SentinelReport([], checking: false, snoozed: 0)),
            storageSummaryProvider.overrideWith((_) => Future.error(StateError('disk error'))),
            backupStatusProvider.overrideWith((_) => Future.error(StateError('backup error'))),
          ],
        );
        addTearDown(fallbackContainer.dispose);
        await fallbackContainer
            .read(backupReminderPrefsProvider.notifier)
            .replaceAll(const BackupReminderPrefs(enabled: false, intervalDays: 30));

        final fallback = await collectDiagnosticsBundle(fallbackContainer, platformOverride: 'android');
        expect(fallback.platform, 'android');
        expect(fallback.databaseCount, 0);
        expect(fallback.backupCount, 0);
        expect(fallback.backupDaysSinceLatest, isNull);
        expect(fallback.backupReminderEnabled, isFalse);
        expect(fallback.backupReminderIntervalDays, 30);
      },
    );
  });

  testWidgets('DiagnosticsCard Preview & Copy summary and CommandPalette Diagnostics entry work', (
    tester,
  ) async {
    String? copiedText;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copiedText = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    final db = _FakeDb();
    final session = _FakeSession(db);
    final overrides = [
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
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides,
        child: MaterialApp(
          home: Builder(
            builder: (ctx) => Scaffold(
              body: SingleChildScrollView(
                child: Column(
                  children: [
                    const DiagnosticsCard(),
                    ElevatedButton(
                      onPressed: () => showCommandPalette(ctx, onOpenApp: (_) {}),
                      child: const Text('Open palette'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    // 1. Copy summary copies redacted Markdown and shows SnackBar.
    await tester.tap(find.text('Copy summary'));
    await tester.pumpAndSettle();
    expect(copiedText, contains('# Brahma Suite Diagnostics Summary'));
    expect(find.text('Copied redacted diagnostics summary.'), findsOneWidget);

    // 2. Preview dialog renders summary.
    await tester.tap(find.text('Preview'));
    await tester.pumpAndSettle();
    expect(find.textContaining('# Brahma Suite Diagnostics Summary'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    // 3. CommandPalette "Diagnostics & support bundle" collects and opens preview dialog.
    await tester.tap(find.text('Open palette'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Diagnostics');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'Diagnostics & support bundle'));
    await tester.pumpAndSettle();
    expect(find.textContaining('# Brahma Suite Diagnostics Summary'), findsOneWidget);
  });
}
