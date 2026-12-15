import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:brahma_core/brahma_core.dart' show today;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vidya/app/app.dart';
import 'package:vidya/app/providers.dart';
import 'package:vidya/domain/book.dart';
import 'package:vidya/domain/curriculum.dart';

import 'app_harness.dart';
import 'seed.dart';
import 'work_log_page_test.dart' show seedLog;

/// Renders the main pages with the real fonts to PNG files, for checking
/// the look and for the README. Runs only when VIDYA_SHOTS names an
/// output folder: `VIDYA_SHOTS=/tmp/shots flutter test test/screenshots_test.dart`.
void main() {
  final out = Platform.environment['VIDYA_SHOTS'];

  Future<void> loadFonts() async {
    Future<void> family(String name, List<String> files) async {
      final loader = FontLoader(name);
      for (final f in files) {
        loader.addFont(Future.value(ByteData.sublistView(File(f).readAsBytesSync())));
      }
      await loader.load();
    }

    await family('Inter', [
      for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) 'assets/fonts/Inter-$w.ttf',
    ]);
    await family('PlusJakartaSans', [
      for (final w in ['Medium', 'SemiBold', 'Bold', 'ExtraBold']) 'assets/fonts/PlusJakartaSans-$w.ttf',
    ]);
    final flutterRoot = Platform.environment['FLUTTER_ROOT'] ?? '';
    final icons = File('$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    if (icons.existsSync()) await family('MaterialIcons', [icons.path]);
  }

  testWidgets('screenshots', skip: out == null, (tester) async {
    await tester.runAsync(loadFonts);
    // Tests draw elevation as black outlines unless told otherwise.
    debugDisableShadows = false;
    final key = GlobalKey();
    var n = 0;

    Future<void> shot(String name) async {
      final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final bytes = await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: tester.view.devicePixelRatio);
        return image.toByteData(format: ui.ImageByteFormat.png);
      });
      File('$out/${(++n).toString().padLeft(2, '0')}-$name.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(bytes!.buffer.asUint8List());
    }

    Widget app(AppHarness h) => RepaintBoundary(
      key: key,
      child: ProviderScope(
        overrides: vidyaOverrides(h.session),
        retry: (_, _) => null,
        child: const VidyaApp(),
      ),
    );

    for (final dark in [false, true]) {
      tester.platformDispatcher.platformBrightnessTestValue = dark ? Brightness.dark : Brightness.light;
      final h = AppHarness(tester);
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3;
      await h.open(seed: seedBook);
      await tester.pumpWidget(app(h));
      await h.settle();
      final mode = dark ? 'dark' : 'light';
      await shot('home-$mode');
      if (!dark) {
        for (final page in ['Learn', 'Progress', 'Achievements', 'Review', 'Skills', 'Portfolio', 'Notes']) {
          await h.go(page);
          await shot('${page.toLowerCase()}-$mode');
        }
      }
      await h.close();
    }
    tester.platformDispatcher.clearPlatformBrightnessTestValue();
    tester.view.reset();

    final h = AppHarness(tester)..desktop();
    await h.open(seed: seedBook);
    await tester.pumpWidget(app(h));
    await h.settle();
    await shot('home-desktop');
    await h.go('Progress');
    await shot('progress-desktop');
    await h.close();
    debugDisableShadows = true;
  });

  // "From your work" (L8): Sachiva's synthetic work log on Home, its page,
  // Settings and the framework page, on a phone and a desktop, light and
  // dark. Only with VIDYA_SHOTS, like the rest.
  testWidgets('work log screenshots', skip: out == null, (tester) async {
    await tester.runAsync(loadFonts);
    debugDisableShadows = false;
    final key = GlobalKey();

    Future<void> shot(String name) async {
      final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final bytes = await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: tester.view.devicePixelRatio);
        return image.toByteData(format: ui.ImageByteFormat.png);
      });
      File('$out/worklog-$name.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(bytes!.buffer.asUint8List());
    }

    Future<void> seed(LearningBook b) async {
      await seedBook(b, today: today());
      await seedLog(b);
      await b.importCurriculum(
        parseCurriculum(
          jsonEncode({
            'format': 'vidya-curriculum',
            'version': 3,
            'program': {'title': 'Band 4 admin'},
            'framework': {
              'id': 'admin-ksf',
              'name': 'Admin KSF (made up)',
              'status': 'final',
              'standards': [
                {'id': 'communication', 'title': 'Communicating well'},
                {'id': 'accuracy', 'title': 'Getting details right'},
              ],
            },
            'courses': [
              {
                'title': 'Admin basics',
                'topics': [
                  {'title': 'Letters'},
                ],
              },
            ],
          }),
        ),
        today: today(),
      );
    }

    for (final (size, ratio, form) in [
      (const Size(1170, 2532), 3.0, 'phone'),
      (const Size(1400, 900), 1.0, 'desktop'),
    ]) {
      for (final dark in [false, true]) {
        tester.platformDispatcher.platformBrightnessTestValue = dark ? Brightness.dark : Brightness.light;
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = ratio;
        final h = AppHarness(tester);
        await h.open(seed: seed);
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: ProviderScope(
              overrides: vidyaOverrides(h.session),
              retry: (_, _) => null,
              child: const VidyaApp(),
            ),
          ),
        );
        await h.settle();
        final tag = '$form-${dark ? 'dark' : 'light'}';
        await tester.ensureVisible(find.byKey(const Key('worklog-home')));
        await h.settle();
        await shot('home-$tag');
        await h.tap(find.byKey(const Key('worklog-see-all')));
        await shot('page-$tag');
        await tester.ensureVisible(find.byKey(const Key('worklog-milestones')));
        await h.settle();
        await shot('milestones-$tag');
        await tester.pageBack();
        await h.settle();
        await h.go('Settings');
        await tester.ensureVisible(find.byKey(const Key('worklog-settings')));
        await h.settle();
        await shot('settings-$tag');
        await h.go('Learn');
        await h.tapText('Band 4 admin');
        await h.tap(find.byKey(const Key('framework-tile')));
        await tester.ensureVisible(find.byKey(const Key('framework-work-communication')));
        await h.settle();
        await shot('framework-$tag');
        await h.close();
      }
    }
    tester.platformDispatcher.clearPlatformBrightnessTestValue();
    tester.view.reset();
    debugDisableShadows = true;
  });
}
