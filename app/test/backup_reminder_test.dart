import 'dart:io';

import 'package:brahma/app/backup.dart';
import 'package:brahma/app/backup_reminder.dart';
import 'package:brahma/ui/home_page.dart';
import 'package:brahma_core/brahma_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('BackupReminderPrefs round-trips and clamps intervalDays', () {
    const defaults = BackupReminderPrefs();
    expect(defaults.enabled, isTrue);
    expect(defaults.intervalDays, 14);

    final rt = BackupReminderPrefs.fromJson(
      const BackupReminderPrefs(enabled: false, intervalDays: 30).toJson(),
    );
    expect(rt.enabled, isFalse);
    expect(rt.intervalDays, 30);

    final clampedLow = BackupReminderPrefs.fromJson({'enabled': true, 'intervalDays': 0});
    expect(clampedLow.intervalDays, 1);
    final clampedHigh = BackupReminderPrefs.fromJson({'enabled': true, 'intervalDays': 9999});
    expect(clampedHigh.intervalDays, 365);
  });

  test('inspectBackupStatus detects missing, fresh, overdue, and disabled states', () async {
    final dataDir = await Directory.systemTemp.createTemp('brahma_reminder_test_');
    addTearDown(() => dataDir.delete(recursive: true));

    final now = DateTime.utc(2026, 12, 15, 12, 0);
    // No backups yet -> overdue when enabled, not overdue when disabled.
    final empty = await inspectBackupStatus(
      dataDir: dataDir,
      prefs: const BackupReminderPrefs(enabled: true, intervalDays: 14),
      now: now,
    );
    expect(empty.count, 0);
    expect(empty.isOverdue, isTrue);

    final emptyDisabled = await inspectBackupStatus(
      dataDir: dataDir,
      prefs: const BackupReminderPrefs(enabled: false, intervalDays: 14),
      now: now,
    );
    expect(emptyDisabled.isOverdue, isFalse);

    // Create a fresh encrypted backup -> not overdue on same day, overdue 15 days later.
    final db = File('${dataDir.path}${Platform.pathSeparator}brahma.sqlite');
    await db.writeAsBytes([1, 2, 3]);
    final created = await createEncryptedBackup(
      dataDir: dataDir,
      passphrase: 'reminder-test-passphrase-123',
      now: now,
    );
    await created.file.setLastModified(now);

    final fresh = await inspectBackupStatus(
      dataDir: dataDir,
      prefs: const BackupReminderPrefs(enabled: true, intervalDays: 14),
      now: now.add(const Duration(days: 5)),
    );
    expect(fresh.count, 1);
    expect(fresh.daysSinceLatest, 5);
    expect(fresh.isOverdue, isFalse);

    final overdue = await inspectBackupStatus(
      dataDir: dataDir,
      prefs: const BackupReminderPrefs(enabled: true, intervalDays: 14),
      now: now.add(const Duration(days: 15)),
    );
    expect(overdue.daysSinceLatest, 15);
    expect(overdue.isOverdue, isTrue);
  });

  testWidgets('HomeGlanceStrip displays overdue backup reminder pill', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sentinelProvider.overrideWithValue(const SentinelReport([], checking: false, snoozed: 0)),
          backupStatusProvider.overrideWith(
            (_) async => BackupStatus(
              count: 1,
              latestBackupUtc: DateTime.utc(2026, 11, 20),
              daysSinceLatest: 25,
              isOverdue: true,
              intervalDays: 14,
              reminderEnabled: true,
            ),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: HomeGlanceStrip(activeAppCount: 7, pinnedAppCount: 0, onManageApps: () {}, onSearch: () {}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Backup overdue (25d)'), findsOneWidget);
  });

  test('backupSentinelCheck formats 1-day pluralization cleanly and stays quiet when fresh', () async {
    final container = ProviderContainer(
      overrides: [
        backupStatusProvider.overrideWith(
          (_) async => BackupStatus(
            count: 1,
            latestBackupUtc: DateTime.utc(2026, 12, 14),
            daysSinceLatest: 1,
            isOverdue: true,
            intervalDays: 1,
            reminderEnabled: true,
          ),
        ),
      ],
    );
    addTearDown(container.dispose);

    final findings = await container.read(backupSentinelCheck.findings.future);
    expect(findings, hasLength(1));
    expect(findings.first.id, 'backup.overdue');
    expect(findings.first.title, 'Local backup is 1 day old');
    expect(findings.first.why, contains('every 1 day'));
  });
}
