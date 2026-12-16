import 'dart:io';

import 'package:brahma/app/backup.dart';
import 'package:brahma/app/storage.dart';
import 'package:brahma/ui/storage_page.dart';
import 'package:brahma_core/brahma_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeSync extends SyncController {
  @override
  SyncState build() => const SyncState(SyncPhase.signedOut);
}

void main() {
  test('formatBytes formats bytes cleanly across units', () {
    expect(formatBytes(0), '0 B');
    expect(formatBytes(512), '512 B');
    expect(formatBytes(1536), '1.5 KB');
    expect(formatBytes(2 * 1024 * 1024), '2.0 MB');
  });

  test('inspectStorage measures sqlite + WAL sidecars and cache files accurately', () async {
    final root = await Directory.systemTemp.createTemp('brahma_storage_test');
    addTearDown(() => root.delete(recursive: true));
    final dataDir = await Directory('${root.path}/data').create();
    final cacheDir = await Directory('${root.path}/cache').create();

    await File('${dataDir.path}/brahma.sqlite').writeAsBytes(List.filled(1000, 1));
    await File('${dataDir.path}/brahma.sqlite-wal').writeAsBytes(List.filled(500, 2));
    await File('${dataDir.path}/artha.sqlite').writeAsBytes(List.filled(2000, 3));
    await File('${cacheDir.path}/temp.tmp').writeAsBytes(List.filled(400, 4));
    final sub = await Directory('${cacheDir.path}/nested').create();
    await File('${sub.path}/thumb.bin').writeAsBytes(List.filled(600, 5));

    // Also create local .brahma-backup files plus a non-backup file in backups/.
    final backupsDir = await Directory('${dataDir.path}/backups').create();
    await File('${backupsDir.path}/Brahma-backup-1$backupExtension').writeAsBytes(List.filled(1200, 6));
    await File('${backupsDir.path}/Brahma-backup-2$backupExtension').writeAsBytes(List.filled(800, 7));
    await File('${backupsDir.path}/ignored.txt').writeAsBytes(List.filled(999, 8));

    final summary = await inspectStorage(
      dataDir: dataDir,
      cacheDir: cacheDir,
      appNames: const {'brahma': 'Brahma', 'artha': 'Artha'},
    );

    expect(summary.totalDatabaseBytes, 3500);
    expect(summary.databases.first.name, 'Artha');
    expect(summary.databases.first.bytes, 2000);
    expect(summary.databases[1].name, 'Brahma');
    expect(summary.databases[1].bytes, 1500);
    expect(summary.backupBytes, 2000);
    expect(summary.backupFileCount, 2);
    expect(summary.cacheBytes, 1000);
    expect(summary.cacheFileCount, 2);
    expect(summary.totalBytes, 6500);
  });

  test('clearCacheDirectory deletes temp files, protects sqlite/keybackup, and refuses overlap', () async {
    final root = await Directory.systemTemp.createTemp('brahma_cache_clean_test');
    addTearDown(() => root.delete(recursive: true));
    final dataDir = await Directory('${root.path}/data').create();
    final cacheDir = await Directory('${root.path}/cache').create();

    final tmp = await File('${cacheDir.path}/old.tmp').writeAsBytes(List.filled(700, 1));
    final protectedDb = await File('${cacheDir.path}/never_delete.sqlite').writeAsBytes(List.filled(300, 2));
    final protectedBackup = await File('${cacheDir.path}/app.sqlite.keybackup')
        .writeAsBytes(List.filled(128, 9));
    final protectedJournal = await File('${cacheDir.path}/app.sqlite-journal')
        .writeAsBytes(List.filled(64, 8));
    final protectedArchive = await File('${cacheDir.path}/kept$backupExtension')
        .writeAsBytes(List.filled(256, 5));
    final protectedPart = await File('${cacheDir.path}/inprogress$backupExtension.part')
        .writeAsBytes(List.filled(128, 6));
    final sub = await Directory('${cacheDir.path}/sub').create();
    await File('${sub.path}/a.cache').writeAsBytes(List.filled(300, 3));

    final beforeClean = await inspectStorage(dataDir: dataDir, cacheDir: cacheDir, appNames: const {});
    expect(beforeClean.cacheBytes, 1000);
    expect(beforeClean.cacheFileCount, 2);

    final result = await clearCacheDirectory(cacheDir, dataDir: dataDir);
    expect(result.filesDeleted, 2);
    expect(result.bytesFreed, 1000);
    expect(await tmp.exists(), isFalse);
    expect(await sub.exists(), isFalse);
    expect(await protectedDb.exists(), isTrue);
    expect(await protectedBackup.exists(), isTrue);
    expect(await protectedJournal.exists(), isTrue);
    expect(await protectedArchive.exists(), isTrue);
    expect(await protectedPart.exists(), isTrue);

    // Overlap guard: refuses to delete anything when cacheDir == dataDir.
    final dataFile = await File('${dataDir.path}/receipt.bin').writeAsBytes(List.filled(200, 7));
    final overlap = await clearCacheDirectory(dataDir, dataDir: dataDir);
    expect(overlap.filesDeleted, 0);
    expect(overlap.bytesFreed, 0);
    expect(await dataFile.exists(), isTrue);
  });

  testWidgets('StoragePage & StorageCard render zero, singular, and compact phone layouts cleanly', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          syncProvider.overrideWith(_FakeSync.new),
          storageSummaryProvider.overrideWith(
            (_) async => const StorageSummary(
              databases: [AppStorageEntry(id: 'artha', name: 'Artha', bytes: 2048)],
              cacheBytes: 512,
              cacheFileCount: 1,
              backupBytes: 4096,
              backupFileCount: 1,
            ),
          ),
        ],
        child: const MaterialApp(home: StoragePage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Local encrypted backups'), findsOneWidget);
    expect(find.textContaining('4.0 KB across 1 backup.'), findsOneWidget);
    expect(find.text('Manage & prune'), findsOneWidget);

    // Zero-backup StorageCard subtitle omits "backups", non-zero includes it.
    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('zero'),
        overrides: [
          storageSummaryProvider.overrideWith(
            (_) async => const StorageSummary(databases: [], cacheBytes: 512, cacheFileCount: 1),
          ),
        ],
        child: const MaterialApp(home: Scaffold(body: StorageCard())),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('0 B data · 512 B cache'), findsOneWidget);

    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('nonzero'),
        overrides: [
          storageSummaryProvider.overrideWith(
            (_) async => const StorageSummary(
              databases: [],
              cacheBytes: 512,
              cacheFileCount: 1,
              backupBytes: 2048,
              backupFileCount: 2,
            ),
          ),
        ],
        child: const MaterialApp(home: Scaffold(body: StorageCard())),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('0 B data · 2.0 KB backups · 512 B cache'), findsOneWidget);
  });
}
