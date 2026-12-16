import 'dart:convert';
import 'dart:io';

import 'package:brahma_core/brahma_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ui/backup_page.dart';
import 'backup.dart';

/// Allowed preset reminder intervals in days.
const backupReminderIntervals = [7, 14, 30];

/// Preset local backup retention caps (`0` = keep unlimited backups).
const backupRetentionOptions = [0, 5, 10];

/// Maximum configurable local backup retention cap when auto-pruning is enabled.
const maxBackupRetentionCount = 100;

/// User preferences for automated local backup reminders and retention.
class BackupReminderPrefs {
  const BackupReminderPrefs({this.enabled = true, this.intervalDays = 14, this.maxLocalBackups = 0});

  final bool enabled;
  final int intervalDays;

  /// Maximum number of local `.brahma-backup` files to keep (`0` = unlimited).
  final int maxLocalBackups;

  Map<String, Object?> toJson() => {
    'enabled': enabled,
    'intervalDays': intervalDays,
    'maxLocalBackups': maxLocalBackups,
  };

  static BackupReminderPrefs fromJson(Object? raw) {
    if (raw is! Map) return const BackupReminderPrefs();
    final enabled = raw['enabled'] is bool ? raw['enabled'] as bool : true;
    final days = raw['intervalDays'] is int ? (raw['intervalDays'] as int).clamp(1, 365) : 14;
    final rawMax = raw['maxLocalBackups'];
    final maxBackups = rawMax is int ? (rawMax <= 0 ? 0 : rawMax.clamp(1, maxBackupRetentionCount)) : 0;
    return BackupReminderPrefs(enabled: enabled, intervalDays: days, maxLocalBackups: maxBackups);
  }
}

/// Snapshot of local `.brahma-backup` freshness on this device.
class BackupStatus {
  const BackupStatus({
    required this.count,
    required this.latestBackupUtc,
    required this.daysSinceLatest,
    required this.isOverdue,
    required this.intervalDays,
    required this.reminderEnabled,
  });

  final int count;
  final DateTime? latestBackupUtc;
  final int? daysSinceLatest;
  final bool isOverdue;
  final int intervalDays;
  final bool reminderEnabled;
}

/// Inspects `<dataDir>/backups` and evaluates whether a local backup is overdue.
/// Never follows symlinks.
Future<BackupStatus> inspectBackupStatus({
  required Directory dataDir,
  required BackupReminderPrefs prefs,
  DateTime? now,
}) async {
  if (await FileSystemEntity.isLink(dataDir.path)) {
    return BackupStatus(
      count: 0,
      latestBackupUtc: null,
      daysSinceLatest: null,
      isOverdue: false,
      intervalDays: prefs.intervalDays,
      reminderEnabled: prefs.enabled,
    );
  }
  final backups = await listLocalBackups(dataDir);
  var validCount = 0;
  DateTime? latest;
  for (final file in backups) {
    try {
      if (await FileSystemEntity.type(file.path, followLinks: false) != FileSystemEntityType.file) continue;
      final stat = await file.stat();
      if (stat.type != FileSystemEntityType.file) continue;
      validCount++;
      final modified = stat.modified.toUtc();
      if (latest == null || modified.isAfter(latest)) latest = modified;
    } on FileSystemException {
      // Ignore transient file access races.
    }
  }
  final refUtc = (now ?? DateTime.now()).toUtc();
  final days = latest == null ? null : refUtc.difference(latest).inDays.clamp(0, 999999);
  final overdue = prefs.enabled && (days == null || days >= prefs.intervalDays);
  return BackupStatus(
    count: validCount,
    latestBackupUtc: latest,
    daysSinceLatest: days,
    isOverdue: overdue,
    intervalDays: prefs.intervalDays,
    reminderEnabled: prefs.enabled,
  );
}

/// Persists [BackupReminderPrefs] in local encrypted device settings.
class BackupReminderNotifier extends AsyncNotifier<BackupReminderPrefs> {
  static const _key = 'suite.backup.reminder.v1';
  Future<void> _queue = Future<void>.value();

  Future<T> _serialized<T>(Future<T> Function() action) {
    final run = _queue.then((_) => action());
    _queue = run.then<void>((_) {}, onError: (_) {});
    return run;
  }

  @override
  Future<BackupReminderPrefs> build() async {
    final saved = await ref.watch(coreSessionProvider).db.localSetting(_key);
    if (saved == null || saved.isEmpty) return const BackupReminderPrefs();
    try {
      return BackupReminderPrefs.fromJson(jsonDecode(saved));
    } on FormatException {
      return const BackupReminderPrefs();
    }
  }

  Future<BackupReminderPrefs> _current() async {
    if (state case AsyncData(:final value)) return value;
    return await future;
  }

  Future<void> setEnabled(bool enabled) => _serialized(() async {
    if (!ref.mounted) return;
    final cur = await _current();
    if (!ref.mounted) return;
    final next = BackupReminderPrefs(
      enabled: enabled,
      intervalDays: cur.intervalDays,
      maxLocalBackups: cur.maxLocalBackups,
    );
    await ref.read(coreSessionProvider).db.setLocalSetting(_key, jsonEncode(next.toJson()));
    if (!ref.mounted) return;
    state = AsyncData(next);
  });

  Future<void> setIntervalDays(int intervalDays) => _serialized(() async {
    if (!ref.mounted) return;
    final cur = await _current();
    if (!ref.mounted) return;
    final clamped = intervalDays.clamp(1, 365);
    final next = BackupReminderPrefs(
      enabled: cur.enabled,
      intervalDays: clamped,
      maxLocalBackups: cur.maxLocalBackups,
    );
    await ref.read(coreSessionProvider).db.setLocalSetting(_key, jsonEncode(next.toJson()));
    if (!ref.mounted) return;
    state = AsyncData(next);
  });

  Future<void> setMaxLocalBackups(int maxCount) => _serialized(() async {
    if (!ref.mounted) return;
    final cur = await _current();
    if (!ref.mounted) return;
    final sanitizedMax = maxCount <= 0 ? 0 : maxCount.clamp(1, maxBackupRetentionCount);
    final next = BackupReminderPrefs(
      enabled: cur.enabled,
      intervalDays: cur.intervalDays,
      maxLocalBackups: sanitizedMax,
    );
    await ref.read(coreSessionProvider).db.setLocalSetting(_key, jsonEncode(next.toJson()));
    if (!ref.mounted) return;
    state = AsyncData(next);
  });

  Future<void> replaceAll(BackupReminderPrefs next) => _serialized(() async {
    if (!ref.mounted) return;
    await _current();
    if (!ref.mounted) return;
    final sanitizedMax = next.maxLocalBackups <= 0
        ? 0
        : next.maxLocalBackups.clamp(1, maxBackupRetentionCount);
    final sanitized = BackupReminderPrefs(
      enabled: next.enabled,
      intervalDays: next.intervalDays.clamp(1, 365),
      maxLocalBackups: sanitizedMax,
    );
    await ref.read(coreSessionProvider).db.setLocalSetting(_key, jsonEncode(sanitized.toJson()));
    if (!ref.mounted) return;
    state = AsyncData(sanitized);
  });
}

final backupReminderPrefsProvider = AsyncNotifierProvider<BackupReminderNotifier, BackupReminderPrefs>(
  BackupReminderNotifier.new,
);

/// Current local backup freshness status on this device.
final backupStatusProvider = FutureProvider<BackupStatus>((ref) async {
  BackupReminderPrefs prefs;
  try {
    prefs = await ref.watch(backupReminderPrefsProvider.future);
  } on Object {
    prefs = const BackupReminderPrefs();
  }
  try {
    final dir = await appDataDirectory();
    return await inspectBackupStatus(dataDir: dir, prefs: prefs);
  } on Object {
    return BackupStatus(
      count: 0,
      latestBackupUtc: null,
      daysSinceLatest: null,
      isOverdue: false,
      intervalDays: prefs.intervalDays,
      reminderEnabled: prefs.enabled,
    );
  }
});

String _daysText(int n) => '$n ${n == 1 ? 'day' : 'days'}';

final _backupFindingsProvider = FutureProvider<List<Finding>>((ref) async {
  final status = await ref.watch(backupStatusProvider.future);
  if (!status.isOverdue) return const [];
  final days = status.daysSinceLatest;
  final title = days == null ? 'No encrypted local backup yet' : 'Local backup is ${_daysText(days)} old';
  final why = days == null
      ? 'You have not created a local .brahma-backup archive on this device yet. '
            'An encrypted backup protects all your Brahma apps if this device is lost or reset.'
      : 'Your newest encrypted local backup is ${_daysText(days)} old '
            '(reminder set to every ${_daysText(status.intervalDays)}).';
  return [
    Finding(
      id: 'backup.overdue',
      status: Status.warning,
      title: title,
      why: why,
      steps: 'Open Settings → Backup & restore to create a fresh encrypted .brahma-backup and save a copy.',
      fix: QuickFix('Back up now', (context, ref) async {
        await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const BackupPage()));
      }),
    ),
  ];
});

/// Sentinel check alerting when no encrypted local backup has been created within the configured interval.
final backupSentinelCheck = SecurityCheck(
  id: 'backup',
  title: 'Local backups',
  findings: _backupFindingsProvider,
);
