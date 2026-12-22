import 'package:brahma_core/brahma_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/app_prefs.dart';
import '../app/apps.dart';
import '../app/diagnostics.dart';
import '../app/managed_apps.dart';
import '../app/providers.dart';
import '../app/recent_searches.dart';
import '../app/release_notes.dart';
import '../app/suite_events.dart';
import 'backup_page.dart';
import 'diagnostics_card.dart';
import 'help_page.dart';
import 'learned_page.dart';
import 'manage_apps_page.dart';
import 'settings_page.dart';
import 'shortcuts_dialog.dart';
import 'sight_page.dart';
import 'whats_new_page.dart';
import 'workflows_page.dart';

/// Opens a Raycast-style quick search dialog across every built-in app,
/// linked app, and suite tool (Sentinel, Manage apps, Settings).
Future<void> showCommandPalette(BuildContext context, {required void Function(SuiteApp app) onOpenApp}) =>
    showDialog<void>(
      context: context,
      builder: (_) => _CommandPaletteDialog(onOpenApp: onOpenApp),
    );

class _Entry {
  const _Entry({
    required this.title,
    required this.subtitle,
    required this.category,
    required this.icon,
    required this.color,
    required this.run,
  });

  final String title;
  final String subtitle;
  final String category;
  final IconData icon;
  final Color color;
  final VoidCallback run;

  bool matches(String query) {
    if (query.isEmpty) return true;
    final q = query.toLowerCase();
    return title.toLowerCase().contains(q) ||
        subtitle.toLowerCase().contains(q) ||
        category.toLowerCase().contains(q);
  }
}

class _CommandPaletteDialog extends ConsumerStatefulWidget {
  const _CommandPaletteDialog({required this.onOpenApp});
  final void Function(SuiteApp app) onOpenApp;

  @override
  ConsumerState<_CommandPaletteDialog> createState() => _CommandPaletteDialogState();
}

class _CommandPaletteDialogState extends ConsumerState<_CommandPaletteDialog> {
  final _controller = TextEditingController();
  var _query = '';
  var _busy = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  List<_Entry> _entries(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final registeredApps = ref.read(suiteProvider).apps;
    return [
      for (final app in registeredApps)
        _Entry(
          title: app.identity.name,
          subtitle: app.tagline,
          category: 'Built-in app',
          icon: app.icon,
          color: app.theme(ref, brightness).colorScheme.primary,
          run: () {
            Navigator.of(context).pop();
            widget.onOpenApp(app);
          },
        ),
      _Entry(
        title: 'Sentinel',
        subtitle: 'Security check-up and active global threats',
        category: 'Suite tool',
        icon: Icons.gpp_good_outlined,
        color: scheme.primary,
        run: () {
          Navigator.of(context).pop();
          openSentinel(context);
        },
      ),
      _Entry(
        title: 'Manage apps',
        subtitle: 'Choose which apps show on Home, pin or reorder',
        category: 'Suite tool',
        icon: Icons.tune,
        color: scheme.primary,
        run: () {
          Navigator.of(context).pop();
          Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ManageAppsPage()));
        },
      ),
      _Entry(
        title: 'Sight',
        subtitle: 'Read the text in a picture or window, or watch a window',
        category: 'Suite tool',
        icon: Icons.visibility_outlined,
        color: scheme.primary,
        run: () => _openTool(const SightPage()),
      ),
      _Entry(
        title: 'Workflows',
        subtitle: 'When something happens, then do something; answer what waits',
        category: 'Suite tool',
        icon: Icons.account_tree_outlined,
        color: scheme.primary,
        run: () => _openTool(const WorkflowsPage()),
      ),
      _Entry(
        title: 'What Brahma has learned',
        subtitle: 'See, change, delete or pause what Brahma knows about you',
        category: 'Suite tool',
        icon: Icons.lightbulb_outline,
        color: scheme.primary,
        run: () => _openTool(const LearnedPage()),
      ),
      _Entry(
        title: 'Backup & restore',
        subtitle: 'Create, verify, or restore encrypted local backups',
        category: 'Suite tool',
        icon: Icons.backup_outlined,
        color: scheme.primary,
        run: () {
          Navigator.of(context).pop();
          Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const BackupPage()));
        },
      ),
      _Entry(
        title: 'Settings',
        subtitle: 'Appearance, storage cleaner, sync, app lock and about Brahma',
        category: 'Suite tool',
        icon: Icons.settings_outlined,
        color: scheme.primary,
        run: () {
          Navigator.of(context).pop();
          Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SettingsPage()));
        },
      ),
      _Entry(
        title: 'Help & FAQ',
        subtitle: 'Search guides for apps, Sentinel, sync, storage and shortcuts',
        category: 'Suite tool',
        icon: Icons.help_outline,
        color: scheme.primary,
        run: () {
          Navigator.of(context).pop();
          Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const HelpPage()));
        },
      ),
      _Entry(
        title: "What's new",
        subtitle: 'Read release notes for Brahma Suite v$latestReleaseVersion and earlier',
        category: 'Suite tool',
        icon: Icons.new_releases_outlined,
        color: scheme.primary,
        run: () {
          Navigator.of(context).pop();
          Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const WhatsNewPage()));
        },
      ),
      _Entry(
        title: 'Keyboard shortcuts',
        subtitle: 'Quick Search, pinned-app launching, and navigation keys',
        category: 'Suite tool',
        icon: Icons.keyboard_outlined,
        color: scheme.primary,
        run: () {
          final prefs = ref.read(appPrefsProvider).value ?? const AppPrefs();
          final pinned = pinnedAppsForShortcuts(prefs.visibleSuiteApps(registeredApps), prefs);
          final navContext = Navigator.of(context).context;
          Navigator.of(context).pop();
          showShortcutsDialog(navContext, pinnedApps: pinned);
        },
      ),
      _Entry(
        title: 'Diagnostics & support bundle',
        subtitle: 'Preview, copy, or save a privacy-redacted diagnostics summary',
        category: 'Suite tool',
        icon: Icons.monitor_heart_outlined,
        color: scheme.primary,
        run: _openDiagnostics,
      ),
      for (final app in linkedApps)
        _Entry(
          title: app.name,
          subtitle: app.tagline,
          category: 'More Brahma apps',
          icon: app.icon,
          color: app.color,
          run: () {
            final container = ProviderScope.containerOf(context, listen: false);
            final messenger = ScaffoldMessenger.maybeOf(context);
            final nav = Navigator.of(context);
            final isInstalled = container.read(managedAppsProvider).installed.containsKey(app.id);
            nav.pop();
            if (isInstalled) {
              container.read(managedAppsProvider.notifier).launch(app).catchError((Object e) {
                if (messenger != null && messenger.mounted) {
                  final msg = e is ManagedAppException ? e.message : 'Could not open ${app.name}.';
                  messenger.showSnackBar(SnackBar(content: Text(msg)));
                }
              });
            } else {
              nav.push(MaterialPageRoute<void>(builder: (_) => const ManageAppsPage()));
            }
          },
        ),
    ];
  }

  void _openTool(Widget page) {
    final navigator = Navigator.of(context);
    navigator.pop();
    navigator.push(MaterialPageRoute<void>(builder: (_) => page));
  }

  Future<void> _openDiagnostics() async {
    if (_busy) return;
    setState(() => _busy = true);
    final container = ProviderScope.containerOf(context, listen: false);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final bundle = await collectDiagnosticsBundle(container);
      if (!mounted) return;
      final nav = Navigator.of(context);
      nav.pop();
      showDiagnosticsPreviewDialog(nav.context, bundle);
    } on Object {
      if (messenger != null && messenger.mounted) {
        messenger.showSnackBar(const SnackBar(content: Text('Could not collect diagnostics summary.')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _runEntry(_Entry entry) {
    if (_busy) return;
    final trimmed = _query.trim();
    if (trimmed.isNotEmpty) {
      ref.read(recentSearchesProvider.notifier).record(trimmed).ignore();
      ref.read(suiteReporterProvider).choseResult(trimmed, entry.title).ignore();
    }
    entry.run();
  }

  void _applyQuery(String value) {
    _controller.text = value;
    _controller.selection = TextSelection.collapsed(offset: value.length);
    setState(() => _query = value.trim());
  }

  Future<void> _removeRecent(String q) async {
    try {
      await ref.read(recentSearchesProvider.notifier).remove(q);
    } on Object {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Could not update recent searches.')));
      }
    }
  }

  Future<void> _clearRecent() async {
    try {
      await ref.read(recentSearchesProvider.notifier).clear();
    } on Object {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Could not clear recent searches.')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final all = _entries(context);
    final recent = ref.watch(recentSearchesProvider).value ?? const <String>[];
    final matches = [
      for (final e in all)
        if (e.matches(_query)) e,
    ];
    final scheme = Theme.of(context).colorScheme;
    final type = Theme.of(context).textTheme;
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 540),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 12, 8),
              child: TextField(
                controller: _controller,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: 'Jump to an app or setting…',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear',
                          icon: const Icon(Icons.close),
                          onPressed: () {
                            _controller.clear();
                            setState(() => _query = '');
                          },
                        ),
                  border: InputBorder.none,
                ),
                onChanged: (v) => setState(() => _query = v.trim()),
                onSubmitted: (_) {
                  if (matches.isNotEmpty) _runEntry(matches.first);
                },
              ),
            ),
            const Divider(height: 1),
            if (_query.isEmpty && recent.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 12, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'Recent searches',
                          style: type.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                        const Spacer(),
                        TextButton(
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          onPressed: _clearRecent,
                          child: const Text('Clear'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final q in recent)
                          InputChip(
                            label: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 180),
                              child: Text(q, maxLines: 1, overflow: TextOverflow.ellipsis),
                            ),
                            visualDensity: VisualDensity.compact,
                            onPressed: () => _applyQuery(q),
                            onDeleted: () => _removeRecent(q),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            Flexible(
              child: matches.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'No apps or settings match "$_query".',
                        style: type.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    )
                  : ListView.builder(
                      shrinkWrap: true,
                      itemCount: matches.length,
                      itemBuilder: (context, i) {
                        final item = matches[i];
                        return ListTile(
                          leading: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              color: item.color.withValues(alpha: 0.16),
                            ),
                            child: Icon(item.icon, size: 20, color: item.color),
                          ),
                          title: Text(item.title),
                          subtitle: Text(item.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
                          trailing: Text(
                            item.category,
                            style: type.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                          onTap: () => _runEntry(item),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
