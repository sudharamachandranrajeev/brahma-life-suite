import 'package:brahma/app/app_prefs.dart';
import 'package:brahma/app/apps.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('AppPrefs defaults keep all apps visible in default order', () {
    const prefs = AppPrefs();
    expect(prefs.isCustomized, isFalse);
    expect(prefs.visibleSuiteApps(suiteApps).length, suiteApps.length);
    expect(prefs.visibleLinkedApps(linkedApps).length, linkedApps.length);
  });

  test('AppPrefs hides, pins, orders, and round-trips through JSON', () {
    final firstId = suiteApps.first.identity.id;
    final lastId = suiteApps.last.identity.id;
    final linkedKey = AppPrefs.linkedAppKey(linkedApps.first);

    final prefs = AppPrefs(hidden: {firstId, linkedKey}, pinned: {lastId}, order: [lastId, firstId]);

    final restored = AppPrefs.fromJson(prefs.toJson());
    expect(restored.isCustomized, isTrue);
    expect(restored.isHidden(firstId), isTrue);
    expect(restored.isPinned(lastId), isTrue);

    final visibleSuite = restored.visibleSuiteApps(suiteApps);
    expect(visibleSuite.first.identity.id, lastId);
    expect(visibleSuite.any((a) => a.identity.id == firstId), isFalse);

    final visibleLinked = restored.visibleLinkedApps(linkedApps);
    expect(visibleLinked.any((a) => AppPrefs.linkedAppKey(a) == linkedKey), isFalse);
  });
}
