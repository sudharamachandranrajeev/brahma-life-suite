import 'dart:io';

import 'package:brahma_core/brahma_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'app/app.dart';
import 'app/providers.dart';
import 'app/session.dart';
import 'ui/zen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await _start();
}

Future<void> _start() async {
  try {
    final session = await AppSession.open(KeyVault(const DeviceSecretStore(), vidyaIdentity));
    runApp(
      ProviderScope(
        overrides: vidyaOverrides(session, updater: await _updater()),
        // Failures are shown with a retry button; silent retries would hide them.
        retry: (_, _) => null,
        child: const VidyaApp(),
      ),
    );
  } catch (e) {
    // Also in release builds' logs, where smoke tests look for it.
    debugPrint('Vidya startup failed: $e');
    runApp(StartupFailure(e, appName: vidyaIdentity.name, theme: vidyaTheme, onRetry: _start));
  }
}

/// This build's version, set by the release workflow (`--dart-define`);
/// empty in local and test builds, which then never update themselves.
const builtVersion = String.fromEnvironment('VIDYA_VERSION');

/// The in-app updater for a released build on Android, Windows or Linux:
/// it downloads the release's file into the app's own folder, checks it
/// against SHA256SUMS.txt and runs the installer. Null otherwise.
Future<AppUpdater?> _updater() async {
  if (builtVersion.isEmpty || !(Platform.isAndroid || Platform.isWindows || Platform.isLinux)) return null;
  return AppUpdater(
    http.Client(),
    app: vidyaIdentity,
    current: builtVersion,
    dir: Directory('${(await getApplicationSupportDirectory()).path}${Platform.pathSeparator}updates'),
  );
}
