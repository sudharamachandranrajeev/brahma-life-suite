import 'dart:convert';
import 'dart:io';

import 'package:brahma_core/brahma_core.dart';

const backupSchema = 'brahma-backup/v1';
const backupExtension = '.brahma-backup';

const _allowedBackupExtensions = ['.sqlite', '.sqlite-wal', '.sqlite-shm', '.keybackup'];
final _safeFileNameRe = RegExp(r'^[A-Za-z0-9._-]+$');

/// Summary of an encrypted local Brahma backup archive.
class BackupManifest {
  const BackupManifest({required this.createdAtUtc, required this.fileNames, required this.totalBytes});

  final String createdAtUtc;
  final List<String> fileNames;
  final int totalBytes;
}

/// Result of creating an encrypted local backup archive.
class BackupCreated {
  const BackupCreated({required this.file, required this.manifest});
  final File file;
  final BackupManifest manifest;
}

/// Result of restoring an encrypted local backup archive.
class BackupRestored {
  const BackupRestored({required this.restoredFiles, required this.snapshotDir, required this.manifest});

  final int restoredFiles;
  final Directory? snapshotDir;
  final BackupManifest manifest;
}

bool _isAllowedBackupFileName(String name) {
  if (name.isEmpty || name == '.' || name == '..' || name.contains('..')) return false;
  if (!_safeFileNameRe.hasMatch(name)) return false;
  final lower = name.toLowerCase();
  return _allowedBackupExtensions.any(lower.endsWith);
}

String _timestampTag(DateTime utc) {
  String p(int n) => n.toString().padLeft(2, '0');
  return '${utc.year}-${p(utc.month)}-${p(utc.day)}-${p(utc.hour)}${p(utc.minute)}${p(utc.second)}';
}

Future<Directory> _ensureSafeSubdir(Directory parent, String name) async {
  final dir = Directory('${parent.path}${Platform.pathSeparator}$name');
  if (await FileSystemEntity.isLink(dir.path)) {
    throw FileSystemException('Refusing to use symlinked directory', dir.path);
  }
  await dir.create(recursive: true);
  return dir;
}

Future<void> _atomicWriteBytes(File target, List<int> bytes) async {
  if (await FileSystemEntity.isLink(target.path)) {
    throw FileSystemException('Refusing to overwrite symlink', target.path);
  }
  final tmp = File('${target.path}.part');
  if (await FileSystemEntity.isLink(tmp.path)) {
    throw FileSystemException('Refusing to overwrite symlink temp file', tmp.path);
  }
  await tmp.writeAsBytes(bytes, flush: true);
  await tmp.rename(target.path);
}

/// Lists existing `.brahma-backup` files inside `<dataDir>/backups`, newest first.
Future<List<File>> listLocalBackups(Directory dataDir) async {
  final dir = Directory('${dataDir.path}${Platform.pathSeparator}backups');
  if (!await dir.exists() || await FileSystemEntity.isLink(dir.path)) return const [];
  final files = <File>[];
  await for (final entity in dir.list(followLinks: false)) {
    if (entity is! File) continue;
    final base = entity.uri.pathSegments.last;
    if (base.endsWith(backupExtension)) files.add(entity);
  }
  files.sort((a, b) => b.uri.pathSegments.last.compareTo(a.uri.pathSegments.last));
  return files;
}

/// Creates a passphrase-encrypted `.brahma-backup` archive of all Brahma `.sqlite`
/// databases and `.keybackup` files in [dataDir] using Argon2id + XChaCha20-Poly1305.
Future<BackupCreated> createEncryptedBackup({
  required Directory dataDir,
  required String passphrase,
  Directory? outputDir,
  DateTime? now,
}) async {
  if (passphrase.length < minPasswordLength) {
    throw CryptoException('Use a passphrase of at least $minPasswordLength characters');
  }
  if (!await dataDir.exists()) {
    throw const FileSystemException('Brahma data folder does not exist yet');
  }

  final entries = <Map<String, Object>>[];
  final names = <String>[];
  var totalBytes = 0;

  await for (final entity in dataDir.list(followLinks: false)) {
    if (entity is! File) continue;
    final name = entity.uri.pathSegments.last;
    if (!_isAllowedBackupFileName(name)) continue;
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
  final payload = {'schema': backupSchema, 'createdAtUtc': createdAtUtc, 'files': entries};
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

  final fileName = 'Brahma-backup-${_timestampTag(utc)}$backupExtension';
  final outFile = File('${destDir.path}${Platform.pathSeparator}$fileName');
  await _atomicWriteBytes(outFile, utf8.encode('$envelope\n'));

  return BackupCreated(
    file: outFile,
    manifest: BackupManifest(createdAtUtc: createdAtUtc, fileNames: names, totalBytes: totalBytes),
  );
}

class _DecodedBackup {
  _DecodedBackup(this.manifest, this.files);
  final BackupManifest manifest;
  final Map<String, List<int>> files;
}

Future<_DecodedBackup> _decryptAndValidate(File backupFile, String passphrase) async {
  if (await FileSystemEntity.isLink(backupFile.path)) {
    throw FileSystemException('Refusing to read symlinked backup file', backupFile.path);
  }
  if (!await backupFile.exists()) {
    throw FileSystemException('Backup file not found', backupFile.path);
  }

  Map<String, Object?> envelope;
  try {
    final decoded = jsonDecode(await backupFile.readAsString());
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
    if (name is! String || bytesB64 is! String || !_isAllowedBackupFileName(name)) {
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

  final names = files.keys.toList()..sort();
  return _DecodedBackup(
    BackupManifest(createdAtUtc: createdAtUtc, fileNames: names, totalBytes: totalBytes),
    files,
  );
}

/// Verifies a `.brahma-backup` file's passphrase, integrity tag, and file list
/// without modifying anything on disk.
Future<BackupManifest> verifyEncryptedBackup({required File backupFile, required String passphrase}) async =>
    (await _decryptAndValidate(backupFile, passphrase)).manifest;

/// Restores a verified `.brahma-backup` archive into [dataDir].
/// Automatically snapshots existing Brahma database files into
/// `<dataDir>/backups/pre-restore-<timestamp>/` before writing restored files.
Future<BackupRestored> restoreEncryptedBackup({
  required File backupFile,
  required Directory dataDir,
  required String passphrase,
  DateTime? now,
}) async {
  // Always decrypt and validate the full archive BEFORE touching disk.
  final decoded = await _decryptAndValidate(backupFile, passphrase);

  if (await FileSystemEntity.isLink(dataDir.path)) {
    throw FileSystemException('Refusing to restore into symlinked data directory', dataDir.path);
  }
  await dataDir.create(recursive: true);

  // Snapshot existing files so nothing is ever lost on restore.
  final existingFiles = <File>[];
  await for (final entity in dataDir.list(followLinks: false)) {
    if (entity is! File) continue;
    final name = entity.uri.pathSegments.last;
    if (_isAllowedBackupFileName(name)) existingFiles.add(entity);
  }

  Directory? snapshotDir;
  if (existingFiles.isNotEmpty) {
    final backupsDir = await _ensureSafeSubdir(dataDir, 'backups');
    final utc = (now ?? DateTime.now()).toUtc();
    snapshotDir = await _ensureSafeSubdir(backupsDir, 'pre-restore-${_timestampTag(utc)}');
    for (final existing in existingFiles) {
      final name = existing.uri.pathSegments.last;
      final copyTarget = File('${snapshotDir.path}${Platform.pathSeparator}$name');
      await _atomicWriteBytes(copyTarget, await existing.readAsBytes());
    }
  }

  for (final entry in decoded.files.entries) {
    final target = File('${dataDir.path}${Platform.pathSeparator}${entry.key}');
    await _atomicWriteBytes(target, entry.value);
  }

  return BackupRestored(
    restoredFiles: decoded.files.length,
    snapshotDir: snapshotDir,
    manifest: decoded.manifest,
  );
}
