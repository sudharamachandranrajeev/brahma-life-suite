import 'dart:convert';
import 'dart:typed_data';

import 'package:brahma/app/app_prefs.dart';
import 'package:brahma/app/backup_reminder.dart';
import 'package:brahma/app/suite_profile.dart';
import 'package:brahma/app/theme_prefs.dart';
import 'package:brahma/ui/suite_profile_card.dart';
import 'package:brahma_core/brahma_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeDb implements SyncedDatabase {
  final Map<String, String> settings = {};
  String? failWriteForKey;

  @override
  Future<String?> localSetting(String key) async => settings[key];

  @override
  Future<void> setLocalSetting(String key, String value) async {
    if (failWriteForKey == key) {
      throw StateError('Simulated DB write failure for $key');
    }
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

void main() {
  group('SuiteProfile serialization & validation', () {
    test('encodes and decodes a full profile round-trip without sensitive fields', () {
      const original = SuiteProfile(
        appPrefs: AppPrefs(
          hidden: {'bhojana'},
          pinned: {'dhana', 'sanchaya'},
          order: ['dhana', 'sanchaya', 'prana'],
          welcomed: true,
        ),
        themeMode: ThemeMode.dark,
        digestPrefs: SentinelDigestPrefs(
          enabled: true,
          cadence: SentinelDigestCadence.daily,
          lastReviewed: '2026-12-10',
        ),
        backupReminder: BackupReminderPrefs(enabled: true, intervalDays: 7),
      );

      final bytes = original.encodeBytes(exportedAt: DateTime.utc(2026, 12, 16, 1, 30));
      final decoded = SuiteProfile.decodeBytes(bytes);

      expect(decoded.themeMode, ThemeMode.dark);
      expect(decoded.appPrefs.hidden, {'bhojana'});
      expect(decoded.appPrefs.pinned, {'dhana', 'sanchaya'});
      expect(decoded.appPrefs.order, ['dhana', 'sanchaya', 'prana']);
      expect(decoded.appPrefs.welcomed, isTrue);
      expect(decoded.digestPrefs.enabled, isTrue);
      expect(decoded.digestPrefs.cadence, SentinelDigestCadence.daily);
      expect(decoded.digestPrefs.lastReviewed, isNull);
      expect(decoded.backupReminder.enabled, isTrue);
      expect(decoded.backupReminder.intervalDays, 7);
      expect(decoded.exportedAtUtc, '2026-12-16T01:30:00.000Z');

      final jsonText = utf8.decode(bytes);
      expect(jsonText, isNot(contains('key')));
      expect(jsonText, isNot(contains('token')));
      expect(jsonText, isNot(contains('password')));
      expect(jsonText, isNot(contains('lastReviewed')));
    });

    test('rejects wrong schema, malformed JSON, invalid UTF-8, and oversized payloads', () {
      expect(
        () => SuiteProfile.decodeBytes(utf8.encode('{"schema":"other/v1"}')),
        throwsA(isA<FormatException>()),
      );
      expect(() => SuiteProfile.decodeBytes(utf8.encode('not json')), throwsA(isA<FormatException>()));
      expect(() => SuiteProfile.decodeBytes(utf8.encode('[]')), throwsA(isA<FormatException>()));
      expect(() => SuiteProfile.decodeBytes(const [0xFF, 0xFE, 0xFD]), throwsA(isA<FormatException>()));
      expect(
        () => SuiteProfile.decodeBytes(Uint8List(maxSuiteProfileBytes + 1)),
        throwsA(isA<FormatException>()),
      );
    });

    test('sanitizes non-string items, control chars, >64 caps, clamping, and bad sections', () {
      final manyIds = List<Object?>.generate(100, (i) => 'app_$i');
      final raw = {
        'schema': suiteProfileSchema,
        'exportedAtUtc': 'not-a-date',
        'themeMode': 'unknown-mode',
        'apps': {
          'hidden': ['  bhojana  ', '', 'a' * 100, 123, null, true, {}, 'bad\nid', 'tab\tid'],
          'pinned': ['  dhana  ', 'x' * 65, 42],
          'order': manyIds,
          'welcomed': true,
        },
        'sentinelDigest': {'enabled': false, 'cadence': 'weekly', 'lastReviewed': '2026-01-01'},
        'backupReminder': {'enabled': true, 'intervalDays': 0},
      };

      final decoded = SuiteProfile.fromJson(raw);
      expect(decoded.exportedAtUtc, isNull);
      expect(decoded.themeMode, ThemeMode.system);
      expect(decoded.appPrefs.hidden, {'bhojana'});
      expect(decoded.appPrefs.pinned, {'dhana'});
      expect(decoded.appPrefs.order.length, 64);
      expect(decoded.digestPrefs.enabled, isFalse);
      expect(decoded.digestPrefs.lastReviewed, isNull);
      expect(decoded.backupReminder.intervalDays, 1);

      // Wrong-typed sections fall back safely without throwing.
      final wrongSections = SuiteProfile.fromJson({
        'schema': suiteProfileSchema,
        'apps': 'bad',
        'sentinelDigest': 123,
        'backupReminder': <Object?>[],
      });
      expect(wrongSections.appPrefs.hidden, isEmpty);
      expect(wrongSections.digestPrefs.enabled, isTrue);
      expect(wrongSections.backupReminder.intervalDays, 14);
    });
  });

  group('captureSuiteProfile & applySuiteProfile', () {
    test('persists across containers and preserves destination lastReviewed', () async {
      final db = _FakeDb();
      final session = _FakeSession(db);
      final container1 = ProviderContainer(overrides: [coreSessionProvider.overrideWithValue(session)]);
      addTearDown(container1.dispose);

      // Seed destination device with a lastReviewed timestamp.
      await container1.read(sentinelDigestProvider.notifier).markReviewed(now: DateTime(2026, 12, 14));

      const incoming = SuiteProfile(
        appPrefs: AppPrefs(hidden: {'bhojana'}, pinned: {'dhana'}, order: ['dhana', 'prana'], welcomed: true),
        themeMode: ThemeMode.dark,
        digestPrefs: SentinelDigestPrefs(enabled: false, cadence: SentinelDigestCadence.daily),
        backupReminder: BackupReminderPrefs(enabled: true, intervalDays: 30),
      );

      await applySuiteProfile(container1, incoming);

      // Reload from a brand-new ProviderContainer to prove DB persistence.
      final container2 = ProviderContainer(overrides: [coreSessionProvider.overrideWithValue(session)]);
      addTearDown(container2.dispose);

      final captured = await captureSuiteProfile(container2);
      expect(captured.themeMode, ThemeMode.dark);
      expect(captured.appPrefs.hidden, {'bhojana'});
      expect(captured.appPrefs.pinned, {'dhana'});
      expect(captured.appPrefs.order, ['dhana', 'prana']);
      expect(captured.digestPrefs.enabled, isFalse);
      expect(captured.digestPrefs.cadence, SentinelDigestCadence.daily);
      expect(captured.digestPrefs.lastReviewed, '2026-12-14');
      expect(captured.backupReminder.enabled, isTrue);
      expect(captured.backupReminder.intervalDays, 30);
    });

    test('rolls back earlier writes when a later notifier write fails', () async {
      final db = _FakeDb();
      final session = _FakeSession(db);
      final container = ProviderContainer(overrides: [coreSessionProvider.overrideWithValue(session)]);
      addTearDown(container.dispose);

      // Establish baseline settings.
      await container.read(themeModeProvider.notifier).set(ThemeMode.light);
      await container.read(appPrefsProvider.notifier).togglePinned('sanchaya');
      await container
          .read(sentinelDigestProvider.notifier)
          .setPrefs(enabled: true, cadence: SentinelDigestCadence.weekly);
      await container
          .read(backupReminderPrefsProvider.notifier)
          .replaceAll(const BackupReminderPrefs(enabled: true, intervalDays: 14));

      // Inject write failure on the final key.
      db.failWriteForKey = 'suite.backup.reminder.v1';

      const incoming = SuiteProfile(
        appPrefs: AppPrefs(hidden: {'bhojana'}, pinned: {'dhana'}, order: ['dhana'], welcomed: true),
        themeMode: ThemeMode.dark,
        digestPrefs: SentinelDigestPrefs(enabled: false, cadence: SentinelDigestCadence.daily),
        backupReminder: BackupReminderPrefs(enabled: false, intervalDays: 7),
      );

      await expectLater(applySuiteProfile(container, incoming), throwsA(isA<StateError>()));

      // Verify all earlier writes were rolled back in state & DB.
      db.failWriteForKey = null;
      final after = await captureSuiteProfile(container);
      expect(after.themeMode, ThemeMode.light);
      expect(after.appPrefs.pinned, {'sanchaya'});
      expect(after.appPrefs.hidden, isEmpty);
      expect(after.digestPrefs.enabled, isTrue);
      expect(after.digestPrefs.cadence, SentinelDigestCadence.weekly);
      expect(after.backupReminder.intervalDays, 14);
    });

    test('ThemeModeNotifier.set leaves state unchanged when DB write fails', () async {
      final db = _FakeDb();
      final session = _FakeSession(db);
      final container = ProviderContainer(overrides: [coreSessionProvider.overrideWithValue(session)]);
      addTearDown(container.dispose);

      expect(await container.read(themeModeProvider.future), ThemeMode.system);
      db.failWriteForKey = 'suite.theme.mode';

      await expectLater(
        container.read(themeModeProvider.notifier).set(ThemeMode.dark),
        throwsA(isA<StateError>()),
      );
      expect(container.read(themeModeProvider).value, ThemeMode.system);
    });
  });

  testWidgets('SuiteProfileCard renders Export and Import buttons', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: SuiteProfileCard())),
        ),
      ),
    );
    expect(find.text('Settings profile'), findsOneWidget);
    expect(find.text('Export settings'), findsOneWidget);
    expect(find.text('Import settings…'), findsOneWidget);
  });
}
