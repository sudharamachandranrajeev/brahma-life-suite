import 'dart:convert';

import 'package:flutter/widgets.dart' show BuildContext;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../dates.dart';
import '../ui/widgets.dart' show Status;
import 'core_checks.dart';

/// Sentinel, Brahma's security watch. Each [SecurityCheck] looks at one
/// thing (sync, updates, an app's tokens) and reports what needs attention
/// as [Finding]s; the Sentinel page lists them, with a fix where there is
/// one. Nothing is changed unless the user taps that fix.

/// A fix the user can apply with one tap.
class QuickFix {
  const QuickFix(this.label, this.run);

  /// The button, e.g. "Sync now".
  final String label;

  /// Gets a context to ask with (a dialog) and the ref to change things.
  final Future<void> Function(BuildContext context, WidgetRef ref) run;
}

/// One thing that needs attention.
class Finding {
  const Finding({
    required this.id,
    required this.status,
    required this.title,
    required this.why,
    this.steps,
    this.fix,
  });

  /// Stable across runs, so a snooze outlasts a restart, e.g. 'sync.stale'.
  final String id;

  /// [Status.info], [Status.warning], [Status.serious] or [Status.critical].
  /// Info is worth knowing but not counted as something to fix.
  final Status status;
  final String title;

  /// What the risk is, in plain words.
  final String why;

  /// What to do about it, when there is no [fix] or as well as one.
  final String? steps;
  final QuickFix? fix;
}

/// One check. [findings] is a provider, so each check decides what it
/// watches and how often it runs: a network check once per start, a sync
/// check whenever sync changes. A check that throws shows as an info
/// finding, so a broken check is seen rather than read as all clear.
class SecurityCheck {
  const SecurityCheck({required this.id, required this.title, required this.findings});
  final String id;

  /// What is checked, e.g. "Updates".
  final String title;
  final FutureProvider<List<Finding>> findings;
}

/// Every check that runs: core's, plus the app's own. The suite app adds
/// each hosted app's [SuiteApp.securityChecks].
final sentinelChecksProvider = Provider<List<SecurityCheck>>((ref) => coreChecks);

/// What the checks found, most severe first, without snoozed findings.
class SentinelReport {
  const SentinelReport(
    this.findings, {
    required this.checking,
    required this.snoozed,
    this.byCheck = const {},
    this.snoozedFindings = const [],
  });
  final List<Finding> findings;

  /// Active (non-snoozed) findings grouped by [SecurityCheck.id].
  final Map<String, List<Finding>> byCheck;

  /// Findings currently hidden by an active snooze.
  final List<Finding> snoozedFindings;

  /// Some checks have not finished yet.
  final bool checking;

  /// How many findings are snoozed and hidden.
  final int snoozed;

  /// The findings worth acting on (all but info).
  List<Finding> get toFix => [
    for (final f in findings)
      if (f.status != Status.info) f,
  ];

  /// The most severe status of [toFix], or [Status.good] when there is none.
  Status get status => toFix.firstOrNull?.status ?? Status.good;

  /// Active actionable findings for the given [checkIds].
  List<Finding> actionableFor(Iterable<String> checkIds) => [
    for (final id in checkIds)
      for (final f in byCheck[id] ?? const <Finding>[])
        if (f.status != Status.info) f,
  ];

  /// Most severe actionable status for [checkIds], or [Status.good] when clear.
  Status statusFor(Iterable<String> checkIds) {
    final hits = actionableFor(checkIds);
    if (hits.isEmpty) return Status.good;
    hits.sort((a, b) => _order.indexOf(a.status).compareTo(_order.indexOf(b.status)));
    return hits.first.status;
  }
}

const _order = [Status.critical, Status.serious, Status.warning, Status.info];

final sentinelProvider = Provider<SentinelReport>((ref) {
  final snoozes = ref.watch(snoozesProvider).value ?? const {};
  final now = today();
  var checking = false, snoozed = 0;
  final shown = <Finding>[];
  final hidden = <Finding>[];
  final byCheck = <String, List<Finding>>{};
  for (final check in ref.watch(sentinelChecksProvider)) {
    final v = ref.watch(check.findings);
    final raw = <Finding>[];
    if (v.hasValue) {
      raw.addAll(v.value!);
    } else if (v.hasError) {
      raw.add(
        Finding(
          id: '${check.id}.failed',
          status: Status.info,
          title: 'Could not check: ${check.title}',
          why: describeError(v.error!),
          steps:
              'Usually the connection: Sentinel tries again when this page opens. Nothing is wrong '
              'with your data.',
        ),
      );
    } else {
      checking = true;
    }
    final checkShown = <Finding>[];
    for (final f in raw) {
      final until = snoozes[f.id];
      if (until != null && isValidIsoDate(until) && until.compareTo(now) > 0) {
        snoozed++;
        hidden.add(f);
      } else {
        shown.add(f);
        checkShown.add(f);
      }
    }
    checkShown.sort((a, b) => _order.indexOf(a.status).compareTo(_order.indexOf(b.status)));
    byCheck[check.id] = checkShown;
  }
  shown.sort((a, b) => _order.indexOf(a.status).compareTo(_order.indexOf(b.status)));
  hidden.sort((a, b) => _order.indexOf(a.status).compareTo(_order.indexOf(b.status)));
  return SentinelReport(
    shown,
    checking: checking,
    snoozed: snoozed,
    byCheck: byCheck,
    snoozedFindings: hidden,
  );
});

/// Runs every check again.
void recheck(WidgetRef ref) {
  for (final check in ref.read(sentinelChecksProvider)) {
    ref.invalidate(check.findings);
  }
}

/// Snoozed findings by id, each with the day it shows again. Kept on this
/// device only, like the findings themselves.
class Snoozes extends AsyncNotifier<Map<String, String>> {
  static const _key = 'sentinel.snoozed';
  static const maxEntries = 128;
  static const _maxInspectedEntries = 512;
  static const _maxIdLength = 128;
  static const _maxStoredBytes = 32768;
  static final _controlChars = RegExp(r'[\x00-\x1F\x7F]');
  Future<void> _queue = Future<void>.value();

  Future<T> _serialized<T>(Future<T> Function() action) {
    final run = _queue.then((_) => action());
    _queue = run.then<void>((_) {}, onError: (_) {});
    return run;
  }

  static bool _isValidId(String id) =>
      id.isNotEmpty && id.length <= _maxIdLength && !_controlChars.hasMatch(id);

  static Map<String, String> _pruneActive(Map<String, String> source, String now) => {
    for (final e in source.entries)
      if (_isValidId(e.key) && isValidIsoDate(e.value) && e.value.compareTo(now) > 0) e.key: e.value,
  };

  @override
  Future<Map<String, String>> build() async {
    final saved = await ref.watch(coreSessionProvider).db.localSetting(_key);
    if (saved == null || saved.isEmpty || saved.length > _maxStoredBytes) return const {};
    try {
      final decoded = jsonDecode(saved);
      if (decoded is! Map) return const {};
      final now = today();
      final out = <String, String>{};
      var inspected = 0;
      for (final entry in decoded.entries) {
        if (inspected++ >= _maxInspectedEntries || out.length >= maxEntries) break;
        final k = entry.key;
        final v = entry.value;
        if (k is! String || v is! String) continue;
        final id = k.trim();
        if (!_isValidId(id) || !isValidIsoDate(v)) continue;
        if (v.compareTo(now) > 0) out[id] = v;
      }
      return out;
    } on FormatException {
      return const {};
    }
  }

  Future<Map<String, String>> _current() async {
    if (state case AsyncData(:final value)) return value;
    return await future;
  }

  Future<void> _persist(Map<String, String> next) async {
    if (!ref.mounted) return;
    final encoded = jsonEncode(next);
    if (encoded.length > _maxStoredBytes) {
      throw StateError('Snoozed checks list exceeds maximum storage size');
    }
    await ref.read(coreSessionProvider).db.setLocalSetting(_key, encoded);
    if (ref.mounted) state = AsyncData(next);
  }

  Future<void> snooze(String id, {int days = 30}) => _serialized(() async {
    if (!ref.mounted) return;
    final cleanId = id.trim();
    if (!_isValidId(cleanId)) return;
    final cur = await _current();
    if (!ref.mounted) return;
    final now = today();
    final next = _pruneActive(cur, now);
    final clampedDays = days.clamp(1, 365);
    next[cleanId] = addDays(now, clampedDays);
    // Enforce entry cap by evicting earliest-expiring entries if needed.
    while (next.length > maxEntries) {
      final earliest = next.entries.reduce((a, b) => a.value.compareTo(b.value) <= 0 ? a : b).key;
      next.remove(earliest);
    }
    await _persist(next);
  });

  /// Restores a single snoozed finding by [id] so it shows again immediately.
  Future<void> unsnooze(String id) => _serialized(() async {
    if (!ref.mounted) return;
    final cleanId = id.trim();
    if (cleanId.isEmpty) return;
    final cur = await _current();
    if (!ref.mounted) return;
    final next = _pruneActive(cur, today());
    final removed = next.remove(cleanId) != null;
    if (!removed && next.length == cur.length) return;
    await _persist(next);
  });

  /// Shows every snoozed finding again.
  Future<void> restore() => _serialized(() async {
    if (!ref.mounted) return;
    final cur = await _current();
    if (!ref.mounted || cur.isEmpty) return;
    await _persist(const {});
  });
}

final snoozesProvider = AsyncNotifierProvider<Snoozes, Map<String, String>>(Snoozes.new);
