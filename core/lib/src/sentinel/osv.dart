import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../ui/widgets.dart' show Status;
import 'core_checks.dart' show releasesClientProvider;
import 'releases.dart' show CheckFailed;
import 'sentinel.dart';

/// Sentinel's OSV.dev software advisory check: queries Google's Open Source
/// Vulnerabilities (OSV) batch API once a day for known flaws in core
/// libraries bundled with Brahma (such as `sqlite3`, `drift`, `cryptography`,
/// and `http`). Controlled by [osvWatchProvider] (on by default).

const osvBatchUrl = 'https://api.osv.dev/v1/querybatch';

/// How long a fetched OSV result counts as fresh.
const osvFresh = Duration(hours: 24);

/// One bundled package to check against OSV.dev.
class OsvPackage {
  const OsvPackage({required this.ecosystem, required this.name, required this.version});
  final String ecosystem;
  final String name;
  final String version;
}

/// Core runtime libraries bundled in Brahma apps.
const defaultOsvPackages = <OsvPackage>[
  OsvPackage(ecosystem: 'Pub', name: 'sqlite3', version: '3.8.0'),
  OsvPackage(ecosystem: 'Pub', name: 'drift', version: '2.35.3'),
  OsvPackage(ecosystem: 'Pub', name: 'cryptography', version: '2.9.0'),
  OsvPackage(ecosystem: 'Pub', name: 'http', version: '1.6.0'),
];

/// Overrideable list of packages to check.
final osvPackagesProvider = Provider<List<OsvPackage>>((_) => defaultOsvPackages);

/// One OSV advisory affecting a bundled package.
class OsvAdvisory {
  const OsvAdvisory({required this.id, required this.package, this.modified});

  /// Advisory id (e.g. `GHSA-...` or `CVE-...`).
  final String id;

  /// Bundled package name (e.g. `sqlite3`).
  final String package;

  /// ISO-8601 timestamp when OSV last updated the advisory, if provided.
  final String? modified;

  static OsvAdvisory? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final pkg = raw['package'];
    if (id is! String || id.isEmpty || pkg is! String || pkg.isEmpty) return null;
    return OsvAdvisory(
      id: id,
      package: pkg,
      modified: raw['modified'] is String ? raw['modified'] as String : null,
    );
  }

  Map<String, Object?> toJson() => {'id': id, 'package': package, if (modified != null) 'modified': modified};
}

/// Cached OSV batch check result.
class OsvReport {
  const OsvReport(this.fetched, this.advisories);
  final DateTime fetched;
  final List<OsvAdvisory> advisories;

  static OsvReport? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final fetched = DateTime.tryParse('${raw['fetched']}');
    final list = raw['advisories'];
    if (fetched == null || list is! List) return null;
    return OsvReport(fetched, [for (final a in list) ?OsvAdvisory.fromJson(a)]);
  }

  Map<String, Object?> toJson() => {
    'fetched': fetched.toUtc().toIso8601String(),
    'advisories': [for (final a in advisories) a.toJson()],
  };
}

/// Parses an OSV.dev `/v1/querybatch` JSON body against the queried [packages].
List<OsvAdvisory> parseOsvBatch(Object? raw, List<OsvPackage> packages) {
  final results = raw is Map ? raw['results'] : null;
  if (results is! List || results.length != packages.length) {
    throw const FormatException('Not an OSV batch response');
  }
  final seen = <String>{};
  final out = <OsvAdvisory>[];
  for (var i = 0; i < packages.length; i++) {
    final entry = results[i];
    final vulns = entry is Map ? entry['vulns'] : null;
    if (vulns is! List) continue;
    final pkgName = packages[i].name;
    for (final v in vulns) {
      if (v is! Map || v['id'] is! String) continue;
      final id = (v['id'] as String).trim();
      if (id.isEmpty || !seen.add('$pkgName:$id')) continue;
      out.add(
        OsvAdvisory(
          id: id,
          package: pkgName,
          modified: v['modified'] is String ? v['modified'] as String : null,
        ),
      );
    }
  }
  out.sort((a, b) => (b.modified ?? '').compareTo(a.modified ?? ''));
  return out;
}

/// Whether Sentinel checks OSV.dev for known library advisories (on by default).
class OsvWatch extends AsyncNotifier<bool> {
  static const _key = 'sentinel.osv';

  @override
  Future<bool> build() async => await ref.watch(coreSessionProvider).db.localSetting(_key) != 'off';

  Future<void> set(bool on) async {
    state = AsyncData(on);
    await ref.read(coreSessionProvider).db.setLocalSetting(_key, on ? 'on' : 'off');
  }
}

final osvWatchProvider = AsyncNotifierProvider<OsvWatch, bool>(OsvWatch.new);

/// Queries OSV.dev once for [osvPackagesProvider]. Tests override this.
final osvFeedProvider = FutureProvider<OsvReport>((ref) async {
  final packages = ref.read(osvPackagesProvider);
  final payload = jsonEncode({
    'queries': [
      for (final p in packages)
        {
          'version': p.version,
          'package': {'name': p.name, 'ecosystem': p.ecosystem},
        },
    ],
  });
  try {
    final res = await ref
        .read(releasesClientProvider)
        .post(
          Uri.parse(osvBatchUrl),
          headers: const {'Content-Type': 'application/json', 'User-Agent': 'Brahma'},
          body: payload,
        )
        .timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) throw CheckFailed('OSV.dev answered ${res.statusCode}');
    final decoded = jsonDecode(utf8.decode(res.bodyBytes));
    return OsvReport(DateTime.now(), parseOsvBatch(decoded, packages));
  } on CheckFailed {
    rethrow;
  } on Object catch (e) {
    throw CheckFailed('Could not reach osv.dev ($e)');
  }
}, retry: (_, _) => null);

const _osvCacheKey = 'sentinel.osv.cache';

/// Forces a fresh OSV.dev advisory check, surfacing errors to the caller while
/// preserving any cached offline copy if the refresh fails.
Future<void> refreshOsvFeed(WidgetRef ref) async {
  if (!await ref.read(osvWatchProvider.future)) return;
  if (!ref.context.mounted) return;
  final db = ref.read(coreSessionProvider).db;
  ref.invalidate(osvFeedProvider);
  final fresh = await ref.read(osvFeedProvider.future);
  await db.setLocalSetting(_osvCacheKey, jsonEncode(fresh.toJson()));
  if (!ref.context.mounted) return;
  ref.invalidate(osvReportProvider);
  await ref.read(osvReportProvider.future);
}

/// Cached OSV report: uses the kept copy while fresh; never poisons cache on error.
final osvReportProvider = FutureProvider<OsvReport?>((ref) async {
  if (!await ref.watch(osvWatchProvider.future)) return null;
  const key = _osvCacheKey;
  final db = ref.watch(coreSessionProvider).db;
  OsvReport? kept;
  final saved = await db.localSetting(key);
  if (saved != null && saved.isNotEmpty) {
    try {
      kept = OsvReport.fromJson(jsonDecode(saved));
    } on FormatException {
      kept = null;
    }
  }
  if (kept != null && DateTime.now().difference(kept.fetched) < osvFresh) return kept;
  try {
    final fresh = await ref.read(osvFeedProvider.future);
    if (ref.mounted) {
      await db.setLocalSetting(key, jsonEncode(fresh.toJson()));
    }
    return fresh;
  } on Object {
    if (kept != null) return kept;
    rethrow;
  }
}, retry: (_, _) => null);

/// Turns OSV advisories into plain-English Sentinel findings.
List<Finding> osvFindings(List<OsvAdvisory> advisories) {
  if (advisories.isEmpty) return const [];
  final sortedIds = [for (final a in advisories) a.id]..sort();
  final distinctLibs = {for (final a in advisories) a.package}.length;
  final ids = [for (final a in advisories.take(3)) '${a.package} (${a.id})'];
  final more = advisories.length > 3 ? ', and ${advisories.length - 3} more' : '';
  return [
    Finding(
      // Includes every active advisory id so a new CVE is never hidden by an older snooze.
      id: 'osv.${sortedIds.join(',')}',
      status: Status.warning,
      title: distinctLibs == 1
          ? 'A bundled library has a known security advisory'
          : '$distinctLibs bundled libraries have known security advisories',
      why:
          'Google\'s Open Source Vulnerabilities database (OSV.dev) lists: '
          '${ids.join('; ')}$more.',
      steps:
          'Check for a newer Brahma release under Sentinel. Updating Brahma updates its '
          'bundled libraries automatically.',
    ),
  ];
}

/// Checks bundled core libraries against OSV.dev.
final osvCheck = SecurityCheck(
  id: 'osv',
  title: 'Library advisories',
  findings: FutureProvider((ref) async {
    final report = await ref.watch(osvReportProvider.future);
    if (report == null) return const [];
    return osvFindings(report.advisories);
  }, retry: (_, _) => null),
);
