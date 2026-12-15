import 'dart:async';
import 'dart:convert';

import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:udyoga/app/app.dart';
import 'package:udyoga/app/background.dart';
import 'package:udyoga/app/modules.dart';
import 'package:udyoga/app/providers.dart';
import 'package:udyoga/app/session.dart';
import 'package:udyoga/domain/background.dart';
import 'package:udyoga/domain/book.dart';
import 'package:udyoga/domain/page_reader.dart';
import 'package:udyoga/ui/site_browser.dart';

import 'support.dart';

/// The whole app over a fresh in-memory database, for widget tests.
class AppHarness {
  AppHarness(this.tester);
  final WidgetTester tester;
  late AppSession session;

  /// Stands in for the in-app web view, which needs a real platform.
  final browser = FakeSiteBrowser();

  /// Stands in for WorkManager, systemd and Task Scheduler, so no test
  /// touches the machine's own timers.
  final scheduler = FakeScheduler();

  CareerBook get book => session.book;

  /// Opens the database; [seed] runs before the app starts.
  Future<void> open({Future<void> Function(CareerBook book)? seed}) async {
    await tester.runAsync(() async {
      final store = await Store.open(memoryDatabase());
      session = AppSession(KeyVault(MemorySecretStore(), udyogaIdentity), store, CareerBook(store));
      // Past the first-run choice between this device only and sync.
      await session.db.setLocalSetting('onboarding.sync', 'done');
      await seed?.call(session.book);
    });
  }

  /// Starts the app; [overrides] stand in for more (a fake mail server),
  /// [home] shows one widget in place of the shell, and [client] answers
  /// the app's web requests (by default, [quietClient]).
  Future<void> run({List<Override> overrides = const [], Widget? home, http.Client? client}) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...udyogaOverrides(session, client: client ?? quietClient()),
          siteBrowserProvider.overrideWithValue(() => browser),
          backgroundSchedulerProvider.overrideWithValue(scheduler),
          // The real device checks run system programs with a 15-second
          // timeout, which outlives a test that opens Settings.
          deviceFactsProvider.overrideWith((ref) async => const DeviceFacts()),
          ...overrides,
        ],
        retry: (_, _) => null,
        child: home == null ? const UdyogaApp() : UdyogaApp(home: home),
      ),
    );
    await settle();
  }

  Future<void> close() async {
    // Disposing the scope stops the sync and refresh timers.
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() => session.db.close());
  }

  /// Lets database work (real I/O) and animations finish.
  Future<void> settle() async {
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 400));
    }
  }

  Future<void> tap(Finder f) async {
    await tester.ensureVisible(f);
    await tester.pump();
    await tester.tap(f);
    await settle();
  }

  Future<void> tapText(String text) => tap(find.text(text).last);

  /// Types into the text field labelled [label].
  Future<void> enter(String label, String text) async {
    final f = find.widgetWithText(TextField, label).last;
    await tester.ensureVisible(f);
    await tester.enterText(f, text);
    await tester.pump();
  }

  /// Goes to a page: through the rail (desktop) or the dock (phone) to its
  /// navigation entry and, when the entry groups pages, through the entry's
  /// switch to the page.
  Future<void> go(String page) async {
    final target = allPages.where((p) => p.label == page).firstOrNull;
    final group = target == null ? null : groupOf(target.id);
    await _entry(group?.label ?? page);
    if (group == null) return;
    // On a narrow screen a crowded switch shows icons, named by tooltips.
    final pills = find.byKey(ValueKey('pills.${group.id}'));
    final label = find.descendant(of: pills, matching: find.text(page));
    await tap(
      label.evaluate().isNotEmpty ? label : find.descendant(of: pills, matching: find.byTooltip(page)),
    );
  }

  /// Goes to a navigation entry through the rail or the dock.
  Future<void> _entry(String page) async {
    final rail = find.descendant(of: find.byType(NavigationRail), matching: find.text(page));
    if (rail.evaluate().isNotEmpty) return tap(rail);
    // Phones: the dock holds every screen and scrolls to the one asked for.
    await tap(
      find.descendant(
        of: find.byWidgetPredicate((w) => '${w.runtimeType}' == '_Dock'),
        matching: find.byTooltip(page),
      ),
    );
  }

  void desktop() => _size(const Size(1400, 900));

  void phone() => _size(const Size(390, 844));

  void _size(Size s) {
    tester.view.physicalSize = s;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }
}

/// A site open inside Udyoga (as on Windows), showing [current]; with
/// [embed] off, open in a window of its own (as on Linux).
class FakeSiteBrowser implements SiteBrowser {
  final opened = <String>[];
  ({String url, String title, String text})? current;
  var embed = true;

  /// What the address bar shows; set by [open], changed by tests.
  final siteState = ValueNotifier(const SiteState());
  var backs = 0, forwards = 0, reloads = 0, suspends = 0, resumes = 0;

  /// When set, [open] waits for it, as a slow web view start-up does.
  Completer<void>? gate;

  @override
  ValueListenable<SiteState>? get state => embed ? siteState : null;

  @override
  Future<void> back() async => backs++;

  @override
  Future<void> forward() async => forwards++;

  @override
  Future<void> reload() async => reloads++;

  @override
  Future<void> suspend() async => suspends++;

  @override
  Future<void> resume() async => resumes++;

  @override
  Future<Widget?> open(String url, {required String title}) async {
    await gate?.future;
    opened.add(url);
    siteState.value = siteState.value.copyWith(url: url, title: title);
    return embed ? const SizedBox.expand(key: ValueKey('fake.page')) : null;
  }

  @override
  Future<({String url, String title, String text})?> page() async => opened.isEmpty ? null : current;

  /// What the page reader sees; built from [current] when not set.
  PageSnapshot? snap;
  Uint8List? canvas;

  /// Each fill asked for, as (selector, text).
  final fills = <(String, String)>[];

  @override
  Future<PageSnapshot?> snapshot() async {
    if (opened.isEmpty) return null;
    final c = current;
    return snap ?? (c == null ? null : PageSnapshot(url: c.url, title: c.title, text: c.text));
  }

  @override
  Future<Uint8List?> canvasImage() async => canvas;

  @override
  Future<Object?> fillTextBox(String selector, String text) async {
    fills.add((selector, text));
    return '{"ok": true}';
  }

  /// Each "Fill from my answers" fill, as the boxes and values asked for.
  final boxFills = <List<({String selector, String value})>>[];

  /// What each read-only script answers, by script; null when not set.
  final reads = <String, Object?>{};

  /// Every read-only script run, in order.
  final scripts = <String>[];
  var focused = 0;
  var closed = 0;

  @override
  void Function()? onClosed;

  /// The address the web view itself reports; [current]'s when not set.
  String? nativeUrl;

  @override
  Future<String?> currentUrl() async => opened.isEmpty ? null : nativeUrl ?? current?.url;

  /// The origins fills were limited to, in order.
  final fillOrigins = <String>[];

  @override
  Future<Object?> fillBoxes(List<({String selector, String value})> items, {required String origin}) async {
    fillOrigins.add(origin);
    // Like fillFormScript: nothing is filled once the page is on another site.
    final at = Uri.tryParse(nativeUrl ?? current?.url ?? '');
    if (at == null || at.host.isEmpty || at.origin != origin) {
      return jsonEncode({'pageChanged': true, 'results': []});
    }
    boxFills.add(items);
    return jsonEncode({
      'results': [
        for (final i in items) {'s': i.selector, 'ok': true},
      ],
    });
  }

  @override
  Future<Object?> read(String script) async {
    scripts.add(script);
    return reads[script];
  }

  @override
  Future<void> focus() async => focused++;

  @override
  Future<void> close() async => closed++;
}

/// A background scheduler that only remembers what it was asked.
class FakeScheduler implements BackgroundScheduler {
  final applied = <BackgroundSettings>[];

  @override
  bool get supported => true;

  @override
  String get description => 'Adds a test timer.';

  @override
  Future<bool> installed() async => applied.lastOrNull?.on ?? false;

  @override
  Future<void> apply(BackgroundSettings s) async => applied.add(s);

  @override
  Future<DateTime?> nextRun() async => null;
}
