import 'dart:io';

import 'package:brahma/app/app_prefs.dart';
import 'package:brahma/app/backup.dart';
import 'package:brahma/app/backup_reminder.dart';
import 'package:brahma/app/suite_profile.dart';
import 'package:brahma/ui/backup_page.dart';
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

class _FakeSync extends SyncController {
  @override
  SyncState build() => const SyncState(SyncPhase.signedOut);
}

void main() {
  group('BackupReminderPrefs retention & SuiteProfile compatibility', () {
    test('defaults to 0 (unlimited), clamps range, and round-trips JSON + SuiteProfile', () {
      expect(const BackupReminderPrefs().maxLocalBackups, 0);
      expect(BackupReminderPrefs.fromJson(const {'enabled': true, 'intervalDays': 14}).maxLocalBackups, 0);
      expect(BackupReminderPrefs.fromJson(const {'maxLocalBackups': -5}).maxLocalBackups, 0);
      expect(
        BackupReminderPrefs.fromJson(const {'maxLocalBackups': 999}).maxLocalBackups,
        maxBackupRetentionCount,
      );

      const profile = SuiteProfile(
        appPrefs: AppPrefs(),
        themeMode: ThemeMode.system,
        digestPrefs: SentinelDigestPrefs(),
        backupReminder: BackupReminderPrefs(enabled: true, intervalDays: 7, maxLocalBackups: 5),
      );
      final decoded = SuiteProfile.decodeBytes(profile.encodeBytes());
      expect(decoded.backupReminder.maxLocalBackups, 5);
    });

    test('BackupReminderNotifier.setMaxLocalBackups persists and preserves state on DB error', () async {
      final db = _FakeDb();
      final session = _FakeSession(db);
      final c1 = ProviderContainer(overrides: [coreSessionProvider.overrideWithValue(session)]);
      addTearDown(c1.dispose);

      expect((await c1.read(backupReminderPrefsProvider.future)).maxLocalBackups, 0);
      await c1.read(backupReminderPrefsProvider.notifier).setMaxLocalBackups(5);
      expect(c1.read(backupReminderPrefsProvider).value!.maxLocalBackups, 5);

      // Reload from a fresh container.
      final c2 = ProviderContainer(overrides: [coreSessionProvider.overrideWithValue(session)]);
      addTearDown(c2.dispose);
      expect((await c2.read(backupReminderPrefsProvider.future)).maxLocalBackups, 5);

      // DB write failure leaves state unchanged.
      db.failWrites = true;
      await expectLater(
        c2.read(backupReminderPrefsProvider.notifier).setMaxLocalBackups(10),
        throwsA(isA<StateError>()),
      );
      expect(c2.read(backupReminderPrefsProvider).value!.maxLocalBackups, 5);
    });
  });

  group('pruneOldBackups', () {
    test('sorts by modified time so newer Brahma-backup-* is kept over older lowercase import', () async {
      final dataDir = await Directory.systemTemp.createTemp('brahma_prune_mtime_');
      addTearDown(() => dataDir.delete(recursive: true));
      final backupsDir = Directory('${dataDir.path}${Platform.pathSeparator}backups')..createSync();

      // Older lowercase imported backup vs newer uppercase Brahma-backup-*.
      final oldImport = File('${backupsDir.path}${Platform.pathSeparator}my-usb-copy$backupExtension');
      await oldImport.writeAsBytes(List<int>.filled(300, 1));
      await oldImport.setLastModified(DateTime.utc(2025, 1, 1));

      final freshBackup = File(
        '${backupsDir.path}${Platform.pathSeparator}Brahma-backup-2026-12-16$backupExtension',
      );
      await freshBackup.writeAsBytes(List<int>.filled(500, 2));
      await freshBackup.setLastModified(DateTime.utc(2026, 12, 16));

      final pruned = await pruneOldBackups(dataDir: dataDir, keepCount: 1);
      expect(pruned.deletedCount, 1);
      expect(pruned.bytesFreed, 300);

      final remaining = (await listLocalBackups(dataDir)).map((f) => pathBasename(f.path)).toList();
      expect(remaining, ['Brahma-backup-2026-12-16$backupExtension']);
    });

    test('keeps newest N backups, preserves keepFile, and ignores protected files & snapshots', () async {
      final dataDir = await Directory.systemTemp.createTemp('brahma_prune_test_');
      addTearDown(() => dataDir.delete(recursive: true));
      final backupsDir = Directory('${dataDir.path}${Platform.pathSeparator}backups')..createSync();

      // Create 5 fake .brahma-backup files with staggered mtimes.
      final files = <File>[];
      for (var i = 1; i <= 5; i++) {
        final f = File('${backupsDir.path}${Platform.pathSeparator}brahma-2026-12-0$i$backupExtension');
        await f.writeAsBytes(List<int>.filled(100 * i, i));
        await f.setLastModified(DateTime.utc(2026, 12, i));
        files.add(f);
      }

      // Create protected sibling files & pre-restore snapshot folder that must NEVER be touched.
      final protectedFiles = [
        File('${backupsDir.path}${Platform.pathSeparator}artha.sqlite')..writeAsBytesSync([1]),
        File('${backupsDir.path}${Platform.pathSeparator}artha.sqlite-wal')..writeAsBytesSync([2]),
        File('${backupsDir.path}${Platform.pathSeparator}artha.sqlite-shm')..writeAsBytesSync([3]),
        File('${backupsDir.path}${Platform.pathSeparator}artha.sqlite-journal')..writeAsBytesSync([4]),
        File('${backupsDir.path}${Platform.pathSeparator}brahma.key')..writeAsBytesSync([5]),
        File('${backupsDir.path}${Platform.pathSeparator}brahma.keybackup')..writeAsBytesSync([6]),
        File('${backupsDir.path}${Platform.pathSeparator}draft$backupExtension.part')..writeAsBytesSync([7]),
      ];
      final preRestoreDir = Directory('${backupsDir.path}${Platform.pathSeparator}pre-restore-2026-12-01')
        ..createSync();
      final preRestoreFile = File('${preRestoreDir.path}${Platform.pathSeparator}artha.sqlite')
        ..writeAsBytesSync([8]);

      // Unlimited (keepCount: 0) and exact-fit (keepCount: 5) delete nothing.
      expect((await pruneOldBackups(dataDir: dataDir, keepCount: 0)).deletedCount, 0);
      expect((await pruneOldBackups(dataDir: dataDir, keepCount: 5)).deletedCount, 0);

      // Keep 2 while pinning the oldest file (files[0]) via keepFile.
      final pruned = await pruneOldBackups(dataDir: dataDir, keepCount: 2, keepFile: files[0]);
      expect(pruned.deletedCount, 3);
      expect(pruned.bytesFreed, 200 + 300 + 400);

      final remaining = (await listLocalBackups(dataDir)).map((f) => pathBasename(f.path)).toSet();
      expect(remaining, {'brahma-2026-12-01$backupExtension', 'brahma-2026-12-05$backupExtension'});

      // All protected files and pre-restore snapshot directory remain untouched.
      for (final f in protectedFiles) {
        expect(await f.exists(), isTrue, reason: '${f.path} must not be deleted');
      }
      expect(await preRestoreDir.exists(), isTrue);
      expect(await preRestoreFile.exists(), isTrue);
    });
  });

  testWidgets('BackupPage retention UI confirms before pruning older backups', (tester) async {
    tester.view.physicalSize = const Size(1000, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final dataDir = (await tester.runAsync(() async {
      final dir = await Directory.systemTemp.createTemp('brahma_backup_ui_');
      final backupsDir = Directory('${dir.path}${Platform.pathSeparator}backups')..createSync();
      for (var i = 1; i <= 6; i++) {
        final f = File(
          '${backupsDir.path}${Platform.pathSeparator}Brahma-backup-2026-12-0$i$backupExtension',
        );
        await f.writeAsBytes(List<int>.filled(200, i));
        await f.setLastModified(DateTime.utc(2026, 12, i));
      }
      return dir;
    }))!;
    addTearDown(() => dataDir.deleteSync(recursive: true));

    final db = _FakeDb();
    final session = _FakeSession(db);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [coreSessionProvider.overrideWithValue(session), syncProvider.overrideWith(_FakeSync.new)],
        child: MaterialApp(home: BackupPage(dataDirOverride: dataDir)),
      ),
    );
    Future<void> drainIo({int steps = 30}) async {
      for (var i = 0; i < steps; i++) {
        await tester.pump();
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
      }
      await tester.pump();
    }

    await drainIo();

    expect(find.text('Keep local backups'), findsOneWidget);
    expect(find.text('Unlimited'), findsOneWidget);
    expect(find.text('Last 5'), findsOneWidget);

    // Switch to Last 5 -> Prune 1 older backup now appears.
    await tester.tap(find.text('Last 5'));
    await drainIo();
    expect(find.text('Prune 1 older backup now'), findsOneWidget);

    // Cancel keeps all 6 files.
    await tester.tap(find.text('Prune 1 older backup now'));
    await drainIo();
    expect(find.text('Prune older backups?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await drainIo();
    expect((await tester.runAsync(() => listLocalBackups(dataDir)))!.length, 6);

    // Confirm prunes the 1 oldest file.
    await tester.tap(find.text('Prune 1 older backup now'));
    await drainIo();
    await tester.tap(find.text('Prune'));
    await drainIo();
    expect((await tester.runAsync(() => listLocalBackups(dataDir)))!.length, 5);
  });
}
