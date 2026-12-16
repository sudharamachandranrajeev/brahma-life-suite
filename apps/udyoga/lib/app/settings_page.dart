import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../domain/book.dart';
import '../domain/ai.dart';
import '../domain/background.dart';
import '../domain/career_data.dart';
import '../domain/career_file.dart';
import '../domain/career_file_sync.dart';
import '../domain/feeds.dart';
import '../domain/gemini.dart';
import '../domain/n8n.dart';
import '../domain/recipes.dart';
import '../domain/search_plans.dart';
import '../domain/subscription.dart';
import '../domain/update.dart';
import '../ui/research_ui.dart';
import '../ui/accounts_page.dart';
import '../ui/activity_ui.dart' show ProblemReportsCard;
import '../ui/common.dart';
import '../ui/interview_lab_page.dart';
import '../ui/preferences_page.dart';
import '../ui/role_insight_page.dart';
import 'background.dart';
import 'check_in_reminder.dart';
import 'employer_checks_settings.dart';
import '../ui/area_profile_card.dart' show AreaProfileSettingsCard;
import 'page_tools.dart';
import 'providers.dart';

/// Settings for the AI and the job sites, read together.
final _aiSettingsProvider = FutureProvider((ref) async {
  ref.watch(revisionProvider);
  final book = ref.watch(sessionProvider).book;
  return (
    keys: await book.aiKeys(),
    model: await book.pref<String>(PrefKeys.aiModel, ''),
    routine: await book.pref<String>(PrefKeys.aiRoutine, 'off'),
    feeds: await ref.watch(feedKeysProvider.future),
    n8n: await book.n8nLink(),
    spend: await book.spend(today().substring(0, 7)),
  );
});

const _routines = {
  'off': 'Off: only when I ask',
  'weekly': 'Weekly job search, monthly career map',
  'daily': 'Daily job search, monthly career map',
};

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(_aiSettingsProvider).value;
    final careerKeys = ref.watch(careerDataKeysProvider).value ?? const CareerDataKeys();
    final keys = s?.keys ?? const <AiProvider, String>{};
    final model = s == null ? null : effectiveModel(s.model, keys);
    return PageScaffold(
      title: 'Settings',
      children: [
        SectionCard(
          title: 'AI',
          hint: 'settings.ai',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                model == null
                    ? 'The AI features (CV reading, assessments, career map, job search, tailored CVs, '
                          'interview reviews and the LinkedIn studio) need a key. The quickest is a free Gemini '
                          'key: sign in to Google AI Studio with your Google account, press Create API key and '
                          'paste it here. A Claude API key from console.anthropic.com works too; Anthropic bills '
                          'you for use.${SubscriptionCli.supported ? ' With a Claude Pro or Max plan, connect it '
                                    'through Claude Code instead; with a ChatGPT plan, through Codex.' : ''}'
                    : 'Spent about \$${(s?.spend ?? 0).toStringAsFixed(2)} this month on this device at '
                          'list prices; a Gemini key on the free tier and your Claude or ChatGPT subscription '
                          'cost nothing more.',
              ),
              if (model == null) ...[
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.icon(
                    onPressed: () {
                      openLink(context, geminiKeyPage);
                      _editKey(context, ref, AiProvider.gemini, '');
                    },
                    icon: const Icon(Icons.bolt),
                    label: const Text('Get a free Gemini key'),
                  ),
                ),
              ],
              const SizedBox(height: 8),
              for (final p in [AiProvider.gemini, AiProvider.claude])
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        (keys[p] ?? '').isEmpty
                            ? '${p.label}: no key'
                            : '${p.label}: key ending ${_tail(keys[p]!)}',
                      ),
                    ),
                    TextButton(
                      onPressed: s == null ? null : () => _editKey(context, ref, p, keys[p] ?? ''),
                      child: Text((keys[p] ?? '').isEmpty ? 'Add key' : 'Change'),
                    ),
                  ],
                ),
              if (SubscriptionCli.supported)
                for (final p in subscriptionClis.keys) _SubscriptionRow(p),
              if (s != null && model != null) ...[
                const SizedBox(height: 12),
                Choice<String>(
                  key: ValueKey(model),
                  label: 'Model',
                  value: model,
                  options: {
                    for (final e in aiModels.entries)
                      if ((keys[AiProvider.of(e.key)] ?? '').isNotEmpty) e.key: e.value,
                  },
                  onChanged: (v) => ref.mutate((x) => x.book.setPref(PrefKeys.aiModel, v)),
                ),
                Hint(
                  'settings.routine',
                  child: Choice<String>(
                    label: 'AI routine',
                    value: s.routine,
                    options: _routines,
                    onChanged: (v) => ref.mutate((x) => x.book.setPref(PrefKeys.aiRoutine, v)),
                  ),
                ),
              ],
            ],
          ),
        ),
        SectionCard(
          title: 'Connected accounts',
          hint: 'accounts.mail',
          trailing: TextButton(
            onPressed: () =>
                Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const AccountsPage())),
            child: const Text('Manage'),
          ),
          child: const Text(
            'E-mail and Bluesky accounts that Conversations sends from and reads replies from. Passwords stay '
            'on this device.',
          ),
        ),
        SectionCard(
          title: 'Job sites',
          hint: 'settings.feeds',
          trailing: TextButton(
            onPressed: s == null ? null : () => _editFeeds(context, ref, s.feeds),
            child: const Text('Keys'),
          ),
          child: Text(
            [
              'NHS Jobs, Remotive, Jobicy, Arbeitnow, Platsbanken (Sweden), arbeidsplassen.no (Norway, with '
                  "NAV's public token) and UN jobs from unvacancies.org need no key.",
              (s?.feeds.adzunaId.isNotEmpty ?? false)
                  ? 'Adzuna is on.'
                  : 'Adzuna (UK, US, India, Australia, Canada, much of Europe) needs a free key.',
              "Adzuna's free tier is for evaluating its API, under Adzuna's current terms; its ads show a "
                  '"Jobs by Adzuna" link.',
              (s?.feeds.reed.isNotEmpty ?? false) ? 'Reed is on.' : 'Reed (UK) needs a free key.',
              (s?.feeds.usajobsKey.isNotEmpty ?? false)
                  ? 'USAJOBS is on.'
                  : 'USAJOBS (US federal jobs) needs a free key and the e-mail you registered with.',
              (s?.feeds.jooble.isNotEmpty ?? false)
                  ? 'Jooble is on for ${s!.feeds.jooble.keys.join(', ')}.'
                  : 'Jooble needs a free key for each country.',
              'The USAJOBS and Jooble keys stay on this device.',
              'Sites without an open feed, such as LinkedIn and Indeed, are searched by the AI or opened '
                  'from the Jobs page.',
            ].join(' '),
          ),
        ),
        SectionCard(
          title: 'Career data (optional)',
          trailing: TextButton(
            key: const ValueKey('settings.careerData'),
            onPressed: s == null ? null : () => _editCareerData(context, ref),
            child: const Text('Keys'),
          ),
          child: Text(
            [
              'Approach this role can add entry routes, pay and progression from the National Careers Service '
                  "and Skills England's occupational maps, with your own free key for each. Both are off "
                  'without a key. Keys stay on this device and are never synced.',
              (careerKeys.ncs.isNotEmpty ? 'National Careers Service is on.' : ''),
              (careerKeys.skillsEngland.isNotEmpty ? 'Skills England is on.' : ''),
            ].where((x) => x.isNotEmpty).join(' '),
          ),
        ),
        if (s != null) const EmployerChecksCard(),
        if (s != null) const AreaProfileSettingsCard(),
        SectionCard(
          title: 'Data sources',
          trailing: TextButton(
            key: const ValueKey('settings.dataSources'),
            onPressed: () =>
                Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const DataSourcesPage())),
            child: const Text('Show'),
          ),
          child: const Text(
            'Where job titles, skills, pay and career data come from, with each credit and licence.',
          ),
        ),
        SectionCard(
          title: 'n8n lead workflow',
          hint: 'settings.n8n',
          trailing: TextButton(
            onPressed: s == null ? null : () => _editN8n(context, ref, s.n8n),
            child: Text(s?.n8n.isSet ?? false ? 'Change' : 'Connect'),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                s?.n8n.isSet ?? false
                    ? 'Connected to ${Uri.tryParse(s!.n8n.url)?.host ?? s.n8n.url}. Each job\'s Contacts card can '
                          'ask it for people to contact.'
                    : 'Optional: your own n8n workflow that finds recruiters and hiring managers for a job from '
                          'public sources, with your own search and AI keys. You send every connection request '
                          'yourself; nothing is automated on LinkedIn.',
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => openLink(
                    context,
                    'https://github.com/sudharamachandranrajeev/udyoga-career-manager/blob/main/docs/n8n/README.md',
                  ),
                  icon: const Icon(Icons.open_in_new, size: 18),
                  label: const Text('How to set it up'),
                ),
              ),
            ],
          ),
        ),
        const _CheckInCard(),
        if (ref.watch(backgroundSchedulerProvider).supported) const _BackgroundCard(),
        const _CareerFileCard(),
        if (ref.watch(handoffFolderProvider) != null) const _HandoffCard(),
        const _RecipesCard(),
        const ResearchModeCard(),
        const ProblemReportsCard(),
        if (ref.watch(updaterProvider) case final updater?) UpdateCard(updater),
        const AppLockCard(),
        const HintsCard(),
        const SyncCard(),
        const PreferencesCard(),
        const SecurityCard(
          network:
              'Nothing leaves the device unless you sign in to sync, refresh jobs (your search terms go to the job '
              'sites) or use an AI feature (your profile and the job go to Google, Anthropic or OpenAI with your key '
              'or plan).',
        ),
        const _DeveloperCard(),
        const AboutCard(
          description:
              'Career and job search: matched openings, tailored CVs, applications, contacts, career paths, '
              'learning and interview practice.',
        ),
      ],
    );
  }

  static String _tail(String key) => key.length > 4 ? key.substring(key.length - 4) : key;

  Future<void> _editKey(BuildContext context, WidgetRef ref, AiProvider provider, String current) {
    final key = TextEditingController(text: current);
    final gemini = provider == AiProvider.gemini;
    return showFormDialog(
      context,
      title: gemini ? 'Gemini API key' : 'Claude API key',
      fields: (_) => [
        Field(
          key,
          'API key',
          obscure: true,
          autofocus: true,
          hint: gemini ? null : 'sk-ant-…',
          helper:
              '${gemini ? 'Free: sign in to Google AI Studio with your Google account and press Create API key.' : 'Create one at console.anthropic.com > API keys.'} '
              'Synced end-to-end encrypted to your devices. Leave empty to remove it.',
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () =>
                openLink(context, gemini ? geminiKeyPage : 'https://console.anthropic.com/settings/keys'),
            icon: const Icon(Icons.open_in_new, size: 18),
            label: Text(gemini ? 'Open Google AI Studio' : 'Open the console'),
          ),
        ),
      ],
      onSave: () async {
        final k = key.text.trim();
        if (k.isNotEmpty && !gemini && !k.startsWith('sk-')) return 'Claude keys start with sk-';
        if (k.isNotEmpty && gemini) {
          try {
            await Gemini(
              apiKey: k,
              model: provider.defaultModel,
              client: ref.read(httpClientProvider),
            ).check();
          } on AiException catch (e) {
            return e.message;
          }
        }
        await ref.mutate((s) => s.book.setPref(gemini ? PrefKeys.geminiKey : PrefKeys.aiKey, k));
        return null;
      },
    );
  }

  Future<void> _editN8n(BuildContext context, WidgetRef ref, N8nLink current) {
    final url = TextEditingController(text: current.url);
    final secret = TextEditingController(text: current.secret);
    return showFormDialog(
      context,
      title: 'n8n lead workflow',
      fields: (_) => [
        Field(
          url,
          'Webhook address',
          autofocus: true,
          hint: 'https://n8n.example.com/webhook/udyoga-leads',
          helper: 'The production URL of the workflow\'s Webhook node. Leave empty to disconnect.',
        ),
        Field(secret, 'Secret', obscure: true, helper: 'The value the workflow checks in X-Udyoga-Secret.'),
      ],
      onSave: () async {
        final u = url.text.trim();
        if (u.isNotEmpty) {
          try {
            N8nLink.check(u);
          } on N8nException catch (e) {
            return e.message;
          }
        }
        await ref.mutate(
          (s) => s.book.setPref(PrefKeys.n8n, N8nLink(url: u, secret: secret.text.trim()).toJson()),
        );
        return null;
      },
    );
  }

  Future<void> _editCareerData(BuildContext context, WidgetRef ref) async {
    final store = ref.read(sessionProvider).keys.store;
    final k = await CareerDataKeys.read(store);
    if (!context.mounted) return;
    final ncs = TextEditingController(text: k.ncs);
    final se = TextEditingController(text: k.skillsEngland);
    await showFormDialog(
      context,
      title: 'Career data keys',
      fields: (_) => [
        const Subhead('Kept on this device only, never synced'),
        Field(
          ncs,
          'National Careers Service key',
          obscure: true,
          helper: 'Job profiles API subscription key, from the Department for Education API catalogue',
        ),
        Field(
          se,
          'Skills England key',
          obscure: true,
          helper: 'Occupational maps API key, from Skills England',
        ),
      ],
      onSave: () async {
        await ref.mutate((_) => CareerDataKeys.save(store, ncs: ncs.text, skillsEngland: se.text));
        return null;
      },
    );
  }

  Future<void> _editFeeds(BuildContext context, WidgetRef ref, FeedKeys k) {
    final adzunaId = TextEditingController(text: k.adzunaId);
    final adzunaKey = TextEditingController(text: k.adzunaKey);
    final reed = TextEditingController(text: k.reed);
    final usajobsKey = TextEditingController(text: k.usajobsKey);
    final usajobsEmail = TextEditingController(text: k.usajobsEmail);
    final jooble = TextEditingController(
      text: [for (final e in k.jooble.entries) '${e.key}: ${e.value}'].join('\n'),
    );
    return showFormDialog(
      context,
      title: 'Job site keys',
      fields: (_) => [
        Field(
          adzunaId,
          'Adzuna app ID',
          helper: "Free at developer.adzuna.com, for evaluation under Adzuna's current terms",
        ),
        Field(adzunaKey, 'Adzuna app key', obscure: true),
        Field(reed, 'Reed API key', obscure: true, helper: 'Free at reed.co.uk/developers/jobseeker'),
        const Subhead('Kept on this device only'),
        Field(
          usajobsKey,
          'USAJOBS API key',
          obscure: true,
          helper: 'Free at developer.usajobs.gov. Udyoga is not endorsed by OPM.',
        ),
        Field(
          usajobsEmail,
          'E-mail you registered with USAJOBS',
          helper: 'USAJOBS asks for it with each search',
        ),
        Field(
          jooble,
          'Jooble keys',
          lines: 3,
          obscure: false,
          helper:
              'One per line, "GB: your-key". Each country has its own Jooble site and key '
              '(jooble.org is the US, uk.jooble.org the UK), 100 searches a day each.',
        ),
      ],
      onSave: () async {
        final email = usajobsEmail.text.trim();
        if (usajobsKey.text.trim().isNotEmpty && !email.contains('@')) {
          return 'USAJOBS needs the e-mail address its key was registered with.';
        }
        final joobleKeys = joobleKeysIn(jooble.text);
        if (jooble.text.trim().isNotEmpty && joobleKeys.isEmpty) {
          return 'Write each Jooble key as "GB: your-key", one per line.';
        }
        await FeedKeys.saveSecrets(
          ref.read(sessionProvider).keys.store,
          usajobsKey: usajobsKey.text,
          usajobsEmail: email,
          jooble: joobleKeys,
        );
        await ref.mutate(
          (s) => s.book.setPref(
            PrefKeys.feedKeys,
            FeedKeys(
              adzunaId: adzunaId.text.trim(),
              adzunaKey: adzunaKey.text.trim(),
              reed: reed.text.trim(),
            ).toJson(),
          ),
        );
        return null;
      },
    );
  }
}

/// The time of the daily check-in and, on Android, its reminder. Kept per
/// device, so a phone can remind while a laptop only asks on the Today page.
class _CheckInCard extends ConsumerWidget {
  const _CheckInCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(checkInSettingsProvider).value;
    final scheduler = ref.watch(checkInSchedulerProvider);
    Future<void> set({String? time, bool? remind}) async {
      await ref.mutate((x) => x.book.setCheckInSettings(time: time, remind: remind));
      await ref.syncReminders();
    }

    return SectionCard(
      title: 'Daily check-in',
      trailing: TextButton(
        onPressed: s == null
            ? null
            : () async {
                final parts = s.time.split(':');
                final picked = await showTimePicker(
                  context: context,
                  initialTime: TimeOfDay(
                    hour: int.tryParse(parts.first) ?? 18,
                    minute: int.tryParse(parts.last) ?? 30,
                  ),
                );
                if (picked == null) return;
                String two(int n) => n.toString().padLeft(2, '0');
                await set(time: '${two(picked.hour)}:${two(picked.minute)}');
              },
        child: Text(s?.time ?? '18:30'),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Each day at ${s?.time ?? '18:30'} the Coach asks how your day went. Your answers become '
            'interview stories and wins for your profile.',
          ),
          if (scheduler.supported && s != null)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Remind me on this phone'),
              value: s.remind,
              onChanged: (on) async {
                if (on && !await scheduler.requestPermission()) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Notifications are off for Udyoga in the phone settings.'),
                      ),
                    );
                  }
                  return;
                }
                await set(remind: on);
              },
            ),
        ],
      ),
    );
  }
}

/// The refresh that runs while Udyoga is closed: on or off, how often, and
/// what the last run did. Per device.
class _BackgroundCard extends ConsumerWidget {
  const _BackgroundCard();

  static String _when(DateTime t) {
    final now = DateTime.now();
    final sameDay = t.year == now.year && t.month == now.month && t.day == now.day;
    return sameDay ? 'today at ${DateFormat.Hm().format(t)}' : DateFormat('d MMM, HH:mm').format(t);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(backgroundStatusProvider).value;
    final scheduler = ref.watch(backgroundSchedulerProvider);
    final s = status?.settings;
    Future<void> set(BackgroundSettings next) async {
      try {
        await ref.setBackground(next);
      } on Object catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(describeError(e))));
        }
      }
    }

    final last = status?.last;
    return SectionCard(
      title: 'Background refresh',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Checks the job sites, the employers you watch, the route tables and the sponsor register while '
            'Udyoga is closed, and tells you about new jobs and to-dos that are due. The AI routine runs '
            'there only on the device that already runs it.',
          ),
          if (s != null) ...[
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Refresh while Udyoga is closed'),
              subtitle: Text(scheduler.description),
              value: s.on,
              onChanged: (on) => set(s.copyWith(on: on)),
            ),
            if (s.on)
              Choice<int>(
                label: 'How often',
                value: s.minutes,
                options: backgroundIntervals,
                onChanged: (m) => set(s.copyWith(minutes: m)),
              ),
            if (s.on && status != null && !status.installed)
              const Text(
                'The schedule is missing (removed outside Udyoga?). Turn it off and on to add it again.',
              ),
          ],
          Text(
            last == null
                ? 'No background run yet.'
                : 'Last run ${_when(last.at)}: ${last.ok ? '' : 'failed: '}${last.summary}',
          ),
          if (status?.next case final next?)
            Text(next.isBefore(DateTime.now()) ? 'Next run: due now.' : 'Next run: about ${_when(next)}.'),
        ],
      ),
    );
  }
}

/// Career items from a helper app on this computer (an app that reads a
/// social network's messages, say), through the hand-off folder. Off by
/// default and kept on this device only.
class _HandoffCard extends ConsumerWidget {
  const _HandoffCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on = ref.watch(handoffEnabledProvider).value ?? false;
    final dir = ref.watch(handoffFolderProvider) ?? '';
    final status = ref.watch(handoffProvider);
    return SectionCard(
      title: 'Helper apps',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Import career items from a helper app'),
            subtitle: const Text(
              'Messages that a helper app on this computer picked as career-related (a recruiter '
              'writing to you, say) are added to Conversations, with any scam warning it found. '
              'Nothing goes online. On this device only.',
            ),
            value: on,
            onChanged: (v) async {
              await ref.read(sessionProvider).db.setLocalSetting(LocalKeys.careerHandoff, v ? 'on' : 'off');
              ref.invalidate(handoffEnabledProvider);
              if (v) ref.read(handoffProvider.notifier).run().catchError((_) => null).ignore();
            },
          ),
          SelectableText('Folder: $dir', style: Theme.of(context).textTheme.bodySmall),
          if (on && status.isNotEmpty) Text(status, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}

/// Developer tools, off by default and kept on this device only: the
/// interview lab that checks the simulator's speech and camera stack.
class _DeveloperCard extends ConsumerWidget {
  const _DeveloperCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on = ref.watch(devToolsProvider).value ?? false;
    return SectionCard(
      title: 'Developer',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Developer tools'),
            subtitle: const Text('Test screens for features still being built. On this device only.'),
            value: on,
            onChanged: (v) async {
              await ref.read(sessionProvider).db.setLocalSetting(devToolsKey, v ? 'on' : 'off');
              ref.invalidate(devToolsProvider);
            },
          ),
          if (on)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.science_outlined),
              title: const Text('Interview lab'),
              subtitle: const Text('Microphone, voice, transcriber and camera, all on this device.'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () =>
                  Navigator.of(context).push(MaterialPageRoute(builder: (_) => const InterviewLabPage())),
            ),
        ],
      ),
    );
  }
}

final _careerFileProvider = FutureProvider<CareerFileStatus>((ref) {
  ref.watch(revisionProvider);
  return CareerFileSync(ref.watch(sessionProvider).book).status();
});

/// The keys of the career file applied here that Udyoga does not use.
final _careerFileUnknownProvider = FutureProvider<List<String>>((ref) {
  ref.watch(revisionProvider);
  return CareerFile.unknownKeysApplied(ref.watch(sessionProvider).book);
});

/// Where the career file in force came from: this device's folder, or
/// another device through sync, and any keys in it Udyoga does not use.
/// Removing it from sync tombstones every row.
class _CareerFileCard extends ConsumerWidget {
  const _CareerFileCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(_careerFileProvider).value;
    final unknown = ref.watch(_careerFileUnknownProvider).value ?? const <String>[];
    final filePlans = [
      for (final p in ref.watch(searchPlansProvider).value ?? const <SearchPlan>[])
        if (p.origin == PlanOrigin.file) p,
    ];
    if (s == null) return const SizedBox.shrink();
    final updated = DateTime.tryParse(s.updated ?? '')?.toLocal();
    final when = updated == null ? '' : DateFormat('d MMM y, HH:mm').format(updated);
    final from = [
      if (when.isNotEmpty) 'last updated $when',
      if (s.device.isNotEmpty) 'from device ${s.device}',
    ];
    final line = switch (s.origin) {
      CareerFileOrigin.folder => 'Career file: from this folder',
      CareerFileOrigin.sync => 'Career file: from sync${from.isEmpty ? '' : ' (${from.join(', ')})'}',
      CareerFileOrigin.none => 'Career file: none yet',
    };
    final muted = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant);
    return SectionCard(
      title: 'Career file',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(line),
          if (s.origin != CareerFileOrigin.none)
            Text(
              filePlans.isEmpty
                  ? 'Search plans from it: none (write them under "targets", "plans").'
                  : 'Search plans from it: ${filePlans.map((p) => p.places.isEmpty ? p.name : '${p.name} (${p.places.map((a) => a.place).join(', ')})').join('; ')}.',
              key: const ValueKey('careerfile.plans'),
              style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
          if (unknown.isNotEmpty && s.origin != CareerFileOrigin.none) ...[
            const SizedBox(height: 4),
            Text(
              unknownKeysLine(unknown),
              key: const ValueKey('careerfile.unknown'),
              style: TextStyle(color: Status.warning.color),
            ),
          ],
          const SizedBox(height: 4),
          Text(
            s.sharing
                ? 'The device that has your career folder shares its settings, recipes and Vidya plans with your '
                      'other devices, end-to-end encrypted, when you tap Read now. Documents and CVs stay where they '
                      'are. ${s.files} ${s.files == 1 ? 'file' : 'files'} shared now.'
                : 'Not shared through sync. Each device uses only its own folder.',
            style: muted,
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: s.sharing
                ? TextButton.icon(
                    icon: const Icon(Icons.cloud_off_outlined),
                    label: const Text('Remove career file from sync'),
                    onPressed: () async {
                      final ok = await confirm(
                        context,
                        title: 'Remove career file from sync?',
                        message:
                            'Your other devices stop receiving it. What they already applied stays. The folder '
                            'on this device is not touched.',
                        action: 'Remove',
                        destructive: true,
                      );
                      if (!ok) return;
                      final n = await ref.mutate(
                        (x) =>
                            CareerFileSync(x.book).removeAll(now: DateTime.now().toUtc().toIso8601String()),
                      );
                      if (context.mounted) {
                        showMessage(context, 'Removed $n ${n == 1 ? 'file' : 'files'} from sync.');
                      }
                    },
                  )
                : TextButton.icon(
                    icon: const Icon(Icons.cloud_upload_outlined),
                    label: const Text('Share it again'),
                    onPressed: () => ref.mutate((x) => CareerFileSync(x.book).share()),
                  ),
          ),
        ],
      ),
    );
  }
}

/// Site recipes: the folder they are read from, each one with its mode and
/// today's use against its cap, and any file that was refused.
class _RecipesCard extends ConsumerWidget {
  const _RecipesCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final folder = ref.watch(recipesFolderProvider).value ?? '';
    final set = ref.watch(recipesProvider).value ?? const RecipeSet();
    final usage = ref.watch(recipeUsageProvider).value ?? const <String, int>{};
    Future<void> pick() async {
      final dir = await FilePicker.getDirectoryPath(dialogTitle: 'Recipes folder');
      if (dir != null) await ref.setRecipesFolder(dir);
    }

    final muted = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant);
    return SectionCard(
      title: 'Recipes',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Recipes teach Udyoga one site each: how to read its jobs politely in the background, how to read a '
            'page you open, or which text box to fill with a draft you approve. Udyoga never presses Send or '
            'Submit. They are JSON files in a folder you choose, such as your career file\'s recipes folder.',
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.folder_open),
            title: const Text('Recipes folder'),
            subtitle: Text(
              folder.isNotEmpty
                  ? folder
                  : set.recipes.isEmpty
                  ? 'None chosen'
                  : 'None chosen: using your career file\'s recipes from sync',
            ),
            trailing: Wrap(
              spacing: 4,
              children: [
                if (folder.isNotEmpty)
                  IconButton(
                    icon: const Icon(Icons.clear),
                    tooltip: 'Stop using this folder',
                    onPressed: () => ref.setRecipesFolder(''),
                  ),
                TextButton(onPressed: pick, child: Text(folder.isEmpty ? 'Choose' : 'Change')),
              ],
            ),
          ),
          if (folder.isNotEmpty && set.recipes.isEmpty && set.problems.isEmpty)
            Text('No recipes in this folder.', style: muted),
          for (final r in set.recipes)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: Icon(switch (r.mode) {
                RecipeMode.fetch => Icons.cloud_download_outlined,
                RecipeMode.browserRead => Icons.document_scanner_outlined,
                RecipeMode.assistFill => Icons.edit_note,
              }),
              title: Text(r.title),
              subtitle: Text('${r.mode.label} · ${r.site} · one every ${r.rate} s'),
              trailing: Text('${usage[r.id] ?? 0} of ${r.effectiveCap} today'),
            ),
          for (final p in set.problems)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('Not loaded: $p', style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
        ],
      ),
    );
  }
}

/// Whether Udyoga looks for a new version at start, on this device.
final _updateOnStartProvider = FutureProvider<bool>((ref) {
  ref.watch(revisionProvider);
  return ref.watch(sessionProvider).book.updateOnStart();
});

/// This version with its channel, a newer one when GitHub has it, installed
/// from here, the test-build switch and the way back to stable.
class UpdateCard extends ConsumerWidget {
  const UpdateCard(this.updater, {super.key});
  final Updater updater;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final update = ref.watch(updateProvider);
    final release = update.value;
    final onStart = ref.watch(_updateOnStartProvider).value ?? true;
    final asked = ref.watch(updateAskedProvider);
    final channel = ref.watch(updateChannelProvider).value ?? UpdateChannel.stable;
    final current = versionLabel(updater.current);
    return SectionCard(
      title: 'Updates',
      trailing: TextButton(
        onPressed: update.isLoading
            ? null
            : () {
                ref.read(updateAskedProvider.notifier).ask();
                ref.invalidate(updateProvider);
              },
        child: Text(asked || onStart ? 'Check again' : 'Check now'),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(switch (update) {
            AsyncLoading() => 'Udyoga $current. Looking for a newer version…',
            AsyncError(:final error) =>
              'Udyoga $current. Could not check: $error Check the internet connection, then press '
                  'Check again.',
            _ when release == null && !asked && !onStart => 'Udyoga $current.',
            _ when release == null => 'Udyoga $current is the newest version.',
            _ => 'Udyoga ${versionLabel(release.version)} is out (this is $current).',
          }),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Look for updates when Udyoga starts'),
            subtitle: const Text('Asks before anything is downloaded.'),
            value: onStart,
            onChanged: (v) => ref.mutate((s) => s.book.setUpdateOnStart(v)),
          ),
          SwitchListTile(
            key: const ValueKey('update.testBuilds'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Get test builds'),
            subtitle: const Text(
              'Try new features before everyone else. A test build can have rough edges; Go back to stable '
              'returns you to the normal versions at any time.',
            ),
            value: channel == UpdateChannel.test,
            onChanged: (v) async {
              await ref.mutate((s) => s.book.setUpdateChannel(v ? UpdateChannel.test : UpdateChannel.stable));
              ref.read(updateAskedProvider.notifier).ask();
              ref.invalidate(updateProvider);
            },
          ),
          if (channel == UpdateChannel.test || isTestBuild(updater.current))
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                key: const ValueKey('update.backToStable'),
                onPressed: () => goBackToStable(context, ref, updater),
                icon: const Icon(Icons.undo),
                label: const Text('Go back to stable'),
              ),
            ),
          const SizedBox(height: 8),
          if (release != null && !update.isLoading) ...[
            if (release.notes.isNotEmpty) ...[
              Text(release.notes, maxLines: 8, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 12),
            ],
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: () => installUpdate(context, updater, release),
                  icon: const Icon(Icons.system_update_outlined),
                  label: const Text('Update now'),
                ),
                TextButton.icon(
                  onPressed: () => openLink(context, releasesPage),
                  icon: const Icon(Icons.open_in_new, size: 18),
                  label: const Text('All releases'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Asks whether to install [release] now; installs it on yes.
Future<void> offerUpdate(BuildContext context, Updater updater, Release release) async {
  final go = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('Udyoga ${release.version} is out'),
      scrollable: true,
      content: SizedBox(
        width: 480,
        child: Text(
          [
            'You have ${updater.current}. Update now? Your data stays as it is.',
            if (release.notes.isNotEmpty) release.notes,
          ].join('\n\n'),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Later')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Update now')),
      ],
    ),
  );
  if (go == true && context.mounted) await installUpdate(context, updater, release);
}

/// Turns test builds off and, on Windows and Linux, offers the newest stable
/// version even when it is older than this test build, installed through the
/// same checked path as an update. A phone cannot install an older version
/// over a newer one, so Android waits for the next stable version, which
/// installs as a normal update. Nothing is uninstalled.
Future<void> goBackToStable(BuildContext context, WidgetRef ref, Updater updater) async {
  Future<void> stable() async {
    await ref.mutate((s) => s.book.setUpdateChannel(UpdateChannel.stable));
    ref.invalidate(updateProvider);
  }

  Future<void> tell(String title, String message) => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: SizedBox(width: 480, child: Text(message)),
      actions: [FilledButton(onPressed: () => Navigator.pop(context), child: const Text('OK'))],
    ),
  );

  if (!isTestBuild(updater.current)) {
    await stable();
    if (context.mounted) {
      await tell(
        'Test builds are off',
        'You already have a stable version (${updater.current}), so nothing needs installing. Udyoga will '
            'offer only stable versions from now on.',
      );
    }
    return;
  }
  if (updater.os == 'android') {
    await stable();
    if (context.mounted) {
      await tell(
        'Back to stable updates',
        'Test builds are off. You keep ${versionLabel(updater.current)} for now, because a phone cannot '
            'install an older version over a newer one. The next stable version is newer than this test '
            'build, so it will install as a normal update when it comes out. Nothing is uninstalled and your '
            'data stays as it is.',
      );
    }
    return;
  }
  final Release? found;
  try {
    found = await updater.newestStable();
  } on Object catch (e) {
    if (context.mounted) {
      showMessage(
        context,
        'Could not find the stable version: ${describeError(e)} Nothing was changed. Check the internet '
        'connection and try again.',
      );
    }
    return;
  }
  if (!context.mounted) return;
  if (found == null) {
    return showMessage(
      context,
      'GitHub lists no stable version for this device yet, so nothing was changed. Try again later.',
    );
  }
  final release = found;
  final older = isNewer(updater.current, release.version);
  final go = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('Go back to Udyoga ${release.version}?'),
      content: SizedBox(
        width: 480,
        child: Text(
          'This installs the stable version ${release.version} in place of ${versionLabel(updater.current)}'
          '${older ? ', even though it is older' : ''}. It is checked against its published checksum first. '
          'Your data stays as it is, and test builds are turned off.',
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Not now')),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text('Install ${release.version}'),
        ),
      ],
    ),
  );
  if (go != true || !context.mounted) return;
  await stable();
  if (context.mounted) await installUpdate(context, updater, release);
}

/// Downloads, checks and installs [release], then offers a restart on Linux.
Future<void> installUpdate(BuildContext context, Updater updater, Release release) async {
  final said = await runAi(
    context,
    title: 'Updating to ${release.version}',
    status: 'Downloading…',
    task: (progress) async {
      final file = await updater.download(
        release,
        onProgress: (d) => progress('Downloading… ${(d * 100).round()}%'),
      );
      progress('Installing…');
      return updater.install(file);
    },
  );
  if (said == null || !context.mounted) return;
  if (updater.os != 'linux') return showMessage(context, said);
  final restart = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('Udyoga ${release.version} is installed'),
      content: const Text('Restart Udyoga to use it. Your data stays as it is.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Later')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Restart now')),
      ],
    ),
  );
  if (restart == true) await Updater.restartLinux();
}

/// A subscription in the AI card: who it is signed in as and for how long
/// Udyoga may use it.
class _SubscriptionRow extends ConsumerWidget {
  const _SubscriptionRow(this.provider);
  final AiProvider provider;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cli = subscriptionClis[provider]!;
    final grant = ref.watch(grantProvider(provider)).value;
    final active = grant != null && grant.activeAt(DateTime.now());
    return Row(
      children: [
        Expanded(
          child: Text(switch (grant) {
            null => '${provider.label}: not connected',
            _ when active =>
              '${provider.label}: ${grant.account.isEmpty ? 'connected' : grant.account} through ${cli.app}, '
                  'until ${niceDateTime(grant.expires.toLocal().toIso8601String())}',
            _ => '${provider.label}: the 24 hours are up',
          }),
        ),
        if (grant != null)
          TextButton(
            onPressed: () => ref.mutate((s) => s.book.setGrant(provider, null)),
            child: const Text('Disconnect'),
          ),
        if (!active)
          TextButton(
            onPressed: () => connectSubscription(context, ref, provider),
            child: Text(grant == null ? 'Connect' : 'Reconnect'),
          ),
      ],
    );
  }
}

/// Lets Udyoga use the subscription [provider] that this device's CLI
/// (Claude Code or Codex) is signed in to, for 24 hours. Signing in happens
/// in the CLI's own flow, in a terminal; Udyoga only asks the CLI who is
/// signed in. Returns whether access was given.
Future<bool> connectSubscription(BuildContext context, WidgetRef ref, AiProvider provider) async {
  final cli = subscriptionClis[provider]!;
  final exe = cli.locate();
  if (exe == null) {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('${cli.app} is not installed'),
        content: Text(
          'Udyoga uses your ${cli.plan} subscription through ${cli.app}, ${cli.maker}\'s own app, so your '
          '${cli.plan} password and sign-in never pass through Udyoga. Install ${cli.app}, then connect again.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
          FilledButton.icon(
            onPressed: () => openLink(context, cli.installPage),
            icon: const Icon(Icons.open_in_new, size: 18),
            label: const Text('How to install it'),
          ),
        ],
      ),
    );
    return false;
  }
  while (true) {
    if (!context.mounted) return false;
    final auth = await runAi(
      context,
      title: provider.label,
      status: 'Asking ${cli.app} who is signed in…',
      task: (_) => cli.status(exe),
    );
    if (auth == null || !context.mounted) return false;
    if (auth.loggedIn && auth.subscription) {
      final allow = await confirm(
        context,
        title: 'Use your ${cli.plan} subscription?',
        message:
            'Udyoga will run ${cli.app}, signed in as ${auth.account.isEmpty ? 'your ${cli.plan} account' : auth.account}, '
            'for its AI features for the next 24 hours. Requests count towards your plan\'s usage limits. After 24 '
            'hours Udyoga stops and asks again when it starts.',
        action: 'Allow for 24 hours',
      );
      if (!allow) return false;
      final first = await ref.read(sessionProvider).book.grant(provider) == null;
      await ref.mutate((s) async {
        await s.book.setGrant(
          provider,
          SubscriptionGrant(at: DateTime.now().toUtc(), account: auth.account, exe: exe),
        );
        // A first connection switches the AI to the subscription; the model
        // can be changed below.
        if (first) await s.book.setPref(PrefKeys.aiModel, provider.defaultModel);
      });
      if (context.mounted) showMessage(context, 'Connected for 24 hours.');
      return true;
    }
    final next = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Sign in to ${cli.app}'),
        content: Text(
          '${auth.loggedIn ? '${cli.app} is signed in with an API key, not a ${cli.plan} plan (${cli.plans}).' : '${cli.app} is not signed in.'} '
          'Udyoga opens ${cli.app}\'s own sign-in in a terminal: choose your ${cli.plan} account there and finish '
          'in the browser. Then come back and press "I have signed in".\n\n'
          'Or run this yourself:\n${cli.signInCommand(exe)}',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, 'check'), child: const Text('I have signed in')),
          FilledButton(onPressed: () => Navigator.pop(context, 'open'), child: const Text('Open sign-in')),
        ],
      ),
    );
    if (next == null || !context.mounted) return false;
    if (next == 'open') {
      if (!await cli.openSignIn(exe) && context.mounted) {
        await copyText(context, cli.signInCommand(exe), what: 'No terminal found. The command is copied.');
      }
      if (!context.mounted) return false;
      final done = await confirm(
        context,
        title: 'Finish signing in',
        message: 'Complete the sign-in in the terminal and your browser, then continue.',
        action: 'I have signed in',
      );
      if (!done) return false;
    }
  }
}
