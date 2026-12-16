import 'dart:convert';

import 'package:brahma_core/brahma_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'apps.dart';

/// User choices for which Brahma apps appear on the home screen, in what
/// order, and which ones are pinned to the top. Kept on this device only.
class AppPrefs {
  const AppPrefs({
    this.hidden = const {},
    this.pinned = const {},
    this.order = const [],
    this.welcomed = false,
  });

  /// Ids of hidden apps: [AppIdentity.id] for built-in apps, or
  /// [linkedAppKey] for linked apps.
  final Set<String> hidden;

  /// Ids of built-in apps pinned to the front of the home grid.
  final Set<String> pinned;

  /// Preferred order of built-in app ids. Any new app not listed yet appears
  /// at the end in its default order.
  final List<String> order;

  /// Whether the first-launch "Choose your apps" prompt has been dismissed.
  final bool welcomed;

  static String linkedAppKey(LinkedApp app) => 'linked:${app.name.toLowerCase()}';

  bool isHidden(String id) => hidden.contains(id);
  bool isPinned(String id) => pinned.contains(id);
  bool get isCustomized => hidden.isNotEmpty || pinned.isNotEmpty || order.isNotEmpty;

  /// Returns [all] in the user's preferred order (pinned first, then custom
  /// order, then any remaining apps in their default order).
  List<SuiteApp> orderedSuiteApps(List<SuiteApp> all) {
    final index = <String, int>{for (var i = 0; i < order.length; i++) order[i]: i};
    final defaultIndex = <String, int>{for (var i = 0; i < all.length; i++) all[i].identity.id: i};
    final sorted = [...all];
    sorted.sort((a, b) {
      final aPin = pinned.contains(a.identity.id) ? 0 : 1;
      final bPin = pinned.contains(b.identity.id) ? 0 : 1;
      if (aPin != bPin) return aPin.compareTo(bPin);
      final aOrd = index[a.identity.id] ?? (order.length + (defaultIndex[a.identity.id] ?? 0));
      final bOrd = index[b.identity.id] ?? (order.length + (defaultIndex[b.identity.id] ?? 0));
      return aOrd.compareTo(bOrd);
    });
    return sorted;
  }

  /// Built-in apps that are currently enabled, in display order.
  List<SuiteApp> visibleSuiteApps(List<SuiteApp> all) => [
    for (final app in orderedSuiteApps(all))
      if (!hidden.contains(app.identity.id)) app,
  ];

  /// Linked apps that are currently enabled, in their default order.
  List<LinkedApp> visibleLinkedApps(List<LinkedApp> all) => [
    for (final app in all)
      if (!hidden.contains(linkedAppKey(app))) app,
  ];

  static AppPrefs fromJson(Object? raw) {
    if (raw is! Map) return const AppPrefs();
    List<String> list(Object? v) => v is List
        ? [
            for (final x in v)
              if (x is String) x,
          ]
        : const [];
    return AppPrefs(
      hidden: list(raw['hidden']).toSet(),
      pinned: list(raw['pinned']).toSet(),
      order: list(raw['order']),
      welcomed: raw['welcomed'] == true,
    );
  }

  Map<String, Object?> toJson() => {
    'hidden': hidden.toList()..sort(),
    'pinned': pinned.toList()..sort(),
    'order': order,
    'welcomed': welcomed,
  };
}

/// Loads and saves [AppPrefs] in Brahma's local encrypted database.
class AppPrefsNotifier extends AsyncNotifier<AppPrefs> {
  static const _key = 'suite.apps.prefs';
  Future<void> _queue = Future<void>.value();

  Future<T> _serialized<T>(Future<T> Function() action) {
    final run = _queue.then((_) => action());
    _queue = run.then<void>((_) {}, onError: (_) {});
    return run;
  }

  @override
  Future<AppPrefs> build() async {
    final saved = await ref.watch(coreSessionProvider).db.localSetting(_key);
    if (saved == null || saved.isEmpty) return const AppPrefs();
    try {
      return AppPrefs.fromJson(jsonDecode(saved));
    } on FormatException {
      return const AppPrefs();
    }
  }

  Future<AppPrefs> _current() async => state.value ?? await future;

  Future<void> _save(AppPrefs next) => _serialized(() async {
    if (!ref.mounted) return;
    await _current();
    if (!ref.mounted) return;
    await ref.read(coreSessionProvider).db.setLocalSetting(_key, jsonEncode(next.toJson()));
    if (ref.mounted) state = AsyncData(next);
  });

  Future<void> setEnabled(String id, bool enabled) async {
    final cur = await _current();
    final nextHidden = {...cur.hidden};
    if (enabled) {
      nextHidden.remove(id);
    } else {
      nextHidden.add(id);
    }
    await _save(AppPrefs(hidden: nextHidden, pinned: cur.pinned, order: cur.order, welcomed: true));
  }

  Future<void> togglePinned(String id) async {
    final cur = await _current();
    final nextPinned = {...cur.pinned};
    if (!nextPinned.remove(id)) nextPinned.add(id);
    await _save(AppPrefs(hidden: cur.hidden, pinned: nextPinned, order: cur.order, welcomed: true));
  }

  Future<void> reorder(List<SuiteApp> currentOrdered, int oldIndex, int newIndex) async {
    final cur = await _current();
    final ids = [for (final a in currentOrdered) a.identity.id];
    if (oldIndex < 0 || oldIndex >= ids.length) return;
    final target = newIndex.clamp(0, ids.length - 1);
    final moved = ids.removeAt(oldIndex);
    ids.insert(target, moved);
    await _save(AppPrefs(hidden: cur.hidden, pinned: cur.pinned, order: ids, welcomed: true));
  }

  Future<void> dismissWelcome() async {
    final cur = await _current();
    await _save(AppPrefs(hidden: cur.hidden, pinned: cur.pinned, order: cur.order, welcomed: true));
  }

  Future<void> resetDefaults() => _save(const AppPrefs(welcomed: true));

  Future<void> replaceAll(AppPrefs next) => _save(next);
}

final appPrefsProvider = AsyncNotifierProvider<AppPrefsNotifier, AppPrefs>(AppPrefsNotifier.new);
