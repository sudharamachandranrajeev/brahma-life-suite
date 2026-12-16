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

const _maxAppIds = 64;
const _maxRawItemsToInspect = 256;
const _maxIdLength = 64;
final _controlChars = RegExp(r'[\x00-\x1F\x7F]');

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

  static List<String> _parseIdList(Object? raw) {
    if (raw is! List) return const [];
    final seen = <String>{};
    final out = <String>[];
    var inspected = 0;
    for (final item in raw) {
      if (inspected++ >= _maxRawItemsToInspect || out.length >= _maxAppIds) break;
      if (item is! String) continue;
      final id = item.trim();
      if (id.isEmpty || id.length > _maxIdLength || _controlChars.hasMatch(id)) continue;
      if (seen.add(id)) out.add(id);
    }
    return out;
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

    final rawApps = raw['apps'];
    final appPrefs = rawApps is Map
        ? AppPrefs(
            hidden: _parseIdList(rawApps['hidden']).toSet(),
            pinned: _parseIdList(rawApps['pinned']).toSet(),
            order: _parseIdList(rawApps['order']),
            welcomed: rawApps['welcomed'] == true,
          )
        : const AppPrefs();

    final digestBase = SentinelDigestPrefs.fromJson(raw['sentinelDigest']);
    // Never import lastReviewed from another device or file.
    final digestPrefs = SentinelDigestPrefs(enabled: digestBase.enabled, cadence: digestBase.cadence);

    final backupReminder = BackupReminderPrefs.fromJson(raw['backupReminder']);

    String? exportedAt;
    final rawExportedAt = raw['exportedAtUtc'];
    if (rawExportedAt is String && rawExportedAt.length <= 64 && DateTime.tryParse(rawExportedAt) != null) {
      exportedAt = rawExportedAt;
    }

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
///
/// Snapshots current values first (ensuring all providers have finished initial
/// `build()`) and rolls back any already-applied preferences if a later write fails.
Future<void> applySuiteProfile(ProviderContainer container, SuiteProfile profile) async {
  final previous = await captureSuiteProfile(container);
  var appliedApps = false;
  var appliedTheme = false;
  var appliedDigest = false;
  try {
    await container.read(appPrefsProvider.notifier).replaceAll(profile.appPrefs);
    appliedApps = true;

    await container.read(themeModeProvider.notifier).set(profile.themeMode);
    appliedTheme = true;

    await container
        .read(sentinelDigestProvider.notifier)
        .setPrefs(enabled: profile.digestPrefs.enabled, cadence: profile.digestPrefs.cadence);
    appliedDigest = true;

    await container.read(backupReminderPrefsProvider.notifier).replaceAll(profile.backupReminder);
  } on Object {
    if (appliedDigest) {
      try {
        await container
            .read(sentinelDigestProvider.notifier)
            .setPrefs(enabled: previous.digestPrefs.enabled, cadence: previous.digestPrefs.cadence);
      } on Object {
        // Best-effort rollback.
      }
    }
    if (appliedTheme) {
      try {
        await container.read(themeModeProvider.notifier).set(previous.themeMode);
      } on Object {
        // Best-effort rollback.
      }
    }
    if (appliedApps) {
      try {
        await container.read(appPrefsProvider.notifier).replaceAll(previous.appPrefs);
      } on Object {
        // Best-effort rollback.
      }
    }
    rethrow;
  }
}
