import 'dart:async';
import 'dart:convert';

import 'package:brahma_core/brahma_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeDb implements SyncedDatabase {
  final Map<String, String> settings = {};
  bool failWrites = false;
  int writeCount = 0;
  Completer<void>? writeGate;

  @override
  Future<String?> localSetting(String key) async => settings[key];

  @override
  Future<void> setLocalSetting(String key, String value) async {
    if (writeGate case final gate?) await gate.future;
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
    test('snooze, trimmed unsnooze, no-op skip, restore all, and persist across containers', () async {
      final db = _FakeDb();
      final session = _FakeSession(db);
      final c1 = ProviderContainer(overrides: [coreSessionProvider.overrideWithValue(session)]);
      addTearDown(c1.dispose);

      expect(await c1.read(snoozesProvider.future), isEmpty);

      await c1.read(snoozesProvider.notifier).snooze('sync.stale', days: 0); // clamped to 1
      await c1.read(snoozesProvider.notifier).snooze('backup.overdue', days: 9999); // clamped to 365
      final afterSnooze = c1.read(snoozesProvider).value!;
      expect(afterSnooze['sync.stale'], addDays(today(), 1));
      expect(afterSnooze['backup.overdue'], addDays(today(), 365));

      // Reload from fresh container to prove DB persistence.
      final c2 = ProviderContainer(overrides: [coreSessionProvider.overrideWithValue(session)]);
      addTearDown(c2.dispose);
      expect((await c2.read(snoozesProvider.future)).keys.toSet(), {'sync.stale', 'backup.overdue'});

      // No-op unsnooze skips DB write.
      final writesBefore = db.writeCount;
      await c2.read(snoozesProvider.notifier).unsnooze('nonexistent.id');
      expect(db.writeCount, writesBefore);

      // Single unsnooze trims whitespace and removes only that finding.
      await c2.read(snoozesProvider.notifier).unsnooze('  sync.stale  ');
      expect(c2.read(snoozesProvider).value!.keys.toList(), ['backup.overdue']);

      // Restore all clears remaining snoozes.
      await c2.read(snoozesProvider.notifier).restore();
      expect(c2.read(snoozesProvider).value, isEmpty);
    });

    test('rejects invalid calendar dates, control chars, oversized IDs, and enforces entry cap', () async {
      final badPayloads = [
        '{bad json',
        '[]',
        '{"x":"${'a' * 33000}"}',
        '{"a":123,"b":"not-a-date","c":"9999-99-99","d":"2026-02-31","e":"2026-13-01"}',
        jsonEncode({'bad\nid': '2099-01-01', 'bad\x00id': '2099-01-01', 'a' * 129: '2099-01-01'}),
      ];
      for (final bad in badPayloads) {
        final db = _FakeDb()..settings['sentinel.snoozed'] = bad;
        final c = ProviderContainer(overrides: [coreSessionProvider.overrideWithValue(_FakeSession(db))]);
        addTearDown(c.dispose);
        expect(await c.read(snoozesProvider.future), isEmpty);
      }

      // Expired date is filtered out while valid future date is kept.
      final db = _FakeDb()
        ..settings['sentinel.snoozed'] = '{"old.check":"2020-01-01","future.check":"2099-12-31"}';
      final c = ProviderContainer(overrides: [coreSessionProvider.overrideWithValue(_FakeSession(db))]);
      addTearDown(c.dispose);
      expect(await c.read(snoozesProvider.future), {'future.check': '2099-12-31'});

      // Invalid IDs are ignored by snooze().
      await c.read(snoozesProvider.notifier).snooze('bad\nid');
      await c.read(snoozesProvider.notifier).snooze('   ');
      await c.read(snoozesProvider.notifier).snooze('x' * 129);
      expect(c.read(snoozesProvider).value, {'future.check': '2099-12-31'});

      // Entry cap enforced on snooze() (maxEntries = 128) and stays <= 32768 bytes.
      final capDb = _FakeDb();
      final capContainer = ProviderContainer(
        overrides: [coreSessionProvider.overrideWithValue(_FakeSession(capDb))],
      );
      addTearDown(capContainer.dispose);
      for (var i = 0; i < Snoozes.maxEntries + 5; i++) {
        await capContainer.read(snoozesProvider.notifier).snooze('check.$i', days: i + 1);
      }
      final capped = capContainer.read(snoozesProvider).value!;
      expect(capped.length, Snoozes.maxEntries);
      expect(capDb.settings['sentinel.snoozed']!.length, lessThanOrEqualTo(32768));
    });

    test('leaves state unchanged on DB write failure and serializes concurrent writes', () async {
      final db = _FakeDb();
      final session = _FakeSession(db);
      final c = ProviderContainer(overrides: [coreSessionProvider.overrideWithValue(session)]);
      addTearDown(c.dispose);

      // Concurrent snoozes serialize cleanly without losing either entry.
      await Future.wait([
        c.read(snoozesProvider.notifier).snooze('a.check'),
        c.read(snoozesProvider.notifier).snooze('b.check'),
      ]);
      expect(c.read(snoozesProvider).value!.keys.toSet(), {'a.check', 'b.check'});

      db.failWrites = true;
      await expectLater(c.read(snoozesProvider.notifier).snooze('c.check'), throwsA(isA<StateError>()));
      expect(c.read(snoozesProvider).value!.keys.toSet(), {'a.check', 'b.check'});

      await expectLater(c.read(snoozesProvider.notifier).unsnooze('a.check'), throwsA(isA<StateError>()));
      expect(c.read(snoozesProvider).value!.keys.toSet(), {'a.check', 'b.check'});

      await expectLater(c.read(snoozesProvider.notifier).restore(), throwsA(isA<StateError>()));
      expect(c.read(snoozesProvider).value!.keys.toSet(), {'a.check', 'b.check'});
    });
  });

  testWidgets('SentinelPage Snoozed & muted checks manager lists, restores, handles orphans & errors', (
    tester,
  ) async {
    final db = _FakeDb()
      ..settings['sentinel.snoozed'] = '{"dev.warn":"2099-05-01","orphan.check":"2099-06-15"}';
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

    // Active finding 'No screen lock' can be snoozed end-to-end.
    expect(find.text('No screen lock'), findsOneWidget);
    await tester.tap(find.text('Snooze 30 days'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('Snoozed & muted checks'), 300);
    await tester.pumpAndSettle();

    expect(find.text('Snoozed & muted checks'), findsOneWidget);
    expect(find.text('3 checks snoozed on this device.'), findsOneWidget);
    expect(find.text('Low disk'), findsOneWidget);
    expect(find.text('orphan.check'), findsOneWidget); // Orphaned snooze renders ID fallback.

    // Error SnackBar shown when Restore fails.
    db.failWrites = true;
    await tester.tap(find.text('Restore').first);
    await tester.pumpAndSettle();
    expect(find.text('Could not update snoozed Sentinel checks.'), findsOneWidget);

    // Restore individually and Restore all succeed once DB recovers.
    db.failWrites = false;
    await tester.tap(find.text('Restore').first);
    await tester.pumpAndSettle();
    expect(find.text('2 checks snoozed on this device.'), findsOneWidget);

    await tester.tap(find.text('Restore all'));
    await tester.pumpAndSettle();
    expect(find.text('No snoozed checks — all Sentinel alerts are active.'), findsOneWidget);
  });
}
