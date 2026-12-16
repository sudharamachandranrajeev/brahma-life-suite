// The in-app updater: a released build checks at start and offers the
// update inside Vidya, and Settings, About can check again.

import 'dart:convert';
import 'dart:io';

import 'package:brahma_core/brahma_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:vidya/app/session.dart';

import 'app_harness.dart';

AppUpdater _updater(List<Object?> releases) => AppUpdater(
  MockClient((r) async => http.Response(jsonEncode(releases), 200)),
  app: vidyaIdentity,
  current: '0.6.0',
  dir: Directory.systemTemp,
  os: 'windows',
);

void main() {
  testWidgets('a released build offers a newer Vidya at start, to install here', (tester) async {
    const repo = 'https://github.com/sudharamachandranrajeev/vidya-learning-manager';
    final app = AppHarness(tester);
    await app.open();
    await app.run(
      overrides: [
        updaterProvider.overrideWithValue(
          _updater([
            {
              'tag_name': 'v0.7.0',
              'html_url': '$repo/releases/tag/v0.7.0',
              'body': 'Detailed courses.',
              'assets': [
                {
                  'name': 'Vidya-0.7.0-windows-x64-setup.exe',
                  'browser_download_url': '$repo/releases/download/v0.7.0/Vidya-0.7.0-windows-x64-setup.exe',
                  'size': 1,
                },
              ],
            },
          ]),
        ),
      ],
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('0.7.0'), findsWidgets);
    expect(find.textContaining('Detailed courses.'), findsOneWidget);
    await app.close();
  });

  testWidgets('with no newer release, nothing is offered and Settings can check again', (tester) async {
    final app = AppHarness(tester);
    await app.open();
    await app.run(overrides: [updaterProvider.overrideWithValue(_updater(const []))]);
    expect(find.byType(AlertDialog), findsNothing);
    await app.go('Settings');
    await tester.scrollUntilVisible(
      find.text('Check for updates'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Check for updates'), findsOneWidget);
    await app.close();
  });
}
