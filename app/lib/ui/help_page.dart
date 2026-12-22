import 'package:brahma_core/brahma_core.dart';
import 'package:flutter/material.dart';

/// One plain-English help topic in Brahma's searchable Help & FAQ hub.
class HelpArticle {
  const HelpArticle({
    required this.id,
    required this.category,
    required this.title,
    required this.body,
    this.keywords = const [],
  });

  final String id;
  final String category;
  final String title;
  final String body;
  final List<String> keywords;

  bool matches(String query) {
    if (query.isEmpty) return true;
    final q = query.toLowerCase();
    return title.toLowerCase().contains(q) ||
        body.toLowerCase().contains(q) ||
        category.toLowerCase().contains(q) ||
        keywords.any((k) => k.toLowerCase().contains(q));
  }
}

/// Categories shown as filter chips on [HelpPage].
const helpCategories = <String>['All', 'Getting started', 'Security', 'Sync', 'Storage', 'Apps'];

/// Built-in plain-English Help & FAQ topics for Brahma Suite.
const brahmaHelpArticles = <HelpArticle>[
  HelpArticle(
    id: 'start.choose-apps',
    category: 'Getting started',
    title: 'How do I hide, pin, or reorder apps on Home?',
    body:
        'Tap "Manage apps" next to "Your apps" on Home (or open Settings → Choose your apps). '
        'Switch off any app you do not need, tap the pin icon to keep favourites at the top, or '
        'drag the handle to reorder. Hiding an app pauses its background checks on this device '
        'and never deletes your encrypted data.',
    keywords: ['manage apps', 'hide', 'pin', 'reorder', 'modular', 'home'],
  ),
  HelpArticle(
    id: 'start.quick-search',
    category: 'Getting started',
    title: 'How do I use Quick Search (Ctrl+K)?',
    body:
        'Tap the search icon at the top of the Home screen, or press Ctrl+K on Windows/Linux '
        '(Cmd+K on macOS). Type any part of an app name or setting — such as "Artha", '
        '"Sentinel", "Backup", or "Diagnostics" — and press Enter to jump straight there. '
        'Quick Search remembers your last 6 searches as tappable chips with a Clear button. '
        'On Home you can also press Ctrl+1 through Ctrl+9 (Cmd+1..9 on macOS) to launch pinned '
        'apps, or press Ctrl+/ or ? to open the Keyboard shortcuts cheat sheet.',
    keywords: [
      'shortcut',
      'keyboard',
      'command palette',
      'ctrl+k',
      'ctrl+1',
      'ctrl+/',
      'recent',
      'search',
      'jump',
    ],
  ),
  HelpArticle(
    id: 'start.theme',
    category: 'Getting started',
    title: 'How do I switch between Light and Dark mode?',
    body:
        'Open Settings → Appearance and pick System, Light, or Dark. Brahma saves your choice in '
        'its encrypted local database and applies it across the Home screen and hosted apps '
        'that follow the suite theme.',
    keywords: ['dark mode', 'light mode', 'theme', 'appearance'],
  ),
  HelpArticle(
    id: 'start.sight',
    category: 'Getting started',
    title: 'How do I read or watch a window with Sight?',
    body:
        'Open Sight from Home, Settings or Quick Search. Choose "Read a picture" or "Read a window" and '
        'Brahma shows the text it finds, to copy, search, remember or send to your workflows. To watch, choose '
        '"Pick a window to watch". Home shows "Watching" for as long as it does, with a Stop button. Watching '
        'waits while Brahma is locked and never starts again by itself after a restart.',
    keywords: ['sight', 'screen', 'ocr', 'picture', 'watch', 'read text'],
  ),
  HelpArticle(
    id: 'start.workflows',
    category: 'Getting started',
    title: 'How do workflows work, and what asks me first?',
    body:
        'A workflow says "When this happens, and this is so, then do that". Open Workflows, choose "New '
        'workflow", and use Test to see what it would do without doing it. Any step that sends, deletes, pays, '
        'posts or lets data leave this device waits for your Yes and shows the exact values first. If what it '
        'would do changes after your Yes, it asks again. Yes comes on a second after a question appears, so a '
        'double click cannot answer the next one. What happens while a workflow is busy, waits for you, '
        'ended less than 5 seconds ago or has reached its limit for the hour has its turn afterwards, and each '
        'event asks its own question. At most 20 events wait for one workflow. More than that is left out for '
        'good, and Workflows shows how many. Events that wait are lost when Brahma closes. Window changes that '
        'wait are dropped when you stop watching that window or turn Sight off. '
        'A run at a time of day does not wait: when the workflow is busy, waits for you or has reached its limit '
        'for the hour then, that run is skipped. All workflows together also have a limit, '
        '${WorkflowEngine.maxStartsPerHour} automatic starts an hour. A skipped run is '
        'not made up later, and "What happened" says so. "Pause all" lets nothing start, stops a running workflow '
        'before its next step, and drops questions and events that wait.',
    keywords: ['workflow', 'automation', 'approve', 'yes', 'when then', 'pause', 'skipped', 'missed'],
  ),
  HelpArticle(
    id: 'start.learned',
    category: 'Getting started',
    title: 'What does Brahma learn about me, and who sees it?',
    body:
        'Brahma learns from your own choices in the app, never from text on a screen. Open "What Brahma has '
        'learned" to search, change, add or delete items, save a copy, or pause learning. An online AI is given '
        'an item only when you switch on "May be sent to an online AI" for it; the switch starts off. An AI on '
        'your own computer or network counts as online too, until you say there that it keeps your questions. '
        'Old guesses fade: they are no longer used, but stay under "Faded" until you delete them, Brahma sees '
        'them again or it needs the room.',
    keywords: ['learn', 'knowledge', 'memory', 'habits', 'online ai', 'forget'],
  ),
  HelpArticle(
    id: 'security.encryption',
    category: 'Security',
    title: 'How is my data encrypted on this device?',
    body:
        'Each built-in app stores its data in its own SQLite3MultipleCiphers encrypted database. '
        'The encryption key is kept in your operating system\'s password store (Windows Credential '
        'Manager, GNOME Keyring/KWallet on Linux, or Android Keystore) — never in plain text.',
    keywords: ['sqlite', 'keychain', 'keyring', 'encryption', 'privacy', 'local'],
  ),
  HelpArticle(
    id: 'security.sentinel',
    category: 'Security',
    title: 'What does Sentinel check?',
    body:
        'Sentinel runs a security check-up across your device and every Brahma app: '
        '1. Device & App Lock (PIN or biometrics). '
        '2. Sync security (HTTPS/Tailscale and fresh syncs). '
        '3. App updates (newest GitHub release). '
        '4. Active global threats (CISA KEV flaws exploited in the wild across OS, browsers, '
        'common office/PDF apps, and routers/VPNs). '
        '5. Bundled library advisories (OSV.dev). '
        '6. Maintainer advisories verified with an Ed25519 signature.',
    keywords: ['sentinel', 'cisa', 'kev', 'osv', 'threats', 'ransomware', 'signature', 'advisory'],
  ),
  HelpArticle(
    id: 'security.applock',
    category: 'Security',
    title: 'How do I lock Brahma with a PIN or fingerprint?',
    body:
        'Open Settings → App lock and choose Lock Brahma. Set a PIN of at least 6 digits (and '
        'optionally enable Windows Hello, fingerprint, or face unlock). App lock covers every '
        'hosted app and blocks keyboard shortcuts while locked.',
    keywords: ['pin', 'lock', 'fingerprint', 'biometrics', 'windows hello'],
  ),
  HelpArticle(
    id: 'sync.how',
    category: 'Sync',
    title: 'Do I need an account or internet to use Brahma?',
    body:
        'No. Brahma works completely offline on one device by default. If you want your data on '
        'a second phone or computer, open Settings → Sync and connect to your own home server '
        'or Cloudflare Worker. Every change is encrypted before it leaves your device, so the '
        'server cannot read your data.',
    keywords: ['offline', 'account', 'server', 'cloudflare', 'tailscale', 'e2ee'],
  ),
  HelpArticle(
    id: 'sync.recovery',
    category: 'Sync',
    title: 'Why is my recovery key so important?',
    body:
        'Because your sync server only stores locked ciphertext, nobody — not even the server '
        'owner — can reset your password for you. Write down your recovery key when you create '
        'your sync account and store it safely away from your devices.',
    keywords: ['recovery key', 'password', 'lost', 'backup'],
  ),
  HelpArticle(
    id: 'storage.cleaner',
    category: 'Storage',
    title: 'What does the Storage cleaner delete?',
    body:
        'Open Settings → Storage cleaner to see how much space each app\'s encrypted database '
        'uses and how much temporary cache exists. Tapping Clean removes only disposable '
        'temporary files inside Brahma\'s cache folder — it never follows symlinks and never '
        'modifies or deletes your encrypted .sqlite databases or key backups.',
    keywords: ['storage', 'cleaner', 'cache', 'space', 'disk', 'sqlite', 'delete'],
  ),
  HelpArticle(
    id: 'security.offline-toggles',
    category: 'Security',
    title: 'Can I turn off Brahma\'s online checks?',
    body:
        'Yes. Open Sentinel → Settings to independently switch off "Look for new versions" '
        '(GitHub), "Watch for attacks under way" (cisa.gov), and "Check software advisories '
        '(OSV)" (osv.dev). Sentinel still fetches signed maintainer advisories (rules.json) '
        'periodically, and enabled built-in apps follow their own Settings for background refreshes.',
    keywords: ['network', 'privacy', 'github', 'cisa', 'osv', 'offline', 'toggle'],
  ),
  HelpArticle(
    id: 'apps.builtin',
    category: 'Apps',
    title: 'Which apps run directly inside Brahma?',
    body:
        'Seven apps run built into Brahma under one sign-in: Artha (money), Udyoga (career and '
        'interviews), Graha Anveshana (property), Vahana Anveshana (cars), Vidya (learning and '
        'flashcards), Bhojana (UK grocery shopping), and Vani (social media). Tap "All apps" '
        'inside any app to return to Brahma Home.',
    keywords: ['artha', 'udyoga', 'graha', 'vahana', 'vidya', 'bhojana', 'vani'],
  ),
  HelpArticle(
    id: 'apps.linked',
    category: 'Apps',
    title: 'How do "More Brahma apps" install, update, and uninstall?',
    body:
        'Companion Brahma apps — including Kosha (encrypted file sync), Sachiva (admin '
        'assistant), Samriddhi & Nidhi (wealth), Paattu (music), Chithram (video/TV), Vastra, '
        'Arogya, Bhandara, and Ganana — are managed directly inside Brahma. Each card shows its '
        'latest version and lets you tap Get, Update (verified with SHA256SUMS and live '
        'progress), or Open. Open Settings → Choose & manage apps to Check for updates, '
        'Update all, or Uninstall any app (Brahma always asks before deleting saved data).',
    keywords: [
      'kosha',
      'sachiva',
      'samriddhi',
      'nidhi',
      'paattu',
      'chithram',
      'vastra',
      'arogya',
      'install',
      'update',
      'uninstall',
      'get',
    ],
  ),
  HelpArticle(
    id: 'start.settings-profile',
    category: 'Getting started',
    title: 'How do I export or import my Brahma Suite settings?',
    body:
        'Open Settings → Settings profile and tap "Export settings" to save a plain JSON file '
        '(brahma-suite-profile/v1) containing your theme, pinned/hidden/ordered apps, Sentinel '
        'digest schedule, and backup reminder interval. On another device, tap "Import settings…" '
        'to preview and apply it. Settings profiles never include keys, tokens, or app data.',
    keywords: ['settings profile', 'export', 'import', 'json', 'preferences', 'layout'],
  ),
  HelpArticle(
    id: 'start.whats-new',
    category: 'Getting started',
    title: 'Where can I see what changed in each update?',
    body:
        'After Brahma updates to a newer version, a dismissible "What\'s new" banner appears once '
        'on Home. You can also read the full plain-English release history any time under '
        'Settings → What\'s new or by searching "What\'s new" in Quick Search (Ctrl+K).',
    keywords: ['whats new', 'changelog', 'release notes', 'update', 'version'],
  ),
  HelpArticle(
    id: 'security.sentinel-snooze',
    category: 'Security',
    title: 'How do I manage snoozed Sentinel alerts, history, and reports?',
    body:
        'Open Sentinel → Settings → Snoozed & muted checks to see every snoozed alert with its '
        'expiry date, restore a single check with "Restore", or bring all checks back with '
        '"Restore all". Sentinel also tracks up to 90 privacy-safe snapshots under Posture '
        'history, offers a Daily or Weekly Scheduled security digest, and lets you export a '
        'redacted Markdown or JSON security report.',
    keywords: ['snooze', 'snoozed', 'muted', 'restore', 'history', 'digest', 'export report', 'audit'],
  ),
  HelpArticle(
    id: 'storage.backup',
    category: 'Storage',
    title: 'How do I create, verify, or restore an encrypted backup?',
    body:
        'Open Settings → Backup & restore and tap "Create encrypted backup" with a strong '
        'passphrase (Argon2id + XChaCha20-Poly1305). Keep "Include database key (portable across '
        'devices)" on to move data to another device, and tap "Save a copy to another folder" '
        '(save icon) to copy the .brahma-backup file to USB or another drive. Use "Import from '
        'file…", "Verify", or "Restore" (which snapshots your current files first). You can also '
        'set automated backup reminders (7, 14, or 30 days).',
    keywords: ['backup', 'restore', 'verify', 'portable', 'passphrase', 'reminder', 'usb', 'transfer'],
  ),
  HelpArticle(
    id: 'storage.diagnostics',
    category: 'Storage',
    title: 'How do I share a Diagnostics & support bundle safely?',
    body:
        'Open Settings → Diagnostics & support bundle (or search "Diagnostics" in Quick Search) '
        'to tap "Preview", "Copy summary" (Markdown), or "Save JSON…". The bundle includes your '
        'app version, OS family, theme, app counts, aggregate database/cache sizes, backup '
        'freshness, Sentinel posture counts, and lock/sync status — automatically redacted so '
        'keys, tokens, emails, sync URLs, file paths, and personal records are never included.',
    keywords: ['diagnostics', 'support bundle', 'troubleshoot', 'redacted', 'report', 'copy', 'json'],
  ),
  HelpArticle(
    id: 'storage.uninstall',
    category: 'Storage',
    title: 'Where is my data stored, and what happens if I uninstall?',
    body:
        'On Windows, Brahma stores encrypted databases under %APPDATA%\\Brahma\\Brahma; the '
        'interactive uninstaller asks whether to remove local Brahma data (default No) and never '
        'touches sibling standalone Brahma apps. On Linux, data lives in '
        '~/.local/share/dev.brahma.app and stays in place when uninstalling. On Android, '
        'uninstalling removes app storage, so create an encrypted backup or enable sync first.',
    keywords: ['uninstall', 'data folder', 'appdata', 'where', 'delete', 'android', 'windows', 'linux'],
  ),
];

/// Filters [articles] by [category] (`'All'` matches every category) and [query].
List<HelpArticle> filterHelpArticles(
  List<HelpArticle> articles, {
  String category = 'All',
  String query = '',
}) {
  final q = query.trim();
  return [
    for (final a in articles)
      if ((category == 'All' || a.category == category) && a.matches(q)) a,
  ];
}

/// Searchable Help & FAQ page for Brahma Suite.
class HelpPage extends StatefulWidget {
  const HelpPage({super.key});

  @override
  State<HelpPage> createState() => _HelpPageState();
}

class _HelpPageState extends State<HelpPage> {
  final _controller = TextEditingController();
  var _query = '';
  var _category = 'All';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final matches = filterHelpArticles(brahmaHelpArticles, category: _category, query: _query);
    final scheme = Theme.of(context).colorScheme;
    final type = Theme.of(context).textTheme;
    return PageScaffold(
      title: 'Help & FAQ',
      children: [
        Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: TextField(
              controller: _controller,
              decoration: InputDecoration(
                hintText: 'Search help topics (e.g. Sentinel, backup, Ctrl+K, diagnostics)…',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          _controller.clear();
                          setState(() => _query = '');
                        },
                      ),
                border: InputBorder.none,
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final cat in helpCategories)
                ChoiceChip(
                  label: Text(cat),
                  selected: _category == cat,
                  onSelected: (_) => setState(() => _category = cat),
                ),
            ],
          ),
        ),
        if (matches.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('No help topics match "$_query".', style: type.titleMedium),
                  const SizedBox(height: 6),
                  Text(
                    'Try another keyword, switch category to All, or use Ask AI below.',
                    style: type.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          )
        else
          for (final article in matches)
            Card(
              margin: const EdgeInsets.only(bottom: 10),
              clipBehavior: Clip.antiAlias,
              child: ExpansionTile(
                key: ValueKey(article.id),
                title: Text(article.title, style: type.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
                subtitle: Text(article.category, style: type.labelSmall?.copyWith(color: scheme.primary)),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                expandedAlignment: Alignment.centerLeft,
                children: [Text(article.body, style: type.bodyMedium)],
              ),
            ),
        const SizedBox(height: 8),
        const Align(
          alignment: Alignment.centerRight,
          child: AskAiButton(screen: 'Help & FAQ', topic: 'Brahma Suite help and troubleshooting'),
        ),
      ],
    );
  }
}

/// Settings card opening [HelpPage].
class HelpCard extends StatelessWidget {
  const HelpCard({super.key});

  @override
  Widget build(BuildContext context) => SectionCard(
    title: 'Help',
    padding: EdgeInsets.zero,
    child: ListTile(
      leading: const Icon(Icons.help_outline),
      title: const Text('Help & FAQ'),
      subtitle: const Text('Search guides for apps, Sentinel, sync, storage and shortcuts'),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const HelpPage())),
    ),
  );
}
