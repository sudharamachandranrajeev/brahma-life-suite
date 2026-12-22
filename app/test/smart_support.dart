import 'dart:async';
import 'dart:typed_data';

import 'package:brahma/app/backup.dart';
import 'package:brahma/app/backup_reminder.dart';
import 'package:brahma/app/linked_releases.dart';
import 'package:brahma/app/providers.dart';
import 'package:brahma/app/session.dart';
import 'package:brahma/app/sight_watches.dart';
import 'package:brahma/app/suite_actions.dart';
import 'package:brahma/ui/sight_page.dart' show picturePickerProvider;
import 'package:brahma_core/brahma_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

/// Local settings in memory; a second root on the same one is a restart.
class FakeDb implements SyncedDatabase {
  final Map<String, String> settings = {'suite.apps.prefs': '{"welcomed":true}', 'onboarding.sync': 'done'};

  /// Setting damaged data aside fails.
  bool copiesFail = false;

  /// What reading the learned items waits for, when a test wants to hold it
  /// or make it fail.
  Future<void>? knowing;
  @override
  Future<String?> localSetting(String key) async {
    if (key == 'learn.knowledge.v1') await knowing;
    return settings[key];
  }

  @override
  Future<void> setLocalSetting(String key, String value) async {
    if (copiesFail && key.endsWith('.damaged')) throw StateError('no room');
    settings[key] = value;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Nobody is signed in to sync.
class _Keys implements KeyVault {
  @override
  Future<Map<String, Object?>?> session() async => null;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeSession implements CoreSession {
  FakeSession(this.db);
  @override
  final FakeDb db;
  @override
  final KeyVault keys = _Keys();
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeSuite implements SuiteSession {
  FakeSuite(this.apps, {FakeDb? db}) : hub = FakeSession(db ?? FakeDb());
  @override
  final List<SuiteApp> apps;
  @override
  final CoreSession hub;
  @override
  final List<CoreSession> sessions = const [];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Sync extends SyncController {
  @override
  SyncState build() => const SyncState(SyncPhase.signedOut);
}

class FakeLock extends AppLock {
  FakeLock(this.locked);
  final bool locked;
  @override
  Future<AppLockState> build() async => AppLockState(enabled: true, locked: locked);
  void set({required bool locked}) => state = AsyncData(AppLockState(enabled: true, locked: locked));
}

class FakeSetup extends HelpAiSettings {
  FakeSetup(this.initial);
  final HelpAiSetup initial;
  @override
  Future<HelpAiSetup> build() async => initial;
  void change(HelpAiSetup setup) => state = AsyncData(setup);
}

/// Keeps what would have been sent, and sends nothing.
class FakeAsker extends HelpAsker {
  FakeAsker(super.setup, this.sent);
  final List<String> sent;
  @override
  Future<String> ask(String system, List<HelpTurn> turns) async {
    sent.add(turns.single.text);
    return 'It costs 2.50.';
  }
}

/// Windows that exist only here.
class FakeScreen implements ScreenCapture {
  List<SightWindow> open = const [
    SightWindow(id: 1, title: 'Prices', processId: -1),
    SightWindow(id: 2, title: 'Parcel tracking', processId: -2),
  ];
  int shade = 0, looks = 0;
  Object? trouble;
  @override
  String? get unsupported => null;
  @override
  bool get listsWindows => true;
  @override
  Future<List<SightWindow>> windows() async => open;
  @override
  Future<SightFrame> capture(SightTarget target) async {
    looks++;
    if (trouble case final t?) throw t;
    return SightFrame(16, 16, Uint8List(1024)..fillRange(0, 1024, shade));
  }
}

class FakeReader implements SightReader {
  List<String> lines = ['Tea 2.50'];
  @override
  String get name => 'fake';
  @override
  Future<SightText> read(SightFrame frame) async => SightText([
    for (final l in lines) SightLine([SightWord(l, left: 0, top: 0, right: 1, bottom: 1)]),
  ]);
}

/// Time that stands still until [next] is called.
class FakeSightClock implements SightClock {
  final _due = <(Timer, void Function())>[];
  @override
  DateTime now() => DateTime(2026, 12, 22, 10);
  @override
  Timer after(Duration wait, void Function() run) {
    final timer = Timer(const Duration(days: 1), () {});
    _due.add((timer, run));
    return timer;
  }

  int get waiting => _due.where((d) => d.$1.isActive).length;

  /// Lets every look that is still wanted happen now.
  void next() {
    final due = [..._due];
    _due.clear();
    for (final (timer, run) in due) {
      if (!timer.isActive) continue;
      timer.cancel();
      run();
    }
  }

  void dispose() {
    for (final (timer, _) in _due) {
      timer.cancel();
    }
  }
}

SuiteApp dummyApp(String id, String name, {List<WorkflowAction> actions = const [], Widget? home}) =>
    SuiteApp(
      identity: AppIdentity(id: id, name: name, androidPackage: 'com.brahma.$id'),
      tagline: '$name tagline',
      icon: Icons.apps,
      open: (_) => throw UnimplementedError(),
      overrides: (_) => const [],
      hints: const {},
      theme: (_, _) => ThemeData.light(),
      home: (_) => home ?? Scaffold(body: Text('$name home screen')),
      summary: (_) => const SizedBox.shrink(),
      workflowActions: actions,
    );

/// Everything the suite's screens need, all of it pretend.
class Smart {
  Smart({List<SuiteApp>? apps, this.setup = const HelpAiSetup(), FakeDb? db, this.locked = false})
    : apps = apps ?? [dummyApp('artha', 'Artha'), dummyApp('vidya', 'Vidya')],
      db = db ?? FakeDb();

  final List<SuiteApp> apps;
  final HelpAiSetup setup;
  final FakeDb db;
  final bool locked;
  final screen = FakeScreen();
  final reader = FakeReader();

  /// Reads instead of [reader] when set, as on Android.
  SightReader? androidReader;
  final clock = FakeSightClock();
  final sent = <String>[];
  DateTime now = DateTime(2026, 12, 22, 10);

  /// Time for the workflows' limits. It stands still, so without
  /// [pastQuietTime] a second event for the same workflow is held, by a real
  /// timer of that length.
  Duration ticks = Duration.zero;
  void pastQuietTime() => ticks += WorkflowEngine.quietTime;

  /// Runs just before a question would go to the AI.
  void Function()? beforeAsking;

  /// The AI fails with this instead of answering.
  Object? aiFails;

  /// What picking a picture waits for, when a test wants to hold it.
  Future<void>? picking;

  /// What workflows may do, when a test needs its own; invalidate
  /// [workflowActionsProvider] after a change.
  List<WorkflowAction>? actions;

  List<Override> get overrides => [
    suiteProvider.overrideWithValue(FakeSuite(apps)),
    coreSessionProvider.overrideWithValue(FakeSession(db)),
    appIdentityProvider.overrideWithValue(brahmaIdentity),
    hintTextsProvider.overrideWithValue(const {}),
    workflowActionsProvider.overrideWith(
      (ref) => actions ?? suiteWorkflowActionsFor(apps, ai: ref.watch(helpAiProvider).value),
    ),
    learnClockProvider.overrideWithValue(() => now),
    learnTicksProvider.overrideWithValue(() => ticks),
    appLockProvider.overrideWith(() => FakeLock(locked)),
    syncProvider.overrideWith(_Sync.new),
    helpAiProvider.overrideWith(() => FakeSetup(setup)),
    helpAskerProvider.overrideWithValue((s) async {
      beforeAsking?.call();
      if (aiFails case final e?) throw e;
      return FakeAsker(s, sent);
    }),
    screenCaptureProvider.overrideWithValue(screen),
    picturePickerProvider.overrideWithValue(() async {
      await picking;
      return Uint8List(1);
    }),
    sightReaderProvider.overrideWithValue(androidReader ?? reader),
    sightClockProvider.overrideWithValue(clock),
    sentinelProvider.overrideWithValue(const SentinelReport([], checking: false, snoozed: 0)),
    startupUpdateProvider.overrideWith((_) async => null),
    localBackupCountProvider.overrideWith((_) async => 1),
    backupStatusProvider.overrideWith(
      (_) async => BackupStatus(
        count: 1,
        latestBackupUtc: DateTime.utc(2026, 12, 22),
        daysSinceLatest: 0,
        isOverdue: false,
        intervalDays: 14,
        reminderEnabled: true,
      ),
    ),
    linkedReleaseDetailsProvider.overrideWith((_) async => const {}),
    linkedReleasesProvider.overrideWith((_) async => const <String, String>{}),
  ];

  ProviderContainer container() => ProviderContainer(overrides: overrides, retry: (_, _) => null);
}

/// Lets everything that is ready run, without waiting for time to pass.
Future<void> settleEvents() async {
  for (var i = 0; i < 40; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}
