import 'dart:convert';
import 'dart:io';

import 'package:brahma/app/backup.dart';
import 'package:brahma/app/backup_reminder.dart';
import 'package:brahma/ui/backup_page.dart';
import 'package:brahma_core/brahma_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _StubSync extends SyncController {
  @override
  SyncState build() => const SyncState(SyncPhase.signedOut);
}

class _StubReminderPrefs extends BackupReminderNotifier {
  @override
  Future<BackupReminderPrefs> build() async => const BackupReminderPrefs();
}

Future<void> _drainIo(WidgetTester tester, {int ticks = 10}) async {
  for (var i = 0; i < ticks; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  group('assessBackupPassphrase', () {
    test('rates short, repeated, fair, strong, and very strong passphrases accurately', () {
      final short = assessBackupPassphrase('abc');
      expect(short.level, PassphraseStrength.tooShort);
      expect(short.label, 'Too short');

      final repeated = assessBackupPassphrase('aaaaaaaaaaaa');
      expect(repeated.level, PassphraseStrength.weak);
      expect(repeated.label, 'Weak');

      final singleClass = assessBackupPassphrase('abcdefghijklm');
      expect(singleClass.level, PassphraseStrength.weak);

      final fair = assessBackupPassphrase('abcdefgh1234');
      expect(fair.level, PassphraseStrength.fair);
      expect(fair.label, 'Fair');

      final strong = assessBackupPassphrase('Correct-Horse-99');
      expect(strong.level, anyOf(PassphraseStrength.strong, PassphraseStrength.veryStrong));

      final veryStrong = assessBackupPassphrase('amber river 42! cedar lantern');
      expect(veryStrong.level, PassphraseStrength.veryStrong);
      expect(veryStrong.score, 1.0);
    });
  });

  group('checkAllLocalBackups', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('brahma_health_test_');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('returns empty healthy report when no backups exist', () async {
      final report = await checkAllLocalBackups(dataDir: tempDir);
      expect(report.checks, isEmpty);
      expect(report.allHealthy, isTrue);
      expect(report.healthyCount, 0);
      expect(report.issueCount, 0);
    });

    test('fast structural check detects valid and corrupted archives without leaking paths', () async {
      await File('${tempDir.path}${Platform.pathSeparator}brahma.sqlite').writeAsBytes([1, 2, 3, 4]);
      await createEncryptedBackup(dataDir: tempDir, passphrase: 'correct horse battery staple');

      final backupsDir = Directory('${tempDir.path}${Platform.pathSeparator}backups');
      final bad = File('${backupsDir.path}${Platform.pathSeparator}corrupted.brahma-backup');
      await bad.writeAsString(jsonEncode({'schema': 'wrong', 'salt': 'bad'}));

      final progressEvents = <String>[];
      final report = await checkAllLocalBackups(
        dataDir: tempDir,
        onProgress: (done, total, name) {
          if (name.isNotEmpty) progressEvents.add('$done/$total:$name');
        },
      );

      expect(report.verifiedWithPassphrase, isFalse);
      expect(report.checks.length, 2);
      expect(report.healthyCount, 1);
      expect(report.issueCount, 1);
      expect(report.allHealthy, isFalse);
      expect(progressEvents.length, 2);
      for (final c in report.checks) {
        expect(c.detail, isNot(contains(tempDir.path)));
        expect(c.fileName, isNot(contains(Platform.pathSeparator)));
      }
    });

    test('passphrase check verifies matching archive and flags mismatched archive cleanly', () async {
      await File('${tempDir.path}${Platform.pathSeparator}brahma.sqlite').writeAsBytes([9, 8, 7]);
      await createEncryptedBackup(dataDir: tempDir, passphrase: 'passphrase-one-strong!');
      await createEncryptedBackup(dataDir: tempDir, passphrase: 'passphrase-two-different!');

      final report = await checkAllLocalBackups(dataDir: tempDir, passphrase: 'passphrase-one-strong!');

      expect(report.verifiedWithPassphrase, isTrue);
      expect(report.checks.length, 2);
      expect(report.healthyCount, 1);
      expect(report.issueCount, 1);
      expect(report.checks.where((c) => c.ok).single.detail, contains('Verified (1 file'));
      expect(report.checks.where((c) => !c.ok).single.detail, contains('Passphrase did not match'));
    });
  });

  testWidgets('BackupPage shows live passphrase strength meter and Verify all health dialog', (tester) async {
    tester.view.physicalSize = const Size(1000, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final tempDir = await tester.runAsync(() async {
      final d = await Directory.systemTemp.createTemp('brahma_backup_ui_');
      await File('${d.path}${Platform.pathSeparator}brahma.sqlite').writeAsBytes([1, 2, 3]);
      await createEncryptedBackup(dataDir: d, passphrase: 'amber river 42! cedar lantern');
      final bad = File(
        '${d.path}${Platform.pathSeparator}backups${Platform.pathSeparator}broken.brahma-backup',
      );
      await bad.writeAsString('not-valid-json');
      return d;
    });
    addTearDown(() async {
      await tester.runAsync(() async {
        if (tempDir != null && await tempDir.exists()) await tempDir.delete(recursive: true);
      });
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          syncProvider.overrideWith(_StubSync.new),
          backupReminderPrefsProvider.overrideWith(_StubReminderPrefs.new),
        ],
        child: MaterialApp(home: BackupPage(dataDirOverride: tempDir)),
      ),
    );
    await _drainIo(tester);

    // 1. Passphrase strength meter updates live as user types.
    expect(find.textContaining('Strength:'), findsNothing);
    final passField = find.widgetWithText(
      TextField,
      'Backup passphrase (at least $minPasswordLength characters)',
    );
    await tester.enterText(passField, 'short');
    await tester.pump();
    expect(find.text('Strength: Too short'), findsOneWidget);

    await tester.enterText(passField, 'amber river 42! cedar lantern');
    await tester.pump();
    expect(find.text('Strength: Very strong'), findsOneWidget);

    // 2. Verify all button opens dialog and runs fast structural check on blank passphrase.
    final verifyAllBtn = find.text('Verify all');
    expect(verifyAllBtn, findsOneWidget);
    await tester.ensureVisible(verifyAllBtn);
    await tester.pump();
    await tester.tap(verifyAllBtn);
    await tester.pumpAndSettle();

    expect(find.text('Verify all local backups'), findsOneWidget);
    // Tap "Verify all" inside the dialog with blank passphrase.
    await tester.tap(find.widgetWithText(FilledButton, 'Verify all'));
    await _drainIo(tester, ticks: 30);

    expect(find.text('1 of 2 backups healthy — 1 issue found'), findsOneWidget);
    expect(find.text('Valid encrypted envelope'), findsOneWidget);
    expect(find.text('Corrupted or invalid backup archive'), findsOneWidget);
  });
}
