import 'dart:io';

import 'package:brahma/app/release_notes.dart';
import 'package:brahma/app/session.dart';
import 'package:brahma/ui/whats_new_page.dart';
import 'package:brahma_core/brahma_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Sync extends SyncController {
  @override
  SyncState build() => const SyncState(SyncPhase.signedOut);
}

void main() {
  test('latestReleaseVersion matches app/pubspec.yaml and top release note entry', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final match = RegExp(r'^version:\s*([0-9]+\.[0-9]+\.[0-9]+)', multiLine: true).firstMatch(pubspec);
    expect(match, isNotNull);
    expect(latestReleaseVersion, match!.group(1));
    expect(brahmaReleaseNotes, isNotEmpty);
    expect(brahmaReleaseNotes.first.version, latestReleaseVersion);
    final seenVersions = <String>{};
    for (final note in brahmaReleaseNotes) {
      expect(seenVersions.add(note.version), isTrue, reason: 'Duplicate version ${note.version}');
      expect(note.highlights, isNotEmpty);
    }
    final changelog = File('../CHANGELOG.md').readAsStringSync();
    expect(changelog, contains('## $latestReleaseVersion '));
  });

  test('shouldShowWhatsNew only triggers on upgrades, not fresh installs, same version, or downgrades', () {
    expect(shouldShowWhatsNew(lastSeenVersion: null, currentVersion: '1.7.0'), isFalse);
    expect(shouldShowWhatsNew(lastSeenVersion: '', currentVersion: '1.7.0'), isFalse);
    expect(shouldShowWhatsNew(lastSeenVersion: '1.7.0', currentVersion: '1.7.0'), isFalse);
    expect(shouldShowWhatsNew(lastSeenVersion: '1.8.0', currentVersion: '1.7.0'), isFalse);
    expect(shouldShowWhatsNew(lastSeenVersion: '1.6.0', currentVersion: '1.7.0'), isTrue);
  });

  testWidgets('WhatsNewPage renders Latest badge and release highlights', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appIdentityProvider.overrideWithValue(brahmaIdentity),
          syncProvider.overrideWith(_Sync.new),
        ],
        child: const MaterialApp(home: WhatsNewPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text("What's new"), findsOneWidget);
    expect(find.text('v$latestReleaseVersion'), findsOneWidget);
    expect(find.text('Latest'), findsOneWidget);
    expect(find.textContaining('Settings → What\'s new'), findsOneWidget);
  });
}
