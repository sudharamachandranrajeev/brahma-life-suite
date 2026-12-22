import 'package:brahma_core/brahma_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ui/home_page.dart';
import 'sight_watches.dart';
import 'suite_nav.dart';
import 'theme_prefs.dart';

/// Dawn indigo with a saffron accent, from the lotus icon.
const dusk = Color(0xFF2B2A6B);
const saffron = Color(0xFFF5A35C);

ThemeData brahmaTheme(Brightness b) => buildTheme(b, seed: dusk, accent: saffron);

class BrahmaApp extends ConsumerWidget {
  const BrahmaApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Runs the workflows that start at a time of day.
    ref.watch(workflowTickerProvider);
    // Everything under the app lock's cover is paused while it is locked, so
    // the watches are held from here: they have to hear of the lock.
    ref.listen(sightWatchesProvider, (_, _) {});
    // Loads the chosen AI, so the first question about it names it.
    ref.listen(workflowActionsProvider, (_, _) {});
    return MaterialApp(
      title: 'Brahma',
      debugShowCheckedModeBanner: false,
      navigatorKey: ref.watch(suiteNavigatorProvider),
      themeMode: ref.watch(themeModeProvider).value ?? ThemeMode.system,
      theme: brahmaTheme(Brightness.light),
      darkTheme: brahmaTheme(Brightness.dark),
      // Over every page, the hosted apps' too.
      builder: (context, child) => AppLockGate(child: child!),
      home: const LinkHandler(child: HomePage()),
    );
  }
}
