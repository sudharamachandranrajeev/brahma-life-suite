import 'package:brahma_core/brahma_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeDb implements SyncedDatabase {
  final Map<String, String> settings = {};
  bool failWrites = false;
  int writeCount = 0;

  @override
  Future<String?> localSetting(String key) async => settings[key];

  @override
  Future<void> setLocalSetting(String key, String value) async {
    if (failWrites) throw StateError('Simulated DB write failure');
    writeCount++;
    settings[key] = value;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSession implements CoreSession {
  _FakeSession(this.db);

  @override
  final _FakeDb db;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Sync extends SyncController {
  @override
  SyncState build() => const SyncState(SyncPhase.signedOut);
}

class _Updates extends UpdateChecks {
  @override
  Future<bool> build() async => true;
}

class _ThreatWatch extends ThreatWatch {
  @override
  Future<bool> build() async => true;
}

class _OsvWatch extends OsvWatch {
  @override
  Future<bool> build() async => true;
}

const _app = AppIdentity(
  id: 'brahma',
  name: 'Brahma',
  androidPackage: 'dev.brahma.app',
  releases: 'o/brahma',
);

void main() {
  group('Snoozes notifier', () {
    test('snooze, unsnooze single item, no-op skip, restore all, and persist across containers', () async {
      final db = _FakeDb();
      final session = _FakeSession(db);
      final c1 = ProviderContainer(overrides: [coreSessionProvider.overrideWithValue(session)]);
      addTearDown(c1.dispose);

      expect(await c1.read(snoozesProvider.future), isEmpty);

      await c1.read(snoozesProvider.notifier).snooze('sync.stale', days: 14);
      await c1.read(snoozesProvider.notifier).snooze('backup.overdue', days: 7);
      final afterSnooze = c1.read(snoozesProvider).value!;
      expect(afterSnooze.keys.toSet(), {'sync.stale', 'backup.overdue'});

      // Reload from fresh container to prove DB persistence.
      final c2 = ProviderContainer(overrides: [coreSessionProvider.overrideWithValue(session)]);
      addTearDown(c2.dispose);
      expect((await c2.read(snoozesProvider.future)).keys.toSet(), {'sync.stale', 'backup.overdue'});

      // No-op unsnooze skips DB write.
      final writesBefore = db.writeCount;
      await c2.read(snoozesProvider.notifier).unsnooze('nonexistent.id');
      expect(db.writeCount, writesBefore);

      // Single unsnooze removes only that finding.
      await c2.read(snoozesProvider.notifier).unsnooze('sync.stale');
      expect(c2.read(snoozesProvider).value!.keys.toList(), ['backup.overdue']);

      // Restore all clears remaining snoozes.
      await c2.read(snoozesProvider.notifier).restore();
      expect(c2.read(snoozesProvider).value, isEmpty);
    });

    test('safely handles corrupted, non-map, oversized, expired, and malformed stored JSON', () async {
      for (final bad in ['{bad json', '[]', '{"x":"${'a' * 33000}"}', '{"a":123,"b":"not-a-date"}']) {
        final db = _FakeDb()..settings['sentinel.snoozed'] = bad;
        final c = ProviderContainer(overrides: [coreSessionProvider.overrideWithValue(_FakeSession(db))]);
        addTearDown(c.dispose);
        expect(await c.read(snoozesProvider.future), isEmpty);
      }

      // Expired date is filtered out while future date is kept.
      final db = _FakeDb()
        ..settings['sentinel.snoozed'] = '{"old.check":"2020-01-01","future.check":"2099-12-31"}';
      final c = ProviderContainer(overrides: [coreSessionProvider.overrideWithValue(_FakeSession(db))]);
      addTearDown(c.dispose);
      expect(await c.read(snoozesProvider.future), {'future.check': '2099-12-31'});
    });

    test('leaves state unchanged when DB write fails', () async {
      final db = _FakeDb();
      final session = _FakeSession(db);
      final c = ProviderContainer(overrides: [coreSessionProvider.overrideWithValue(session)]);
      addTearDown(c.dispose);

      await c.read(snoozesProvider.notifier).snooze('sync.stale');
      db.failWrites = true;

      await expectLater(c.read(snoozesProvider.notifier).unsnooze('sync.stale'), throwsA(isA<StateError>()));
      expect(c.read(snoozesProvider).value!.keys.toList(), ['sync.stale']);

      await expectLater(c.read(snoozesProvider.notifier).restore(), throwsA(isA<StateError>()));
      expect(c.read(snoozesProvider).value!.keys.toList(), ['sync.stale']);
    });
  });

  testWidgets('SentinelPage Snoozed & muted checks manager lists items and restores individually or all', (
    tester,
  ) async {
    final db = _FakeDb()
      ..settings['sentinel.snoozed'] = '{"dev.warn":"2099-05-01","dev.serious":"2099-06-15"}';
    final session = _FakeSession(db);
    final check = SecurityCheck(
      id: 'device',
      title: 'This device',
      findings: FutureProvider(
        (_) async => const [
          Finding(id: 'dev.warn', status: Status.warning, title: 'Low disk', why: 'Free up space'),
          Finding(id: 'dev.serious', status: Status.serious, title: 'No screen lock', why: 'Set a PIN'),
        ],
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          coreSessionProvider.overrideWithValue(session),
          appIdentityProvider.overrideWithValue(_app),
          syncProvider.overrideWith(_Sync.new),
          updateChecksProvider.overrideWith(_Updates.new),
          threatWatchProvider.overrideWith(_ThreatWatch.new),
          osvWatchProvider.overrideWith(_OsvWatch.new),
          sentinelRulesProvider.overrideWith(
            (_) async => SentinelRules(DateTime.utc(2026, 12, 16), null, const []),
          ),
          sentinelChecksProvider.overrideWithValue([check]),
          threatsProvider.overrideWith((_) async => ThreatList(DateTime(2026, 12, 16), const [])),
        ],
        child: const MaterialApp(home: SentinelPage()),
      ),
    );
    await tester.pumpAndSettle();

    // Scroll to the Snoozed & muted checks section.
    await tester.scrollUntilVisible(find.text('Snoozed & muted checks'), 300);
    await tester.pumpAndSettle();

    expect(find.text('Snoozed & muted checks'), findsOneWidget);
    expect(find.text('2 checks snoozed on this device.'), findsOneWidget);
    expect(find.text('Low disk'), findsOneWidget);
    expect(find.text('Hidden until 2099-05-01'), findsOneWidget);
    expect(find.text('No screen lock'), findsOneWidget);
    expect(find.text('Hidden until 2099-06-15'), findsOneWidget);

    // Restore one check individually (dev.serious is sorted alphabetically before dev.warn).
    await tester.tap(find.text('Restore').first);
    await tester.pumpAndSettle();
    expect(find.text('1 check snoozed on this device.'), findsOneWidget);
    expect(find.text('Hidden until 2099-06-15'), findsNothing);
    expect(find.text('Hidden until 2099-05-01'), findsOneWidget);

    // Restore all remaining checks.
    await tester.tap(find.text('Restore all'));
    await tester.pumpAndSettle();
    expect(find.text('No snoozed checks — all Sentinel alerts are active.'), findsOneWidget);
  });
}
