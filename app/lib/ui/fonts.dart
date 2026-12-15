import 'dart:convert';

import 'package:flutter/services.dart';

/// Makes the fonts the apps bundle usable under their plain family names.
///
/// An app's fonts are registered as `packages/<app>/<Family>` when the app
/// is a dependency, but its theme asks for `<Family>` (right when it runs on
/// its own). This loads each such family once under its plain name too, so
/// the apps look the same inside the suite.
Future<void> shareAppFonts() async {
  final manifest = jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
  final plain = {for (final f in manifest) (f as Map)['family'] as String};
  final loaded = <String>{};
  for (final f in manifest.cast<Map<String, Object?>>()) {
    final match = RegExp(r'^packages/[^/]+/(.+)$').firstMatch(f['family']! as String);
    if (match == null) continue;
    final family = match.group(1)!;
    if (plain.contains(family) || !loaded.add(family)) continue;
    try {
      final loader = FontLoader(family);
      for (final font in (f['fonts']! as List).cast<Map<String, Object?>>()) {
        final asset = font['asset']! as String;
        loader.addFont(rootBundle.load(asset).catchError((_) => rootBundle.load(Uri.decodeFull(asset))));
      }
      await loader.load();
    } on Object {
      // A single third-party font asset must never prevent Brahma from starting.
    }
  }
}
