import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:brahma_core/brahma_core.dart';
import 'package:brahma_core/src/sentinel/releases.dart' show CheckFailed;
import 'package:cryptography/cryptography.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';

void main() {
  final now = DateTime.utc(2026, 10, 26);
  late SimpleKeyPair keys;
  late String pub;

  setUpAll(() async {
    keys = await Ed25519().newKeyPair();
    pub = base64.encode((await keys.extractPublicKey()).bytes);
  });

  Future<String> sign(String text) async =>
      base64.encode((await Ed25519().sign(utf8.encode(text), keyPair: keys)).bytes);

  String file({String issued = '2026-10-20T00:00:00Z', String expires = '2028-01-01T00:00:00Z'}) =>
      jsonEncode({
        'issued': issued,
        'expires': expires,
        'advisories': [
          {
            'id': 'artha-leak',
            'apps': ['artha'],
            'below': '0.2.1',
            'status': 'serious',
            'title': 'Update Artha',
            'why': 'Old versions log the sync token.',
          },
          {'id': 'all', 'status': 'info', 'title': 'Note', 'why': 'For everyone.'},
          {'id': 'broken'},
        ],
      });

  Future<String> reason(Future<SentinelRules> f) async {
    try {
      await f;
    } on CheckFailed catch (e) {
      return e.message;
    }
    fail('verified');
  }

  test('a file signed with the key verifies and reads', () async {
    final text = file();
    final r = await verifyRules(text, await sign(text), now: now, publicKey: pub);
    expect(r.issued, DateTime.utc(2026, 10, 20));
    expect([for (final a in r.advisories) a.id], ['artha-leak', 'all']);
    final leak = r.advisories.first;
    expect(leak.status, Status.serious);
    expect(leak.concerns('artha', '0.2.0'), isTrue);
    expect(leak.concerns('artha', '0.2.1'), isFalse);
    expect(leak.concerns('vidya', '0.1.0'), isFalse);
    expect(r.advisories.last.concerns('vidya', '9.9.9'), isTrue);
  });

  test('a changed, foreign, expired or replayed file is refused', () async {
    final text = file();
    final sig = await sign(text);
    expect(await reason(verifyRules('$text ', sig, now: now, publicKey: pub)), contains('not signed'));
    expect(await reason(verifyRules(text, sig, now: now)), contains('not signed'));
    expect(
      await reason(verifyRules(text, 'not base64!', now: now, publicKey: pub)),
      contains('not readable'),
    );
    final old = file(expires: '2026-01-01T00:00:00Z');
    expect(await reason(verifyRules(old, await sign(old), now: now, publicKey: pub)), contains('expired'));
    expect(
      await reason(verifyRules(text, sig, now: now, notBefore: DateTime.utc(2026, 10, 25), publicKey: pub)),
      contains('older'),
    );
  });

  test('the published rules file verifies against the built-in key', () async {
    final text = File('../sentinel/rules.json').readAsStringSync();
    final sig = File('../sentinel/rules.json.sig').readAsStringSync();
    expect((await verifyRules(text, sig, now: now)).issued, isNotNull);
  });

  test('staleRulesFinding checks fetchedAt first, handles clock skew, and warns at 30+ days', () {
    // Recently fetched even if rules.issued is older -> quiet (no false alarm).
    final recentlyVerified = SentinelRules(
      DateTime.utc(2026, 10, 26),
      null,
      const [],
      fetchedAt: DateTime.utc(2026, 12, 16),
    );
    expect(staleRulesFinding(recentlyVerified, now: DateTime.utc(2026, 12, 16)), isNull);
    expect(staleRulesFinding(recentlyVerified, now: DateTime.utc(2027, 1, 14)), isNull);

    // Future fetchedAt / issued (negative clock skew) -> quiet.
    final future = SentinelRules(
      DateTime.utc(2026, 12, 20),
      null,
      const [],
      fetchedAt: DateTime.utc(2026, 12, 25),
    );
    expect(staleRulesFinding(future, now: DateTime.utc(2026, 12, 16)), isNull);

    // Falls back to issued when fetchedAt is null.
    final noFetchedAt = SentinelRules(DateTime.utc(2026, 12, 1), null, const []);
    expect(staleRulesFinding(noFetchedAt, now: DateTime.utc(2026, 12, 30)), isNull);

    final atThreshold = staleRulesFinding(noFetchedAt, now: DateTime.utc(2026, 12, 31));
    expect(atThreshold, isNotNull);
    expect(atThreshold!.id, 'rules.stale');
    expect(atThreshold.status, Status.warning);
    expect(atThreshold.title, 'Security rules haven\'t been checked in 30 days');
    expect(atThreshold.why, contains('2026-12-01'));
    expect(atThreshold.fix?.label, 'Refresh rules');

    // Stale fetchedAt triggers warning with both checkedDate and issuedDate.
    final staleFetched = SentinelRules(
      DateTime.utc(2026, 10, 26),
      null,
      const [],
      fetchedAt: DateTime.utc(2026, 11, 10),
    );
    final stale = staleRulesFinding(staleFetched, now: DateTime.utc(2026, 12, 16));
    expect(stale, isNotNull);
    expect(stale!.title, 'Security rules haven\'t been checked in 36 days');
    expect(stale.why, contains('2026-11-10'));
    expect(stale.why, contains('2026-10-26'));
  });

  test('clearRulesCacheTimestamp preserves text/sig and safely ignores malformed or huge entries', () async {
    final db = _MemRulesDb();
    // Missing key (null) -> no-op.
    await clearRulesCacheTimestamp(db);
    expect(db.settings.containsKey('sentinel.rules'), isFalse);

    // Empty string -> no-op.
    db.settings['sentinel.rules'] = '';
    await clearRulesCacheTimestamp(db);
    expect(db.settings['sentinel.rules'], '');

    // Non-Map JSON -> no-op.
    db.settings['sentinel.rules'] = '["not-a-map"]';
    await clearRulesCacheTimestamp(db);
    expect(db.settings['sentinel.rules'], '["not-a-map"]');

    // Missing text/sig -> no-op.
    db.settings['sentinel.rules'] = jsonEncode({'at': '2026-12-16T00:00:00Z'});
    await clearRulesCacheTimestamp(db);
    expect(db.settings['sentinel.rules'], jsonEncode({'at': '2026-12-16T00:00:00Z'}));

    // Oversized (> 512 KB) -> no-op.
    final huge = jsonEncode({'text': 'x' * (513 * 1024), 'sig': 'abc', 'at': '2026-12-16T00:00:00Z'});
    db.settings['sentinel.rules'] = huge;
    await clearRulesCacheTimestamp(db);
    expect(db.settings['sentinel.rules'], huge);

    // Corrupted JSON -> no-op without throwing.
    db.settings['sentinel.rules'] = '{not-json';
    await clearRulesCacheTimestamp(db);
    expect(db.settings['sentinel.rules'], '{not-json');

    // Valid cached entry -> clears only `at` while preserving `text` and `sig`.
    db.settings['sentinel.rules'] = jsonEncode({
      'text': '{"issued":"2026-12-01T00:00:00Z"}',
      'sig': 'abc123',
      'at': '2026-12-16T00:00:00Z',
    });
    await clearRulesCacheTimestamp(db);
    final updated = jsonDecode(db.settings['sentinel.rules']!) as Map<String, Object?>;
    expect(updated['text'], '{"issued":"2026-12-01T00:00:00Z"}');
    expect(updated['sig'], 'abc123');
    expect(updated.containsKey('at'), isFalse);
  });

  test(
    'sentinelRulesProvider enforces anti-rollback and offline fallback after clearRulesCacheTimestamp',
    () async {
      final db = _MemRulesDb();
      final session = _FakeSession(db);
      final newerText = file(issued: '2026-12-10T00:00:00Z');
      final newerSig = await sign(newerText);
      final olderText = file(issued: '2026-12-01T00:00:00Z');
      final olderSig = await sign(olderText);

      // Seed cache with newer rules and a recent timestamp, then clear `at`.
      db.settings['sentinel.rules'] = jsonEncode({
        'text': newerText,
        'sig': newerSig,
        'at': DateTime.now().toIso8601String(),
      });
      await clearRulesCacheTimestamp(db);

      // 1. Feed serves an older (rolled-back) rules file -> provider rejects it and falls back to `old`.
      final containerRollback = ProviderContainer(
        overrides: [
          coreSessionProvider.overrideWithValue(session),
          rulesPublicKeyProvider.overrideWithValue(pub),
          sentinelRulesFeedProvider.overrideWith((_) async => (text: olderText, sig: olderSig)),
        ],
      );
      addTearDown(containerRollback.dispose);
      final afterRollback = await containerRollback.read(sentinelRulesProvider.future);
      expect(afterRollback.issued, DateTime.utc(2026, 12, 10));

      // 2. Feed fails offline -> provider falls back to `old` without crashing.
      final containerOffline = ProviderContainer(
        overrides: [
          coreSessionProvider.overrideWithValue(session),
          rulesPublicKeyProvider.overrideWithValue(pub),
          sentinelRulesFeedProvider.overrideWith((_) async => throw CheckFailed('No connection to GitHub.')),
        ],
      );
      addTearDown(containerOffline.dispose);
      final afterOffline = await containerOffline.read(sentinelRulesProvider.future);
      expect(afterOffline.issued, DateTime.utc(2026, 12, 10));
    },
  );

  test('advisoryCheck emits rules.stale when rules are stale and omits it when fresh', () async {
    PackageInfo.setMockInitialValues(
      appName: 'Brahma',
      packageName: 'dev.brahma.app',
      version: '1.16.0',
      buildNumber: '29',
      buildSignature: '',
    );
    const identity = AppIdentity(id: 'brahma', name: 'Brahma', androidPackage: 'dev.brahma.app');

    final staleRules = SentinelRules(
      DateTime.now().toUtc().subtract(const Duration(days: 45)),
      null,
      const [],
      fetchedAt: DateTime.now().toUtc().subtract(const Duration(days: 35)),
    );
    final staleContainer = ProviderContainer(
      overrides: [
        appIdentityProvider.overrideWithValue(identity),
        sentinelRulesProvider.overrideWith((_) async => staleRules),
      ],
    );
    addTearDown(staleContainer.dispose);
    final staleFindings = await staleContainer.read(advisoryCheck.findings.future);
    expect(staleFindings.map((f) => f.id), contains('rules.stale'));

    final freshRules = SentinelRules(
      DateTime.now().toUtc().subtract(const Duration(days: 45)),
      null,
      const [],
      fetchedAt: DateTime.now().toUtc(),
    );
    final freshContainer = ProviderContainer(
      overrides: [
        appIdentityProvider.overrideWithValue(identity),
        sentinelRulesProvider.overrideWith((_) async => freshRules),
      ],
    );
    addTearDown(freshContainer.dispose);
    final freshFindings = await freshContainer.read(advisoryCheck.findings.future);
    expect(freshFindings.map((f) => f.id), isNot(contains('rules.stale')));
  });

  testWidgets(
    'Refresh rules quick fix clears stale state online, shows error offline, and survives unmount',
    (tester) async {
      final db = _MemRulesDb();
      final session = _FakeSession(db);
      final rulesText = file(issued: '2026-10-26T00:00:00Z');
      final rulesSig = await sign(rulesText);
      final staleAt = DateTime.now().toUtc().subtract(const Duration(days: 35)).toIso8601String();
      db.settings['sentinel.rules'] = jsonEncode({'text': rulesText, 'sig': rulesSig, 'at': staleAt});

      // 1. Offline tap: surfaces CheckFailed via guarded() SnackBar and preserves cached `at`.
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            coreSessionProvider.overrideWithValue(session),
            rulesPublicKeyProvider.overrideWithValue(pub),
            sentinelRulesFeedProvider.overrideWith(
              (_) async => throw CheckFailed('No connection to GitHub.'),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Consumer(
                builder: (context, ref, _) => ElevatedButton(
                  onPressed: () => guarded(context, () => refreshSentinelRules(ref)),
                  child: const Text('Refresh rules'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Refresh rules'));
      await tester.pumpAndSettle();
      expect(find.text('No connection to GitHub.'), findsOneWidget);
      final preserved = jsonDecode(db.settings['sentinel.rules']!) as Map<String, Object?>;
      expect(preserved['at'], staleAt);

      // 2. Online tap: verifies feed, updates `at`, and clears `staleRulesFinding`.
      SentinelRules? latestRules;
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            coreSessionProvider.overrideWithValue(session),
            rulesPublicKeyProvider.overrideWithValue(pub),
            sentinelRulesFeedProvider.overrideWith((_) async => (text: rulesText, sig: rulesSig)),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Consumer(
                builder: (context, ref, _) {
                  latestRules = ref.watch(sentinelRulesProvider).value;
                  return ElevatedButton(
                    onPressed: () => guarded(context, () => refreshSentinelRules(ref)),
                    child: const Text('Refresh rules'),
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Refresh rules'));
      await tester.pumpAndSettle();
      expect(latestRules, isNotNull);
      expect(staleRulesFinding(latestRules!), isNull);
      final refreshed = jsonDecode(db.settings['sentinel.rules']!) as Map<String, Object?>;
      expect(refreshed['at'], isNot(staleAt));

      // 3. Unmount mid-refresh: completes cleanly without throwing StateError.
      final completer = Completer<({String text, String sig})>();
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            coreSessionProvider.overrideWithValue(session),
            rulesPublicKeyProvider.overrideWithValue(pub),
            sentinelRulesFeedProvider.overrideWith((_) => completer.future),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Consumer(
                builder: (context, ref, _) => ElevatedButton(
                  onPressed: () => guarded(context, () => refreshSentinelRules(ref)),
                  child: const Text('Refresh rules'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Refresh rules'));
      await tester.pump();
      // Unmount widget while feed future is still pending.
      await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
      completer.complete((text: rulesText, sig: rulesSig));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}

class _FakeSession implements CoreSession {
  _FakeSession(this.db);

  @override
  final SyncedDatabase db;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MemRulesDb implements SyncedDatabase {
  final Map<String, String> settings = {};

  @override
  Future<String?> localSetting(String key) async => settings[key];

  @override
  Future<void> setLocalSetting(String key, String value) async => settings[key] = value;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
