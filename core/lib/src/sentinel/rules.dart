import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

import '../app/providers.dart';
import '../dates.dart' show isoDate;
import '../db/synced_database.dart';
import '../ui/widgets.dart' show Status;
import 'core_checks.dart' show releasesClientProvider;
import 'releases.dart' show CheckFailed, isNewerVersion;
import 'sentinel.dart';

/// Sentinel's rules file: advisories the Brahma maintainers publish between
/// releases ("Artha below 0.2.0 sends ... : update"), in sentinel/rules.json
/// of the brahma repository, signed with an Ed25519 key that never leaves
/// the maintainer's machine (scripts/sign-rules.ts). A device trusts only
/// what verifies against [rulesPublicKey], so neither GitHub nor the user's
/// sync server, which relays the file for synced devices, can change it.

/// The public half of the rules signing key.
const rulesPublicKey = 'ta/VHytnMj2bUMTwDHpP5i0NGy2PYXle1MOGE2krkdc=';

const rulesUrl =
    'https://raw.githubusercontent.com/sudharamachandranrajeev/brahma-life-suite/main/sentinel/rules.json';

/// How long a fetched rules file counts as fresh.
const rulesFresh = Duration(hours: 12);

/// Days since this device last verified signed rules before Sentinel warns.
const staleRulesDays = 30;

const _rulesCacheKey = 'sentinel.rules';
const _maxRulesCacheBytes = 512 * 1024;

/// One maintainer advisory.
class Advisory {
  const Advisory({
    required this.id,
    required this.status,
    required this.title,
    required this.why,
    this.apps = const [],
    this.below,
    this.steps,
  });

  final String id;

  /// App ids it concerns ([AppIdentity.id]); empty for every app.
  final List<String> apps;

  /// Only versions older than this; null for every version.
  final String? below;
  final Status status;
  final String title, why;
  final String? steps;

  static Advisory? fromJson(Object? j) {
    if (j is! Map) return null;
    final id = j['id'], title = j['title'], why = j['why'];
    if (id is! String || id.isEmpty || title is! String || why is! String) return null;
    return Advisory(
      id: id,
      apps: [for (final a in j['apps'] is List ? j['apps'] as List : const []) '$a'],
      below: j['below'] is String ? j['below'] as String : null,
      status: Status.values.firstWhere((s) => s.name == j['status'], orElse: () => Status.warning),
      title: title,
      why: why,
      steps: j['steps'] is String ? j['steps'] as String : null,
    );
  }

  bool concerns(String app, String version) =>
      (apps.isEmpty || apps.contains(app)) && (below == null || isNewerVersion(below!, version));
}

/// A rules file that verified.
class SentinelRules {
  const SentinelRules(this.issued, this.expires, this.advisories, {this.fetchedAt});
  final DateTime issued;
  final DateTime? expires;
  final List<Advisory> advisories;

  /// When this device last fetched and verified the signed rules file, if known.
  final DateTime? fetchedAt;
}

/// Public Ed25519 key used to verify Sentinel rules. Tests may override this
/// with a test keypair; production always uses [rulesPublicKey].
@visibleForTesting
final rulesPublicKeyProvider = Provider<String>((_) => rulesPublicKey);

/// Checks [sig] (base64 Ed25519 over the exact bytes of [text]) and reads
/// the file. Throws [CheckFailed] when it is not the maintainers' own, has
/// expired, or is older than [notBefore] (an old file replayed).
Future<SentinelRules> verifyRules(
  String text,
  String sig, {
  required DateTime now,
  DateTime? notBefore,
  String publicKey = rulesPublicKey,
}) async {
  final bool ok;
  try {
    ok = await Ed25519().verify(
      utf8.encode(text),
      signature: Signature(
        base64.decode(sig.trim()),
        publicKey: SimplePublicKey(base64.decode(publicKey), type: KeyPairType.ed25519),
      ),
    );
  } on FormatException {
    throw CheckFailed('The rules file\'s signature is not readable');
  }
  if (!ok) throw CheckFailed('The rules file is not signed by Brahma\'s maintainers');
  final j = jsonDecode(text);
  final issued = j is Map ? DateTime.tryParse('${j['issued']}') : null;
  if (j is! Map || issued == null || j['advisories'] is! List) {
    throw CheckFailed('The rules file is malformed');
  }
  final expires = DateTime.tryParse('${j['expires']}');
  if (expires != null && expires.isBefore(now)) throw CheckFailed('The rules file has expired');
  if (notBefore != null && issued.isBefore(notBefore)) {
    throw CheckFailed('The rules file is older than one seen');
  }
  return SentinelRules(issued, expires, [for (final a in j['advisories'] as List) ?Advisory.fromJson(a)]);
}

/// The signed file as fetched: its text and signature. From the sync server
/// when this device syncs to one that relays it, else from GitHub. Tests
/// override it.
final sentinelRulesFeedProvider = FutureProvider<({String text, String sig})>((ref) async {
  if (ref.read(syncProvider).server != null) {
    try {
      final j = await (await ref.read(coreSessionProvider).account.api()).rules();
      if (j != null && j['rules'] is String && j['sig'] is String) {
        return (text: j['rules']! as String, sig: j['sig']! as String);
      }
    } on Object {
      // The server is away or too old: GitHub's copy is just as good.
    }
  }
  final client = ref.read(releasesClientProvider);
  Future<String> get(String url) async {
    final http.Response r;
    try {
      r = await client.get(Uri.parse(url)).timeout(const Duration(seconds: 30));
    } on TimeoutException {
      throw CheckFailed('GitHub did not answer in time.');
    } on SocketException {
      throw CheckFailed('No connection to GitHub.');
    } on http.ClientException catch (e) {
      throw CheckFailed('No connection to GitHub: ${e.message}');
    }
    if (r.statusCode != 200) throw CheckFailed('GitHub answered ${r.statusCode}');
    return r.body;
  }

  final both = await Future.wait([get(rulesUrl), get('$rulesUrl.sig')]);
  return (text: both[0], sig: both[1]);
}, retry: (_, _) => null);

Future<({SentinelRules? rules, DateTime? at})> _readCachedRules(
  SyncedDatabase db, {
  required DateTime now,
  required String publicKey,
}) async {
  final rawSaved = await db.localSetting(_rulesCacheKey);
  if (rawSaved == null || rawSaved.isEmpty || rawSaved.length > _maxRulesCacheBytes) {
    return (rules: null, at: null);
  }
  Object? kept;
  try {
    kept = jsonDecode(rawSaved);
  } on FormatException {
    return (rules: null, at: null);
  }
  if (kept is! Map || kept['text'] is! String || kept['sig'] is! String) {
    return (rules: null, at: null);
  }
  final at = DateTime.tryParse('${kept['at']}');
  try {
    final verified = await verifyRules(
      kept['text'] as String,
      kept['sig'] as String,
      now: now,
      publicKey: publicKey,
    );
    return (
      rules: SentinelRules(verified.issued, verified.expires, verified.advisories, fetchedAt: at),
      at: at,
    );
  } on CheckFailed {
    return (rules: null, at: null);
  }
}

/// Clears only the cached fetch timestamp (`at`) on `sentinel.rules` while
/// preserving the previously verified `text` and `sig` so anti-rollback
/// (`notBefore: old.issued`) and offline fallback remain intact.
Future<void> clearRulesCacheTimestamp(SyncedDatabase db) async {
  final raw = await db.localSetting(_rulesCacheKey);
  if (raw == null || raw.isEmpty || raw.length > _maxRulesCacheBytes) return;
  Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException {
    return;
  }
  if (decoded is! Map || decoded['text'] is! String || decoded['sig'] is! String) return;
  await db.setLocalSetting(_rulesCacheKey, jsonEncode({'text': decoded['text'], 'sig': decoded['sig']}));
}

var _rulesRefreshInFlight = false;

/// Forces a fresh fetch and Ed25519 verification of Sentinel rules while
/// preserving anti-rollback (`notBefore: old.issued`) and surfacing network or
/// signature errors to the caller instead of silently falling back.
Future<void> refreshSentinelRules(WidgetRef ref) async {
  if (_rulesRefreshInFlight) return;
  _rulesRefreshInFlight = true;
  try {
    final db = ref.read(coreSessionProvider).db;
    final publicKey = ref.read(rulesPublicKeyProvider);
    final now = DateTime.now();
    final cached = await _readCachedRules(db, now: now, publicKey: publicKey);
    if (!ref.context.mounted) return;
    ref.invalidate(sentinelRulesFeedProvider);
    final f = await ref.read(sentinelRulesFeedProvider.future);
    await verifyRules(f.text, f.sig, now: now, notBefore: cached.rules?.issued, publicKey: publicKey);
    await db.setLocalSetting(
      _rulesCacheKey,
      jsonEncode({'text': f.text, 'sig': f.sig, 'at': now.toIso8601String()}),
    );
    if (!ref.context.mounted) return;
    ref.invalidate(sentinelRulesProvider);
    await ref.read(sentinelRulesProvider.future);
  } finally {
    _rulesRefreshInFlight = false;
  }
}

/// Returns a warning [Finding] when this device has not verified signed rules
/// for [staleRulesDays] or more, or `null` when the rules check is still fresh.
Finding? staleRulesFinding(SentinelRules rules, {DateTime? now}) {
  final current = (now ?? DateTime.now()).toUtc();
  final checkedAt = (rules.fetchedAt ?? rules.issued).toUtc();
  final ageDays = current.difference(checkedAt).inDays;
  if (ageDays < staleRulesDays) return null;
  final checkedDate = isoDate(checkedAt);
  final issuedDate = isoDate(rules.issued.toUtc());
  return Finding(
    id: 'rules.stale',
    status: Status.warning,
    title: 'Security rules haven\'t been checked in $ageDays days',
    why:
        'This device last verified Brahma\'s Ed25519-signed maintainer advisories on '
        '$checkedDate (rules issued $issuedDate). New app advisories may be missed '
        'while offline or if fetches are blocked.',
    steps:
        'Tap Refresh rules while connected to the internet, or check that your sync server '
        'relays rules.json.',
    fix: QuickFix('Refresh rules', (_, ref) => refreshSentinelRules(ref)),
  );
}

/// The verified rules: the kept copy while fresh, else a new one; offline,
/// the kept copy however old (until it expires). A new file must not be
/// older than the newest one this device has seen.
final sentinelRulesProvider = FutureProvider<SentinelRules>((ref) async {
  final db = ref.watch(coreSessionProvider).db;
  final publicKey = ref.watch(rulesPublicKeyProvider);
  final now = DateTime.now();
  final cached = await _readCachedRules(db, now: now, publicKey: publicKey);
  final old = cached.rules;
  final at = cached.at;
  if (old != null && at != null && now.difference(at) < rulesFresh) return old;
  try {
    final f = await ref.read(sentinelRulesFeedProvider.future);
    final fresh = await verifyRules(f.text, f.sig, now: now, notBefore: old?.issued, publicKey: publicKey);
    final verified = SentinelRules(fresh.issued, fresh.expires, fresh.advisories, fetchedAt: now);
    if (ref.mounted) {
      await db.setLocalSetting(
        _rulesCacheKey,
        jsonEncode({'text': f.text, 'sig': f.sig, 'at': now.toIso8601String()}),
      );
    }
    return verified;
  } on Object {
    if (old != null) return old;
    rethrow;
  }
}, retry: (_, _) => null);

/// Advisories from Brahma's maintainers for this app and version.
final advisoryCheck = SecurityCheck(
  id: 'rules',
  title: 'Advisories',
  findings: FutureProvider((ref) async {
    final rules = await ref.watch(sentinelRulesProvider.future);
    final app = ref.watch(appIdentityProvider).id;
    final version = (await PackageInfo.fromPlatform()).version;
    return [
      ?staleRulesFinding(rules),
      for (final a in rules.advisories)
        if (a.concerns(app, version))
          Finding(id: 'rule.${a.id}', status: a.status, title: a.title, why: a.why, steps: a.steps),
    ];
  }, retry: (_, _) => null),
);
