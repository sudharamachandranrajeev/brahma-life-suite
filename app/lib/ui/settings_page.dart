import 'package:brahma_core/brahma_core.dart';
import 'package:flutter/material.dart';

import '../app/theme_prefs.dart';
import 'backup_page.dart';
import 'diagnostics_card.dart';
import 'help_page.dart';
import 'manage_apps_page.dart';
import 'smart_cards.dart';
import 'storage_page.dart';
import 'suite_profile_card.dart';
import 'whats_new_page.dart';

/// The suite's own settings. Each app keeps its own under its Settings page.
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) => const PageScaffold(
    title: 'Settings',
    children: [
      ManageAppsCard(),
      SmartFeaturesCard(),
      AppearanceCard(),
      StorageCard(),
      BackupCard(),
      SuiteProfileCard(),
      DiagnosticsCard(),
      SyncCard(),
      AppLockCard(),
      HintsCard(),
      HelpCard(),
      WhatsNewCard(),
      SecurityCard(
        network:
            'Brahma itself talks only to your sync server, if you sign in, to GitHub to look for '
            'new versions, to cisa.gov for active threats, and to osv.dev for library advisories '
            '(each can be turned off under Sentinel). What you ask an AI goes to the AI you chose; '
            'the text in pictures and windows is read on this device. On Android, Google ML Kit reads it '
            'and tells Google that it was used, not what it read. Each app reaches the online services '
            'its own Settings page lists.',
      ),
      AboutCard(
        description:
            'Every Brahma app in one place: money, career, property, learning and social media. '
            'One sign-in and one sync account for all of them; each app keeps its own encrypted '
            'database.',
      ),
    ],
  );
}
