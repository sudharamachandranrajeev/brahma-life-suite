import 'dart:async';

import 'package:brahma_core/brahma_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'suite_events.dart';

/// The user's switch for reading and watching, on by default.
class SightOn extends AsyncNotifier<bool> {
  static const _key = 'suite.sight.on';

  @override
  Future<bool> build() async => await ref.watch(coreSessionProvider).db.localSetting(_key) != 'off';

  Future<void> set(bool on) async {
    await ref.read(coreSessionProvider).db.setLocalSetting(_key, on ? 'on' : 'off');
    if (ref.mounted) state = AsyncData(on);
  }
}

final sightOnProvider = AsyncNotifierProvider<SightOn, bool>(SightOn.new);

/// Whether the user has agreed to Google ML Kit reading pictures here. False
/// where it is not what reads them. Refresh it after anything that may ask.
final mlKitAgreedProvider = FutureProvider.autoDispose<bool>(
  (ref) async => switch (ref.watch(sightReaderProvider)) {
    MlKitSightReader(isInApp: true) => await ref.watch(sightConsentProvider).given(),
    _ => false,
  },
);

enum WatchStatus { watching, paused, stopped }

/// One window on the watch list.
class SightWatch {
  const SightWatch({
    required this.window,
    required this.every,
    required this.status,
    this.changedAt,
    this.change = '',
    this.note = '',
  });

  final SightWindow window;
  final Duration every;
  final WatchStatus status;

  /// When it last changed and what was new.
  final DateTime? changedAt;
  final String change;

  /// Why it stopped or what is in the way; empty when all is well.
  final String note;

  /// On, even if it waits for the app lock.
  bool get isOn => status != WatchStatus.stopped;

  SightWatch _with({WatchStatus? status, DateTime? changedAt, String? change, String? note}) => SightWatch(
    window: window,
    every: every,
    status: status ?? this.status,
    changedAt: changedAt ?? this.changedAt,
    change: change ?? this.change,
    note: note ?? this.note,
  );
}

/// How time passes for the watchers; tests override it.
final sightClockProvider = Provider<SightClock>((ref) => const SightClock());

/// The windows the user asked Brahma to watch. The list lives in memory only,
/// so nothing is watched after a restart until the user starts it again. The
/// app's root listens to it, which keeps the pause for the app lock working.
class SightWatches extends Notifier<List<SightWatch>> {
  static const intervals = [
    Duration(seconds: 5),
    Duration(seconds: 15),
    Duration(seconds: 30),
    Duration(minutes: 1),
    Duration(minutes: 5),
  ];
  static const usual = Duration(seconds: 15);

  /// Each look costs some work, so not too many at once.
  static const maxOn = 5;

  final _running = <int, (SightWatcher, StreamSubscription<SightEvent>)>{};

  /// What each window said last, to notice what changed during a pause.
  final _texts = <int, SightText>{};

  /// How often the user stopped each one, so that a change on its way to the
  /// workflows knows it is no longer wanted.
  final _stops = <int, int>{};

  @override
  List<SightWatch> build() {
    ref.listen(appLockProvider, (_, next) => _lockChanged());
    ref.listen(sightOnProvider, (_, next) {
      if (next.value == false) stopAll();
    });
    ref.onDispose(() {
      for (final id in _running.keys.toList()) {
        _halt(id);
      }
    });
    return const [];
  }

  /// Until the lock is known, the app counts as locked.
  bool get _locked => ref.read(appLockProvider).value?.locked ?? true;

  SightWatch? _find(int id) => state.where((w) => w.window.id == id).firstOrNull;

  void _set(SightWatch watch) => state = [
    if (_find(watch.window.id) == null) ...[
      ...state,
      watch,
    ] else
      for (final w in state) w.window.id == watch.window.id ? watch : w,
  ];

  /// Starts watching [window]. Only the user's own tap calls this.
  Future<void> start(SightWindow window, Duration every) async {
    if (window.isOwn) throw SightException('Brahma does not watch its own window.');
    if (!await ref.read(sightOnProvider.future)) {
      throw SightException('Sight is turned off. Turn it on first.');
    }
    if (!ref.mounted) return;
    final others = state.where((w) => w.isOn && w.window.id != window.id).length;
    if (others >= maxOn) {
      throw SightException('Brahma watches at most $maxOn windows at a time. Stop one first.');
    }
    _halt(window.id);
    _texts.remove(window.id);
    _set(
      SightWatch(window: window, every: every, status: _locked ? WatchStatus.paused : WatchStatus.watching),
    );
    if (!_locked) _begin(window, every);
  }

  /// The user's stop. Changes that still wait for a workflow go too; a
  /// question on screen and a workflow already running stay.
  void stop(int id) {
    _halt(id);
    _texts.remove(id);
    _stops[id] = (_stops[id] ?? 0) + 1;
    ref.read(suiteReporterProvider).dropChanges(id).ignore();
    final watch = _find(id);
    if (watch != null && watch.isOn) _set(watch._with(status: WatchStatus.stopped, note: ''));
  }

  void stopAll() {
    for (final w in state) {
      stop(w.window.id);
    }
  }

  void remove(int id) {
    stop(id);
    state = [
      for (final w in state)
        if (w.window.id != id) w,
    ];
  }

  void _begin(SightWindow window, Duration every) {
    final watcher = SightWatcher(
      window,
      capture: ref.read(screenCaptureProvider),
      reader: ref.read(sightReaderProvider),
      every: every,
      clock: ref.read(sightClockProvider),
    );
    _running[window.id] = (watcher, watcher.events.listen((e) => _onEvent(window.id, e)));
    watcher.start();
  }

  void _halt(int id) {
    if (_running.remove(id) case (final watcher, final events)?) {
      events.cancel().ignore();
      watcher.stop().ignore();
    }
  }

  void _lockChanged() {
    final locked = _locked;
    for (final w in state) {
      if (locked && w.status == WatchStatus.watching) {
        _halt(w.window.id);
        _set(w._with(status: WatchStatus.paused));
      } else if (!locked && w.status == WatchStatus.paused) {
        _set(w._with(status: WatchStatus.watching));
        _begin(w.window, w.every);
      }
    }
  }

  void _onEvent(int id, SightEvent event) {
    final watch = _find(id);
    if (watch == null) return;
    switch (event) {
      case SightChanged():
        final before = _texts[id];
        _texts[id] = event.text;
        // The first look has nothing to compare, unless this is after a pause.
        if (event.first && before == null) return _set(watch._with(note: ''));
        final (:added, :removed) = event.first
            ? sightTextDiff(before!, event.text)
            : (added: event.added, removed: event.removed);
        final words = added.isNotEmpty || removed.isNotEmpty;
        if (event.first && !words) return _set(watch._with(note: ''));
        _set(
          watch._with(
            changedAt: event.at,
            change: added.isNotEmpty
                ? 'New: ${added.take(3).join(' · ')}'
                : words
                ? 'Some text has gone.'
                : 'The picture changed.',
            note: '',
          ),
        );
        final reporter = ref.read(suiteReporterProvider), title = watch.window.title, stops = _stops[id];
        bool wanted() => _stops[id] == stops;
        if (words) {
          reporter.windowChanged(id, title, added: added, removed: removed, wanted: wanted).ignore();
        } else {
          reporter.pictureChanged(id, title, wanted: wanted).ignore();
        }
      case SightTrouble(:final message):
        _set(watch._with(note: '$message Trying again.'));
      case SightEnded(:final message):
        _running.remove(id);
        _texts.remove(id);
        _set(watch._with(status: WatchStatus.stopped, note: message ?? ''));
    }
  }
}

final sightWatchesProvider = NotifierProvider<SightWatches, List<SightWatch>>(SightWatches.new);
