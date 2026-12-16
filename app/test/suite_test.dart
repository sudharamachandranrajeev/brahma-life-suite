import 'dart:io';

import 'package:brahma/app/app.dart';
import 'package:brahma/app/apps.dart';
import 'package:brahma/app/backup_reminder.dart';
import 'package:brahma/app/linked_releases.dart';
import 'package:brahma/app/providers.dart';
import 'package:brahma/app/session.dart';
import 'package:brahma_core/brahma_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;
  late MemorySecretStore secrets;
  late SuiteSession suite;
  // What the update check finds; GitHub is never asked from the tests.
  var updates = <Finding>[];
  var threats = <Threat>[];
  var feedCalls = 0;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('brahma');
    secrets = MemorySecretStore();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => dir.path,
    );
  });

  tearDown(() {
    updates = [];
    threats = [];
    feedCalls = 0;
    return dir.delete(recursive: true);
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 16; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  Future<void> start(WidgetTester tester) async {
    await tester.runAsync(() async {
      suite = await SuiteSession.open(KeyVault(secrets, brahmaIdentity), suiteApps);
      // Past the first-run choice between this device only and sync.
      await suite.hub.db.setLocalSetting('onboarding.sync', 'done');
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...suiteOverrides(suite),
          updateCheck.findings.overrideWith((_) async => updates),
          startupUpdateProvider.overrideWith((_) async => null),
          linkedReleaseDetailsProvider.overrideWith((_) async => const {}),
          linkedReleasesProvider.overrideWith((_) async => const {}),
          backupStatusProvider.overrideWith(
            (_) async => BackupStatus(
              count: 1,
              latestBackupUtc: DateTime.now().toUtc(),
              daysSinceLatest: 0,
              isOverdue: false,
              intervalDays: 14,
              reminderEnabled: true,
            ),
          ),
          deviceFactsProvider.overrideWith((_) async => const DeviceFacts()),
          sentinelRulesProvider.overrideWith((_) async => SentinelRules(DateTime.now(), null, const [])),
          osvFeedProvider.overrideWith((_) async => OsvReport(DateTime.now(), const [])),
          threatFeedProvider.overrideWith((_) async {
            feedCalls++;
            return ThreatList(DateTime.now(), threats);
          }),
        ],
        retry: (_, _) => null,
        child: const BrahmaApp(),
      ),
    );
    await settle(tester);
  }

  Future<void> stop(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(suite.close);
  }

  testWidgets('every app opens its own encrypted database under one key', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await start(tester);

    final files = dir.listSync().map((f) => f.uri.pathSegments.last).toSet();
    expect(files, containsAll(['brahma.sqlite', for (final a in suiteApps) '${a.identity.id}.sqlite']));
    // One database key for the suite; the standalone apps' entries are untouched.
    expect(secrets.values.keys, ['brahma.db.key']);
    // Every database is encrypted: none starts with the plain SQLite header.
    for (final f in files.where((f) => f.endsWith('.sqlite'))) {
      final head = File('${dir.path}/$f').openSync().readSync(16);
      expect(String.fromCharCodes(head), isNot(startsWith('SQLite format 3')), reason: f);
    }
    // Sync covers every app's database.
    final container = ProviderScope.containerOf(tester.element(find.byType(BrahmaApp)));
    expect(container.read(syncStoresProvider), hasLength(suiteApps.length));
    await stop(tester);
  });

  testWidgets('the home shows each app and opens it, with a way back', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await start(tester);

    for (final app in suiteApps) {
      expect(find.text(app.identity.name), findsOneWidget);
      expect(find.text(app.tagline), findsOneWidget);
    }
    // Each card shows its app's figures.
    for (final label in ['open applications', 'viewings booked', 'studied today']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }

    await tester.tap(find.text('Udyoga'));
    await settle(tester);
    expect(find.text('Jobs'), findsWidgets);
    // Inside the app, the app's identity and hints are in force.
    final inside = ProviderScope.containerOf(tester.element(find.text('Jobs').first));
    expect(inside.read(appIdentityProvider).id, 'udyoga');

    await tester.tap(find.byTooltip('All apps'));
    await settle(tester);
    expect(find.textContaining(RegExp('^Good (morning|afternoon|evening)')), findsOneWidget);
    expect(find.text('Vidya'), findsOneWidget);
    await stop(tester);
  });

  testWidgets('the home lists the linked apps after the hosted ones', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await start(tester);

    await tester.scrollUntilVisible(find.text('More Brahma apps'), 200);
    for (final app in linkedApps) {
      await tester.scrollUntilVisible(find.text(app.name), 200);
      expect(find.text(app.tagline), findsOneWidget);
    }
    await stop(tester);
  });

  testWidgets('Sentinel shows on the home panel, snoozes a finding and fixes another', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    updates = [
      const Finding(
        id: 'update.9.0.0',
        status: Status.warning,
        title: 'Brahma 9.0.0 is out',
        why: 'You have 0.2.0.',
      ),
    ];
    await start(tester);
    // Every app's checks run next to core's, and the suite's lock check.
    final container = ProviderScope.containerOf(tester.element(find.byType(BrahmaApp)));
    expect(container.read(sentinelChecksProvider), containsAll([...coreChecks, lockCheck]));

    await tester.tap(find.text('Sentinel · 2 to look at'));
    await settle(tester);
    expect(find.text('Brahma 9.0.0 is out'), findsOneWidget);
    expect(find.text('App lock is off'), findsOneWidget);
    await tester.tap(find.text('Snooze 30 days').first);
    await settle(tester);
    expect(find.text('1 check snoozed on this device.'), findsOneWidget);
    expect(find.text('Restore all'), findsOneWidget);

    // The fix: a PIN, and the lock is on.
    await tester.tap(find.text('Turn on app lock'));
    await settle(tester);
    await tester.enterText(find.widgetWithText(TextField, 'New PIN (at least 6 digits)'), '246810');
    await tester.enterText(find.widgetWithText(TextField, 'Repeat PIN'), '246810');
    await tester.tap(find.text('Turn on'));
    await settle(tester);
    expect(find.text('App lock is off'), findsNothing);
    expect(find.text('All clear'), findsOneWidget);

    await tester.pageBack();
    await settle(tester);
    expect(find.text('Sentinel · All clear'), findsOneWidget);
    await stop(tester);
  });

  testWidgets('Sentinel watches for attacks, keeps the list a while and can stop', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final today = DateTime.now().toIso8601String().substring(0, 10);
    threats = [
      Threat(cve: 'CVE-1', vendor: 'Google', product: 'Chromium V8', name: 'V8 type confusion', added: today),
    ];
    await start(tester);
    await tester.tap(find.textContaining('Sentinel · '));
    await settle(tester);
    expect(find.text('A browser flaw under attack this month'), findsOneWidget);
    expect(find.textContaining('V8 type confusion (CVE-1)'), findsOneWidget);
    expect(feedCalls, 1);

    await tester.tap(find.text('Watch for attacks under way'));
    await settle(tester);
    expect(find.text('A browser flaw under attack this month'), findsNothing);
    await stop(tester);

    // Off stays off; back on, the kept list serves without a new fetch.
    await start(tester);
    await tester.tap(find.textContaining('Sentinel · '));
    await settle(tester);
    expect(find.text('A browser flaw under attack this month'), findsNothing);
    await tester.tap(find.text('Watch for attacks under way'));
    await settle(tester);
    expect(find.text('A browser flaw under attack this month'), findsOneWidget);
    expect(feedCalls, 1);
    await stop(tester);
  });

  testWidgets('the app lock covers every page until the PIN is given', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await start(tester);

    await tester.tap(find.byTooltip('Settings'));
    await settle(tester);
    await tester.tap(find.text('Lock Brahma'));
    await settle(tester);
    await tester.enterText(find.widgetWithText(TextField, 'New PIN (at least 6 digits)'), '246810');
    await tester.enterText(find.widgetWithText(TextField, 'Repeat PIN'), '135790');
    await tester.tap(find.text('Turn on'));
    await settle(tester);
    expect(find.text('The PINs do not match'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Repeat PIN'), '246810');
    await tester.tap(find.text('Turn on'));
    await settle(tester);
    expect(find.text('App lock is on.'), findsOneWidget);

    await tester.tap(find.text('Lock'));
    await settle(tester);
    expect(find.text('Brahma is locked'), findsOneWidget);
    // Settings is still there underneath, but hidden.
    expect(find.text('App lock'), findsNothing);

    await tester.enterText(find.widgetWithText(TextField, 'PIN'), '000000');
    await tester.tap(find.text('Unlock'));
    await settle(tester);
    expect(find.text('Wrong PIN'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'PIN'), '246810');
    await tester.tap(find.text('Unlock'));
    await settle(tester);
    expect(find.text('Brahma is locked'), findsNothing);
    expect(find.text('App lock'), findsOneWidget);
    // The keychain holds the lock next to the database key, as a hash.
    expect(secrets.values.keys, containsAll(['brahma.db.key', 'brahma.lock']));
    await stop(tester);
  });
}
