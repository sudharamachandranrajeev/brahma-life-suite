import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:brahma_core/brahma_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const backupSchema = 'brahma-backup/v1';
const backupExtension = '.brahma-backup';

/// Maximum accepted `.brahma-backup` archive size (256 MB) to prevent memory exhaustion.
const maxBackupFileBytes = 256 * 1024 * 1024;

// Exclude transient `.sqlite-shm` WAL index files; SQLite recreates them on open.
const _allowedBackupExtensions = ['.sqlite', '.sqlite-wal', '.keybackup'];
const _staleSidecarSuffixes = ['-wal', '-shm', '-journal'];
final _safeFileNameRe = RegExp(r'^[A-Za-z0-9._-]+$');
final _windowsReservedStemRe = RegExp(r'^(?:CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])$', caseSensitive: false);

/// Summary of an encrypted local Brahma backup archive.
class BackupManifest {
  const BackupManifest({
    required this.createdAtUtc,
    required this.fileNames,
    required this.totalBytes,
    this.includesDatabaseKey = false,
  });

  final String createdAtUtc;
  final List<String> fileNames;
  final int totalBytes;

  /// True when the encrypted payload also seals `brahma.db.key` for cross-device restore.
  final bool includesDatabaseKey;
}

/// Result of creating an encrypted local backup archive.
class BackupCreated {
  const BackupCreated({required this.file, required this.manifest});
  final File file;
  final BackupManifest manifest;
}

/// Result of restoring an encrypted local backup archive.
class BackupRestored {
  const BackupRestored({
    required this.restoredFiles,
    required this.snapshotDir,
    required this.manifest,
    this.databaseKeyRestored = false,
  });

  final int restoredFiles;
  final Directory? snapshotDir;
  final BackupManifest manifest;
  final bool databaseKeyRestored;
}

/// Returns the non-empty basename of [path] even if it has trailing separators.
String pathBasename(String path) {
  final trimmed = path.replaceAll(RegExp(r'[\\/]+$'), '');
  final idx = trimmed.lastIndexOf(RegExp(r'[\\/]'));
  return idx == -1 ? trimmed : trimmed.substring(idx + 1);
}

/// Validates that [name] is a safe, allowlisted Brahma database/keybackup filename.
bool isAllowedBackupFileName(String name) {
  if (name.isEmpty || name == '.' || name == '..' || name.contains('..')) return false;
  if (!_safeFileNameRe.hasMatch(name)) return false;
  final dot = name.indexOf('.');
  if (dot <= 0) return false;
  final stem = name.substring(0, dot);
  if (_windowsReservedStemRe.hasMatch(stem)) return false;
  final lower = name.toLowerCase();
  return _allowedBackupExtensions.any(lower.endsWith);
}

String _timestampTag(DateTime utc) {
  String p(int n, [int w = 2]) => n.toString().padLeft(w, '0');
  return '${utc.year}-${p(utc.month)}-${p(utc.day)}-${p(utc.hour)}${p(utc.minute)}${p(utc.second)}-${p(utc.millisecond, 3)}';
}

Future<Directory> _ensureSafeSubdir(Directory parent, String name) async {
  final dir = Directory('${parent.path}${Platform.pathSeparator}$name');
  if (await FileSystemEntity.isLink(dir.path)) {
    throw FileSystemException('Refusing to use symlinked directory', dir.path);
  }
  await dir.create(recursive: true);
  return dir;
}

Future<Directory> _createUniqueSubdir(Directory parent, String baseName) async {
  var candidate = baseName;
  var attempt = 1;
  while (true) {
    final dir = Directory('${parent.path}${Platform.pathSeparator}$candidate');
    if (await FileSystemEntity.isLink(dir.path)) {
      throw FileSystemException('Refusing to use symlinked directory', dir.path);
    }
    if (!await dir.exists()) {
      await dir.create(recursive: true);
      return dir;
    }
    attempt++;
    candidate = '$baseName-$attempt';
  }
}

Future<File> _uniqueOutputFile(Directory dir, String baseStem, String ext) async {
  var candidate = '$baseStem$ext';
  var attempt = 1;
  while (true) {
    final file = File('${dir.path}${Platform.pathSeparator}$candidate');
    if (!await file.exists() && !await FileSystemEntity.isLink(file.path)) return file;
    attempt++;
    candidate = '$baseStem-$attempt$ext';
  }
}

Future<void> _atomicWriteBytes(File target, List<int> bytes) async {
  if (await FileSystemEntity.isLink(target.path)) {
    throw FileSystemException('Refusing to overwrite symlink', target.path);
  }
  final tmp = File('${target.path}.part');
  if (await FileSystemEntity.isLink(tmp.path)) {
    throw FileSystemException('Refusing to overwrite symlink temp file', tmp.path);
  }
  try {
    await tmp.writeAsBytes(bytes, flush: true);
    await tmp.rename(target.path);
  } catch (_) {
    try {
      if (await tmp.exists()) await tmp.delete();
    } on FileSystemException {
      // Best-effort cleanup of temp file.
    }
    rethrow;
  }
}

String _normPath(String path) => Platform.isWindows ? path.toLowerCase() : path;

/// Lists existing `.brahma-backup` files inside `<dataDir>/backups`, newest first
/// (sorted by modification time descending, breaking ties by case-insensitive basename).
Future<List<File>> listLocalBackups(Directory dataDir) async {
  if (await FileSystemEntity.isLink(dataDir.path)) return const [];
  final dir = Directory('${dataDir.path}${Platform.pathSeparator}backups');
  if (!await dir.exists() || await FileSystemEntity.isLink(dir.path)) return const [];
  final entries = <({File file, DateTime modified, String nameLower})>[];
  try {
    await for (final entity in dir.list(followLinks: false)) {
      if (entity is! File) continue;
      final base = pathBasename(entity.path);
      final lower = base.toLowerCase();
      if (!lower.endsWith(backupExtension)) continue;
      try {
        final stat = await entity.stat();
        if (stat.type != FileSystemEntityType.file) continue;
        entries.add((file: entity, modified: stat.modified, nameLower: lower));
      } on FileSystemException {
        // Skip concurrently deleted or unreadable files.
      }
    }
  } on FileSystemException {
    return const [];
  }
  entries.sort((a, b) {
    final byTime = b.modified.compareTo(a.modified);
    if (byTime != 0) return byTime;
    return b.nameLower.compareTo(a.nameLower);
  });
  return [for (final e in entries) e.file];
}

/// Number of encrypted local `.brahma-backup` files currently saved on this device.
final localBackupCountProvider = FutureProvider<int>((ref) async {
  try {
    final dir = await appDataDirectory();
    return (await listLocalBackups(dir)).length;
  } on Object {
    return 0;
  }
});

/// Creates a passphrase-encrypted `.brahma-backup` archive of all Brahma `.sqlite`
/// databases and `.keybackup` files in [dataDir] using Argon2id + XChaCha20-Poly1305.
/// Pass [beforeSnapshot] to checkpoint open SQLite WAL journals first.
Future<BackupCreated> createEncryptedBackup({
  required Directory dataDir,
  required String passphrase,
  String? databaseKey,
  Directory? outputDir,
  Future<void> Function()? beforeSnapshot,
  DateTime? now,
}) async {
  if (passphrase.length < minPasswordLength) {
    throw CryptoException('Use a passphrase of at least $minPasswordLength characters');
  }
  if (databaseKey != null && !KeyVault.validDatabaseKeyRe.hasMatch(databaseKey)) {
    throw CryptoException('Database key format is not valid');
  }
  if (await FileSystemEntity.isLink(dataDir.path)) {
    throw FileSystemException('Refusing to read symlinked data directory', dataDir.path);
  }
  if (!await dataDir.exists()) {
    throw const FileSystemException('Brahma data folder does not exist yet');
  }

  if (beforeSnapshot != null) {
    await beforeSnapshot();
  }

  final entries = <Map<String, Object>>[];
  final names = <String>[];
  var totalBytes = 0;

  await for (final entity in dataDir.list(followLinks: false)) {
    if (entity is! File) continue;
    final name = pathBasename(entity.path);
    if (!isAllowedBackupFileName(name)) continue;
    final bytes = await entity.readAsBytes();
    entries.add({'name': name, 'bytes': base64Encode(bytes), 'size': bytes.length});
    names.add(name);
    totalBytes += bytes.length;
  }

  if (entries.isEmpty) {
    throw const FileSystemException('No Brahma database files found to back up yet');
  }
  names.sort();

  final utc = (now ?? DateTime.now()).toUtc();
  final createdAtUtc = utc.toIso8601String();
  final salt = VaultCrypto.randomBytes(32);
  final saltB64 = base64Encode(salt);
  final key = await VaultCrypto.deriveBackupKey(passphrase, salt);
  final payload = {
    'schema': backupSchema,
    'createdAtUtc': createdAtUtc,
    'files': entries,
    if (databaseKey != null) 'databaseKey': databaseKey.toLowerCase(),
  };
  final ciphertext = await VaultCrypto.seal(payload, key, '$backupSchema|$saltB64');

  final envelope = jsonEncode({
    'schema': backupSchema,
    'createdAtUtc': createdAtUtc,
    'salt': saltB64,
    'ciphertext': ciphertext,
  });

  final destDir = outputDir ?? await _ensureSafeSubdir(dataDir, 'backups');
  if (await FileSystemEntity.isLink(destDir.path)) {
    throw FileSystemException('Refusing to write into symlinked backup directory', destDir.path);
  }
  await destDir.create(recursive: true);

  final outFile = await _uniqueOutputFile(destDir, 'Brahma-backup-${_timestampTag(utc)}', backupExtension);
  await _atomicWriteBytes(outFile, utf8.encode('$envelope\n'));

  return BackupCreated(
    file: outFile,
    manifest: BackupManifest(
      createdAtUtc: createdAtUtc,
      fileNames: names,
      totalBytes: totalBytes,
      includesDatabaseKey: databaseKey != null,
    ),
  );
}

class _DecodedBackup {
  _DecodedBackup(this.manifest, this.files, this.databaseKey);
  final BackupManifest manifest;
  final Map<String, List<int>> files;
  final String? databaseKey;
}

Future<_DecodedBackup> _decryptAndValidate(File backupFile, String passphrase) async {
  if (await FileSystemEntity.isLink(backupFile.path)) {
    throw FileSystemException('Refusing to read symlinked backup file', backupFile.path);
  }
  final stat = await backupFile.stat();
  if (stat.type == FileSystemEntityType.notFound) {
    throw FileSystemException('Backup file not found', backupFile.path);
  }
  if (stat.type != FileSystemEntityType.file) {
    throw CryptoException('Not a regular backup file');
  }
  if (stat.size > maxBackupFileBytes) {
    throw CryptoException('Backup file exceeds the maximum supported size');
  }

  Map<String, Object?> envelope;
  try {
    final text = utf8.decode(await backupFile.readAsBytes());
    final decoded = jsonDecode(text);
    if (decoded is! Map<String, Object?>) {
      throw CryptoException('Not a valid Brahma backup file');
    }
    envelope = decoded;
  } on FormatException {
    throw CryptoException('Not a valid Brahma backup file');
  }

  if (envelope['schema'] != backupSchema) {
    throw CryptoException('Unsupported backup format');
  }
  final saltB64 = envelope['salt'];
  final ciphertext = envelope['ciphertext'];
  if (saltB64 is! String || ciphertext is! String) {
    throw CryptoException('Backup file is missing required fields');
  }

  List<int> salt;
  try {
    salt = base64Decode(saltB64);
  } on FormatException {
    throw CryptoException('Backup file salt is damaged');
  }

  final key = await VaultCrypto.deriveBackupKey(passphrase, salt);
  Object? payloadObj;
  try {
    payloadObj = await VaultCrypto.open(ciphertext, key, '$backupSchema|$saltB64');
  } on CryptoException {
    throw CryptoException('Wrong backup passphrase or damaged backup file');
  }

  if (payloadObj is! Map<String, Object?> || payloadObj['schema'] != backupSchema) {
    throw CryptoException('Backup contents are damaged');
  }
  final rawFiles = payloadObj['files'];
  final createdAtUtc = payloadObj['createdAtUtc'];
  if (rawFiles is! List || createdAtUtc is! String) {
    throw CryptoException('Backup contents are missing file records');
  }

  final files = <String, List<int>>{};
  var totalBytes = 0;
  for (final item in rawFiles) {
    if (item is! Map<String, Object?>) {
      throw CryptoException('Backup contains an invalid file record');
    }
    final name = item['name'];
    final bytesB64 = item['bytes'];
    if (name is! String || bytesB64 is! String || !isAllowedBackupFileName(name)) {
      throw CryptoException('Backup contains an unsafe or invalid file name');
    }
    if (files.containsKey(name)) {
      throw CryptoException('Backup contains duplicate file entries');
    }
    List<int> decodedBytes;
    try {
      decodedBytes = base64Decode(bytesB64);
    } on FormatException {
      throw CryptoException('Backup file data is damaged');
    }
    files[name] = decodedBytes;
    totalBytes += decodedBytes.length;
  }

  if (files.isEmpty) {
    throw CryptoException('Backup archive contains no files');
  }

  final rawDbKey = payloadObj['databaseKey'];
  String? databaseKey;
  if (rawDbKey != null) {
    if (rawDbKey is! String || !KeyVault.validDatabaseKeyRe.hasMatch(rawDbKey)) {
      throw CryptoException('Backup database key is damaged');
    }
    databaseKey = rawDbKey.toLowerCase();
  }

  final names = files.keys.toList()..sort();
  return _DecodedBackup(
    BackupManifest(
      createdAtUtc: createdAtUtc,
      fileNames: names,
      totalBytes: totalBytes,
      includesDatabaseKey: databaseKey != null,
    ),
    files,
    databaseKey,
  );
}

/// Verifies a `.brahma-backup` file's passphrase, integrity tag, and file list
/// without modifying anything on disk.
Future<BackupManifest> verifyEncryptedBackup({required File backupFile, required String passphrase}) async =>
    (await _decryptAndValidate(backupFile, passphrase)).manifest;

/// Restores a verified `.brahma-backup` archive into [dataDir].
///
/// Always decrypts and validates the archive in memory BEFORE calling [beforeWrite]
/// (which should close open SQLite handles) or modifying disk. Snapshots existing
/// Brahma files into `<dataDir>/backups/pre-restore-<timestamp>/`, removes stale
/// `-wal`/`-shm`/`-journal` sidecars for restored `.sqlite` files, and rolls back
/// from the snapshot if any write fails.
Future<BackupRestored> restoreEncryptedBackup({
  required File backupFile,
  required Directory dataDir,
  required String passphrase,
  KeyVault? keyVault,
  Future<void> Function()? beforeWrite,
  DateTime? now,
}) async {
  // Always decrypt and validate the full archive BEFORE touching open DBs or disk.
  final decoded = await _decryptAndValidate(backupFile, passphrase);

  if (await FileSystemEntity.isLink(dataDir.path)) {
    throw FileSystemException('Refusing to restore into symlinked data directory', dataDir.path);
  }
  await dataDir.create(recursive: true);

  if (beforeWrite != null) {
    await beforeWrite();
  }

  // Snapshot existing files (including sidecars) so nothing is ever lost on restore.
  final existingFiles = <File>[];
  await for (final entity in dataDir.list(followLinks: false)) {
    if (entity is! File) continue;
    final name = pathBasename(entity.path);
    final lower = name.toLowerCase();
    final isSidecar = lower.endsWith('.sqlite-shm') || lower.endsWith('.sqlite-journal');
    if (isAllowedBackupFileName(name) || isSidecar) existingFiles.add(entity);
  }

  Directory? snapshotDir;
  if (existingFiles.isNotEmpty) {
    final backupsDir = await _ensureSafeSubdir(dataDir, 'backups');
    final utc = (now ?? DateTime.now()).toUtc();
    snapshotDir = await _createUniqueSubdir(backupsDir, 'pre-restore-${_timestampTag(utc)}');
    for (final existing in existingFiles) {
      final name = pathBasename(existing.path);
      final copyTarget = File('${snapshotDir.path}${Platform.pathSeparator}$name');
      await _atomicWriteBytes(copyTarget, await existing.readAsBytes());
    }
  }

  final existingNames = {for (final f in existingFiles) pathBasename(f.path)};

  var databaseKeyRestored = false;
  try {
    // If we are swapping `brahma.db.key` to a different key from a portable backup,
    // remove any pre-existing DB/keybackup files in dataDir that are NOT in the backup
    // archive (they are safely preserved in snapshotDir). Otherwise those extra DBs
    // remain encrypted with the old device key and lock out Brahma on restart.
    final willSwapKey =
        decoded.databaseKey != null &&
        keyVault != null &&
        (await keyVault.readDatabaseKey()) != decoded.databaseKey;
    if (willSwapKey) {
      for (final existing in existingFiles) {
        final name = pathBasename(existing.path);
        if (decoded.files.containsKey(name)) continue;
        if (await FileSystemEntity.isLink(existing.path)) {
          throw FileSystemException('Refusing to delete symlinked database file', existing.path);
        }
        if (await existing.exists()) await existing.delete();
      }
    }

    // Remove stale WAL/SHM/journal sidecars for every restored `.sqlite` file so SQLite
    // never replays old WAL frames onto a restored database.
    for (final name in decoded.files.keys) {
      if (!name.toLowerCase().endsWith('.sqlite')) continue;
      for (final suffix in _staleSidecarSuffixes) {
        final sidecarName = '$name$suffix';
        if (decoded.files.containsKey(sidecarName)) continue;
        final sidecar = File('${dataDir.path}${Platform.pathSeparator}$sidecarName');
        if (await FileSystemEntity.isLink(sidecar.path)) {
          throw FileSystemException('Refusing to delete symlinked sidecar', sidecar.path);
        }
        if (await sidecar.exists()) await sidecar.delete();
      }
    }

    for (final entry in decoded.files.entries) {
      final target = File('${dataDir.path}${Platform.pathSeparator}${entry.key}');
      await _atomicWriteBytes(target, entry.value);
    }

    // Only update the OS keychain AFTER all restored database files are safely on disk.
    // If keychain write fails, the catch block rolls back the database files from snapshotDir.
    if (decoded.databaseKey != null && keyVault != null) {
      await keyVault.replaceDatabaseKey(decoded.databaseKey!);
      databaseKeyRestored = true;
    }
  } catch (_) {
    // Delete any newly written files that did not exist before restore so rollback is clean.
    for (final name in decoded.files.keys) {
      if (existingNames.contains(name)) continue;
      final written = File('${dataDir.path}${Platform.pathSeparator}$name');
      try {
        if (!await FileSystemEntity.isLink(written.path) && await written.exists()) {
          await written.delete();
        }
      } on FileSystemException {
        // Best-effort cleanup; preserve original error.
      }
    }
    // Best-effort rollback from snapshot if any write/rename/keychain update failed mid-restore.
    if (snapshotDir != null && await snapshotDir.exists()) {
      await for (final entity in snapshotDir.list(followLinks: false)) {
        if (entity is! File) continue;
        final name = pathBasename(entity.path);
        final target = File('${dataDir.path}${Platform.pathSeparator}$name');
        try {
          await _atomicWriteBytes(target, await entity.readAsBytes());
        } on FileSystemException {
          // Preserve original error if rollback cannot write a locked file.
        }
      }
    }
    rethrow;
  }

  return BackupRestored(
    restoredFiles: decoded.files.length,
    snapshotDir: snapshotDir,
    manifest: decoded.manifest,
    databaseKeyRestored: databaseKeyRestored,
  );
}

/// Validates the outer JSON envelope bytes of a `.brahma-backup` archive without requiring the passphrase.
void _validateEnvelopeBytes(List<int> bytes) {
  if (bytes.length > maxBackupFileBytes) {
    throw CryptoException('Backup file exceeds the maximum supported size');
  }
  try {
    final decoded = jsonDecode(utf8.decode(bytes));
    if (decoded is! Map<String, Object?> ||
        decoded['schema'] != backupSchema ||
        decoded['salt'] is! String ||
        decoded['ciphertext'] is! String) {
      throw CryptoException('Not a valid Brahma backup file');
    }
    final saltBytes = base64Decode(decoded['salt']! as String);
    final cipherBytes = base64Decode(decoded['ciphertext']! as String);
    // 32-byte salt; XChaCha20-Poly1305 ciphertext has at least 24B nonce + 16B Poly1305 tag.
    if (saltBytes.length != 32 || cipherBytes.length < 40) {
      throw CryptoException('Not a valid Brahma backup file');
    }
  } on FormatException {
    throw CryptoException('Not a valid Brahma backup file');
  }
}

/// Validates and reads a `.brahma-backup` file (rejecting symlinks, special files,
/// oversized archives, and malformed envelopes) without duplicating the byte buffer.
Future<Uint8List> readValidatedBackupBytes(File source) async {
  if (await FileSystemEntity.isLink(source.path)) {
    throw FileSystemException('Refusing to read symlinked backup file', source.path);
  }
  final stat = await source.stat();
  if (stat.type == FileSystemEntityType.notFound) {
    throw FileSystemException('Backup file not found', source.path);
  }
  if (stat.type != FileSystemEntityType.file) {
    throw CryptoException('Not a regular backup file');
  }
  if (stat.size > maxBackupFileBytes) {
    throw CryptoException('Backup file exceeds the maximum supported size');
  }
  final bytes = await source.readAsBytes();
  _validateEnvelopeBytes(bytes);
  return bytes;
}

/// Sanitizes an imported backup filename stem so traversal or reserved names are impossible.
String sanitizeBackupStem(String fileName) {
  var stem = fileName;
  if (stem.toLowerCase().endsWith(backupExtension)) {
    stem = stem.substring(0, stem.length - backupExtension.length);
  }
  stem = stem.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
  stem = stem.replaceAll(RegExp(r'^\.+|\.+$'), '');
  stem = stem.replaceAll(RegExp(r'\.{2,}'), '_');
  if (stem.length > 80) {
    stem = stem.substring(0, 80).replaceAll(RegExp(r'\.+$'), '');
  }
  final dot = stem.indexOf('.');
  final firstSegment = dot == -1 ? stem : stem.substring(0, dot);
  if (stem.isEmpty || _windowsReservedStemRe.hasMatch(firstSegment)) {
    stem = 'Brahma-imported';
  }
  return stem;
}

/// Imports validated `.brahma-backup` bytes (from a file picker or SAF stream) into `<dataDir>/backups/`.
Future<File> importBackupBytes({
  required String fileName,
  required List<int> bytes,
  required Directory dataDir,
}) async {
  if (await FileSystemEntity.isLink(dataDir.path)) {
    throw FileSystemException('Refusing to import into symlinked data directory', dataDir.path);
  }
  _validateEnvelopeBytes(bytes);
  final backupsDir = await _ensureSafeSubdir(dataDir, 'backups');
  final stem = sanitizeBackupStem(pathBasename(fileName));
  final target = await _uniqueOutputFile(backupsDir, stem, backupExtension);
  await _atomicWriteBytes(target, bytes);
  return target;
}

/// Copies an external `.brahma-backup` file (e.g. from USB or Downloads) into
/// `<dataDir>/backups/` after validating its envelope and sanitizing its filename.
Future<File> importBackupFile({required File sourceBackup, required Directory dataDir}) async {
  final bytes = await readValidatedBackupBytes(sourceBackup);
  return importBackupBytes(fileName: pathBasename(sourceBackup.path), bytes: bytes, dataDir: dataDir);
}

/// Saves a verified copy of [sourceBackup] to [destinationFile] atomically.
Future<File> exportBackupFile({required File sourceBackup, required File destinationFile}) async {
  final bytes = await readValidatedBackupBytes(sourceBackup);
  if (await FileSystemEntity.isLink(destinationFile.parent.path)) {
    throw FileSystemException('Refusing to export into symlinked directory', destinationFile.parent.path);
  }
  final rawBase = pathBasename(destinationFile.path);
  final dot = rawBase.indexOf('.');
  final firstSeg = dot == -1 ? rawBase : rawBase.substring(0, dot);
  if (rawBase.isEmpty || rawBase == '.' || rawBase == '..' || _windowsReservedStemRe.hasMatch(firstSeg)) {
    throw FileSystemException('Invalid export file name', destinationFile.path);
  }
  await destinationFile.parent.create(recursive: true);
  final targetPath = destinationFile.path.toLowerCase().endsWith(backupExtension)
      ? destinationFile.path
      : '${destinationFile.path}$backupExtension';
  final target = File(targetPath);
  await _atomicWriteBytes(target, bytes);
  return target;
}

/// Safely prunes the oldest `.brahma-backup` files in `<dataDir>/backups/` so at
/// most [keepCount] backups remain.
///
/// - When [keepCount] `<= 0`, does nothing (unlimited retention).
/// - Never deletes [keepFile] (e.g. a newly created backup), even if timestamps skew.
/// - Never follows symlinks, never leaves `<dataDir>/backups/`, and never touches
///   non-`.brahma-backup` files or `pre-restore-*` snapshot folders.
Future<({int deletedCount, int bytesFreed})> pruneOldBackups({
  required Directory dataDir,
  required int keepCount,
  File? keepFile,
}) async {
  if (keepCount <= 0) return (deletedCount: 0, bytesFreed: 0);
  if (await FileSystemEntity.isLink(dataDir.path)) return (deletedCount: 0, bytesFreed: 0);
  final backupsDir = Directory('${dataDir.path}${Platform.pathSeparator}backups');
  if (!await backupsDir.exists() || await FileSystemEntity.isLink(backupsDir.path)) {
    return (deletedCount: 0, bytesFreed: 0);
  }

  String canonicalBackupsDir;
  try {
    canonicalBackupsDir = _normPath(await backupsDir.resolveSymbolicLinks());
  } on FileSystemException {
    return (deletedCount: 0, bytesFreed: 0);
  }

  String? canonicalKeep;
  if (keepFile != null) {
    try {
      if (await FileSystemEntity.type(keepFile.path, followLinks: false) == FileSystemEntityType.file) {
        canonicalKeep = _normPath(await keepFile.resolveSymbolicLinks());
      }
    } on FileSystemException {
      canonicalKeep = _normPath(keepFile.path);
    }
  }

  final backups = await listLocalBackups(dataDir);
  if (backups.length <= keepCount) return (deletedCount: 0, bytesFreed: 0);

  // Preserve keepFile first (if present), then the newest remaining regular backups up to keepCount.
  final kept = <File>[];
  final candidates = <File>[];
  for (final file in backups) {
    try {
      if (await FileSystemEntity.type(file.path, followLinks: false) != FileSystemEntityType.file) continue;
      final resolved = _normPath(await file.resolveSymbolicLinks());
      if (canonicalKeep != null && resolved == canonicalKeep) {
        kept.add(file);
      } else {
        candidates.add(file);
      }
    } on FileSystemException {
      // Skip vanished files or broken symlinks so they neither abort nor steal a keepCount slot.
    }
  }
  if (kept.length + candidates.length <= keepCount) return (deletedCount: 0, bytesFreed: 0);

  final slotsRemaining = (keepCount - kept.length).clamp(0, candidates.length);
  final toDelete = candidates.skip(slotsRemaining).toList();

  var deletedCount = 0;
  var bytesFreed = 0;
  for (final file in toDelete) {
    if (!file.path.toLowerCase().endsWith(backupExtension)) continue;
    try {
      final entityType = await FileSystemEntity.type(file.path, followLinks: false);
      if (entityType != FileSystemEntityType.file) continue;
      final canonicalParent = _normPath(await file.parent.resolveSymbolicLinks());
      if (canonicalParent != canonicalBackupsDir) continue;
      final size = (await file.stat()).size;
      await file.delete();
      deletedCount++;
      bytesFreed += size;
    } on FileSystemException {
      // Skip locked, symlinked, or concurrently removed files.
    }
  }
  return (deletedCount: deletedCount, bytesFreed: bytesFreed);
}

/// Strength rating for a local backup encryption passphrase.
enum PassphraseStrength { tooShort, weak, fair, strong, veryStrong }

/// Plain-English assessment of a backup passphrase, evaluated 100% locally.
class PassphraseAssessment {
  const PassphraseAssessment({
    required this.level,
    required this.label,
    required this.score,
    required this.hint,
  });

  final PassphraseStrength level;
  final String label;
  final double score;
  final String hint;
}

/// Evaluates [passphrase] locally without storing, logging, or transmitting it.
PassphraseAssessment assessBackupPassphrase(String passphrase) {
  final codeUnitLen = passphrase.length;
  if (codeUnitLen < minPasswordLength) {
    final progress = minPasswordLength <= 0 ? 0.0 : (codeUnitLen / minPasswordLength).clamp(0.0, 0.2);
    return PassphraseAssessment(
      level: PassphraseStrength.tooShort,
      label: 'Too short',
      score: progress,
      hint: 'Use at least $minPasswordLength characters.',
    );
  }

  final runes = passphrase.runes.toList(growable: false);
  final length = runes.length;
  final distinct = runes.toSet().length;

  var hasLower = false;
  var hasUpper = false;
  var hasDigit = false;
  var hasSymbolOrSpace = false;
  for (final r in runes) {
    if (r >= 0x61 && r <= 0x7A) {
      hasLower = true;
    } else if (r >= 0x41 && r <= 0x5A) {
      hasUpper = true;
    } else if (r >= 0x30 && r <= 0x39) {
      hasDigit = true;
    } else {
      hasSymbolOrSpace = true;
    }
  }
  final classes = [hasLower, hasUpper, hasDigit, hasSymbolOrSpace].where((b) => b).length;
  final wordCount = passphrase.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;

  // Strongly penalize trivially repeated characters (e.g. "aaaaaaaaaaaa").
  if (distinct <= 3 || (classes == 1 && length < 14 && wordCount < 3)) {
    return const PassphraseAssessment(
      level: PassphraseStrength.weak,
      label: 'Weak',
      score: 0.35,
      hint: 'Use 4+ random words or mix uppercase, numbers, and symbols.',
    );
  }

  var points = 0;
  if (length >= 12) points++;
  if (length >= 16) points++;
  if (length >= 20) points++;
  if (classes >= 2) points++;
  if (classes >= 3) points++;
  if (classes == 4) points++;
  if (wordCount >= 3 && length >= 15) points++;
  if (distinct >= 10) points++;

  if (points >= 6) {
    return const PassphraseAssessment(
      level: PassphraseStrength.veryStrong,
      label: 'Very strong',
      score: 1.0,
      hint: 'Great length and variety — store a copy somewhere safe.',
    );
  }
  if (points >= 4) {
    return const PassphraseAssessment(
      level: PassphraseStrength.strong,
      label: 'Strong',
      score: 0.80,
      hint: 'Good protection for encrypted backups.',
    );
  }
  if (points >= 2) {
    return const PassphraseAssessment(
      level: PassphraseStrength.fair,
      label: 'Fair',
      score: 0.58,
      hint: 'Longer passphrases (16+ characters or 4 words) are much harder to guess.',
    );
  }
  return const PassphraseAssessment(
    level: PassphraseStrength.weak,
    label: 'Weak',
    score: 0.35,
    hint: 'Use 4+ random words or mix uppercase, numbers, and symbols.',
  );
}

/// Health check result for one local `.brahma-backup` archive.
class BackupEnvelopeCheck {
  const BackupEnvelopeCheck({
    required this.fileName,
    required this.sizeBytes,
    required this.ok,
    required this.detail,
    this.verifiedWithPassphrase = false,
  });

  final String fileName;
  final int sizeBytes;
  final bool ok;
  final String detail;
  final bool verifiedWithPassphrase;
}

/// Aggregate result of checking all local `.brahma-backup` archives.
class BackupHealthReport {
  const BackupHealthReport({required this.checks, required this.verifiedWithPassphrase});

  final List<BackupEnvelopeCheck> checks;
  final bool verifiedWithPassphrase;

  int get healthyCount => checks.where((c) => c.ok).length;
  int get issueCount => checks.where((c) => !c.ok).length;
  bool get allHealthy => issueCount == 0;
}

/// Runs a read-only health check over every local `.brahma-backup` file in `<dataDir>/backups/`.
///
/// - When [passphrase] is null or empty, validates file safety, size cap, and outer encrypted
///   envelope structure (schema, 32-byte salt, ciphertext length).
/// - When [passphrase] is provided, also verifies the Argon2id + XChaCha20-Poly1305 authentication
///   tag and inner manifest for each archive.
Future<BackupHealthReport> checkAllLocalBackups({
  required Directory dataDir,
  String? passphrase,
  void Function(int done, int total, String fileName)? onProgress,
}) async {
  final files = await listLocalBackups(dataDir);
  final usePassphrase = passphrase != null && passphrase.isNotEmpty;
  final results = <BackupEnvelopeCheck>[];

  for (var i = 0; i < files.length; i++) {
    final file = files[i];
    final name = pathBasename(file.path);
    onProgress?.call(i, files.length, name);

    var sizeBytes = 0;
    try {
      sizeBytes = (await file.stat()).size;
    } on FileSystemException {
      sizeBytes = 0;
    }

    try {
      await readValidatedBackupBytes(file);
      if (usePassphrase) {
        final manifest = await verifyEncryptedBackup(backupFile: file, passphrase: passphrase);
        final mode = manifest.includesDatabaseKey ? 'portable' : 'same-device';
        results.add(
          BackupEnvelopeCheck(
            fileName: name,
            sizeBytes: sizeBytes,
            ok: true,
            verifiedWithPassphrase: true,
            detail:
                'Verified (${manifest.fileNames.length} '
                '${manifest.fileNames.length == 1 ? 'file' : 'files'}, $mode)',
          ),
        );
      } else {
        results.add(
          BackupEnvelopeCheck(
            fileName: name,
            sizeBytes: sizeBytes,
            ok: true,
            detail: 'Valid encrypted envelope',
          ),
        );
      }
    } on CryptoException {
      results.add(
        BackupEnvelopeCheck(
          fileName: name,
          sizeBytes: sizeBytes,
          ok: false,
          verifiedWithPassphrase: usePassphrase,
          detail: usePassphrase
              ? 'Passphrase did not match or archive is corrupted'
              : 'Corrupted or invalid backup archive',
        ),
      );
    } on FileSystemException {
      results.add(
        BackupEnvelopeCheck(
          fileName: name,
          sizeBytes: sizeBytes,
          ok: false,
          verifiedWithPassphrase: usePassphrase,
          detail: 'File could not be read safely',
        ),
      );
    } on Object {
      results.add(
        BackupEnvelopeCheck(
          fileName: name,
          sizeBytes: sizeBytes,
          ok: false,
          verifiedWithPassphrase: usePassphrase,
          detail: 'Could not verify backup file',
        ),
      );
    }
  }

  onProgress?.call(files.length, files.length, '');
  return BackupHealthReport(checks: results, verifiedWithPassphrase: usePassphrase);
}
