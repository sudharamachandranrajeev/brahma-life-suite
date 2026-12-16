import 'dart:convert';

import 'package:brahma_core/brahma_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Maximum number of recent Quick Search queries remembered on this device.
const maxRecentSearches = 6;
const _maxQueryLength = 64;
final _controlChars = RegExp(r'[\x00-\x1F\x7F]');

/// Sanitizes and deduplicates a list of recent search queries (case-insensitive).
List<String> sanitizeRecentSearches(Iterable<Object?> raw) {
  final seenLower = <String>{};
  final out = <String>[];
  var inspected = 0;
  for (final item in raw) {
    if (inspected++ >= 64 || out.length >= maxRecentSearches) break;
    if (item is! String) continue;
    final clean = item.trim();
    if (clean.isEmpty || clean.length > _maxQueryLength || _controlChars.hasMatch(clean)) continue;
    if (seenLower.add(clean.toLowerCase())) out.add(clean);
  }
  return out;
}

/// Persists recent Quick Search queries in Brahma's local encrypted database.
class RecentSearchesNotifier extends AsyncNotifier<List<String>> {
  static const _key = 'suite.quick_search.recent.v1';
  Future<void> _queue = Future<void>.value();

  Future<T> _serialized<T>(Future<T> Function() action) {
    final run = _queue.then((_) => action());
    _queue = run.then<void>((_) {}, onError: (_) {});
    return run;
  }

  @override
  Future<List<String>> build() async {
    final saved = await ref.watch(coreSessionProvider).db.localSetting(_key);
    if (saved == null || saved.isEmpty || saved.length > 8192) return const [];
    try {
      final decoded = jsonDecode(saved);
      if (decoded is! List) return const [];
      return sanitizeRecentSearches(decoded);
    } on FormatException {
      return const [];
    }
  }

  Future<List<String>> _current() async {
    if (state case AsyncData(:final value)) return value;
    return await future;
  }

  Future<void> record(String rawQuery) => _serialized(() async {
    if (!ref.mounted) return;
    final clean = rawQuery.trim();
    if (clean.isEmpty || clean.length > _maxQueryLength || _controlChars.hasMatch(clean)) return;
    final cur = await _current();
    if (!ref.mounted) return;
    final lower = clean.toLowerCase();
    final next = <String>[
      clean,
      for (final existing in cur)
        if (existing.toLowerCase() != lower) existing,
    ].take(maxRecentSearches).toList();
    await ref.read(coreSessionProvider).db.setLocalSetting(_key, jsonEncode(next));
    if (ref.mounted) state = AsyncData(next);
  });

  Future<void> remove(String query) => _serialized(() async {
    if (!ref.mounted) return;
    final cur = await _current();
    if (!ref.mounted) return;
    final lower = query.trim().toLowerCase();
    final next = [
      for (final existing in cur)
        if (existing.toLowerCase() != lower) existing,
    ];
    if (next.length == cur.length) return;
    await ref.read(coreSessionProvider).db.setLocalSetting(_key, jsonEncode(next));
    if (ref.mounted) state = AsyncData(next);
  });

  Future<void> clear() => _serialized(() async {
    if (!ref.mounted) return;
    await _current();
    if (!ref.mounted) return;
    await ref.read(coreSessionProvider).db.setLocalSetting(_key, '[]');
    if (ref.mounted) state = const AsyncData([]);
  });
}

final recentSearchesProvider = AsyncNotifierProvider<RecentSearchesNotifier, List<String>>(
  RecentSearchesNotifier.new,
);
