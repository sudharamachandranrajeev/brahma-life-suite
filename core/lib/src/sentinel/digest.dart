import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../dates.dart';

/// How often Sentinel reminds the user to review their security posture.
enum SentinelDigestCadence { daily, weekly }

/// Stored preferences for Sentinel's scheduled in-app security digest banner.
class SentinelDigestPrefs {
  const SentinelDigestPrefs({
    this.enabled = true,
    this.cadence = SentinelDigestCadence.weekly,
    this.lastReviewed,
  });

  final bool enabled;
  final SentinelDigestCadence cadence;

  /// ISO-8601 date (`YYYY-MM-DD`) when the user last reviewed or dismissed a digest.
  final String? lastReviewed;

  int get intervalDays => cadence == SentinelDigestCadence.daily ? 1 : 7;

  /// True when reminders are on and [intervalDays] have elapsed since [lastReviewed].
  bool isDue({DateTime? now}) {
    if (!enabled) return false;
    final last = lastReviewed;
    if (last == null || last.isEmpty || !isValidIsoDate(last)) return true;
    final parsed = DateTime.parse(last);
    final ref = now ?? DateTime.now();
    final todayCal = DateTime.utc(ref.year, ref.month, ref.day);
    final lastCal = DateTime.utc(parsed.year, parsed.month, parsed.day);
    return todayCal.difference(lastCal).inDays >= intervalDays;
  }

  Map<String, Object?> toJson() => {
    'enabled': enabled,
    'cadence': cadence.name,
    'lastReviewed': lastReviewed,
  };

  static SentinelDigestPrefs fromJson(Object? raw) {
    if (raw is! Map) return const SentinelDigestPrefs();
    final enabled = raw['enabled'] is bool ? raw['enabled'] as bool : true;
    final cadenceName = raw['cadence'];
    final cadence = cadenceName == SentinelDigestCadence.daily.name
        ? SentinelDigestCadence.daily
        : SentinelDigestCadence.weekly;
    final last = raw['lastReviewed'] is String ? raw['lastReviewed'] as String : null;
    return SentinelDigestPrefs(enabled: enabled, cadence: cadence, lastReviewed: last);
  }
}

/// Persists [SentinelDigestPrefs] in local encrypted device settings.
class SentinelDigestNotifier extends AsyncNotifier<SentinelDigestPrefs> {
  static const _key = 'sentinel.digest.prefs';
  Future<void> _queue = Future<void>.value();

  Future<T> _serialized<T>(Future<T> Function() action) {
    final run = _queue.then((_) => action());
    _queue = run.then<void>((_) {}, onError: (_) {});
    return run;
  }

  @override
  Future<SentinelDigestPrefs> build() async {
    final saved = await ref.watch(coreSessionProvider).db.localSetting(_key);
    if (saved == null || saved.isEmpty) return const SentinelDigestPrefs();
    try {
      return SentinelDigestPrefs.fromJson(jsonDecode(saved));
    } on FormatException {
      return const SentinelDigestPrefs();
    }
  }

  Future<SentinelDigestPrefs> _current() async => state.value ?? await future;

  Future<void> _save(SentinelDigestPrefs next) async {
    if (!ref.mounted) return;
    await ref.read(coreSessionProvider).db.setLocalSetting(_key, jsonEncode(next.toJson()));
    if (ref.mounted) state = AsyncData(next);
  }

  Future<void> setEnabled(bool enabled) => _serialized(() async {
    if (!ref.mounted) return;
    final cur = await _current();
    await _save(SentinelDigestPrefs(enabled: enabled, cadence: cur.cadence, lastReviewed: cur.lastReviewed));
  });

  Future<void> setCadence(SentinelDigestCadence cadence) => _serialized(() async {
    if (!ref.mounted) return;
    final cur = await _current();
    await _save(SentinelDigestPrefs(enabled: cur.enabled, cadence: cadence, lastReviewed: cur.lastReviewed));
  });

  Future<void> setPrefs({required bool enabled, required SentinelDigestCadence cadence}) =>
      _serialized(() async {
        if (!ref.mounted) return;
        final cur = await _current();
        await _save(SentinelDigestPrefs(enabled: enabled, cadence: cadence, lastReviewed: cur.lastReviewed));
      });

  Future<void> markReviewed({DateTime? now}) => _serialized(() async {
    if (!ref.mounted) return;
    final cur = await _current();
    final day = now != null ? isoDate(now) : today();
    await _save(SentinelDigestPrefs(enabled: cur.enabled, cadence: cur.cadence, lastReviewed: day));
  });
}

final sentinelDigestProvider = AsyncNotifierProvider<SentinelDigestNotifier, SentinelDigestPrefs>(
  SentinelDigestNotifier.new,
);
