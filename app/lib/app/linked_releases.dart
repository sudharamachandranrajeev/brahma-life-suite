import 'dart:convert';

import 'package:brahma_core/brahma_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'apps.dart';

/// How long cached linked-app release tags count as fresh.
const linkedReleasesFresh = Duration(hours: 12);

/// Cached map of `owner/repo` -> newest GitHub release tag (e.g. `v0.1.0`).
class LinkedReleaseCache {
  const LinkedReleaseCache(this.fetched, this.tags);

  final DateTime fetched;
  final Map<String, String> tags;

  static LinkedReleaseCache? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final fetched = DateTime.tryParse('${raw['fetched']}');
    final map = raw['tags'];
    if (fetched == null || map is! Map) return null;
    return LinkedReleaseCache(fetched, {
      for (final e in map.entries)
        if (e.key is String && e.value is String && (e.value as String).isNotEmpty)
          e.key as String: e.value as String,
    });
  }

  Map<String, Object?> toJson() => {'fetched': fetched.toUtc().toIso8601String(), 'tags': tags};
}

/// Fetches the latest GitHub release tag for each [LinkedApp] with a [LinkedApp.repo],
/// respecting Sentinel's [updateChecksProvider] toggle and caching for 12 hours
/// in Brahma's local encrypted database.
final linkedReleasesProvider = FutureProvider<Map<String, String>>((ref) async {
  if (!await ref.watch(updateChecksProvider.future)) return const {};
  const key = 'suite.linked.releases';
  final db = ref.watch(coreSessionProvider).db;
  final now = DateTime.now();
  LinkedReleaseCache? kept;
  final raw = await db.localSetting(key);
  if (raw != null && raw.isNotEmpty) {
    try {
      kept = LinkedReleaseCache.fromJson(jsonDecode(raw));
    } on FormatException {
      kept = null;
    }
  }
  if (kept != null && now.difference(kept.fetched) < linkedReleasesFresh) {
    return kept.tags;
  }

  final http = ref.read(releasesClientProvider);
  final fresh = <String, String>{...?kept?.tags};
  final repos = [for (final a in linkedApps) ?a.repo];
  var anySucceeded = false;
  for (final repo in repos) {
    if (!ref.mounted) return fresh;
    final outcome = await _fetchLatestTag(http, repo);
    if (outcome.rateLimited) break;
    if (outcome.ok) {
      anySucceeded = true;
      if (outcome.tag != null) fresh[repo] = outcome.tag!;
    }
  }
  if (anySucceeded && ref.mounted) {
    await db.setLocalSetting(key, jsonEncode(LinkedReleaseCache(now, fresh).toJson()));
  }
  return fresh;
}, retry: (_, _) => null);

Future<({bool ok, bool rateLimited, String? tag})> _fetchLatestTag(dynamic http, String repo) async {
  try {
    final uri = Uri.https('api.github.com', '/repos/$repo/releases', {'per_page': '1'});
    final res = await http
        .get(uri, headers: const {'Accept': 'application/vnd.github+json', 'User-Agent': 'Brahma'})
        .timeout(const Duration(seconds: 15));
    if (res.statusCode == 403 || res.statusCode == 429) {
      return (ok: false, rateLimited: true, tag: null);
    }
    if (res.statusCode == 404) return (ok: true, rateLimited: false, tag: null);
    if (res.statusCode != 200) return (ok: false, rateLimited: false, tag: null);
    final list = jsonDecode(utf8.decode(res.bodyBytes as List<int>));
    if (list is! List || list.isEmpty) return (ok: true, rateLimited: false, tag: null);
    final first = list.first;
    if (first is Map && first['draft'] != true && first['tag_name'] is String) {
      final tag = (first['tag_name'] as String).trim();
      return (ok: true, rateLimited: false, tag: tag.isEmpty ? null : tag);
    }
    return (ok: true, rateLimited: false, tag: null);
  } on Object {
    // Offline or timeout: show no badge rather than failing Home.
    return (ok: false, rateLimited: false, tag: null);
  }
}
