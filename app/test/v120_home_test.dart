import 'package:brahma/app/backup.dart';
import 'package:brahma/app/backup_reminder.dart';
import 'package:brahma/ui/home_page.dart';
import 'package:brahma_core/brahma_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('HomeGlanceStrip shows live Sentinel, app, backup, and search pills', (tester) async {
    var managed = false;
    var searched = false;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sentinelProvider.overrideWithValue(
            const SentinelReport(
              [Finding(id: 'test.warn', status: Status.warning, title: 'Check sync', why: 'Out of date')],
              checking: false,
              snoozed: 0,
            ),
          ),
          localBackupCountProvider.overrideWith((_) async => 2),
          backupStatusProvider.overrideWith(
            (_) async => BackupStatus(
              count: 2,
              latestBackupUtc: DateTime.utc(2026, 12, 15),
              daysSinceLatest: 0,
              isOverdue: false,
              intervalDays: 14,
              reminderEnabled: true,
            ),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: HomeGlanceStrip(
              activeAppCount: 7,
              pinnedAppCount: 2,
              onManageApps: () => managed = true,
              onSearch: () => searched = true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sentinel: 1 to look at'), findsOneWidget);
    expect(find.text('7 apps · 2 pinned'), findsOneWidget);
    expect(find.text('2 local backups'), findsOneWidget);
    expect(find.text('Quick search (Ctrl+K)'), findsOneWidget);

    await tester.tap(find.text('7 apps · 2 pinned'));
    await tester.pump();
    expect(managed, isTrue);

    await tester.tap(find.text('Quick search (Ctrl+K)'));
    await tester.pump();
    expect(searched, isTrue);
  });

  test('SuiteQuickAction holds label, icon, and callback', () {
    var tapped = false;
    final action = SuiteQuickAction(label: 'Add bill', icon: Icons.add, onTap: () => tapped = true);
    expect(action.label, 'Add bill');
    expect(action.icon, Icons.add);
    action.onTap();
    expect(tapped, isTrue);
  });
}
