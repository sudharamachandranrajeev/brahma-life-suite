import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:brahma_core/brahma_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_prefs.dart';
import 'backup_reminder.dart';
import 'providers.dart';
import 'release_notes.dart';
import 'storage.dart';
import 'theme_prefs.dart';

const diagnosticsBundleSchema = 'brahma-diagnostics/v1';

/// Privacy-redacted Brahma Suite diagnostics summary for troubleshooting.
///
/// Contains only version, OS family, aggregate storage/backup/app counts, and
/// Sentinel posture counts. Never includes keys, tokens, emails, sync URLs,
/// file paths, hostnames, or personal data.
class DiagnosticsBundle {
  const DiagnosticsBundle({
    required this.generatedAtUtc,
    required this.appVersion,
    required this.platform,
    required this.themeMode,
    required this.activeAppCount,
    required this.pinnedAppCount,
    required this.hiddenAppCount,
    required this.databaseCount,
    required this.totalDatabaseBytes,
    required this.cacheBytes,
    required this.backupCount,
    required this.backupDaysSinceLatest,
    required this.backupOverdue,
    required this.backupReminderEnabled,
    required this.backupReminderIntervalDays,
    required this.sentinelStatus,
    required this.sentinelFindingCount,
    required this.sentinelSnoozedCount,
    required this.sentinelDigestEnabled,
    required this.sentinelDigestCadence,
    required this.appLockEnabled,
    required this.syncConfigured,
    this.sentinelChecking = false,
  });

  final String generatedAtUtc;
  final String appVersion;
  final String platform;
  final ThemeMode themeMode;
  final int activeAppCount;
  final int pinnedAppCount;
  final int hiddenAppCount;
  final int databaseCount;
  final int totalDatabaseBytes;
  final int cacheBytes;
  final int backupCount;
  final int? backupDaysSinceLatest;
  final bool backupOverdue;
  final bool backupReminderEnabled;
  final int backupReminderIntervalDays;
  final Status sentinelStatus;
  final int sentinelFindingCount;
  final int sentinelSnoozedCount;
  final bool sentinelDigestEnabled;
  final SentinelDigestCadence sentinelDigestCadence;
  final bool sentinelChecking;
  final bool appLockEnabled;
  final bool syncConfigured;

  Map<String, Object?> toJson() => {
    'schema': diagnosticsBundleSchema,
    'generatedAtUtc': redactReportText(generatedAtUtc),
    'appVersion': redactReportText(appVersion),
    'platform': redactReportText(platform),
    'themeMode': themeMode.name,
    'apps': {'active': activeAppCount, 'pinned': pinnedAppCount, 'hidden': hiddenAppCount},
    'storage': {
      'databaseCount': databaseCount,
      'totalDatabaseBytes': totalDatabaseBytes,
      'cacheBytes': cacheBytes,
    },
    'backups': {
      'count': backupCount,
      'daysSinceLatest': backupDaysSinceLatest,
      'overdue': backupOverdue,
      'reminderEnabled': backupReminderEnabled,
      'reminderIntervalDays': backupReminderIntervalDays,
    },
    'sentinel': {
      'status': sentinelStatus.name,
      'checking': sentinelChecking,
      'activeFindings': sentinelFindingCount,
      'snoozedCount': sentinelSnoozedCount,
      'digestEnabled': sentinelDigestEnabled,
      'digestCadence': sentinelDigestCadence.name,
    },
    'security': {'appLockEnabled': appLockEnabled, 'syncConfigured': syncConfigured},
  };

  /// Pretty-printed UTF-8 JSON bytes for saving via file picker.
  Uint8List encodeJsonBytes() {
    final text = '${const JsonEncoder.withIndent('  ').convert(toJson())}\n';
    return Uint8List.fromList(utf8.encode(text));
  }

  /// Human-readable, privacy-redacted Markdown summary for clipboard sharing.
  String toMarkdown() {
    final backupAge = backupDaysSinceLatest == null
        ? 'none'
        : (backupDaysSinceLatest == 0
              ? 'today'
              : '$backupDaysSinceLatest ${backupDaysSinceLatest == 1 ? 'day' : 'days'} ago');
    final dbLabel = databaseCount == 1 ? 'database' : 'databases';
    final sentinelLabel = sentinelChecking ? '${sentinelStatus.name}, checking…' : sentinelStatus.name;
    final buf = StringBuffer()
      ..writeln('# Brahma Suite Diagnostics Summary')
      ..writeln()
      ..writeln('- **Schema:** `$diagnosticsBundleSchema`')
      ..writeln('- **Generated (UTC):** $generatedAtUtc')
      ..writeln('- **App version:** v$appVersion')
      ..writeln('- **Platform:** $platform')
      ..writeln('- **Theme:** ${themeMode.name}')
      ..writeln('- **Apps:** $activeAppCount active, $pinnedAppCount pinned, $hiddenAppCount hidden')
      ..writeln(
        '- **Storage:** $databaseCount $dbLabel (${formatBytes(totalDatabaseBytes)}), '
        'cache ${formatBytes(cacheBytes)}',
      )
      ..writeln(
        '- **Local backups:** $backupCount ($backupAge; '
        '${backupReminderEnabled ? 'reminder every $backupReminderIntervalDays d' : 'reminder off'}'
        '${backupOverdue ? ', overdue' : ''})',
      )
      ..writeln(
        '- **Sentinel:** $sentinelLabel ($sentinelFindingCount active, '
        '$sentinelSnoozedCount snoozed; '
        'digest ${sentinelDigestEnabled ? sentinelDigestCadence.name : 'off'})',
      )
      ..writeln('- **App lock:** ${appLockEnabled ? 'enabled' : 'off'}')
      ..writeln('- **Sync configured:** ${syncConfigured ? 'yes' : 'no'}')
      ..writeln()
      ..writeln('_Redacted automatically: contains no keys, tokens, emails, file paths, or app data._');
    return redactReportText(buf.toString());
  }
}

/// Safely collects a [DiagnosticsBundle] from Brahma Suite's current providers.
///
/// Any individual provider failure falls back to safe defaults so diagnostics
/// generation never crashes during troubleshooting.
Future<DiagnosticsBundle> collectDiagnosticsBundle(
  ProviderContainer container, {
  DateTime? now,
  String? platformOverride,
}) async {
  Future<T> safeRead<T>(Future<T> Function() fn, T fallback) async {
    try {
      return await fn();
    } on Object {
      return fallback;
    }
  }

  final appPrefs = await safeRead(() => container.read(appPrefsProvider.future), const AppPrefs());
  final themeMode = await safeRead(() => container.read(themeModeProvider.future), ThemeMode.system);
  final digest = await safeRead(
    () => container.read(sentinelDigestProvider.future),
    const SentinelDigestPrefs(),
  );
  final reminderPrefs = await safeRead(
    () => container.read(backupReminderPrefsProvider.future),
    const BackupReminderPrefs(),
  );
  final backupStatus = await safeRead(
    () => container.read(backupStatusProvider.future),
    BackupStatus(
      count: 0,
      latestBackupUtc: null,
      daysSinceLatest: null,
      isOverdue: false,
      intervalDays: reminderPrefs.intervalDays,
      reminderEnabled: reminderPrefs.enabled,
    ),
  );
  final storage = await safeRead(
    () => container.read(storageSummaryProvider.future),
    const StorageSummary(databases: [], cacheBytes: 0, cacheFileCount: 0),
  );
  final lockState = await safeRead(
    () => container.read(appLockProvider.future),
    const AppLockState(enabled: false, locked: false),
  );
  // Ensure snoozes are loaded before reading sentinelProvider.
  await safeRead(() => container.read(snoozesProvider.future), const <String, String>{});

  int activeApps = 0;
  try {
    final allSuite = container.read(suiteProvider).apps;
    activeApps = appPrefs.visibleSuiteApps(allSuite).length;
  } on Object {
    activeApps = 0;
  }

  SentinelReport sentinelReport;
  try {
    sentinelReport = container.read(sentinelProvider);
  } on Object {
    sentinelReport = const SentinelReport([], checking: false, snoozed: 0);
  }

  bool syncConfigured = false;
  try {
    syncConfigured = container.read(syncProvider).phase != SyncPhase.signedOut;
  } on Object {
    syncConfigured = false;
  }

  return DiagnosticsBundle(
    generatedAtUtc: (now ?? DateTime.now()).toUtc().toIso8601String(),
    appVersion: latestReleaseVersion,
    platform: platformOverride ?? Platform.operatingSystem,
    themeMode: themeMode,
    activeAppCount: activeApps,
    pinnedAppCount: appPrefs.pinned.length,
    hiddenAppCount: appPrefs.hidden.length,
    databaseCount: storage.databases.length,
    totalDatabaseBytes: storage.totalDatabaseBytes,
    cacheBytes: storage.cacheBytes,
    backupCount: backupStatus.count,
    backupDaysSinceLatest: backupStatus.daysSinceLatest,
    backupOverdue: backupStatus.isOverdue,
    backupReminderEnabled: backupStatus.reminderEnabled,
    backupReminderIntervalDays: backupStatus.intervalDays,
    sentinelStatus: sentinelReport.status,
    sentinelChecking: sentinelReport.checking,
    sentinelFindingCount: sentinelReport.toFix.length,
    sentinelSnoozedCount: sentinelReport.snoozed,
    sentinelDigestEnabled: digest.enabled,
    sentinelDigestCadence: digest.cadence,
    appLockEnabled: lockState.enabled,
    syncConfigured: syncConfigured,
  );
}
