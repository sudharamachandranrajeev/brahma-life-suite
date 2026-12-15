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
        '"Sentinel", "Manage apps", or "Storage" — and press Enter to jump straight there.',
    keywords: ['shortcut', 'keyboard', 'command palette', 'ctrl+k', 'search', 'jump'],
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
    title: 'What are "More Brahma apps" on Home?',
    body:
        'Apps that run on their own for now (outside Brahma\'s built-in Flutter shell) — '
        'including Kosha (encrypted file sync), Sachiva (admin assistant), Samriddhi & Nidhi '
        '(wealth), Paattu (music), Chithram (video/TV), Vastra, Arogya, Bhandara, and Ganana — '
        'appear as linked cards. Apps with published GitHub releases show their newest version '
        'pill. Tap a card to open its download page, or hide any card under Manage apps.',
    keywords: ['kosha', 'sachiva', 'samriddhi', 'nidhi', 'paattu', 'chithram', 'vastra', 'arogya'],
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
                hintText: 'Search help topics (e.g. Sentinel, Ctrl+K, storage)…',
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
