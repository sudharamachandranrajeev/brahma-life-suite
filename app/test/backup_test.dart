import 'dart:convert';
import 'dart:io';

import 'package:brahma/app/backup.dart';
import 'package:brahma_core/brahma_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('create, verify, and restore encrypted backup round-trips and snapshots existing data', () async {
    final dataDir = await Directory.systemTemp.createTemp('brahma_backup_test_');
    addTearDown(() => dataDir.delete(recursive: true));

    final arthaDb = File('${dataDir.path}${Platform.pathSeparator}artha.sqlite');
    final keyBackup = File('${dataDir.path}${Platform.pathSeparator}brahma.keybackup');
    final ignoredTxt = File('${dataDir.path}${Platform.pathSeparator}notes.txt');
    await arthaDb.writeAsBytes([1, 2, 3, 4, 5]);
    await keyBackup.writeAsBytes([9, 8, 7]);
    await ignoredTxt.writeAsString('should not be backed up');

    const passphrase = 'correct-horse-battery-staple';
    final created = await createEncryptedBackup(
      dataDir: dataDir,
      passphrase: passphrase,
      now: DateTime.utc(2026, 12, 15, 14, 30, 0),
    );
    expect(created.file.existsSync(), isTrue);
    expect(created.manifest.fileNames, ['artha.sqlite', 'brahma.keybackup']);
    expect(created.manifest.totalBytes, 8);

    // Wrong passphrase is rejected cleanly.
    await expectLater(
      verifyEncryptedBackup(backupFile: created.file, passphrase: 'wrong-passphrase-12345'),
      throwsA(isA<CryptoException>()),
    );

    // Right passphrase verifies cleanly.
    final verified = await verifyEncryptedBackup(backupFile: created.file, passphrase: passphrase);
    expect(verified.fileNames, ['artha.sqlite', 'brahma.keybackup']);

    // Mutate current database, then restore and verify snapshot + restored bytes.
    await arthaDb.writeAsBytes([99, 99, 99]);
    final restored = await restoreEncryptedBackup(
      backupFile: created.file,
      dataDir: dataDir,
      passphrase: passphrase,
      now: DateTime.utc(2026, 12, 15, 14, 35, 0),
    );
    expect(restored.restoredFiles, 2);
    expect(restored.snapshotDir, isNotNull);
    expect(await arthaDb.readAsBytes(), [1, 2, 3, 4, 5]);
    final snapArtha = File('${restored.snapshotDir!.path}${Platform.pathSeparator}artha.sqlite');
    expect(await snapArtha.readAsBytes(), [99, 99, 99]);

    final listed = await listLocalBackups(dataDir);
    expect(listed, hasLength(1));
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
    final ct = envelope['ciphertext']! as String;
    // Flip a character in the ciphertext to simulate tampering.
    envelope['ciphertext'] = '${ct.substring(0, ct.length - 2)}${ct.endsWith('A') ? 'B' : 'A'}=';
    await created.file.writeAsString(jsonEncode(envelope));

    await expectLater(
      verifyEncryptedBackup(backupFile: created.file, passphrase: passphrase),
      throwsA(isA<CryptoException>()),
    );
  });
}
