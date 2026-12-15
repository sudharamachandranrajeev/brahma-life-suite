import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../dates.dart';
import '../ui/widgets.dart' show Status;
import 'sentinel.dart';

/// Maximum number of posture snapshots retained in local device history.
const maxSentinelHistoryEntries = 90;

/// One privacy-safe snapshot of Sentinel's security posture (IDs and counts only;
/// never stores emails, paths, tokens, or raw error messages).
class SentinelHistoryEntry {
  const SentinelHistoryEntry({
    required this.recordedAtUtc,
    required this.date,
    required this.status,
    required this.actionableCount,
    required this.checksRun,
    required this.findingIds,
    this.resolvedIds = const [],
  });

  final String recordedAtUtc;

  /// Local calendar date (`YYYY-MM-DD`).
  final String date;
  final Status status;
  final int actionableCount;
  final int checksRun;

  /// Sorted, deduplicated active actionable finding IDs.
  final List<String> findingIds;

  /// Finding IDs that were active in the previous snapshot and are now resolved.
  final List<String> resolvedIds;

  Map<String, Object?> toJson() => {
    'recordedAtUtc': recordedAtUtc,
    'date': date,
    'status': status.name,
    'actionableCount': actionableCount,
    'checksRun': checksRun,
    'findingIds': findingIds,
    if (resolvedIds.isNotEmpty) 'resolvedIds': resolvedIds,
  };

  static SentinelHistoryEntry? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final recordedAtUtc = raw['recordedAtUtc'];
    final date = raw['date'];
    final statusName = raw['status'];
    final actionableCount = raw['actionableCount'];
    final checksRun = raw['checksRun'];
    if (recordedAtUtc is! String ||
        DateTime.tryParse(recordedAtUtc) == null ||
        date is! String ||
        !isValidIsoDate(date) ||
        statusName is! String ||
        actionableCount is! int ||
        checksRun is! int) {
      return null;
    }
    final status = Status.values.where((s) => s.name == statusName).firstOrNull;
    if (status == null) return null;
    List<String> stringList(Object? v) => v is List
        ? ({
            for (final item in v)
              if (item is String && item.trim().isNotEmpty) item.trim(),
          }.toList()..sort())
        : const [];
    return SentinelHistoryEntry(
      recordedAtUtc: recordedAtUtc,
      date: date,
      status: status,
      actionableCount: actionableCount < 0 ? 0 : actionableCount,
      checksRun: checksRun < 0 ? 0 : checksRun,
      findingIds: stringList(raw['findingIds']),
      resolvedIds: stringList(raw['resolvedIds']),
    );
  }
}

bool _listEquals(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Pure reducer that appends a new [SentinelHistoryEntry] (newest first) unless
/// the latest entry already matches today's date, status, checksRun, and findingIds.
List<SentinelHistoryEntry> appendHistoryEntry(
  List<SentinelHistoryEntry> current,
  SentinelReport report, {
  required int checksRun,
  DateTime? now,
}) {
  if (report.checking) return current;
  final ref = now ?? DateTime.now();
  final date = isoDate(ref);
  final activeIds = {
    for (final f in report.toFix)
      if (f.id.trim().isNotEmpty) f.id.trim(),
  }.toList()..sort();

  final latest = current.firstOrNull;
  if (latest != null &&
      latest.date == date &&
      latest.status == report.status &&
      latest.checksRun == checksRun &&
      _listEquals(latest.findingIds, activeIds)) {
    return current;
  }

  final activeSet = activeIds.toSet();
  final resolved = latest == null
      ? const <String>[]
      : ([
          for (final id in latest.findingIds)
            if (!activeSet.contains(id)) id,
        ]..sort());

  final entry = SentinelHistoryEntry(
    recordedAtUtc: ref.toUtc().toIso8601String(),
    date: date,
    status: report.status,
    actionableCount: activeIds.length,
    checksRun: checksRun,
    findingIds: activeIds,
    resolvedIds: resolved,
  );
  final next = [entry, ...current];
  return next.length > maxSentinelHistoryEntries ? next.sublist(0, maxSentinelHistoryEntries) : next;
}

/// Persists Sentinel posture history (newest first) in local encrypted device settings.
class SentinelHistoryNotifier extends AsyncNotifier<List<SentinelHistoryEntry>> {
  static const _key = 'sentinel.history.v1';
  Future<void> _queue = Future<void>.value();

  Future<T> _serialized<T>(Future<T> Function() action) {
    final run = _queue.then((_) => action());
    _queue = run.then<void>((_) {}, onError: (_) {});
    return run;
  }

  @override
  Future<List<SentinelHistoryEntry>> build() async {
    final saved = await ref.watch(coreSessionProvider).db.localSetting(_key);
    if (saved == null || saved.isEmpty) return const [];
    try {
      final decoded = jsonDecode(saved);
      if (decoded is! List) return const [];
      return [for (final item in decoded) ?SentinelHistoryEntry.fromJson(item)]
          .take(maxSentinelHistoryEntries)
          .toList();
    } on FormatException {
      return const [];
    }
  }

  Future<List<SentinelHistoryEntry>> _current() async => state.value ?? await future;

  Future<void> record(SentinelReport report, {required int checksRun, DateTime? now}) =>
      _serialized(() async {
        if (report.checking || !ref.mounted) return;
        final cur = await _current();
        if (!ref.mounted) return;
        final next = appendHistoryEntry(cur, report, checksRun: checksRun, now: now);
        if (identical(next, cur)) return;
        await ref
            .read(coreSessionProvider)
            .db
            .setLocalSetting(_key, jsonEncode([for (final e in next) e.toJson()]));
        if (!ref.mounted) return;
        state = AsyncData(next);
      });

  Future<void> clear() => _serialized(() async {
    if (!ref.mounted) return;
    await ref.read(coreSessionProvider).db.setLocalSetting(_key, '[]');
    if (!ref.mounted) return;
    state = const AsyncData([]);
  });
}

final sentinelHistoryProvider = AsyncNotifierProvider<SentinelHistoryNotifier, List<SentinelHistoryEntry>>(
  SentinelHistoryNotifier.new,
);
