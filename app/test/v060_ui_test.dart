import 'package:brahma/app/app_prefs.dart';
import 'package:brahma/app/apps.dart';
import 'package:brahma/app/linked_releases.dart';
import 'package:brahma/app/theme_prefs.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeThemeMode extends ThemeModeNotifier {
  _FakeThemeMode(this.initial);
  ThemeMode initial;

  @override
  Future<ThemeMode> build() async => initial;

  @override
  Future<void> set(ThemeMode mode) async {
    initial = mode;
    state = AsyncData(mode);
  }
}

void main() {
  test('LinkedReleaseCache round-trips through JSON and filters blank values', () {
    final now = DateTime.utc(2026, 12, 15, 2, 0);
    final cache = LinkedReleaseCache(now, const {'o/kosha': 'v0.1.0-alpha.3', 'o/empty': ''});
    final restored = LinkedReleaseCache.fromJson(cache.toJson());
    expect(restored, isNotNull);
    expect(restored!.fetched, now);
    expect(restored.tags, {'o/kosha': 'v0.1.0-alpha.3'});
  });

  test('AppPrefs preserves welcomed flag through JSON', () {
    const fresh = AppPrefs();
    expect(fresh.welcomed, isFalse);
    final saved = AppPrefs.fromJson(const AppPrefs(welcomed: true).toJson());
    expect(saved.welcomed, isTrue);
  });

  test('Every linked app defines a valid repo slug', () {
    for (final app in linkedApps) {
      expect(app.repo, isNotNull, reason: app.name);
      expect(app.repo!, contains('/'), reason: app.name);
    }
  });

  testWidgets('AppearanceCard switches theme mode between System, Light, and Dark', (tester) async {
    final notifier = _FakeThemeMode(ThemeMode.system);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [themeModeProvider.overrideWith(() => notifier)],
        child: const MaterialApp(home: Scaffold(body: AppearanceCard())),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Appearance'), findsOneWidget);
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(notifier.initial, ThemeMode.dark);

    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();
    expect(notifier.initial, ThemeMode.light);
  });
}
