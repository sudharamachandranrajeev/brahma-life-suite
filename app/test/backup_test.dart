import 'dart:convert';
import 'dart:io';

import 'package:brahma/app/backup.dart';
import 'package:brahma/app/session.dart';
import 'package:brahma_core/brahma_core.dart';
import 'package:flutter_test/flutter_test.dart';

class _MemSecrets implements SecretStore {
  final _map = <String, String>{};
  bool failWrites = false;

  @override
  Future<String?> read(String key) async => _map[key];

  @override
  Future<void> write(String key, String value) async {
    if (failWrites) throw Exception('keychain unavailable');
    _map[key] = value;
  }

  @override
  Future<void> delete(String key) async => _map.remove(key);
}

void main() {
  test('isAllowedBackupFileName rejects reserved names, traversal, and .sqlite-shm', () {
    expect(isAllowedBackupFileName('artha.sqlite'), isTrue);
    expect(isAllowedBackupFileName('artha.sqlite-wal'), isTrue);
    expect(isAllowedBackupFileName('brahma.keybackup'), isTrue);
    expect(isAllowedBackupFileName('artha.sqlite-shm'), isFalse);
    expect(isAllowedBackupFileName('.sqlite'), isFalse);
    expect(isAllowedBackupFileName('CON.sqlite'), isFalse);
    expect(isAllowedBackupFileName('nul.sqlite'), isFalse);
    expect(isAllowedBackupFileName('COM1.keybackup'), isFalse);
    expect(isAllowedBackupFileName('../artha.sqlite'), isFalse);
    expect(isAllowedBackupFileName('notes.txt'), isFalse);
  });

  test('create, verify, and restore removes stale WAL/SHM/journal and snapshots existing data', () async {
    final dataDir = await Directory.systemTemp.createTemp('brahma_backup_test_');
    addTearDown(() => dataDir.delete(recursive: true));

    final arthaDb = File('${dataDir.path}${Platform.pathSeparator}artha.sqlite');
    final arthaShm = File('${dataDir.path}${Platform.pathSeparator}artha.sqlite-shm');
    final keyBackup = File('${dataDir.path}${Platform.pathSeparator}brahma.keybackup');
    final ignoredTxt = File('${dataDir.path}${Platform.pathSeparator}notes.txt');
    await arthaDb.writeAsBytes([1, 2, 3, 4, 5]);
    await arthaShm.writeAsBytes([7, 7, 7]);
    await keyBackup.writeAsBytes([9, 8, 7]);
    await ignoredTxt.writeAsString('should not be backed up');

    var checkpointCalled = false;
    const passphrase = 'correct-horse-battery-staple';
    final created = await createEncryptedBackup(
      dataDir: dataDir,
      passphrase: passphrase,
      beforeSnapshot: () async => checkpointCalled = true,
      now: DateTime.utc(2026, 12, 15, 14, 30, 0),
    );
    expect(checkpointCalled, isTrue);
    expect(created.file.existsSync(), isTrue);
    // `.sqlite-shm` must be excluded from backup archives.
    expect(created.manifest.fileNames, ['artha.sqlite', 'brahma.keybackup']);
    expect(created.manifest.totalBytes, 8);

    // Same-millisecond second backup creates a unique disambiguated filename.
    final created2 = await createEncryptedBackup(
      dataDir: dataDir,
      passphrase: passphrase,
      now: DateTime.utc(2026, 12, 15, 14, 30, 0),
    );
    expect(created2.file.path, isNot(created.file.path));

    // Wrong passphrase is rejected cleanly.
    await expectLater(
      verifyEncryptedBackup(backupFile: created.file, passphrase: 'wrong-passphrase-12345'),
      throwsA(isA<CryptoException>()),
    );

    // Right passphrase verifies cleanly.
    final verified = await verifyEncryptedBackup(backupFile: created.file, passphrase: passphrase);
    expect(verified.fileNames, ['artha.sqlite', 'brahma.keybackup']);

    // Mutate current database and leave stale -wal/-shm/-journal sidecars behind.
    await arthaDb.writeAsBytes([99, 99, 99]);
    final staleWal = File('${dataDir.path}${Platform.pathSeparator}artha.sqlite-wal');
    final staleJournal = File('${dataDir.path}${Platform.pathSeparator}artha.sqlite-journal');
    await staleWal.writeAsBytes([42, 42]);
    await staleJournal.writeAsBytes([43, 43]);

    var closedBeforeWrite = false;
    final restored = await restoreEncryptedBackup(
      backupFile: created.file,
      dataDir: dataDir,
      passphrase: passphrase,
      beforeWrite: () async => closedBeforeWrite = true,
      now: DateTime.utc(2026, 12, 15, 14, 35, 0),
    );
    expect(closedBeforeWrite, isTrue);
    expect(restored.restoredFiles, 2);
    expect(restored.snapshotDir, isNotNull);
    expect(pathBasename(restored.snapshotDir!.path), startsWith('pre-restore-'));
    expect(await arthaDb.readAsBytes(), [1, 2, 3, 4, 5]);
    // Stale sidecars must be deleted on restore so SQLite never replays old WAL frames.
    expect(staleWal.existsSync(), isFalse);
    expect(arthaShm.existsSync(), isFalse);
    expect(staleJournal.existsSync(), isFalse);
    // Snapshot preserved pre-restore database.
    final snapArtha = File('${restored.snapshotDir!.path}${Platform.pathSeparator}artha.sqlite');
    expect(await snapArtha.readAsBytes(), [99, 99, 99]);

    final listed = await listLocalBackups(dataDir);
    expect(listed, hasLength(2));
  });

  test('verifyEncryptedBackup rejects tampered ciphertext and short passphrases', () async {
    final dataDir = await Directory.systemTemp.createTemp('brahma_backup_tamper_');
    addTearDown(() => dataDir.delete(recursive: true));

    final db = File('${dataDir.path}${Platform.pathSeparator}vidya.sqlite');
    await db.writeAsBytes([10, 20, 30]);

    await expectLater(
      createEncryptedBackup(dataDir: dataDir, passphrase: 'short'),
      throwsA(isA<CryptoException>()),
    );

    const passphrase = 'another-strong-backup-passphrase';
    final created = await createEncryptedBackup(dataDir: dataDir, passphrase: passphrase);
    final envelope = jsonDecode(await created.file.readAsString()) as Map<String, Object?>;
    final ctBytes = base64Decode(envelope['ciphertext']! as String);
    ctBytes[ctBytes.length - 1] ^= 0xFF;
    envelope['ciphertext'] = base64Encode(ctBytes);
    await created.file.writeAsString(jsonEncode(envelope));

    await expectLater(
      verifyEncryptedBackup(backupFile: created.file, passphrase: passphrase),
      throwsA(isA<CryptoException>()),
    );
  });

  test('portable backup seals and restores database key and rolls back DBs if keychain fails', () async {
    final dataDir = await Directory.systemTemp.createTemp('brahma_backup_portable_');
    addTearDown(() => dataDir.delete(recursive: true));

    final db = File('${dataDir.path}${Platform.pathSeparator}brahma.sqlite');
    await db.writeAsBytes([1, 2, 3]);

    final sourceKey = 'f' * 64;
    const passphrase = 'portable-backup-passphrase-123';
    final created = await createEncryptedBackup(
      dataDir: dataDir,
      passphrase: passphrase,
      databaseKey: sourceKey,
    );
    expect(created.manifest.includesDatabaseKey, isTrue);

    final verified = await verifyEncryptedBackup(backupFile: created.file, passphrase: passphrase);
    expect(verified.includesDatabaseKey, isTrue);

    // Restore onto a "new device" KeyVault that already had a different key.
    final targetSecrets = _MemSecrets();
    final targetVault = KeyVault(targetSecrets, brahmaIdentity);
    final oldDeviceKey = await targetVault.databaseKey();
    expect(oldDeviceKey, isNot(sourceKey));

    await db.writeAsBytes([9, 9, 9]);
    // Extra DB encrypted with oldDeviceKey (not in backup) must be removed on key swap
    // so it cannot lock out Brahma on restart (while still preserved in snapshotDir).
    final extraOldDb = File('${dataDir.path}${Platform.pathSeparator}extra_old.sqlite');
    await extraOldDb.writeAsBytes([5, 5, 5]);
    final restored = await restoreEncryptedBackup(
      backupFile: created.file,
      dataDir: dataDir,
      passphrase: passphrase,
      keyVault: targetVault,
    );
    expect(restored.databaseKeyRestored, isTrue);
    expect(await targetVault.databaseKey(create: false), sourceKey);
    expect(await db.readAsBytes(), [1, 2, 3]);
    expect(extraOldDb.existsSync(), isFalse);
    final snapExtra = File('${restored.snapshotDir!.path}${Platform.pathSeparator}extra_old.sqlite');
    expect(await snapExtra.readAsBytes(), [5, 5, 5]);

    // If keychain write fails on a fresh/empty dataDir, newly written DB files must be deleted.
    final emptyDir = await Directory.systemTemp.createTemp('brahma_backup_empty_rollback_');
    addTearDown(() => emptyDir.delete(recursive: true));
    final brokenSecrets = _MemSecrets();
    final brokenVault = KeyVault(brokenSecrets, brahmaIdentity);
    await brokenVault.databaseKey();
    brokenSecrets.failWrites = true;
    await expectLater(
      restoreEncryptedBackup(
        backupFile: created.file,
        dataDir: emptyDir,
        passphrase: passphrase,
        keyVault: brokenVault,
      ),
      throwsA(isA<Exception>()),
    );
    expect(File('${emptyDir.path}${Platform.pathSeparator}brahma.sqlite').existsSync(), isFalse);
  });

  test('exportBackupFile and importBackupFile validate envelopes, sanitize names, and round-trip', () async {
    final srcData = await Directory.systemTemp.createTemp('brahma_export_src_');
    final externalDir = await Directory.systemTemp.createTemp('brahma_export_usb_');
    final dstData = await Directory.systemTemp.createTemp('brahma_import_dst_');
    addTearDown(() async {
      await srcData.delete(recursive: true);
      await externalDir.delete(recursive: true);
      await dstData.delete(recursive: true);
    });

    final db = File('${srcData.path}${Platform.pathSeparator}brahma.sqlite');
    await db.writeAsBytes([11, 22, 33]);
    const passphrase = 'export-import-strong-passphrase';
    final created = await createEncryptedBackup(dataDir: srcData, passphrase: passphrase);

    // Export to external folder (auto-appends .brahma-backup if omitted).
    final exported = await exportBackupFile(
      sourceBackup: created.file,
      destinationFile: File('${externalDir.path}${Platform.pathSeparator}my-usb-copy'),
    );
    expect(pathBasename(exported.path), 'my-usb-copy.brahma-backup');
    expect(exported.existsSync(), isTrue);

    // Import into another dataDir and verify with original passphrase.
    final imported = await importBackupFile(sourceBackup: exported, dataDir: dstData);
    expect(pathBasename(imported.path), 'my-usb-copy.brahma-backup');
    final manifest = await verifyEncryptedBackup(backupFile: imported, passphrase: passphrase);
    expect(manifest.fileNames, ['brahma.sqlite']);

    // Importing a non-backup file is rejected cleanly.
    final badFile = File('${externalDir.path}${Platform.pathSeparator}not-a-backup.txt');
    await badFile.writeAsString('hello world');
    await expectLater(
      importBackupFile(sourceBackup: badFile, dataDir: dstData),
      throwsA(isA<CryptoException>()),
    );

    // Bogus salt/ciphertext JSON envelopes are rejected at import time.
    final bogusEnvelope = File('${externalDir.path}${Platform.pathSeparator}bogus.brahma-backup');
    await bogusEnvelope.writeAsString(jsonEncode({'schema': backupSchema, 'salt': 'bad', 'ciphertext': ''}));
    await expectLater(
      importBackupFile(sourceBackup: bogusEnvelope, dataDir: dstData),
      throwsA(isA<CryptoException>()),
    );

    // Reserved Windows stems (including dotted variants) and unsafe characters are sanitized cleanly.
    expect(sanitizeBackupStem('CON.brahma-backup'), 'Brahma-imported');
    expect(sanitizeBackupStem('CON.foo.brahma-backup'), 'Brahma-imported');
    expect(sanitizeBackupStem('..CON.foo.brahma-backup'), 'Brahma-imported');
    expect(sanitizeBackupStem('CON..brahma-backup'), 'Brahma-imported');
    expect(sanitizeBackupStem('..weird name!.brahma-backup'), 'weird_name_');
    expect(sanitizeBackupStem('...brahma-backup'), 'Brahma-imported');

    // readValidatedBackupBytes returns valid Uint8List bytes.
    final validated = await readValidatedBackupBytes(exported);
    expect(validated, isNotEmpty);
  });
}
