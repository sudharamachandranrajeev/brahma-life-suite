import 'dart:convert';
import 'dart:io';

import 'package:brahma_core/brahma_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'apps.dart';

/// How long cached companion-app release metadata counts as fresh.
const linkedReleasesFresh = Duration(hours: 12);

/// How a companion app release asset is installed on the current OS.
enum CompanionAssetKind { portableZip, appImage, tarGz, windowsSetup, androidApk }

/// One verified GitHub release asset for a companion Brahma app.
class LinkedReleaseAsset {
  const LinkedReleaseAsset({required this.name, required this.url, required this.size, required this.kind});

  final String name;
  final Uri url;
  final int size;
  final CompanionAssetKind kind;

  Map<String, Object?> toJson() => {'name': name, 'url': url.toString(), 'size': size, 'kind': kind.name};

  static LinkedReleaseAsset? fromJson(Object? raw, String repo) {
    if (raw is! Map) return null;
    final name = raw['name'];
    final urlStr = raw['url'];
    final kindStr = raw['kind'];
    if (name is! String || name.isEmpty || urlStr is! String || kindStr is! String) return null;
    final url = Uri.tryParse(urlStr);
    if (url == null || !isAllowedReleaseAssetUrl(url, repo)) return null;
    final kind = CompanionAssetKind.values.where((k) => k.name == kindStr).firstOrNull;
    if (kind == null) return null;
    final size = (raw['size'] as num?)?.toInt() ?? 0;
    return LinkedReleaseAsset(name: name, url: url, size: size < 0 ? 0 : size, kind: kind);
  }
}

/// Latest GitHub release metadata for one companion app on the current OS.
class LinkedReleaseInfo {
  const LinkedReleaseInfo({
    required this.repo,
    required this.tag,
    required this.version,
    this.asset,
    this.checksumsUrl,
    this.checksumsSignatureUrl,
  });

  final String repo;
  final String tag;
  final String version;
  final LinkedReleaseAsset? asset;
  final Uri? checksumsUrl;
  final Uri? checksumsSignatureUrl;

  bool get canInstall => asset != null;

  Map<String, Object?> toJson() => {
    'repo': repo,
    'tag': tag,
    'version': version,
    if (asset != null) 'asset': asset!.toJson(),
    if (checksumsUrl != null) 'checksumsUrl': checksumsUrl.toString(),
    if (checksumsSignatureUrl != null) 'checksumsSignatureUrl': checksumsSignatureUrl.toString(),
  };

  static LinkedReleaseInfo? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final repo = raw['repo'];
    final tag = raw['tag'];
    final version = raw['version'];
    if (repo is! String || repo.isEmpty || tag is! String || tag.isEmpty || version is! String) {
      return null;
    }
    final asset = LinkedReleaseAsset.fromJson(raw['asset'], repo);
    final sumsRaw = raw['checksumsUrl'];
    Uri? sumsUrl;
    if (sumsRaw is String && sumsRaw.isNotEmpty) {
      final parsed = Uri.tryParse(sumsRaw);
      if (parsed != null && isAllowedReleaseAssetUrl(parsed, repo)) sumsUrl = parsed;
    }
    final sigRaw = raw['checksumsSignatureUrl'];
    Uri? sigUrl;
    if (sigRaw is String && sigRaw.isNotEmpty) {
      final parsed = Uri.tryParse(sigRaw);
      if (parsed != null && isAllowedReleaseAssetUrl(parsed, repo)) sigUrl = parsed;
    }
    return LinkedReleaseInfo(
      repo: repo,
      tag: tag,
      version: version,
      asset: asset,
      checksumsUrl: sumsUrl,
      checksumsSignatureUrl: sigUrl,
    );
  }
}

/// True only when [url] points to an HTTPS GitHub release asset inside [repo]
/// with no userinfo, custom port, or `..` path traversal segments.
bool isAllowedReleaseAssetUrl(Uri url, String repo) {
  if (url.scheme != 'https' ||
      url.host.toLowerCase() != 'github.com' ||
      url.userInfo.isNotEmpty ||
      url.hasPort) {
    return false;
  }
  if (url.pathSegments.contains('..')) return false;
  return url.normalizePath().path.toLowerCase().startsWith('/${repo.toLowerCase()}/releases/');
}

/// Normalizes a release tag like `v0.11.0` to `0.11.0`.
String normalizeVersionTag(String tag) => tag.trim().replaceFirst(RegExp(r'^[vV]'), '');

/// Compares two version strings (`candidate` > `current`), including pre-release suffixes.
bool isNewerReleaseVersion(String candidate, String current) {
  final a = normalizeVersionTag(candidate);
  final b = normalizeVersionTag(current);
  if (a.isEmpty || b.isEmpty || a == b) return false;
  List<int> coreParts(String v) => [
    for (final p in v.split(RegExp(r'[-+]')).first.split('.')) int.tryParse(p) ?? 0,
  ];
  final ap = coreParts(a);
  final bp = coreParts(b);
  for (var i = 0; i < ap.length || i < bp.length; i++) {
    final x = i < ap.length ? ap[i] : 0;
    final y = i < bp.length ? bp[i] : 0;
    if (x != y) return x > y;
  }
  final aPre = a.contains('-') ? a.substring(a.indexOf('-') + 1) : '';
  final bPre = b.contains('-') ? b.substring(b.indexOf('-') + 1) : '';
  if (aPre.isEmpty && bPre.isNotEmpty) return true;
  if (aPre.isNotEmpty && bPre.isEmpty) return false;
  if (aPre != bPre) return aPre.compareTo(bPre) > 0;
  return false;
}

/// Picks the best installable release asset for [os] from [assets], preferring
/// portable/managed formats inside Brahma's own apps folder.
LinkedReleaseAsset? pickCompanionAsset(List<({String name, Uri url, int size})> assets, String os) {
  LinkedReleaseAsset? firstMatch(bool Function(String lower) test, CompanionAssetKind kind) {
    for (final a in assets) {
      if (test(a.name.toLowerCase())) {
        return LinkedReleaseAsset(name: a.name, url: a.url, size: a.size, kind: kind);
      }
    }
    return null;
  }

  switch (os) {
    case 'windows':
      return firstMatch(
            (n) => n.endsWith('.zip') && n.contains('portable') && !n.endsWith('.sig'),
            CompanionAssetKind.portableZip,
          ) ??
          firstMatch(
            (n) =>
                n.endsWith('.zip') &&
                !n.contains('linux') &&
                !n.contains('macos') &&
                !n.contains('darwin') &&
                !n.contains('apple') &&
                !n.contains('android') &&
                !n.endsWith('.sig'),
            CompanionAssetKind.portableZip,
          ) ??
          firstMatch(
            (n) => n.endsWith('.exe') && n.contains('setup') && !n.endsWith('.sig'),
            CompanionAssetKind.windowsSetup,
          ) ??
          firstMatch((n) => n.endsWith('.exe') && !n.endsWith('.sig'), CompanionAssetKind.windowsSetup);
    case 'linux':
      return firstMatch((n) => n.endsWith('.appimage') && !n.endsWith('.sig'), CompanionAssetKind.appImage) ??
          firstMatch(
            (n) =>
                n.endsWith('.tar.gz') &&
                !n.contains('.app.tar.gz') &&
                !n.contains('macos') &&
                !n.contains('darwin') &&
                !n.contains('apple') &&
                !n.contains('windows') &&
                !n.contains('android') &&
                !n.endsWith('.sig'),
            CompanionAssetKind.tarGz,
          );
    case 'android':
      return firstMatch(
            (n) =>
                n.endsWith('.apk') &&
                !n.contains('-tv') &&
                !n.contains('debug') &&
                !n.endsWith('.sig') &&
                (n.contains('android.apk') ||
                    n.contains('universal') ||
                    n.contains('arm64') ||
                    n.contains('aarch64')),
            CompanionAssetKind.androidApk,
          ) ??
          firstMatch(
            (n) => n.endsWith('.apk') && !n.contains('-tv') && !n.contains('debug') && !n.endsWith('.sig'),
            CompanionAssetKind.androidApk,
          ) ??
          firstMatch(
            (n) => n.endsWith('.apk') && !n.contains('-tv') && !n.endsWith('.sig'),
            CompanionAssetKind.androidApk,
          );
    default:
      return null;
  }
}

/// Finds `SHA256SUMS.txt` or `SHA256SUMS` in a release's assets.
Uri? findChecksumsAssetUrl(List<({String name, Uri url, int size})> assets) {
  for (final a in assets) {
    final lower = a.name.toLowerCase();
    if (lower == 'sha256sums.txt' || lower == 'sha256sums') return a.url;
  }
  return null;
}

/// Finds `SHA256SUMS.txt.sig` or `SHA256SUMS.sig` in a release's assets.
Uri? findChecksumsSignatureAssetUrl(List<({String name, Uri url, int size})> assets) {
  for (final a in assets) {
    final lower = a.name.toLowerCase();
    if (lower == 'sha256sums.txt.sig' || lower == 'sha256sums.sig') return a.url;
  }
  return null;
}

/// Cached map of `owner/repo` -> newest GitHub release tag and OS asset details.
class LinkedReleaseCache {
  const LinkedReleaseCache(this.fetched, this.tags, {this.details = const {}, this.os});

  final DateTime fetched;
  final Map<String, String> tags;
  final Map<String, LinkedReleaseInfo> details;
  final String? os;

  static LinkedReleaseCache? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final fetched = DateTime.tryParse('${raw['fetched']}');
    final map = raw['tags'];
    if (fetched == null || map is! Map) return null;
    final parsedDetails = <String, LinkedReleaseInfo>{};
    final rawDetails = raw['details'];
    if (rawDetails is Map) {
      for (final e in rawDetails.entries) {
        if (e.key is String) {
          final info = LinkedReleaseInfo.fromJson(e.value);
          if (info != null) parsedDetails[e.key as String] = info;
        }
      }
    }
    return LinkedReleaseCache(
      fetched,
      {
        for (final e in map.entries)
          if (e.key is String && e.value is String && (e.value as String).isNotEmpty)
            e.key as String: e.value as String,
      },
      details: parsedDetails,
      os: raw['os'] is String ? raw['os'] as String : null,
    );
  }

  Map<String, Object?> toJson() => {
    'fetched': fetched.toUtc().toIso8601String(),
    'tags': tags,
    if (os != null) 'os': os,
    if (details.isNotEmpty) 'details': {for (final e in details.entries) e.key: e.value.toJson()},
  };
}

/// Clears the cached companion-app release metadata so the next watch of
/// [linkedReleaseDetailsProvider] fetches fresh releases from GitHub.
Future<void> clearLinkedReleasesCache(SyncedDatabase db) => db.setLocalSetting('suite.linked.releases', '');

/// Fetches the latest GitHub release tag + OS installer asset for each [LinkedApp],
/// respecting Sentinel's [updateChecksProvider] toggle and caching for 12 hours
/// in Brahma's local encrypted database.
final linkedReleaseDetailsProvider = FutureProvider<Map<String, LinkedReleaseInfo>>((ref) async {
  if (!await ref.watch(updateChecksProvider.future)) return const {};
  const key = 'suite.linked.releases';
  final db = ref.watch(coreSessionProvider).db;
  final now = DateTime.now();
  final currentOs = Platform.operatingSystem;
  LinkedReleaseCache? kept;
  final raw = await db.localSetting(key);
  if (raw != null && raw.isNotEmpty) {
    try {
      kept = LinkedReleaseCache.fromJson(jsonDecode(raw));
    } on FormatException {
      kept = null;
    }
  }
  if (kept != null &&
      kept.os == currentOs &&
      kept.details.isNotEmpty &&
      now.difference(kept.fetched) < linkedReleasesFresh) {
    return kept.details;
  }

  final http = ref.read(releasesClientProvider);
  final freshTags = <String, String>{...?kept?.tags};
  final freshDetails = <String, LinkedReleaseInfo>{if (kept?.os == currentOs) ...?kept?.details};
  final repos = [for (final a in linkedApps) ?a.repo];
  var anySucceeded = false;
  for (final repo in repos) {
    if (!ref.mounted) return freshDetails;
    final outcome = await _fetchLatestRelease(http, repo, currentOs);
    if (outcome.rateLimited) break;
    if (outcome.ok) {
      anySucceeded = true;
      if (outcome.info != null) {
        freshTags[repo] = outcome.info!.tag;
        freshDetails[repo] = outcome.info!;
      }
    }
  }
  if (anySucceeded && ref.mounted) {
    await db.setLocalSetting(
      key,
      jsonEncode(LinkedReleaseCache(now, freshTags, details: freshDetails, os: currentOs).toJson()),
    );
  }
  return freshDetails;
}, retry: (_, _) => null);

/// Backward-compatible map of `owner/repo` -> newest GitHub release tag.
final linkedReleasesProvider = FutureProvider<Map<String, String>>((ref) async {
  final details = await ref.watch(linkedReleaseDetailsProvider.future);
  return {for (final e in details.entries) e.key: e.value.tag};
}, retry: (_, _) => null);

Future<({bool ok, bool rateLimited, LinkedReleaseInfo? info})> _fetchLatestRelease(
  dynamic http,
  String repo,
  String os,
) async {
  try {
    final uri = Uri.https('api.github.com', '/repos/$repo/releases', {'per_page': '5'});
    final res = await http
        .get(uri, headers: const {'Accept': 'application/vnd.github+json', 'User-Agent': 'Brahma'})
        .timeout(const Duration(seconds: 15));
    if (res.statusCode == 403 || res.statusCode == 429) {
      return (ok: false, rateLimited: true, info: null);
    }
    if (res.statusCode == 404) return (ok: true, rateLimited: false, info: null);
    if (res.statusCode != 200) return (ok: false, rateLimited: false, info: null);
    final list = jsonDecode(utf8.decode(res.bodyBytes as List<int>));
    if (list is! List || list.isEmpty) return (ok: true, rateLimited: false, info: null);

    Map<Object?, Object?>? chosen;
    String? chosenVersion;
    for (final item in list) {
      if (item is! Map || item['draft'] == true) continue;
      final tag = '${item['tag_name'] ?? ''}'.trim();
      final ver = normalizeVersionTag(tag);
      if (ver.isEmpty) continue;
      if (chosenVersion == null || isNewerReleaseVersion(ver, chosenVersion)) {
        chosen = item;
        chosenVersion = ver;
      }
    }
    if (chosen == null || chosenVersion == null) {
      return (ok: true, rateLimited: false, info: null);
    }

    final tag = '${chosen['tag_name']}'.trim();
    final assets = <({String name, Uri url, int size})>[];
    for (final a in chosen['assets'] is List ? chosen['assets'] as List : const []) {
      if (a is! Map) continue;
      final name = '${a['name'] ?? ''}'.trim();
      final url = Uri.tryParse('${a['browser_download_url'] ?? ''}');
      if (name.isEmpty || url == null || !isAllowedReleaseAssetUrl(url, repo)) continue;
      assets.add((name: name, url: url, size: (a['size'] as num?)?.toInt() ?? 0));
    }

    return (
      ok: true,
      rateLimited: false,
      info: LinkedReleaseInfo(
        repo: repo,
        tag: tag,
        version: chosenVersion,
        asset: pickCompanionAsset(assets, os),
        checksumsUrl: findChecksumsAssetUrl(assets),
        checksumsSignatureUrl: findChecksumsSignatureAssetUrl(assets),
      ),
    );
  } on Object {
    return (ok: false, rateLimited: false, info: null);
  }
}
