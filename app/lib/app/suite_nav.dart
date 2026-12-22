import 'package:brahma_core/brahma_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ui/hosted_app.dart';

/// The suite's own navigator, so a workflow can open an app from anywhere.
final suiteNavigatorProvider = Provider<GlobalKey<NavigatorState>>((ref) => GlobalKey<NavigatorState>());

String _routeName(SuiteApp app) => 'app:${app.identity.id}';

/// Whether [app] is the page on top.
bool isAppOnTop(NavigatorState navigator, SuiteApp app) {
  var top = false;
  navigator.popUntil((route) {
    top = route.settings.name == _routeName(app);
    return true;
  });
  return top;
}

/// Shows [app] over whatever is open; "All apps" and Back return there.
void openSuiteApp(NavigatorState navigator, SuiteApp app) => navigator.push(
  PageRouteBuilder<void>(
    settings: RouteSettings(name: _routeName(app)),
    transitionDuration: Motion.medium,
    reverseTransitionDuration: Motion.short,
    pageBuilder: (context, _, _) => HostedApp(app, onHome: () => Navigator.of(context).pop()),
    transitionsBuilder: (context, animation, _, child) {
      final eased = CurvedAnimation(parent: animation, curve: Motion.curve);
      return FadeTransition(
        opacity: eased,
        child: ScaleTransition(scale: Tween(begin: 0.97, end: 1.0).animate(eased), child: child),
      );
    },
  ),
);
