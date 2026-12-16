import 'dart:convert';
import 'dart:io';

import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:udyoga/app/providers.dart';
import 'package:udyoga/app/settings_page.dart';
import 'package:udyoga/db/database.dart';
import 'package:udyoga/domain/book.dart';
import 'package:udyoga/domain/update.dart';

import 'app_harness.dart';

/// A release as GitHub lists it, with files for Linux, Windows and Android.
Map<String, Object?> release(String tag, {bool draft = false}) => {
  'tag_name': tag,
  'draft': draft,
  // GitHub marks every v0.* release a pre-release; the updater ignores it.
  'prerelease': true,
  'body': 'Notes for $tag',
  'assets': [
    for (final name in [
      'Udyoga-x-linux-x64.tar.gz',
      'Udyoga-x-windows-x64-setup.exe',
      'Udyoga-x-android.apk',
      checksumsName,
    ])
      {'name': name, 'browser_download_url': 'https://dl.example/$name', 'size': 4},
  ],
};

final releases = [
  release('v0.11.0'),
  release('v0.12.0-beta.1'),
  release('v0.12.0-beta.2'),
  release('v0.10.1'),
  release('v0.13.0', draft: true),
];

http.Client github() => MockClient((_) async => http.Response(jsonEncode(releases), 200));

void main() {
  group('versions', () {
    test('a test build sorts below its release and by its number', () {
      final sorted = [
        '0.12.0',
        '0.12.0-beta.2',
        '0.11.0',
        'v0.12.0-beta.10',
        '0.12.0-beta.1',
        '0.12.1-beta.1',
      ]..sort(compareVersions);
      expect(sorted, [
        '0.11.0',
        '0.12.0-beta.1',
        '0.12.0-beta.2',
        'v0.12.0-beta.10',
        '0.12.0',
        '0.12.1-beta.1',
      ]);
      expect(isNewer('0.12.0', '0.12.0-beta.2'), isTrue);
      expect(isNewer('0.12.0-beta.2', '0.12.0-beta.1'), isTrue);
      expect(isNewer('0.12.0-beta.1', '0.12.0'), isFalse);
      expect(isNewer('0.12.0-beta.1', '0.11.9'), isTrue);
      expect(compareVersions('0.12.0+41', '0.12.0'), 0, reason: 'build numbers do not count');
      expect(compareVersions('0.12.0-alpha.1', '0.12.0-beta.1'), lessThan(0));
    });

    test('a test build is a version with a suffix, and says so', () {
      expect(isTestBuild('0.12.0-beta.1'), isTrue);
      expect(isTestBuild('v0.12.0'), isFalse);
      expect(isTestBuild('0.12.0+7'), isFalse);
      expect(versionLabel('0.12.0-beta.1'), '0.12.0-beta.1, test build');
      expect(versionLabel('0.11.0'), '0.11.0, stable');
    });
  });

  group('channels', () {
    test('stable skips test builds; test takes the newest of all; drafts never count', () {
      expect(newestRelease(releases, channel: UpdateChannel.stable)?.version, '0.11.0');
      expect(newestRelease(releases, channel: UpdateChannel.test)?.version, '0.12.0-beta.2');
      expect(
        newestRelease([...releases, release('v0.12.0')], channel: UpdateChannel.test)?.version,
        '0.12.0',
      );
      expect(UpdateChannel.of('test'), UpdateChannel.test);
      expect(UpdateChannel.of(null), UpdateChannel.stable);
      expect(UpdateChannel.of('anything'), UpdateChannel.stable);
    });

    test('the updater offers what the channel takes, and the way back finds an older stable', () async {
      Updater u(String current) =>
          Updater(github(), current: current, os: 'linux', dir: Directory.systemTemp);
      expect((await u('0.11.0').check())?.version, isNull, reason: 'stable: 0.11.0 is the newest');
      expect((await u('0.11.0').check(channel: UpdateChannel.test))?.version, '0.12.0-beta.2');
      expect((await u('0.12.0-beta.1').check(channel: UpdateChannel.test))?.version, '0.12.0-beta.2');
      expect(
        await u('0.12.0-beta.2').check(),
        isNull,
        reason: 'stable has nothing newer than the test build',
      );
      expect((await u('0.12.0-beta.2').newestStable())?.version, '0.11.0');
    });
  });

  test('the test-build setting survives a restart', () async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final dir = await Directory.systemTemp.createTemp('udyoga-channel-');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/udyoga.db');
    var store = await Store.open(AppDatabase(NativeDatabase(file)));
    expect(await CareerBook(store).updateChannel(), UpdateChannel.stable, reason: 'off by default');
    await CareerBook(store).setUpdateChannel(UpdateChannel.test);
    await store.db.close();

    store = await Store.open(AppDatabase(NativeDatabase(file)));
    expect(await CareerBook(store).updateChannel(), UpdateChannel.test);
    await store.db.close();
  });

  group('Settings > Updates', () {
    Future<AppHarness> card(WidgetTester tester, Updater updater) async {
      final app = AppHarness(tester)..desktop();
      await app.open();
      await app.run(
        home: Scaffold(body: ListView(children: [UpdateCard(updater)])),
        overrides: [updaterProvider.overrideWithValue(updater)],
      );
      return app;
    }

    testWidgets('shows the version with its channel and keeps the test-build switch', (tester) async {
      final updater = Updater(github(), current: '0.11.0', os: 'linux', dir: Directory.systemTemp);
      final app = await card(tester, updater);
      expect(find.textContaining('0.11.0, stable'), findsWidgets);
      expect(find.byKey(const ValueKey('update.backToStable')), findsNothing);

      await app.tap(find.byKey(const ValueKey('update.testBuilds')));
      expect(await tester.runAsync(app.book.updateChannel), UpdateChannel.test);
      expect(find.byKey(const ValueKey('update.backToStable')), findsOneWidget);
      expect(find.textContaining('0.12.0-beta.2, test build is out'), findsOneWidget);
      await app.close();
    });

    testWidgets('desktop: Go back to stable offers the older stable version', (tester) async {
      final updater = Updater(github(), current: '0.12.0-beta.2', os: 'linux', dir: Directory.systemTemp);
      final app = await card(tester, updater);
      await tester.runAsync(() => app.book.setUpdateChannel(UpdateChannel.test));
      expect(find.textContaining('0.12.0-beta.2, test build'), findsWidgets);

      await app.tap(find.byKey(const ValueKey('update.backToStable')));
      expect(find.text('Go back to Udyoga 0.11.0?'), findsOneWidget);
      expect(find.textContaining('even though it is older'), findsOneWidget);
      await app.tapText('Not now');
      expect(await tester.runAsync(app.book.updateChannel), UpdateChannel.test, reason: 'nothing changed');
      await app.close();
    });

    testWidgets('Android: Go back to stable turns test builds off and explains why', (tester) async {
      final updater = Updater(github(), current: '0.12.0-beta.2', os: 'android', dir: Directory.systemTemp);
      final app = await card(tester, updater);
      await tester.runAsync(() => app.book.setUpdateChannel(UpdateChannel.test));
      await app.tap(find.byKey(const ValueKey('update.backToStable')));
      expect(find.text('Back to stable updates'), findsOneWidget);
      expect(find.textContaining('cannot install an older version over a newer one'), findsOneWidget);
      expect(find.textContaining('Nothing is uninstalled'), findsOneWidget);
      await app.tapText('OK');
      expect(await tester.runAsync(app.book.updateChannel), UpdateChannel.stable);
      await app.close();
    });
  });
}
