import 'dart:io';

import 'package:brahma/app/backup.dart';
import 'package:brahma/app/backup_reminder.dart';
import 'package:brahma_core/brahma_core.dart';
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

void main() {
  group('BackupReminderPrefs retention', () {
    test('defaults to 0 (unlimited), clamps range, and round-trips JSON', () {
      expect(const BackupReminderPrefs().maxLocalBackups, 0);
      expect(BackupReminderPrefs.fromJson(const {'enabled': true, 'intervalDays': 14}).maxLocalBackups, 0);
      expect(BackupReminderPrefs.fromJson(const {'maxLocalBackups': -5}).maxLocalBackups, 0);
      expect(
        BackupReminderPrefs.fromJson(const {'maxLocalBackups': 999}).maxLocalBackups,
        maxBackupRetentionCount,
      );

      const prefs = BackupReminderPrefs(enabled: true, intervalDays: 7, maxLocalBackups: 5);
      final roundTrip = BackupReminderPrefs.fromJson(prefs.toJson());
      expect(roundTrip.enabled, isTrue);
      expect(roundTrip.intervalDays, 7);
      expect(roundTrip.maxLocalBackups, 5);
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
    test('keeps newest N backups, preserves keepFile, and ignores non-backup files & snapshots', () async {
      final dataDir = await Directory.systemTemp.createTemp('brahma_prune_test_');
      addTearDown(() => dataDir.delete(recursive: true));
      final backupsDir = Directory('${dataDir.path}${Platform.pathSeparator}backups')..createSync();

      // Create 5 fake .brahma-backup files with distinct names and sizes.
      final files = <File>[];
      for (var i = 1; i <= 5; i++) {
        final f = File('${backupsDir.path}${Platform.pathSeparator}brahma-2026-12-0$i$backupExtension');
        await f.writeAsBytes(List<int>.filled(100 * i, i));
        files.add(f);
      }
      // Create protected sibling files & pre-restore snapshot folder that must NEVER be touched.
      final strayDb = File('${backupsDir.path}${Platform.pathSeparator}artha.sqlite')
        ..writeAsBytesSync([1, 2, 3]);
      final preRestoreDir = Directory('${backupsDir.path}${Platform.pathSeparator}pre-restore-2026-12-01')
        ..createSync();
      final preRestoreFile = File('${preRestoreDir.path}${Platform.pathSeparator}artha.sqlite')
        ..writeAsBytesSync([4, 5, 6]);

      // Unlimited (keepCount: 0) deletes nothing.
      final noop = await pruneOldBackups(dataDir: dataDir, keepCount: 0);
      expect(noop.deletedCount, 0);
      expect(noop.bytesFreed, 0);
      expect((await listLocalBackups(dataDir)).length, 5);

      // Keep 2 while pinning the oldest file (files[0]) via keepFile:
      // keeps files[0] + the newest remaining (files[4]), deletes files[1], files[2], files[3].
      final pruned = await pruneOldBackups(dataDir: dataDir, keepCount: 2, keepFile: files[0]);
      expect(pruned.deletedCount, 3);
      expect(pruned.bytesFreed, 200 + 300 + 400);

      final remaining = (await listLocalBackups(dataDir)).map((f) => pathBasename(f.path)).toSet();
      expect(remaining, {'brahma-2026-12-01$backupExtension', 'brahma-2026-12-05$backupExtension'});

      // Protected files and pre-restore snapshot directory remain untouched.
      expect(await strayDb.exists(), isTrue);
      expect(await preRestoreDir.exists(), isTrue);
      expect(await preRestoreFile.exists(), isTrue);
    });
  });
}
