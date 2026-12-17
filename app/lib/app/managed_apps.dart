import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:brahma_core/brahma_core.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'app_prefs.dart';
import 'apps.dart';
import 'backup.dart' show pathBasename;
import 'linked_releases.dart';
import 'session.dart' show brahmaIdentity;
import 'storage.dart';

/// Directory under `<dataDir>` where Brahma installs and manages companion apps.
const managedAppsDirName = 'managed_apps';
const _registryFileName = 'registry.json';
const _pendingPurgeFileName = 'pending_module_purge.json';
const maxManagedDownloadBytes = 512 * 1024 * 1024; // 512 MB cap
const _maxChecksumsBytes = 1024 * 1024; // 1 MB cap for SHA256SUMS files
const _maxSignatureBytes = 16 * 1024; // 16 KB cap for SHA256SUMS.txt.sig files
const maxManagedArchiveEntries = 10000;
const _maxRegistryBytes = 512 * 1024;
const _maxRedirectHops = 5;

final _validAppIdRe = RegExp(r'^[a-z0-9][a-z0-9_-]{0,39}$');
final _windowsReservedRe = RegExp(r'^(?:CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])(?:\.|$)', caseSensitive: false);

Future<void> _registryQueue = Future<void>.value();
var _tempCounter = 0;

Future<T> _withRegistryLock<T>(Future<T> Function() action) {
  final completer = Completer<T>();
  _registryQueue = _registryQueue.catchError((_) {}).then((_) async {
    try {
      completer.complete(await action());
    } on Object catch (e, st) {
      completer.completeError(e, st);
    }
  });
  return completer.future;
}

/// User-facing error from installing, updating, launching, or uninstalling an app.
class ManagedAppException implements Exception, UserFacingError {
  ManagedAppException(this.message);
  @override
  final String message;
  @override
  String toString() => message;
}

/// How a companion app was installed by Brahma.
enum ManagedInstallMode { managedFolder, systemInstaller }

/// One companion app installed and tracked by Brahma's in-suite App Manager.
class InstalledAppRecord {
  const InstalledAppRecord({
    required this.id,
    required this.name,
    required this.repo,
    required this.version,
    required this.installMode,
    required this.installedAtUtc,
    this.executableRelativePath,
    this.signatureVerified = false,
  });

  final String id;
  final String name;
  final String repo;
  final String version;
  final ManagedInstallMode installMode;
  final String installedAtUtc;

  /// Relative path inside `<dataDir>/managed_apps/<id>/` to the launchable binary.
  final String? executableRelativePath;

  /// True when `SHA256SUMS.txt.sig` verified against one of the app's Ed25519 update keys.
  final bool signatureVerified;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'repo': repo,
    'version': version,
    'installMode': installMode.name,
    'installedAtUtc': installedAtUtc,
    if (executableRelativePath != null) 'executableRelativePath': executableRelativePath,
    if (signatureVerified) 'signatureVerified': true,
  };

  static InstalledAppRecord? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final name = raw['name'];
    final repo = raw['repo'];
    final version = raw['version'];
    final modeStr = raw['installMode'];
    final installedAt = raw['installedAtUtc'];
    if (id is! String ||
        !isValidManagedAppId(id) ||
        name is! String ||
        name.isEmpty ||
        repo is! String ||
        repo.isEmpty ||
        version is! String ||
        version.isEmpty ||
        modeStr is! String ||
        installedAt is! String) {
      return null;
    }
    final mode = ManagedInstallMode.values.where((m) => m.name == modeStr).firstOrNull;
    if (mode == null) return null;
    final exeRaw = raw['executableRelativePath'];
    final exe = exeRaw is String && exeRaw.isNotEmpty ? sanitizeArchiveEntryPath(exeRaw) : null;
    return InstalledAppRecord(
      id: id,
      name: name,
      repo: repo,
      version: version,
      installMode: mode,
      installedAtUtc: installedAt,
      executableRelativePath: exe,
      signatureVerified: raw['signatureVerified'] == true,
    );
  }
}

/// Live progress phase for a managed app action.
enum ManagedAppPhase { downloading, verifying, installing, uninstalling }

/// Active background job for one app.
class ManagedAppJob {
  const ManagedAppJob({required this.phase, required this.message, this.progress});

  final ManagedAppPhase phase;
  final String message;
  final double? progress;
}

/// Snapshot of all installed companion apps and active jobs.
class ManagedAppsState {
  const ManagedAppsState({
    this.loaded = false,
    this.installed = const {},
    this.jobs = const {},
    this.errors = const {},
  });

  final bool loaded;
  final Map<String, InstalledAppRecord> installed;
  final Map<String, ManagedAppJob> jobs;
  final Map<String, String> errors;

  ManagedAppsState copyWith({
    bool? loaded,
    Map<String, InstalledAppRecord>? installed,
    Map<String, ManagedAppJob>? jobs,
    Map<String, String>? errors,
  }) => ManagedAppsState(
    loaded: loaded ?? this.loaded,
    installed: installed ?? this.installed,
    jobs: jobs ?? this.jobs,
    errors: errors ?? this.errors,
  );
}

/// True only for safe lowercase managed app IDs.
bool isValidManagedAppId(String id) => _validAppIdRe.hasMatch(id);

/// Validates and normalizes an archive entry path to forward-slash relative segments,
/// returning `null` for any traversal, absolute path, drive prefix, or reserved Windows name.
String? sanitizeArchiveEntryPath(String raw) {
  if (raw.isEmpty || raw.contains('\x00')) return null;
  final normalized = raw.replaceAll('\\', '/');
  if (normalized.startsWith('/') || RegExp(r'^[A-Za-z]:').hasMatch(normalized)) return null;
  final segments = <String>[];
  for (final part in normalized.split('/')) {
    if (part.isEmpty || part == '.') continue;
    if (part == '..' || _windowsReservedRe.hasMatch(part)) return null;
    if (part.codeUnits.any((c) => c < 0x20)) return null;
    segments.add(part);
  }
  if (segments.isEmpty) return null;
  return segments.join('/');
}

String _sanitizeDownloadFileName(String raw) {
  var safe = pathBasename(raw).replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
  safe = safe.replaceAll(RegExp(r'^\.+'), '');
  if (safe.isEmpty || _windowsReservedRe.hasMatch(safe)) {
    safe = 'app_$safe';
  }
  return safe;
}

String _normPath(String p) => Platform.isWindows ? p.toLowerCase() : p;

/// True only for HTTPS GitHub hosts allowed during release asset redirect chains.
bool isAllowedDownloadRedirectHost(Uri url) {
  if (url.scheme != 'https' || url.userInfo.isNotEmpty || url.hasPort) return false;
  final host = url.host.toLowerCase();
  return host == 'github.com' || host.endsWith('.githubusercontent.com');
}

/// Sends a GET request following at most [_maxRedirectHops] validated HTTPS redirects
/// strictly to `github.com` or `*.githubusercontent.com`.
Future<http.StreamedResponse> _sendValidatedDownload(
  http.Client client,
  Uri initialUrl, {
  required String repo,
}) async {
  if (!isAllowedReleaseAssetUrl(initialUrl, repo)) {
    throw ManagedAppException('Refusing to download from an untrusted URL.');
  }
  var current = initialUrl;
  for (var hop = 0; hop <= _maxRedirectHops; hop++) {
    final req = http.Request('GET', current)
      ..headers['user-agent'] = 'Brahma'
      ..followRedirects = false;
    final http.StreamedResponse res;
    try {
      res = await client.send(req).timeout(const Duration(seconds: 30));
    } on TimeoutException {
      throw ManagedAppException('Download timed out. Check your connection and try again.');
    } on SocketException {
      throw ManagedAppException('No internet connection. Try again when online.');
    } on http.ClientException {
      throw ManagedAppException('Could not connect to GitHub. Try again.');
    }

    if (res.statusCode == 301 ||
        res.statusCode == 302 ||
        res.statusCode == 303 ||
        res.statusCode == 307 ||
        res.statusCode == 308) {
      res.stream.listen(null).cancel().ignore();
      final loc = res.headers['location'];
      if (loc == null || loc.isEmpty) {
        throw ManagedAppException('GitHub returned an invalid redirect.');
      }
      final next = current.resolve(loc);
      if (!isAllowedDownloadRedirectHost(next)) {
        throw ManagedAppException('Blocked redirect to an untrusted host.');
      }
      current = next;
      continue;
    }

    if (res.statusCode != 200) {
      res.stream.listen(null).cancel().ignore();
      throw ManagedAppException('GitHub answered with error ${res.statusCode}.');
    }
    return res;
  }
  throw ManagedAppException('Too many redirects while downloading from GitHub.');
}

Future<Directory> _managedRootDir(Directory dataDir) async {
  if (await FileSystemEntity.isLink(dataDir.path)) {
    throw ManagedAppException('Brahma data folder cannot be a symbolic link.');
  }
  final root = Directory('${dataDir.path}${Platform.pathSeparator}$managedAppsDirName');
  if (await FileSystemEntity.isLink(root.path)) {
    throw ManagedAppException('Managed apps folder cannot be a symbolic link.');
  }
  await root.create(recursive: true);
  return root;
}

/// Loads `<dataDir>/managed_apps/registry.json`, pruning any managed-folder entries
/// whose install directory was manually deleted.
Future<Map<String, InstalledAppRecord>> loadManagedAppsRegistry(Directory dataDir) async {
  if (await FileSystemEntity.isLink(dataDir.path)) return const {};
  final root = Directory('${dataDir.path}${Platform.pathSeparator}$managedAppsDirName');
  if (!await root.exists() || await FileSystemEntity.isLink(root.path)) return const {};
  final regFile = File('${root.path}${Platform.pathSeparator}$_registryFileName');
  if (!await regFile.exists() || await FileSystemEntity.isLink(regFile.path)) return const {};
  try {
    final stat = await regFile.stat();
    if (stat.type != FileSystemEntityType.file || stat.size > _maxRegistryBytes) return const {};
    final decoded = jsonDecode(await regFile.readAsString());
    if (decoded is! Map || decoded['apps'] is! Map) return const {};
    final result = <String, InstalledAppRecord>{};
    for (final entry in (decoded['apps'] as Map).entries) {
      final rec = InstalledAppRecord.fromJson(entry.value);
      if (rec == null) continue;
      if (rec.installMode == ManagedInstallMode.managedFolder) {
        final dir = Directory('${root.path}${Platform.pathSeparator}${rec.id}');
        if (!await dir.exists() || await FileSystemEntity.isLink(dir.path)) continue;
      }
      result[rec.id] = rec;
    }
    return result;
  } on Object {
    return const {};
  }
}

/// Atomically writes `<dataDir>/managed_apps/registry.json` using a unique temp file.
Future<void> saveManagedAppsRegistry(Directory dataDir, Map<String, InstalledAppRecord> installed) async {
  final root = await _managedRootDir(dataDir);
  final target = File('${root.path}${Platform.pathSeparator}$_registryFileName');
  if (await FileSystemEntity.isLink(target.path)) {
    throw ManagedAppException('Refusing to overwrite symlinked registry.');
  }
  final unique = '${DateTime.now().microsecondsSinceEpoch}.${_tempCounter++}';
  final part = File('${target.path}.$unique.part');
  if (await FileSystemEntity.isLink(part.path)) {
    throw ManagedAppException('Refusing to overwrite symlinked temp registry.');
  }
  final payload = jsonEncode({
    'schema': 'brahma-managed-apps/v1',
    'apps': {for (final e in installed.entries) e.key: e.value.toJson()},
  });
  try {
    await part.writeAsString(payload, flush: true);
    await part.rename(target.path);
  } catch (_) {
    if (await part.exists()) await part.delete().catchError((_) => part);
    rethrow;
  }
}

/// Safely extracts a `.zip` or `.tar.gz` archive into [destination], defending against
/// Zip Slip / Tar Slip, symlinks, excessive entry counts, and decompression bombs.
Future<void> extractArchiveSafely({
  required List<int> bytes,
  required CompanionAssetKind kind,
  required Directory destination,
}) async {
  if (await FileSystemEntity.isLink(destination.path)) {
    throw ManagedAppException('Target extraction folder cannot be a symbolic link.');
  }
  await destination.create(recursive: true);
  final canonicalDest = _normPath(await destination.resolveSymbolicLinks());
  final destPrefix = canonicalDest.endsWith(Platform.pathSeparator)
      ? canonicalDest
      : '$canonicalDest${Platform.pathSeparator}';

  final Archive archive;
  try {
    if (kind == CompanionAssetKind.portableZip) {
      archive = ZipDecoder().decodeBytes(bytes);
    } else if (kind == CompanionAssetKind.tarGz) {
      final tarBytes = GZipDecoder().decodeBytes(bytes, maxOutputSize: maxManagedDownloadBytes);
      if (tarBytes.length > maxManagedDownloadBytes) {
        throw ManagedAppException('Archive exceeds maximum allowed size.');
      }
      archive = TarDecoder().decodeBytes(tarBytes);
    } else {
      throw ManagedAppException('Unsupported archive format.');
    }
  } on ManagedAppException {
    rethrow;
  } on Object {
    throw ManagedAppException('The downloaded archive is corrupted or unreadable.');
  }

  if (archive.length > maxManagedArchiveEntries) {
    throw ManagedAppException('Archive contains too many files to extract safely.');
  }

  var totalWritten = 0;
  for (final entry in archive) {
    if (entry.isSymbolicLink) {
      throw ManagedAppException('Archive contains an unsafe symbolic link and was rejected.');
    }
    final safeRel = sanitizeArchiveEntryPath(entry.name);
    if (safeRel == null) {
      throw ManagedAppException('Archive contains an unsafe file path and was rejected.');
    }
    final osRel = safeRel.replaceAll('/', Platform.pathSeparator);
    final outPath = '${destination.path}${Platform.pathSeparator}$osRel';
    if (entry.isFile) {
      if (entry.size < 0 ||
          entry.size > maxManagedDownloadBytes ||
          totalWritten + entry.size > maxManagedDownloadBytes) {
        throw ManagedAppException('Extracted files exceed maximum allowed size.');
      }
      final content = entry.content as List<int>;
      totalWritten += content.length;
      if (totalWritten > maxManagedDownloadBytes) {
        throw ManagedAppException('Extracted files exceed maximum allowed size.');
      }
      final outFile = File(outPath);
      await outFile.parent.create(recursive: true);
      final canonicalParent = _normPath(await outFile.parent.resolveSymbolicLinks());
      if (canonicalParent != canonicalDest && !canonicalParent.startsWith(destPrefix)) {
        throw ManagedAppException('Archive path escaped the target folder.');
      }
      if (await FileSystemEntity.isLink(outFile.path)) {
        throw ManagedAppException('Refusing to overwrite symlink during extraction.');
      }
      await outFile.writeAsBytes(content, flush: true);
    } else {
      final outDir = Directory(outPath);
      if (await FileSystemEntity.isLink(outDir.path)) {
        throw ManagedAppException('Refusing to extract into symlinked directory.');
      }
      await outDir.create(recursive: true);
      final canonicalDir = _normPath(await outDir.resolveSymbolicLinks());
      if (canonicalDir != canonicalDest && !canonicalDir.startsWith(destPrefix)) {
        throw ManagedAppException('Archive directory escaped the target folder.');
      }
    }
  }
}

/// Finds the best launchable executable inside an extracted managed app directory,
/// returning a normalized forward-slash relative path or `null` if none is found.
Future<String?> findLaunchableExecutable(
  Directory appDir, {
  required String os,
  required String appId,
}) async {
  if (!await appDir.exists()) return null;
  final candidates = <({String rel, int depth, int score})>[];
  final rootPath = appDir.path.endsWith(Platform.pathSeparator)
      ? appDir.path
      : '${appDir.path}${Platform.pathSeparator}';
  final idLower = appId.toLowerCase();

  await for (final entity in appDir.list(recursive: true, followLinks: false)) {
    if (entity is! File) continue;
    if (!entity.path.startsWith(rootPath)) continue;
    final relOs = entity.path.substring(rootPath.length);
    final rel = relOs.replaceAll('\\', '/');
    final depth = rel.split('/').length - 1;
    if (depth > 2) continue;
    final base = pathBasename(entity.path).toLowerCase();

    if (os == 'windows') {
      if (!base.endsWith('.exe')) continue;
      if (base.startsWith('unins') ||
          base.contains('crash') ||
          base.contains('helper') ||
          base.contains('updater') ||
          base.contains('vc_redist')) {
        continue;
      }
      var score = 10 - depth * 2;
      if (base == '$idLower.exe') score += 50;
      if (base.contains(idLower)) score += 25;
      candidates.add((rel: rel, depth: depth, score: score));
    } else if (os == 'linux') {
      if (base.endsWith('.appimage')) {
        candidates.add((rel: rel, depth: depth, score: 80 - depth * 2));
      } else if (base == idLower || (base.contains(idLower) && !base.contains('.'))) {
        candidates.add((rel: rel, depth: depth, score: 50 - depth * 2));
      }
    }
  }

  if (candidates.isEmpty) return null;
  candidates.sort((a, b) {
    final byScore = b.score.compareTo(a.score);
    if (byScore != 0) return byScore;
    return a.depth.compareTo(b.depth);
  });
  return candidates.first.rel;
}

/// Downloads, checksum-verifies (fail-closed unless [allowUnverified] is explicitly true),
/// and installs/updates a companion app inside `<dataDir>/managed_apps/<app.id>/`.
Future<InstalledAppRecord> installOrUpdateCompanionApp({
  required LinkedApp app,
  required LinkedReleaseInfo release,
  required Directory dataDir,
  required http.Client client,
  String? os,
  bool allowUnverified = false,
  void Function(ManagedAppJob job)? onProgress,
  Future<void> Function(File installerFile, CompanionAssetKind kind)? launchInstallerOverride,
}) async {
  final platform = os ?? Platform.operatingSystem;
  if (!isValidManagedAppId(app.id)) {
    throw ManagedAppException('Invalid app identifier.');
  }
  if (app.repo == null || release.repo.toLowerCase() != app.repo!.toLowerCase()) {
    throw ManagedAppException('Release repository does not match ${app.name}.');
  }
  final asset = release.asset;
  if (asset == null) {
    throw ManagedAppException('${app.name} ${release.tag} has no download for $platform.');
  }
  if (!isAllowedReleaseAssetUrl(asset.url, release.repo)) {
    throw ManagedAppException('Refusing to download from an untrusted URL.');
  }
  if (app.updateKeys.isNotEmpty && release.checksumsUrl == null) {
    throw ManagedAppException(unsignedUpdateMessage(app.name));
  }
  if (release.checksumsUrl == null && !allowUnverified) {
    throw ManagedAppException(
      '${app.name} ${release.tag} publishes no SHA256SUMS checksums, so it was not installed.',
    );
  }

  // 1. Fail-fast: fetch & verify SHA256SUMS (+ Ed25519 signature when app has updateKeys)
  // BEFORE downloading the installer binary.
  String? expectedSha256;
  var signatureVerified = false;
  if (release.checksumsUrl != null) {
    onProgress?.call(
      ManagedAppJob(
        phase: ManagedAppPhase.verifying,
        message: app.updateKeys.isNotEmpty
            ? 'Verifying Ed25519 release signature…'
            : 'Fetching release checksums…',
      ),
    );
    try {
      final sumsRes = await _sendValidatedDownload(client, release.checksumsUrl!, repo: release.repo);
      final sumBuf = BytesBuilder(copy: false);
      await for (final chunk in sumsRes.stream.timeout(const Duration(seconds: 30))) {
        if (sumBuf.length + chunk.length > _maxChecksumsBytes) {
          throw ManagedAppException('Checksums file exceeds maximum allowed size.');
        }
        sumBuf.add(chunk);
      }
      final sumsBytes = sumBuf.takeBytes();

      if (app.updateKeys.isNotEmpty) {
        String? sigText;
        if (release.checksumsSignatureUrl != null) {
          final sigRes = await _sendValidatedDownload(
            client,
            release.checksumsSignatureUrl!,
            repo: release.repo,
          );
          final sigBuf = BytesBuilder(copy: false);
          await for (final chunk in sigRes.stream.timeout(const Duration(seconds: 30))) {
            if (sigBuf.length + chunk.length > _maxSignatureBytes) {
              throw ManagedAppException('Signature file exceeds maximum allowed size.');
            }
            sigBuf.add(chunk);
          }
          sigText = utf8.decode(sigBuf.takeBytes(), allowMalformed: true);
        }
        final problem = await signedReleaseProblem(
          sums: sumsBytes,
          signature: sigText,
          keys: app.updateKeys,
          appId: app.id,
          appName: app.name,
          version: release.version,
          assetName: asset.name,
        );
        if (problem != null) throw ManagedAppException(problem);
        signatureVerified = true;
      }

      final sums = parseChecksums(utf8.decode(sumsBytes, allowMalformed: true));
      expectedSha256 = sums[asset.name];
      if (expectedSha256 == null) {
        throw ManagedAppException('${asset.name} is missing from SHA256SUMS, so it was not installed.');
      }
    } on ManagedAppException {
      rethrow;
    } on Object {
      throw ManagedAppException('Could not verify release checksums. Please try again.');
    }
  }

  final root = await _managedRootDir(dataDir);
  final downloadsDir = Directory('${root.path}${Platform.pathSeparator}.downloads');
  if (await FileSystemEntity.isLink(downloadsDir.path)) {
    throw ManagedAppException('Downloads folder cannot be a symbolic link.');
  }
  await downloadsDir.create(recursive: true);

  final safeAssetName = _sanitizeDownloadFileName(asset.name);
  final unique = '${DateTime.now().microsecondsSinceEpoch}.${_tempCounter++}';
  final partFile = File('${downloadsDir.path}${Platform.pathSeparator}$safeAssetName.$unique.part');
  if (await FileSystemEntity.isLink(partFile.path)) {
    throw ManagedAppException('Refusing to overwrite symlinked temp download.');
  }

  // 2. Stream download with validated HTTPS redirects, size limit, and live progress.
  onProgress?.call(
    ManagedAppJob(
      phase: ManagedAppPhase.downloading,
      message: 'Downloading ${app.name} ${release.tag}…',
      progress: 0,
    ),
  );
  final response = await _sendValidatedDownload(client, asset.url, repo: release.repo);

  final totalBytes = response.contentLength ?? asset.size;
  var received = 0;
  final sink = partFile.openWrite();
  try {
    await for (final chunk in response.stream.timeout(const Duration(seconds: 60))) {
      received += chunk.length;
      if (received > maxManagedDownloadBytes) {
        throw ManagedAppException('Download exceeded maximum allowed size.');
      }
      sink.add(chunk);
      if (totalBytes > 0) {
        onProgress?.call(
          ManagedAppJob(
            phase: ManagedAppPhase.downloading,
            message: 'Downloading ${app.name} ${release.tag}…',
            progress: (received / totalBytes).clamp(0.0, 1.0),
          ),
        );
      }
    }
    await sink.close();
  } on Object catch (e) {
    await sink.close().catchError((_) {});
    if (await partFile.exists()) await partFile.delete().catchError((_) => partFile);
    if (e is ManagedAppException) rethrow;
    throw ManagedAppException('Download interrupted. Please try again.');
  }

  // 3. Verify downloaded file SHA-256 against the verified expected checksum.
  if (expectedSha256 != null) {
    onProgress?.call(
      const ManagedAppJob(phase: ManagedAppPhase.verifying, message: 'Verifying SHA-256 checksum…'),
    );
    try {
      final actual = (await sha256.bind(partFile.openRead()).first).toString().toLowerCase();
      if (actual != expectedSha256.toLowerCase()) {
        throw ManagedAppException('Checksum mismatch — download rejected for safety.');
      }
    } on Object catch (e) {
      if (await partFile.exists()) await partFile.delete().catchError((_) => partFile);
      if (e is ManagedAppException) rethrow;
      throw ManagedAppException('Could not verify checksum. Please try again.');
    }
  }

  // 3. Install into managed folder or launch OS installer fallback.
  onProgress?.call(
    ManagedAppJob(phase: ManagedAppPhase.installing, message: 'Installing ${app.name} ${release.tag}…'),
  );
  final nowUtc = DateTime.now().toUtc().toIso8601String();
  final ts = '${DateTime.now().microsecondsSinceEpoch}.${_tempCounter++}';

  if (asset.kind == CompanionAssetKind.portableZip ||
      asset.kind == CompanionAssetKind.tarGz ||
      asset.kind == CompanionAssetKind.appImage) {
    final stagingDir = Directory('${root.path}${Platform.pathSeparator}.staging-${app.id}-$ts');
    final targetDir = Directory('${root.path}${Platform.pathSeparator}${app.id}');
    final backupDir = Directory('${root.path}${Platform.pathSeparator}.backup-${app.id}-$ts');
    var swapped = false;
    try {
      if (await FileSystemEntity.isLink(targetDir.path)) {
        throw ManagedAppException('Target app folder cannot be a symbolic link.');
      }
      await stagingDir.create(recursive: true);
      if (asset.kind == CompanionAssetKind.appImage) {
        final outFile = File('${stagingDir.path}${Platform.pathSeparator}$safeAssetName');
        await partFile.rename(outFile.path);
        if (platform == 'linux') {
          await Process.run('chmod', ['+x', outFile.path]);
        }
      } else {
        final archiveBytes = await partFile.readAsBytes();
        await extractArchiveSafely(bytes: archiveBytes, kind: asset.kind, destination: stagingDir);
        if (await partFile.exists()) await partFile.delete();
      }

      final exeRel = await findLaunchableExecutable(stagingDir, os: platform, appId: app.id);
      if (exeRel == null) {
        throw ManagedAppException('Could not find a launchable ${app.name} program in this archive.');
      }
      if (platform == 'linux') {
        final exeFile = File(
          '${stagingDir.path}${Platform.pathSeparator}${exeRel.replaceAll('/', Platform.pathSeparator)}',
        );
        if (await exeFile.exists() && !await FileSystemEntity.isLink(exeFile.path)) {
          await Process.run('chmod', ['+x', exeFile.path]);
        }
      }

      if (await targetDir.exists()) {
        await targetDir.rename(backupDir.path);
      }
      await stagingDir.rename(targetDir.path);
      swapped = true;

      final record = InstalledAppRecord(
        id: app.id,
        name: app.name,
        repo: release.repo,
        version: release.version,
        installMode: ManagedInstallMode.managedFolder,
        installedAtUtc: nowUtc,
        executableRelativePath: exeRel,
        signatureVerified: signatureVerified,
      );
      await _withRegistryLock(() async {
        final current = await loadManagedAppsRegistry(dataDir);
        final updated = Map<String, InstalledAppRecord>.from(current)..[app.id] = record;
        await saveManagedAppsRegistry(dataDir, updated);
      });

      if (await backupDir.exists()) {
        await backupDir.delete(recursive: true).catchError((_) => backupDir);
      }
      return record;
    } on Object {
      if (swapped && await targetDir.exists()) {
        await targetDir.delete(recursive: true).catchError((_) => targetDir);
      }
      if (await backupDir.exists() && !await targetDir.exists()) {
        await backupDir.rename(targetDir.path).catchError((_) => backupDir);
      }
      if (await stagingDir.exists()) {
        await stagingDir.delete(recursive: true).catchError((_) => stagingDir);
      }
      if (await partFile.exists()) {
        await partFile.delete().catchError((_) => partFile);
      }
      rethrow;
    }
  } else {
    // Fallback for releases that only publish a Windows setup .exe.
    final installersDir = Directory('${root.path}${Platform.pathSeparator}.installers');
    if (await FileSystemEntity.isLink(installersDir.path)) {
      throw ManagedAppException('Installers folder cannot be a symbolic link.');
    }
    await installersDir.create(recursive: true);
    final installerFile = File('${installersDir.path}${Platform.pathSeparator}$safeAssetName');
    if (await FileSystemEntity.isLink(installerFile.path)) {
      throw ManagedAppException('Refusing to overwrite symlinked installer.');
    }
    if (await installerFile.exists()) await installerFile.delete();
    await partFile.rename(installerFile.path);

    if (launchInstallerOverride != null) {
      await launchInstallerOverride(installerFile, asset.kind);
    } else if (asset.kind == CompanionAssetKind.windowsSetup && platform == 'windows') {
      await Process.start(installerFile.path, const [
        '/CURRENTUSER',
        '/NORESTART',
      ], mode: ProcessStartMode.detached);
    } else if (asset.kind == CompanionAssetKind.androidApk && platform == 'android') {
      await MethodChannel(brahmaIdentity.updateChannel)
          .invokeMethod<bool>('installApk', {'path': installerFile.path});
    } else {
      throw ManagedAppException('Cannot launch ${asset.name} on $platform.');
    }

    final record = InstalledAppRecord(
      id: app.id,
      name: app.name,
      repo: release.repo,
      version: release.version,
      installMode: ManagedInstallMode.systemInstaller,
      installedAtUtc: nowUtc,
      signatureVerified: signatureVerified,
    );
    await _withRegistryLock(() async {
      final current = await loadManagedAppsRegistry(dataDir);
      final updated = Map<String, InstalledAppRecord>.from(current)..[app.id] = record;
      await saveManagedAppsRegistry(dataDir, updated);
    });
    return record;
  }
}

/// Launches a managed companion app installed inside `<dataDir>/managed_apps/<id>/`.
Future<void> launchManagedApp(
  InstalledAppRecord record,
  Directory dataDir, {
  Future<void> Function(String exePath, String workingDir)? startProcess,
}) async {
  if (!isValidManagedAppId(record.id)) {
    throw ManagedAppException('Invalid app identifier.');
  }
  if (record.installMode != ManagedInstallMode.managedFolder || record.executableRelativePath == null) {
    throw ManagedAppException(
      '${record.name} was installed with your system installer — open it from your Start menu or app drawer.',
    );
  }
  final safeRel = sanitizeArchiveEntryPath(record.executableRelativePath!);
  if (safeRel == null) {
    throw ManagedAppException('${record.name} executable path is invalid. Try reinstalling it.');
  }
  final root = await _managedRootDir(dataDir);
  final appDir = Directory('${root.path}${Platform.pathSeparator}${record.id}');
  if (!await appDir.exists() || await FileSystemEntity.isLink(appDir.path)) {
    throw ManagedAppException('${record.name} is no longer installed. Tap Get to install it again.');
  }
  final exeFile = File(
    '${appDir.path}${Platform.pathSeparator}${safeRel.replaceAll('/', Platform.pathSeparator)}',
  );
  if (!await exeFile.exists() || await FileSystemEntity.isLink(exeFile.path)) {
    throw ManagedAppException('${record.name} executable is missing. Try updating or reinstalling.');
  }
  final canonicalAppDir = _normPath(await appDir.resolveSymbolicLinks());
  final canonicalExe = _normPath(await exeFile.resolveSymbolicLinks());
  final prefix = canonicalAppDir.endsWith(Platform.pathSeparator)
      ? canonicalAppDir
      : '$canonicalAppDir${Platform.pathSeparator}';
  if (!canonicalExe.startsWith(prefix)) {
    throw ManagedAppException('Refusing to launch executable outside the managed app folder.');
  }
  if (startProcess != null) {
    await startProcess(exeFile.path, exeFile.parent.path);
  } else {
    await Process.start(
      exeFile.path,
      const [],
      workingDirectory: exeFile.parent.path,
      mode: ProcessStartMode.detached,
    );
  }
}

/// Uninstalls a managed companion app from `<dataDir>/managed_apps/<appId>/`
/// and updates `registry.json` under the registry lock.
Future<void> uninstallManagedApp({
  required String appId,
  required Directory dataDir,
  required bool deleteData,
}) async {
  if (!isValidManagedAppId(appId)) {
    throw ManagedAppException('Invalid app identifier.');
  }
  final root = await _managedRootDir(dataDir);
  final canonicalRoot = _normPath(await root.resolveSymbolicLinks());
  final appDir = Directory('${root.path}${Platform.pathSeparator}$appId');
  if (await appDir.exists() && !await FileSystemEntity.isLink(appDir.path)) {
    final canonicalParent = _normPath(await appDir.parent.resolveSymbolicLinks());
    if (canonicalParent == canonicalRoot) {
      await appDir.delete(recursive: true);
    }
  }
  if (deleteData) {
    final dataRoot = Directory('${dataDir.path}${Platform.pathSeparator}managed_apps_data');
    if (await dataRoot.exists() && !await FileSystemEntity.isLink(dataRoot.path)) {
      final canonicalDataRoot = _normPath(await dataRoot.resolveSymbolicLinks());
      final appDataDir = Directory('${dataRoot.path}${Platform.pathSeparator}$appId');
      if (await appDataDir.exists() && !await FileSystemEntity.isLink(appDataDir.path)) {
        final canonicalParent = _normPath(await appDataDir.parent.resolveSymbolicLinks());
        if (canonicalParent == canonicalDataRoot) {
          await appDataDir.delete(recursive: true);
        }
      }
    }
  }
  await _withRegistryLock(() async {
    final current = await loadManagedAppsRegistry(dataDir);
    if (current.containsKey(appId)) {
      final updated = Map<String, InstalledAppRecord>.from(current)..remove(appId);
      await saveManagedAppsRegistry(dataDir, updated);
    }
  });
}

/// Queues a built-in module's local database for safe deletion on the next startup
/// BEFORE `SuiteSession.open` opens any SQLite handles (avoiding Windows OS Error 32
/// file locks and live POSIX inode leaks).
Future<void> scheduleSuiteModuleDataPurge({
  required String moduleId,
  required Directory dataDir,
  Iterable<String>? allowedIds,
}) async {
  final allowlist = (allowedIds ?? suiteApps.map((a) => a.identity.id)).toSet()..remove('brahma');
  if (!allowlist.contains(moduleId) || !isValidManagedAppId(moduleId)) {
    throw ManagedAppException('Cannot delete data for unknown or protected module.');
  }
  if (await FileSystemEntity.isLink(dataDir.path)) {
    throw ManagedAppException('Refusing to operate on symlinked data directory.');
  }
  await _withRegistryLock(() async {
    final file = File('${dataDir.path}${Platform.pathSeparator}$_pendingPurgeFileName');
    if (await FileSystemEntity.isLink(file.path)) {
      throw ManagedAppException('Refusing to overwrite symlinked purge queue.');
    }
    final existing = <String>{};
    if (await file.exists()) {
      try {
        final decoded = jsonDecode(await file.readAsString());
        if (decoded is List) {
          for (final item in decoded) {
            if (item is String && allowlist.contains(item)) existing.add(item);
          }
        }
      } on Object {
        // Reset corrupt queue file cleanly.
      }
    }
    existing.add(moduleId);
    final unique = '${DateTime.now().microsecondsSinceEpoch}.${_tempCounter++}';
    final part = File('${file.path}.$unique.part');
    await part.writeAsString(jsonEncode(existing.toList()..sort()), flush: true);
    await part.rename(file.path);
  });
}

/// Removes [moduleId] from `pending_module_purge.json` if the user re-enables
/// the module before restarting Brahma.
Future<void> cancelPendingModulePurge({required String moduleId, required Directory dataDir}) async {
  if (!isValidManagedAppId(moduleId) || await FileSystemEntity.isLink(dataDir.path)) return;
  await _withRegistryLock(() async {
    final file = File('${dataDir.path}${Platform.pathSeparator}$_pendingPurgeFileName');
    if (!await file.exists() || await FileSystemEntity.isLink(file.path)) return;
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! List) return;
      final remaining = [
        for (final item in decoded)
          if (item is String && item != moduleId) item,
      ];
      if (remaining.length == decoded.length) return;
      if (remaining.isEmpty) {
        await file.delete();
      } else {
        final unique = '${DateTime.now().microsecondsSinceEpoch}.${_tempCounter++}';
        final part = File('${file.path}.$unique.part');
        await part.writeAsString(jsonEncode(remaining), flush: true);
        await part.rename(file.path);
      }
    } on Object {
      // Ignore malformed queue file.
    }
  });
}

/// Executes any queued built-in module database deletions before `SuiteSession.open`.
Future<int> applyPendingModulePurges(Directory dataDir, {Iterable<String>? allowedIds}) async {
  if (await FileSystemEntity.isLink(dataDir.path)) return 0;
  final file = File('${dataDir.path}${Platform.pathSeparator}$_pendingPurgeFileName');
  if (!await file.exists() || await FileSystemEntity.isLink(file.path)) return 0;
  var totalDeleted = 0;
  try {
    final decoded = jsonDecode(await file.readAsString());
    if (decoded is List) {
      for (final item in decoded) {
        if (item is String && isValidManagedAppId(item) && item != 'brahma') {
          try {
            totalDeleted += await uninstallSuiteModuleData(
              moduleId: item,
              dataDir: dataDir,
              allowedIds: allowedIds,
            );
          } on Object {
            // Skip unknown or locked files without blocking startup.
          }
        }
      }
    }
  } on Object {
    // Ignore malformed queue file.
  } finally {
    if (await file.exists() && !await FileSystemEntity.isLink(file.path)) {
      await file.delete().catchError((_) => file);
    }
  }
  return totalDeleted;
}

/// Safely deletes the local SQLite database (and WAL/SHM/journal sidecars) for one
/// allowlisted built-in suite module. Never touches `brahma.sqlite` or key backups.
Future<int> uninstallSuiteModuleData({
  required String moduleId,
  required Directory dataDir,
  Iterable<String>? allowedIds,
}) async {
  final allowlist = (allowedIds ?? suiteApps.map((a) => a.identity.id)).toSet()..remove('brahma');
  if (!allowlist.contains(moduleId) || !isValidManagedAppId(moduleId)) {
    throw ManagedAppException('Cannot delete data for unknown or protected module.');
  }
  if (await FileSystemEntity.isLink(dataDir.path)) {
    throw ManagedAppException('Refusing to operate on symlinked data directory.');
  }
  final canonicalData = _normPath(await dataDir.resolveSymbolicLinks());
  var deleted = 0;
  for (final suffix in const ['.sqlite', '.sqlite-wal', '.sqlite-shm', '.sqlite-journal']) {
    final file = File('${dataDir.path}${Platform.pathSeparator}$moduleId$suffix');
    if (!await file.exists() || await FileSystemEntity.isLink(file.path)) continue;
    final canonicalParent = _normPath(await file.parent.resolveSymbolicLinks());
    if (canonicalParent != canonicalData) continue;
    await file.delete();
    deleted++;
  }
  return deleted;
}

/// Riverpod controller managing in-suite companion app installs, updates, launches, and uninstalls.
class ManagedAppsNotifier extends Notifier<ManagedAppsState> {
  final _launching = <String>{};

  @override
  ManagedAppsState build() {
    Future.microtask(_load);
    return const ManagedAppsState();
  }

  Future<void> _load() async {
    try {
      final dir = await appDataDirectory();
      final installed = await loadManagedAppsRegistry(dir);
      if (ref.mounted) {
        state = state.copyWith(loaded: true, installed: installed);
      }
    } on Object {
      if (ref.mounted) state = state.copyWith(loaded: true);
    }
  }

  void clearError(String appId) {
    if (!state.errors.containsKey(appId)) return;
    final next = Map<String, String>.from(state.errors)..remove(appId);
    state = state.copyWith(errors: next);
  }

  Future<void> installOrUpdate(
    LinkedApp app,
    LinkedReleaseInfo release, {
    bool allowUnverified = false,
  }) async {
    if (state.jobs.containsKey(app.id)) return;
    _setJob(
      app.id,
      ManagedAppJob(phase: ManagedAppPhase.downloading, message: 'Starting ${app.name}…', progress: 0),
    );
    clearError(app.id);
    try {
      final dir = await appDataDirectory();
      final client = ref.read(releasesClientProvider);
      final record = await installOrUpdateCompanionApp(
        app: app,
        release: release,
        dataDir: dir,
        client: client,
        allowUnverified: allowUnverified,
        onProgress: (job) {
          if (ref.mounted) _setJob(app.id, job);
        },
      );
      if (!ref.mounted) return;
      final nextInstalled = Map<String, InstalledAppRecord>.from(state.installed)..[app.id] = record;
      final nextJobs = Map<String, ManagedAppJob>.from(state.jobs)..remove(app.id);
      state = state.copyWith(installed: nextInstalled, jobs: nextJobs);
      ref.invalidate(storageSummaryProvider);
    } on Object catch (e) {
      if (!ref.mounted) return;
      final nextJobs = Map<String, ManagedAppJob>.from(state.jobs)..remove(app.id);
      final msg = e is ManagedAppException ? e.message : 'Could not install ${app.name}.';
      final nextErrors = Map<String, String>.from(state.errors)..[app.id] = msg;
      state = state.copyWith(jobs: nextJobs, errors: nextErrors);
    }
  }

  Future<void> launch(LinkedApp app) async {
    if (!_launching.add(app.id)) return;
    try {
      final record = state.installed[app.id];
      if (record == null) {
        throw ManagedAppException('${app.name} is not installed yet.');
      }
      final dir = await appDataDirectory();
      await launchManagedApp(record, dir);
    } finally {
      _launching.remove(app.id);
    }
  }

  Future<void> uninstallCompanion(LinkedApp app, {required bool deleteData}) async {
    if (state.jobs.containsKey(app.id)) return;
    _setJob(app.id, ManagedAppJob(phase: ManagedAppPhase.uninstalling, message: 'Uninstalling ${app.name}…'));
    clearError(app.id);
    try {
      final dir = await appDataDirectory();
      await uninstallManagedApp(appId: app.id, dataDir: dir, deleteData: deleteData);
      if (!ref.mounted) return;
      final nextInstalled = Map<String, InstalledAppRecord>.from(state.installed)..remove(app.id);
      final nextJobs = Map<String, ManagedAppJob>.from(state.jobs)..remove(app.id);
      state = state.copyWith(installed: nextInstalled, jobs: nextJobs);
      ref.invalidate(storageSummaryProvider);
    } on Object catch (e) {
      if (!ref.mounted) return;
      final nextJobs = Map<String, ManagedAppJob>.from(state.jobs)..remove(app.id);
      final msg = e is ManagedAppException ? e.message : 'Could not uninstall ${app.name}.';
      final nextErrors = Map<String, String>.from(state.errors)..[app.id] = msg;
      state = state.copyWith(jobs: nextJobs, errors: nextErrors);
    }
  }

  Future<void> uninstallSuiteModule(SuiteApp app, {required bool deleteData}) async {
    final id = app.identity.id;
    if (deleteData) {
      final dir = await appDataDirectory();
      await scheduleSuiteModuleDataPurge(moduleId: id, dataDir: dir);
    }
    await ref.read(appPrefsProvider.notifier).setEnabled(id, false);
  }

  void _setJob(String appId, ManagedAppJob job) {
    final nextJobs = Map<String, ManagedAppJob>.from(state.jobs)..[appId] = job;
    state = state.copyWith(jobs: nextJobs);
  }
}

/// Live state and actions for Brahma's in-suite App Manager.
final managedAppsProvider = NotifierProvider<ManagedAppsNotifier, ManagedAppsState>(ManagedAppsNotifier.new);
