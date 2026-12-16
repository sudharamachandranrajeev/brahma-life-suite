import 'dart:convert';
import 'dart:typed_data';

import 'package:brahma_core/brahma_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_prefs.dart';
import 'backup_reminder.dart';
import 'theme_prefs.dart';

const suiteProfileSchema = 'brahma-suite-profile/v1';

/// Maximum accepted settings profile file size (512 KB) to prevent memory DoS.
const maxSuiteProfileBytes = 512 * 1024;

/// Portable, non-sensitive Brahma Suite preferences profile (UI layout, theme,
/// Sentinel digest schedule, and backup reminder schedule). Never includes keys,
/// tokens, sync credentials, emails, or app database records.
class SuiteProfile {
  const SuiteProfile({
    required this.appPrefs,
    required this.themeMode,
    required this.digestPrefs,
    required this.backupReminder,
    this.exportedAtUtc,
  });

  final AppPrefs appPrefs;
  final ThemeMode themeMode;
  final SentinelDigestPrefs digestPrefs;
  final BackupReminderPrefs backupReminder;
  final String? exportedAtUtc;

  Map<String, Object?> toJson({DateTime? exportedAt}) => {
    'schema': suiteProfileSchema,
    'exportedAtUtc': (exportedAt ?? DateTime.now()).toUtc().toIso8601String(),
    'themeMode': themeMode.name,
    'apps': appPrefs.toJson(),
    'sentinelDigest': {'enabled': digestPrefs.enabled, 'cadence': digestPrefs.cadence.name},
    'backupReminder': backupReminder.toJson(),
  };

  /// Pretty-printed UTF-8 JSON bytes ready for saving via file picker.
  Uint8List encodeBytes({DateTime? exportedAt}) {
    final text = '${const JsonEncoder.withIndent('  ').convert(toJson(exportedAt: exportedAt))}\n';
    return Uint8List.fromList(utf8.encode(text));
  }

  static SuiteProfile fromJson(Object? raw) {
    if (raw is! Map) throw const FormatException('Not a valid Brahma settings profile');
    if (raw['schema'] != suiteProfileSchema) {
      throw const FormatException('Unsupported Brahma settings profile format');
    }

    final rawTheme = raw['themeMode'];
    final themeMode = switch (rawTheme) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      'system' => ThemeMode.system,
      _ => ThemeMode.system,
    };

    final rawApps = AppPrefs.fromJson(raw['apps']);
    // Sanitize imported IDs (cap length and count to prevent abusive payloads).
    Set<String> cleanSet(Set<String> s) => {
      for (final id in s.take(64))
        if (id.trim().isNotEmpty && id.trim().length <= 64) id.trim(),
    };
    final seenOrder = <String>{};
    final cleanOrder = <String>[];
    for (final rawId in rawApps.order.take(64)) {
      final id = rawId.trim();
      if (id.isNotEmpty && id.length <= 64 && seenOrder.add(id)) {
        cleanOrder.add(id);
      }
    }
    final appPrefs = AppPrefs(
      hidden: cleanSet(rawApps.hidden),
      pinned: cleanSet(rawApps.pinned),
      order: cleanOrder,
      welcomed: rawApps.welcomed,
    );

    final rawDigest = raw['sentinelDigest'];
    final digestBase = SentinelDigestPrefs.fromJson(rawDigest);
    final digestPrefs = SentinelDigestPrefs(enabled: digestBase.enabled, cadence: digestBase.cadence);

    final backupReminder = BackupReminderPrefs.fromJson(raw['backupReminder']);
    final exportedAt = raw['exportedAtUtc'] is String ? raw['exportedAtUtc'] as String : null;

    return SuiteProfile(
      appPrefs: appPrefs,
      themeMode: themeMode,
      digestPrefs: digestPrefs,
      backupReminder: backupReminder,
      exportedAtUtc: exportedAt,
    );
  }

  /// Decodes and validates UTF-8 JSON bytes (enforcing [maxSuiteProfileBytes]).
  static SuiteProfile decodeBytes(List<int> bytes) {
    if (bytes.length > maxSuiteProfileBytes) {
      throw const FormatException('Settings profile exceeds the maximum supported size');
    }
    final decoded = jsonDecode(utf8.decode(bytes));
    return SuiteProfile.fromJson(decoded);
  }
}

/// Captures the current Brahma Suite preferences into a [SuiteProfile].
Future<SuiteProfile> captureSuiteProfile(ProviderContainer container) async {
  final apps = await container.read(appPrefsProvider.future);
  final theme = await container.read(themeModeProvider.future);
  final digest = await container.read(sentinelDigestProvider.future);
  final reminder = await container.read(backupReminderPrefsProvider.future);
  return SuiteProfile(appPrefs: apps, themeMode: theme, digestPrefs: digest, backupReminder: reminder);
}

/// Applies [profile] across Brahma Suite's preference notifiers.
Future<void> applySuiteProfile(ProviderContainer container, SuiteProfile profile) async {
  await container.read(appPrefsProvider.notifier).replaceAll(profile.appPrefs);
  await container.read(themeModeProvider.notifier).set(profile.themeMode);
  await container.read(sentinelDigestProvider.notifier).setEnabled(profile.digestPrefs.enabled);
  await container.read(sentinelDigestProvider.notifier).setCadence(profile.digestPrefs.cadence);
  await container.read(backupReminderPrefsProvider.notifier).setEnabled(profile.backupReminder.enabled);
  await container
      .read(backupReminderPrefsProvider.notifier)
      .setIntervalDays(profile.backupReminder.intervalDays);
}
