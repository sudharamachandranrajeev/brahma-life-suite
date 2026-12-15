import 'package:brahma_core/brahma_core.dart';
import 'package:flutter_test/flutter_test.dart';

class _MemSecrets implements SecretStore {
  final _map = <String, String>{};
  bool failWrite = false;

  @override
  Future<String?> read(String key) async => _map[key];

  @override
  Future<void> write(String key, String value) async {
    if (failWrite) throw Exception('keychain write failed');
    _map[key] = value;
  }

  @override
  Future<void> delete(String key) async => _map.remove(key);
}

void main() {
  test('SentinelDigestPrefs computes due dates and round-trips through JSON', () {
    final now = DateTime.utc(2026, 12, 15);
    const fresh = SentinelDigestPrefs();
    expect(fresh.enabled, isTrue);
    expect(fresh.cadence, SentinelDigestCadence.weekly);
    expect(fresh.isDue(now: now), isTrue);

    const reviewedToday = SentinelDigestPrefs(lastReviewed: '2026-12-15');
    expect(reviewedToday.isDue(now: now), isFalse);

    const reviewed6DaysAgo = SentinelDigestPrefs(lastReviewed: '2026-12-09');
    expect(reviewed6DaysAgo.isDue(now: now), isFalse);

    const reviewed7DaysAgo = SentinelDigestPrefs(lastReviewed: '2026-12-08');
    expect(reviewed7DaysAgo.isDue(now: now), isTrue);

    const dailyYesterday = SentinelDigestPrefs(
      cadence: SentinelDigestCadence.daily,
      lastReviewed: '2026-12-14',
    );
    expect(dailyYesterday.isDue(now: now), isTrue);

    const disabled = SentinelDigestPrefs(enabled: false);
    expect(disabled.isDue(now: now), isFalse);

    // Local evening hours must compare local calendar date (not UTC rollover),
    // and invalid calendar dates like 2026-02-31 must be treated as due.
    final localEvening = DateTime(2026, 12, 15, 22, 30);
    const reviewedLocalDay = SentinelDigestPrefs(
      cadence: SentinelDigestCadence.daily,
      lastReviewed: '2026-12-15',
    );
    expect(reviewedLocalDay.isDue(now: localEvening), isFalse);
    const invalidDate = SentinelDigestPrefs(lastReviewed: '2026-02-31');
    expect(invalidDate.isDue(now: localEvening), isTrue);

    final roundTripped = SentinelDigestPrefs.fromJson(dailyYesterday.toJson());
    expect(roundTripped.enabled, isTrue);
    expect(roundTripped.cadence, SentinelDigestCadence.daily);
    expect(roundTripped.lastReviewed, '2026-12-14');
  });

  test('KeyVault.replaceDatabaseKey validates format and returns previous key', () async {
    final store = _MemSecrets();
    const id = AppIdentity(id: 'brahma', name: 'Brahma', androidPackage: 'dev.brahma.app');
    final vault = KeyVault(store, id);
    final first = await vault.databaseKey();

    final replacement = 'a' * 64;
    final prev = await vault.replaceDatabaseKey(replacement);
    expect(prev, first);
    expect(await vault.databaseKey(create: false), replacement);

    await expectLater(vault.replaceDatabaseKey('not-a-valid-hex-key'), throwsA(isA<CryptoException>()));
  });
}
