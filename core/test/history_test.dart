import 'dart:convert';

import 'package:brahma_core/brahma_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('appendHistoryEntry deduplicates same-day identical posture and tracks resolved findings', () {
    final day1 = DateTime(2026, 12, 15, 10, 0);
    const warnReport = SentinelReport(
      [
        Finding(id: 'osv.demo', status: Status.serious, title: 'Lib bug', why: 'Update'),
        Finding(id: 'sync.stale', status: Status.warning, title: 'Sync stale', why: 'Old'),
      ],
      checking: false,
      snoozed: 0,
    );

    final h1 = appendHistoryEntry(const [], warnReport, checksRun: 5, now: day1);
    expect(h1, hasLength(1));
    expect(h1.first.date, '2026-12-15');
    expect(h1.first.status, Status.serious);
    expect(h1.first.actionableCount, 2);
    expect(h1.first.findingIds, ['osv.demo', 'sync.stale']);
    expect(h1.first.resolvedIds, isEmpty);

    // Same day + identical findings => unchanged list (no duplicate row).
    final h1Dup = appendHistoryEntry(h1, warnReport, checksRun: 5, now: DateTime(2026, 12, 15, 11, 0));
    expect(identical(h1Dup, h1), isTrue);

    // Fixing one finding on the same day records a new snapshot with resolvedIds.
    const partialFixed = SentinelReport(
      [Finding(id: 'osv.demo', status: Status.serious, title: 'Lib bug', why: 'Update')],
      checking: false,
      snoozed: 0,
    );
    final h2 = appendHistoryEntry(h1, partialFixed, checksRun: 5, now: DateTime(2026, 12, 15, 12, 0));
    expect(h2, hasLength(2));
    expect(h2.first.resolvedIds, ['sync.stale']);
    expect(h2.first.actionableCount, 1);

    // Fixing the remaining finding records All clear with osv.demo resolved.
    const allClear = SentinelReport([], checking: false, snoozed: 0);
    final h3 = appendHistoryEntry(h2, allClear, checksRun: 5, now: DateTime(2026, 12, 16, 9, 0));
    expect(h3, hasLength(3));
    expect(h3.first.status, Status.good);
    expect(h3.first.resolvedIds, ['osv.demo']);

    // JSON round-trip and invalid payload rejection.
    final rt = SentinelHistoryEntry.fromJson(h3.first.toJson());
    expect(rt, isNotNull);
    expect(rt!.date, '2026-12-16');
    expect(rt.resolvedIds, ['osv.demo']);
    expect(SentinelHistoryEntry.fromJson({'date': '2026-02-31'}), isNull);
  });

  test('appendHistoryEntry enforces maxSentinelHistoryEntries cap and exports in MD/JSON', () {
    var history = const <SentinelHistoryEntry>[];
    const clear = SentinelReport([], checking: false, snoozed: 0);
    for (var i = 0; i < maxSentinelHistoryEntries + 15; i++) {
      history = appendHistoryEntry(
        history,
        clear,
        checksRun: 4,
        now: DateTime(2026, 1, 1).add(Duration(days: i)),
      );
    }
    expect(history, hasLength(maxSentinelHistoryEntries));

    final md = formatSentinelMarkdown(
      appName: 'Brahma',
      report: clear,
      checks: const [],
      history: history,
      generatedAt: DateTime.utc(2026, 12, 15),
    );
    expect(md, contains('## Posture History'));

    final rawJson = formatSentinelJson(
      appName: 'Brahma',
      report: clear,
      checks: const [],
      history: history,
      generatedAt: DateTime.utc(2026, 12, 15),
    );
    final decoded = jsonDecode(rawJson) as Map<String, Object?>;
    expect(decoded['history'], isA<List>());
    expect((decoded['history']! as List).length, 30);
  });
}
