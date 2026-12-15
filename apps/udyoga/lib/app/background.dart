/// The refresh that runs while Udyoga is closed, on each platform:
/// WorkManager on Android, a systemd user timer on Linux and a Task
/// Scheduler entry on Windows, each running [refreshOnce] with no window.
/// The parts that need no platform are in domain/background.dart.
library;

import 'dart:io';

import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:workmanager/workmanager.dart';

import '../domain/advisor.dart';
import '../domain/ats.dart';
import '../domain/background.dart';
import '../domain/cqc.dart';
import '../domain/expiry.dart';
import '../domain/polite.dart';
import '../domain/recipes.dart';
import '../domain/site_watch.dart';
import '../domain/refresh.dart';
import '../domain/route_refresh.dart';
import '../domain/sponsors.dart';
import 'providers.dart';
import 'session.dart';

/// WorkManager's name for the periodic refresh.
const backgroundTaskName = 'udyoga.refresh';

/// WorkManager's name for the CQC data download on Android, which waits
/// for an unmetered network (Wi-Fi) so it never uses mobile data.
const cqcTaskName = 'udyoga.cqc';

/// Android runs this in a fresh engine when WorkManager starts the job,
/// whether or not the app is open.
@pragma('vm:entry-point')
void backgroundDispatcher() {
  Workmanager().executeTask(
    (task, input) async =>
        task == cqcTaskName ? await cqcOnce(force: input?['force'] == true) == 0 : await refreshOnce() == 0,
  );
}

/// The CQC download with no window (Android, on Wi-Fi): with the person's
/// consent, loads this month's file when it is new, or now when [force].
Future<int> cqcOnce({bool force = false}) async {
  WidgetsFlutterBinding.ensureInitialized();
  final AppSession session;
  try {
    session = await AppSession.open(KeyVault(const DeviceSecretStore(), udyogaIdentity));
  } on Object catch (e) {
    debugPrint('Udyoga CQC download: could not open the database: $e');
    return 2;
  }
  final client = http.Client();
  try {
    final dir = (await getApplicationSupportDirectory()).path;
    final store = CqcStore(
      session.db,
      PoliteFetcher(session.db, client),
      Directory('$dir${Platform.pathSeparator}cqc'),
    );
    if (!(await store.status()).consent) return 0;
    if (force) {
      await store.load(await store.currentFile());
    } else {
      await store.refreshIfDue();
    }
    return 0;
  } on Object catch (e) {
    debugPrint('Udyoga CQC download failed: $e');
    return 1;
  } finally {
    client.close();
    await session.db.close();
  }
}

/// On Android, puts the CQC download in WorkManager's hands, on Wi-Fi
/// only: a weekly look for a new monthly file and, with [now], one run as
/// soon as there is Wi-Fi. [on] false takes both away.
Future<void> scheduleCqcDownload({required bool on, bool now = false}) async {
  final wm = Workmanager();
  await wm.initialize(backgroundDispatcher);
  if (!on) {
    await wm.cancelByUniqueName(cqcTaskName);
    await wm.cancelByUniqueName('$cqcTaskName.now');
    return;
  }
  final wifi = Constraints(networkType: NetworkType.unmetered, requiresBatteryNotLow: true);
  await wm.registerPeriodicTask(
    cqcTaskName,
    cqcTaskName,
    frequency: const Duration(days: 7),
    constraints: wifi,
    existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
  );
  if (now) {
    await wm.registerOneOffTask(
      '$cqcTaskName.now',
      cqcTaskName,
      constraints: wifi,
      inputData: {'force': true},
      existingWorkPolicy: ExistingWorkPolicy.replace,
    );
  }
}

/// One refresh with no window: opens the database with the key from the
/// system keychain, runs the routine refresh under the refresh lock,
/// notifies and records the run. Returns the process exit code.
Future<int> refreshOnce() async {
  WidgetsFlutterBinding.ensureInitialized();
  final AppSession session;
  try {
    session = await AppSession.open(KeyVault(const DeviceSecretStore(), udyogaIdentity));
  } on Object catch (e) {
    // Nothing to record into; the system log keeps it.
    debugPrint('Udyoga background refresh: could not open the database: $e');
    return 2;
  }
  final client = http.Client();
  try {
    final dir = (await getApplicationSupportDirectory()).path;
    final book = session.book;
    Advisor? advisor;
    try {
      advisor = await advisorFor(book, client);
    } on Object {
      // No usable AI: the feeds still run.
    }
    final run = await HeadlessRefresh(
      book: book,
      refresher: Refresher(
        book,
        client,
        advisor: advisor,
        sponsors: SponsorStore(Directory('$dir${Platform.pathSeparator}sponsors'), client, session.db),
        // Phones fetch the CQC file from their own Wi-Fi-only task.
        cqc: Platform.isAndroid
            ? null
            : CqcStore(
                session.db,
                PoliteFetcher(session.db, client),
                Directory('$dir${Platform.pathSeparator}cqc'),
              ),
        secrets: session.keys.store,
        goneProbe: politeGoneProbe(PoliteFetcher(session.db, client)),
        watch: EmployerWatch(book, client),
        siteWatch: SiteWatch(session.db, client),
        recipes: () => recipeFetchFor(session.db, client),
        routes: RouteRefresh(client, session.db),
        leaseOnly: true,
      ),
      lock: RefreshLock.inFolder(dir),
      notify: platformNotify(),
    ).run(today: today());
    debugPrint('Udyoga background refresh: ${run.summary}');
    return run.ok ? 0 : 1;
  } on Object catch (e) {
    debugPrint('Udyoga background refresh failed: $e');
    return 1;
  } finally {
    client.close();
    await session.db.close();
  }
}

/// This platform's notification: the shade on Android, notify-send on
/// Linux when it is installed, a toast on Windows; null elsewhere.
Notify? platformNotify() {
  if (Platform.isAndroid) return _androidNotify;
  if (Platform.isLinux) return _linuxNotify;
  if (Platform.isWindows) return _windowsNotify;
  return null;
}

Future<void> _windowsNotify(String title, String body) async {
  final plugin = FlutterLocalNotificationsPlugin();
  await plugin.initialize(
    settings: const InitializationSettings(
      windows: WindowsInitializationSettings(
        appName: 'Udyoga',
        appUserModelId: 'Brahma.Udyoga',
        // The toast activator's own id; fixed so Windows keeps one entry
        // for Udyoga in its notification settings.
        guid: 'caf0ee55-6aee-4f23-ba71-66ed9b0a624e',
      ),
    ),
  );
  await plugin.show(id: 900, title: title, body: body);
}

Future<void> _androidNotify(String title, String body) async {
  final plugin = FlutterLocalNotificationsPlugin();
  await plugin.initialize(
    settings: const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')),
  );
  await plugin.show(
    // Clear of the check-in reminders and the mail alerts (1000 and up).
    id: 900,
    title: title,
    body: body,
    notificationDetails: const NotificationDetails(
      android: AndroidNotificationDetails(
        'refresh',
        'New jobs and to-dos',
        channelDescription: 'What the background refresh found while Udyoga was closed.',
      ),
    ),
  );
}

Future<void> _linuxNotify(String title, String body) async {
  final which = await Process.run('which', ['notify-send']);
  if (which.exitCode != 0) return;
  await Process.run('notify-send', ['--app-name=Udyoga', title, body]);
}

/// The path the desktop schedulers start: the AppImage itself when Udyoga
/// runs from one (its mount point changes each run), else this program.
String launcherPath([Map<String, String>? env]) {
  final appImage = (env ?? Platform.environment)['APPIMAGE'] ?? '';
  return appImage.isNotEmpty ? appImage : Platform.resolvedExecutable;
}

/// Puts this device's background refresh in place, or takes it away.
abstract class BackgroundScheduler {
  /// Whether this platform can refresh while Udyoga is closed.
  bool get supported;

  /// What turning it on does, in a few words for Settings.
  String get description;

  /// Whether the schedule is in place now (a desktop entry can be removed
  /// by hand); always true on Android, where WorkManager holds it.
  Future<bool> installed();

  /// Registers or removes the schedule to match [s].
  Future<void> apply(BackgroundSettings s);

  /// When the scheduler says the next run is, or null when it does not.
  Future<DateTime?> nextRun();
}

class AndroidScheduler implements BackgroundScheduler {
  var _ready = false;

  @override
  bool get supported => true;

  @override
  String get description =>
      'Android runs it when there is a network and the battery is not low, so it can be late.';

  @override
  Future<bool> installed() async => true;

  @override
  Future<void> apply(BackgroundSettings s) async {
    final wm = Workmanager();
    if (!_ready) {
      await wm.initialize(backgroundDispatcher);
      _ready = true;
    }
    if (!s.on) return wm.cancelByUniqueName(backgroundTaskName);
    await wm.registerPeriodicTask(
      backgroundTaskName,
      backgroundTaskName,
      frequency: s.every,
      constraints: Constraints(networkType: NetworkType.connected, requiresBatteryNotLow: true),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
      backoffPolicy: BackoffPolicy.exponential,
      backoffPolicyDelay: const Duration(minutes: 15),
    );
  }

  @override
  Future<DateTime?> nextRun() async => null;
}

class LinuxScheduler implements BackgroundScheduler {
  LinuxScheduler(this.timer, {String? exe}) : exe = exe ?? launcherPath();
  final SystemdTimer timer;
  final String exe;

  @override
  bool get supported => true;

  @override
  String get description =>
      'Adds a systemd user timer (${timer.unitDir}/${SystemdTimer.name}.timer). It runs only while you are '
      'logged in to a desktop session: not over SSH, and not on a machine without a screen.';

  @override
  Future<bool> installed() => timer.installed();

  @override
  Future<void> apply(BackgroundSettings s) => s.on ? timer.install(exe, s.every) : timer.remove();

  @override
  Future<DateTime?> nextRun() => timer.nextRun();
}

class WindowsScheduler implements BackgroundScheduler {
  WindowsScheduler(this.task, {String? exe}) : exe = exe ?? launcherPath();
  final WindowsTask task;
  final String exe;

  @override
  bool get supported => true;

  @override
  String get description => 'Adds a Task Scheduler entry (${WindowsTask.name}).';

  @override
  Future<bool> installed() => task.installed();

  @override
  Future<void> apply(BackgroundSettings s) => s.on ? task.install(exe, s.every) : task.remove();

  @override
  Future<DateTime?> nextRun() async => null;
}

class NoScheduler implements BackgroundScheduler {
  const NoScheduler();
  @override
  bool get supported => false;
  @override
  String get description => '';
  @override
  Future<bool> installed() async => false;
  @override
  Future<void> apply(BackgroundSettings s) async {}
  @override
  Future<DateTime?> nextRun() async => null;
}

/// This platform's scheduler; tests override it.
final backgroundSchedulerProvider = Provider<BackgroundScheduler>((ref) {
  if (Platform.isAndroid) return AndroidScheduler();
  if (Platform.isLinux) return LinuxScheduler(SystemdTimer.forUser());
  if (Platform.isWindows) return WindowsScheduler(WindowsTask());
  return const NoScheduler();
});

/// The background refresh as Settings shows it.
typedef BackgroundStatus = ({
  BackgroundSettings settings,
  BackgroundRun? last,
  bool installed,
  DateTime? next,
});

final backgroundStatusProvider = FutureProvider<BackgroundStatus>((ref) async {
  ref.watch(revisionProvider);
  final book = ref.watch(sessionProvider).book;
  final scheduler = ref.watch(backgroundSchedulerProvider);
  final settings = await book.backgroundSettings();
  final last = await book.lastBackgroundRun();
  final installed = scheduler.supported && await scheduler.installed();
  final scheduled = settings.on && installed ? await scheduler.nextRun() : null;
  return (
    settings: settings,
    last: last,
    installed: installed,
    next: nextBackgroundRun(settings, last, scheduled: scheduled),
  );
});

extension BackgroundControl on WidgetRef {
  /// Saves [s] and puts the schedule in place to match; a scheduler that
  /// fails leaves the setting off and rethrows.
  Future<void> setBackground(BackgroundSettings s) async {
    final book = read(sessionProvider).book;
    try {
      await read(backgroundSchedulerProvider).apply(s);
      await book.setBackgroundSettings(s);
    } on Object {
      if (s.on) await book.setBackgroundSettings(s.copyWith(on: false));
      rethrow;
    } finally {
      changed();
    }
  }

  /// At start on Android: registers the periodic work (when the user turned
  /// it on) so it survives an update, or cancels it. Desktop entries change only from Settings.
  Future<void> syncBackground() async {
    final scheduler = read(backgroundSchedulerProvider);
    if (scheduler is! AndroidScheduler) return;
    await scheduler.apply(await read(sessionProvider).book.backgroundSettings()).catchError((_) {});
  }
}
