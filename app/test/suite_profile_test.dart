import 'dart:convert';
import 'dart:typed_data';

import 'package:brahma_core/brahma_core.dart';
import 'package:brahma/app/app_prefs.dart';
import 'package:brahma/app/backup_reminder.dart';
import 'package:brahma/app/suite_profile.dart';
import 'package:brahma/ui/suite_profile_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SuiteProfile', () {
    test('encodes and decodes a full profile round-trip', () {
      const original = SuiteProfile(
        appPrefs: AppPrefs(
          hidden: {'bhojana'},
          pinned: {'dhana', 'sanchaya'},
          order: ['dhana', 'sanchaya', 'prana'],
          welcomed: true,
        ),
        themeMode: ThemeMode.dark,
        digestPrefs: SentinelDigestPrefs(enabled: true, cadence: SentinelDigestCadence.daily),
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
      expect(decoded.backupReminder.enabled, isTrue);
      expect(decoded.backupReminder.intervalDays, 7);
      expect(decoded.exportedAtUtc, '2026-12-16T01:30:00.000Z');

      // Ensure no sensitive fields are emitted in the exported JSON.
      final jsonText = utf8.decode(bytes);
      expect(jsonText, isNot(contains('key')));
      expect(jsonText, isNot(contains('token')));
      expect(jsonText, isNot(contains('password')));
    });

    test('rejects wrong schema, malformed JSON, and oversized payloads', () {
      expect(
        () => SuiteProfile.decodeBytes(utf8.encode('{"schema":"other/v1"}')),
        throwsA(isA<FormatException>()),
      );
      expect(() => SuiteProfile.decodeBytes(utf8.encode('not json')), throwsA(isA<FormatException>()));
      expect(() => SuiteProfile.decodeBytes(utf8.encode('[]')), throwsA(isA<FormatException>()));
      expect(
        () => SuiteProfile.decodeBytes(Uint8List(maxSuiteProfileBytes + 1)),
        throwsA(isA<FormatException>()),
      );
    });

    test('sanitizes and deduplicates app IDs and clamps backup interval', () {
      final raw = {
        'schema': suiteProfileSchema,
        'themeMode': 'unknown-mode',
        'apps': {
          'hidden': ['  bhojana  ', '', 'a' * 100],
          'pinned': ['dhana'],
          'order': ['dhana', 'dhana', 'prana', '   '],
          'welcomed': true,
        },
        'sentinelDigest': {'enabled': false, 'cadence': 'weekly'},
        'backupReminder': {'enabled': true, 'intervalDays': 9999},
      };

      final decoded = SuiteProfile.fromJson(raw);
      expect(decoded.themeMode, ThemeMode.system);
      expect(decoded.appPrefs.hidden, {'bhojana'});
      expect(decoded.appPrefs.order, ['dhana', 'prana']);
      expect(decoded.digestPrefs.enabled, isFalse);
      expect(decoded.backupReminder.intervalDays, 365);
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
