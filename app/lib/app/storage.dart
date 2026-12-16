import 'dart:io';

import 'package:brahma_core/brahma_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'backup.dart';
import 'providers.dart';

/// Disk usage for one encrypted Brahma database (including WAL/SHM sidecars).
class AppStorageEntry {
  const AppStorageEntry({required this.id, required this.name, required this.bytes});
  final String id;
  final String name;
  final int bytes;
}

/// Snapshot of Brahma's local storage usage on this device.
class StorageSummary {
  const StorageSummary({
    required this.databases,
    required this.cacheBytes,
    required this.cacheFileCount,
    this.backupBytes = 0,
    this.backupFileCount = 0,
    this.managedAppsBytes = 0,
    this.managedAppsCount = 0,
    this.managedTempBytes = 0,
    this.managedTempFileCount = 0,
  });

  final List<AppStorageEntry> databases;
  final int cacheBytes;
  final int cacheFileCount;
  final int backupBytes;
  final int backupFileCount;
  final int managedAppsBytes;
  final int managedAppsCount;
  final int managedTempBytes;
  final int managedTempFileCount;

  int get totalDatabaseBytes => databases.fold(0, (sum, e) => sum + e.bytes);
  int get totalBytes => totalDatabaseBytes + backupBytes + managedAppsBytes + managedTempBytes + cacheBytes;
}

/// Formats [bytes] in plain, human-readable units.
String formatBytes(int bytes) {
  if (bytes <= 0) return '0 B';
  const units = ['B', 'KB', 'MB', 'GB'];
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  return unit == 0 ? '${value.round()} B' : '${value.toStringAsFixed(1)} ${units[unit]}';
}

const _protectedExtensions = [
  '.sqlite',
  '.sqlite-wal',
  '.sqlite-shm',
  '.sqlite-journal',
  '.db',
  '.db-wal',
  '.db-shm',
  '.db-journal',
  '.key',
  '.keybackup',
  '.keybackup.part',
  backupExtension,
  '$backupExtension.part',
];

bool _isProtectedFile(String path) {
  final lower = path.toLowerCase();
  return _protectedExtensions.any(lower.endsWith);
}

Future<bool> _dirsOverlap(Directory a, Directory b) async {
  try {
    final ca = (await a.resolveSymbolicLinks()).toLowerCase();
    final cb = (await b.resolveSymbolicLinks()).toLowerCase();
    final sep = Platform.pathSeparator;
    final aPrefix = ca.endsWith(sep) ? ca : '$ca$sep';
    final bPrefix = cb.endsWith(sep) ? cb : '$cb$sep';
    return ca == cb || ca.startsWith(bPrefix) || cb.startsWith(aPrefix);
  } on FileSystemException {
    // If either path cannot be resolved safely, refuse cleanup.
    return true;
  }
}

/// Measures encrypted databases in [dataDir] and disposable cache files in [cacheDir].
/// Never follows symlinks.
Future<StorageSummary> inspectStorage({
  required Directory dataDir,
  required Directory cacheDir,
  required Map<String, String> appNames,
}) async {
  final dbSizes = <String, int>{};
  if (await dataDir.exists() && !await FileSystemEntity.isLink(dataDir.path)) {
    try {
      await for (final entity in dataDir.list(followLinks: false)) {
        if (entity is! File) continue;
        final base = entity.uri.pathSegments.last;
        String? id;
        if (base.endsWith('.sqlite')) {
          id = base.substring(0, base.length - '.sqlite'.length);
        } else if (base.endsWith('.sqlite-wal')) {
          id = base.substring(0, base.length - '.sqlite-wal'.length);
        } else if (base.endsWith('.sqlite-shm')) {
          id = base.substring(0, base.length - '.sqlite-shm'.length);
        }
        if (id == null || id.isEmpty) continue;
        try {
          dbSizes[id] = (dbSizes[id] ?? 0) + await entity.length();
        } on FileSystemException {
          // Ignore transient file access races.
        }
      }
    } on FileSystemException {
      // Ignore unreadable directory.
    }
  }

  final databases = [
    for (final e in dbSizes.entries)
      AppStorageEntry(id: e.key, name: appNames[e.key] ?? e.key, bytes: e.value),
  ]..sort((a, b) => b.bytes.compareTo(a.bytes));

  var cacheBytes = 0;
  var cacheFileCount = 0;
  if (await cacheDir.exists() &&
      !await FileSystemEntity.isLink(cacheDir.path) &&
      (!await dataDir.exists() || !await _dirsOverlap(cacheDir, dataDir))) {
    try {
      await for (final entity in cacheDir.list(recursive: true, followLinks: false)) {
        if (entity is! File || _isProtectedFile(entity.path)) continue;
        if (await FileSystemEntity.isLink(entity.path)) continue;
        try {
          cacheBytes += await entity.length();
          cacheFileCount++;
        } on FileSystemException {
          // Ignore unreadable/locked files.
        }
      }
    } on FileSystemException {
      // Ignore unreadable directory.
    }
  }

  var backupBytes = 0;
  var backupFileCount = 0;
  for (final backup in await listLocalBackups(dataDir)) {
    if (await FileSystemEntity.isLink(backup.path)) continue;
    try {
      backupBytes += await backup.length();
      backupFileCount++;
    } on FileSystemException {
      // Ignore transient file access races.
    }
  }

  var managedAppsBytes = 0;
  var managedAppsCount = 0;
  var managedTempBytes = 0;
  var managedTempFileCount = 0;
  final managedRoot = Directory('${dataDir.path}${Platform.pathSeparator}managed_apps');
  if (await managedRoot.exists() && !await FileSystemEntity.isLink(managedRoot.path)) {
    try {
      await for (final entry in managedRoot.list(followLinks: false)) {
        if (entry is! Directory || await FileSystemEntity.isLink(entry.path)) continue;
        final name = pathBasename(entry.path);
        final isTempDir =
            name == '.downloads' ||
            name == '.installers' ||
            name.startsWith('.staging-') ||
            name.startsWith('.backup-');
        var dirBytes = 0;
        var dirFiles = 0;
        try {
          await for (final child in entry.list(recursive: true, followLinks: false)) {
            if (child is! File || await FileSystemEntity.isLink(child.path)) continue;
            try {
              dirBytes += await child.length();
              dirFiles++;
            } on FileSystemException {
              // Skip unreadable/locked files.
            }
          }
        } on FileSystemException {
          // Skip unreadable subdirectories.
        }
        if (isTempDir) {
          managedTempBytes += dirBytes;
          managedTempFileCount += dirFiles;
        } else if (!name.startsWith('.')) {
          managedAppsCount++;
          managedAppsBytes += dirBytes;
        }
      }
    } on FileSystemException {
      // Ignore unreadable managed_apps root.
    }
  }

  return StorageSummary(
    databases: databases,
    cacheBytes: cacheBytes,
    cacheFileCount: cacheFileCount,
    backupBytes: backupBytes,
    backupFileCount: backupFileCount,
    managedAppsBytes: managedAppsBytes,
    managedAppsCount: managedAppsCount,
    managedTempBytes: managedTempBytes,
    managedTempFileCount: managedTempFileCount,
  );
}

/// Safely removes temporary installer/download/staging folders inside `<dataDir>/managed_apps/`
/// (`.downloads`, `.installers`, `.staging-*`, `.backup-*`) without touching installed companion apps
/// or `registry.json`. Never follows symlinks.
Future<({int filesDeleted, int bytesFreed})> clearManagedAppTempFiles(Directory dataDir) async {
  if (!await dataDir.exists() || await FileSystemEntity.isLink(dataDir.path)) {
    return (filesDeleted: 0, bytesFreed: 0);
  }
  final managedRoot = Directory('${dataDir.path}${Platform.pathSeparator}managed_apps');
  if (!await managedRoot.exists() || await FileSystemEntity.isLink(managedRoot.path)) {
    return (filesDeleted: 0, bytesFreed: 0);
  }
  final canonicalRoot = (await managedRoot.resolveSymbolicLinks()).toLowerCase();
  var filesDeleted = 0;
  var bytesFreed = 0;
  try {
    await for (final entry in managedRoot.list(followLinks: false)) {
      if (entry is! Directory || await FileSystemEntity.isLink(entry.path)) continue;
      final name = pathBasename(entry.path);
      final isTempDir =
          name == '.downloads' ||
          name == '.installers' ||
          name.startsWith('.staging-') ||
          name.startsWith('.backup-');
      if (!isTempDir) continue;
      final canonicalParent = (await entry.parent.resolveSymbolicLinks()).toLowerCase();
      if (canonicalParent != canonicalRoot) continue;
      try {
        await for (final child in entry.list(recursive: true, followLinks: false)) {
          if (child is! File || await FileSystemEntity.isLink(child.path)) continue;
          try {
            bytesFreed += await child.length();
            filesDeleted++;
          } on FileSystemException {
            // Skip locked files.
          }
        }
        await entry.delete(recursive: true);
      } on FileSystemException {
        // Skip locked temp folders.
      }
    }
  } on FileSystemException {
    // Ignore unreadable managed_apps root.
  }
  return (filesDeleted: filesDeleted, bytesFreed: bytesFreed);
}

/// Deletes disposable temporary files inside [cacheDir], never following
/// symlinks, never touching protected database/key files, and refusing to run
/// if canonical [cacheDir] overlaps [dataDir].
Future<({int filesDeleted, int bytesFreed})> clearCacheDirectory(
  Directory cacheDir, {
  required Directory dataDir,
}) async {
  if (!await cacheDir.exists() || await FileSystemEntity.isLink(cacheDir.path)) {
    return (filesDeleted: 0, bytesFreed: 0);
  }
  if (await dataDir.exists() && await _dirsOverlap(cacheDir, dataDir)) {
    return (filesDeleted: 0, bytesFreed: 0);
  }
  var filesDeleted = 0;
  var bytesFreed = 0;
  final dirs = <Directory>[];
  try {
    await for (final entity in cacheDir.list(recursive: true, followLinks: false)) {
      if (entity is File) {
        if (_isProtectedFile(entity.path) || await FileSystemEntity.isLink(entity.path)) continue;
        try {
          final size = await entity.length();
          await entity.delete();
          filesDeleted++;
          bytesFreed += size;
        } on FileSystemException {
          // Skip files currently locked by the OS.
        }
      } else if (entity is Directory && !await FileSystemEntity.isLink(entity.path)) {
        dirs.add(entity);
      }
    }
  } on FileSystemException {
    // Stop cleanly if a subdirectory disappears or denies access.
  }
  // Remove empty subdirectories deepest-first.
  dirs.sort((a, b) => b.path.length.compareTo(a.path.length));
  for (final d in dirs) {
    if (await FileSystemEntity.isLink(d.path)) continue;
    try {
      if (await d.list(followLinks: false).isEmpty) {
        await d.delete();
      }
    } on FileSystemException {
      // Ignore non-empty or locked dirs.
    }
  }
  return (filesDeleted: filesDeleted, bytesFreed: bytesFreed);
}

/// Clears cached CISA KEV, OSV, and linked-app release metadata so fresh copies
/// are fetched on the next check.
Future<void> clearCachedFeeds(SyncedDatabase db) async {
  for (final key in const ['sentinel.threats.list', 'sentinel.osv.cache', 'suite.linked.releases']) {
    await db.setLocalSetting(key, 'null');
  }
}

final storageSummaryProvider = FutureProvider<StorageSummary>((ref) async {
  final apps = ref.watch(suiteProvider).apps;
  final names = <String, String>{
    'brahma': 'Brahma (suite settings)',
    for (final a in apps) a.identity.id: a.identity.name,
  };
  final dataDir = await appDataDirectory();
  final cacheDir = await appCacheDirectory();
  return inspectStorage(dataDir: dataDir, cacheDir: cacheDir, appNames: names);
});
