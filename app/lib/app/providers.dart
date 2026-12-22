import 'package:brahma_core/brahma_core.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:sight_mlkit/sight_mlkit.dart' show mlKitSight;
import 'package:udyoga/domain/profile_interview.dart' show InterviewLibrary;
import 'package:udyoga/ui/profile_interview_page.dart' show interviewLibraryProvider;
import 'package:vidya/domain/work_log.dart' show WorkTopicCatalogue;
import 'package:vidya/ui/work_log_page.dart' show workTopicCatalogueProvider;

import 'backup_reminder.dart';
import 'session.dart';
import 'suite_actions.dart';

/// The open suite; main() overrides this before the first frame.
final suiteProvider = Provider<SuiteSession>((ref) => throw StateError('No session'));

/// What main() and the tests override: the suite's own session for core,
/// sync over every app's database, and each app's own providers.
List<Override> suiteOverrides(SuiteSession s) => [
  suiteProvider.overrideWithValue(s),
  coreSessionProvider.overrideWithValue(s.hub),
  appIdentityProvider.overrideWithValue(brahmaIdentity),
  hintTextsProvider.overrideWithValue({...coreHints, ...brahmaHints}),
  // The suite's own database holds only device settings, so it stays out
  // of sync; each app's database syncs as its own device on the account.
  syncStoresProvider.overrideWithValue([for (final x in s.sessions) x.store]),
  sentinelChecksProvider.overrideWithValue([
    ...coreChecks,
    lockCheck,
    backupSentinelCheck,
    for (final a in s.apps) ...a.securityChecks,
  ]),
  // Reads the text in pictures on Android, once the user agrees.
  mlKitSight,
  // What the user's workflows may do: every app's actions and the suite's own.
  workflowActionsProvider.overrideWith(
    (ref) => suiteWorkflowActionsFor(s.apps, ai: ref.watch(helpAiProvider).value),
  ),
  // Hosted package assets live under `packages/<pkg>/...` when bundled inside Brahma Suite.
  interviewLibraryProvider.overrideWith(
    (_) async =>
        InterviewLibrary.parse(await rootBundle.loadString('packages/udyoga/${InterviewLibrary.assetPath}')),
  ),
  workTopicCatalogueProvider.overrideWith(
    (_) async =>
        WorkTopicCatalogue.parse(await rootBundle.loadString('packages/vidya/${WorkTopicCatalogue.asset}')),
  ),
  for (var i = 0; i < s.apps.length; i++) ...s.apps[i].overrides(s.sessions[i]),
];

const brahmaHints = <String, String>{'home.open': 'Open the app. "All apps" brings you back here.'};
