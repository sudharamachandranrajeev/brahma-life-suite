import 'dart:io';

import 'package:brahma/app/storage.dart';
import 'package:flutter_test/flutter_test.dart';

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
    expect(summary.cacheBytes, 1000);
    expect(summary.cacheFileCount, 2);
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
    final sub = await Directory('${cacheDir.path}/sub').create();
    await File('${sub.path}/a.cache').writeAsBytes(List.filled(300, 3));

    final result = await clearCacheDirectory(cacheDir, dataDir: dataDir);
    expect(result.filesDeleted, 2);
    expect(result.bytesFreed, 1000);
    expect(await tmp.exists(), isFalse);
    expect(await sub.exists(), isFalse);
    expect(await protectedDb.exists(), isTrue);
    expect(await protectedBackup.exists(), isTrue);
    expect(await protectedJournal.exists(), isTrue);

    // Overlap guard: refuses to delete anything when cacheDir == dataDir.
    final dataFile = await File('${dataDir.path}/receipt.bin').writeAsBytes(List.filled(200, 7));
    final overlap = await clearCacheDirectory(dataDir, dataDir: dataDir);
    expect(overlap.filesDeleted, 0);
    expect(overlap.bytesFreed, 0);
    expect(await dataFile.exists(), isTrue);
  });
}
