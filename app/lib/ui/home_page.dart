import 'package:brahma_core/brahma_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app/app.dart';
import '../app/app_prefs.dart';
import '../app/apps.dart';
import '../app/backup.dart';
import '../app/backup_reminder.dart';
import '../app/linked_releases.dart';
import '../app/providers.dart';
import 'backup_page.dart';
import 'command_palette.dart';
import 'help_page.dart';
import 'hosted_app.dart';
import 'manage_apps_page.dart';
import 'settings_page.dart';
import 'shortcuts_dialog.dart';
import 'whats_new_page.dart';

/// The life dashboard: a greeting, then one card per app with its figures
/// for today. A card opens the app.
class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> {
  final _started = <String>{};
  final _focusNode = FocusNode(skipTraversal: true);

  @override
  void initState() {
    super.initState();
    // Start the sync controller; enabled apps start once preferences load.
    ref.read(syncProvider);
    ref.read(appPrefsProvider.future).then((prefs) {
      if (!mounted) return;
      _startEnabled(prefs);
    });
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  void _startEnabled(AppPrefs prefs) {
    for (final app in ref.read(suiteProvider).apps) {
      if (!prefs.isHidden(app.identity.id) && _started.add(app.identity.id)) {
        app.onStart?.call(ref);
      }
    }
  }

  bool get _isTopRoute => ModalRoute.of(context)?.isCurrent == true;

  bool get _isEditingText => FocusManager.instance.primaryFocus?.context?.widget is EditableText;

  void _openSearch() {
    if (!_isTopRoute) return;
    showCommandPalette(context, onOpenApp: _open);
  }

  void _openShortcuts(List<SuiteApp> pinnedApps) {
    if (!_isTopRoute) return;
    showShortcutsDialog(context, pinnedApps: pinnedApps);
  }

  void _openShortcutsIfNotTyping(List<SuiteApp> pinnedApps) {
    if (!_isTopRoute || _isEditingText) return;
    showShortcutsDialog(context, pinnedApps: pinnedApps);
  }

  void _openPinned(List<SuiteApp> pinnedApps, int index) {
    if (!_isTopRoute) return;
    if (index >= 0 && index < pinnedApps.length) {
      _open(pinnedApps[index]);
    }
  }

  void _openManage() =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ManageAppsPage()));

  void _open(SuiteApp app) => Navigator.of(context).push(
    PageRouteBuilder<void>(
      transitionDuration: Motion.medium,
      reverseTransitionDuration: Motion.short,
      pageBuilder: (context, _, _) => HostedApp(app, onHome: () => Navigator.of(context).pop()),
      transitionsBuilder: (context, animation, _, child) {
        final eased = CurvedAnimation(parent: animation, curve: Motion.curve);
        return FadeTransition(
          opacity: eased,
          child: ScaleTransition(scale: Tween(begin: 0.97, end: 1.0).animate(eased), child: child),
        );
      },
    ),
  );

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<AppPrefs>>(appPrefsProvider, (_, next) {
      if (next.hasValue) _startEnabled(next.value!);
    });
    ref.listen<AsyncValue<AppLockState>>(appLockProvider, (prev, next) {
      if (prev?.value?.locked == true && next.value?.locked == false && mounted) {
        _focusNode.requestFocus();
      }
    });
    final prefsAsync = ref.watch(appPrefsProvider);
    final prefs = prefsAsync.value ?? const AppPrefs();
    final showWelcome = prefsAsync.hasValue && !prefs.welcomed && !prefs.isCustomized;
    final linkedTags = ref.watch(linkedReleasesProvider).value ?? const <String, String>{};
    final allSuite = ref.watch(suiteProvider).apps;
    final apps = prefs.visibleSuiteApps(allSuite);
    final linked = prefs.visibleLinkedApps(linkedApps);
    final type = Theme.of(context).textTheme;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final width = MediaQuery.sizeOf(context).width;
    final columns = width >= 1100 ? 3 : (width >= 700 ? 2 : 1);
    final gap = width >= 700 ? 16.0 : 12.0;
    final pinnedShortcuts = pinnedAppsForShortcuts(apps, prefs);
    const digitKeys = [
      LogicalKeyboardKey.digit1,
      LogicalKeyboardKey.digit2,
      LogicalKeyboardKey.digit3,
      LogicalKeyboardKey.digit4,
      LogicalKeyboardKey.digit5,
      LogicalKeyboardKey.digit6,
      LogicalKeyboardKey.digit7,
      LogicalKeyboardKey.digit8,
      LogicalKeyboardKey.digit9,
    ];
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyK, control: true, includeRepeats: false): _openSearch,
        const SingleActivator(LogicalKeyboardKey.keyK, meta: true, includeRepeats: false): _openSearch,
        const SingleActivator(LogicalKeyboardKey.slash, control: true, includeRepeats: false): () =>
            _openShortcuts(pinnedShortcuts),
        const SingleActivator(LogicalKeyboardKey.slash, meta: true, includeRepeats: false): () =>
            _openShortcuts(pinnedShortcuts),
        const SingleActivator(LogicalKeyboardKey.slash, shift: true, includeRepeats: false): () =>
            _openShortcutsIfNotTyping(pinnedShortcuts),
        for (var i = 0; i < digitKeys.length; i++) ...{
          SingleActivator(digitKeys[i], control: true, includeRepeats: false): () =>
              _openPinned(pinnedShortcuts, i),
          SingleActivator(digitKeys[i], meta: true, includeRepeats: false): () =>
              _openPinned(pinnedShortcuts, i),
        },
      },
      child: Focus(
        focusNode: _focusNode,
        autofocus: true,
        child: Scaffold(
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1240),
                child: ListView(
                  padding: EdgeInsets.fromLTRB(gap, gap, gap, 32),
                  children: [
                    FadeIn(child: _Hero(onSearch: _openSearch)),
                    const SizedBox(height: 14),
                    HomeGlanceStrip(
                      activeAppCount: apps.length,
                      pinnedAppCount: apps.where((a) => prefs.isPinned(a.identity.id)).length,
                      onManageApps: _openManage,
                      onSearch: _openSearch,
                    ),
                    const SentinelDigestBanner(),
                    const WhatsNewBanner(),
                    if (showWelcome) ...[
                      const SizedBox(height: 16),
                      _WelcomeAppsCard(
                        onChoose: () {
                          ref.read(appPrefsProvider.notifier).dismissWelcome();
                          _openManage();
                        },
                        onKeepAll: () => ref.read(appPrefsProvider.notifier).dismissWelcome(),
                      ),
                    ],
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 24, 4, 8),
                      child: Row(
                        children: [
                          Text('Your apps', style: type.titleSmall?.copyWith(color: muted)),
                          const Spacer(),
                          TextButton.icon(
                            onPressed: _openManage,
                            icon: const Icon(Icons.tune, size: 18),
                            label: const Text('Manage apps'),
                          ),
                        ],
                      ),
                    ),
                    if (apps.isEmpty)
                      Card(
                        margin: const EdgeInsets.only(bottom: 16),
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Row(
                            children: [
                              Icon(Icons.apps_outlined, color: muted),
                              const SizedBox(width: 14),
                              const Expanded(
                                child: Text(
                                  'All built-in apps are hidden. Turn on the ones you want to use.',
                                ),
                              ),
                              const SizedBox(width: 12),
                              FilledButton.tonal(onPressed: _openManage, child: const Text('Choose apps')),
                            ],
                          ),
                        ),
                      )
                    else
                      ..._grid(
                        [
                          for (final app in apps)
                            _AppCard(
                              app,
                              key: ValueKey(app.identity.id),
                              pinned: prefs.isPinned(app.identity.id),
                              onOpen: _open,
                            ),
                        ],
                        columns,
                        gap,
                      ),
                    if (linked.isNotEmpty) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 16, 4, 12),
                        child: Text('More Brahma apps', style: type.titleSmall?.copyWith(color: muted)),
                      ),
                      ..._grid(
                        [for (final app in linked) _LinkedCard(app, version: linkedTags[app.repo])],
                        columns,
                        gap,
                        after: apps.length,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// [cards] in rows of [columns] equal-height cells, each fading in after
/// the [after] cards above it.
List<Widget> _grid(List<Widget> cards, int columns, double gap, {int after = 0}) => [
  for (var row = 0; row * columns < cards.length; row++)
    Padding(
      padding: EdgeInsets.only(bottom: gap),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var c = 0; c < columns; c++) ...[
              if (c > 0) SizedBox(width: gap),
              Expanded(
                child: row * columns + c < cards.length
                    ? FadeIn(
                        delay: Duration(milliseconds: 50 * (after + row * columns + c + 1)),
                        child: cards[row * columns + c],
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ],
        ),
      ),
    ),
];

/// The top of the page: Brahma's dusk-to-saffron panel with the greeting,
/// the date, Sentinel, sync and settings.
class _Hero extends StatelessWidget {
  const _Hero({required this.onSearch});
  final VoidCallback onSearch;

  static String _greeting() {
    final h = DateTime.now().hour;
    return h < 12 ? 'Good morning' : (h < 18 ? 'Good afternoon' : 'Good evening');
  }

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final wide = MediaQuery.sizeOf(context).width >= 700;
    const ink = Colors.white;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [dusk, Color(0xFF4A3D8F), Color(0xFF8A4F7D)],
        ),
      ),
      child: Stack(
        children: [
          // Sunrise: a saffron glow behind the top corner.
          Positioned(
            right: -120,
            top: -140,
            child: Container(
              width: 360,
              height: 360,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [saffron.withValues(alpha: 0.55), saffron.withValues(alpha: 0)],
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(wide ? 28 : 20, 12, 12, wide ? 32 : 24),
            child: IconButtonTheme(
              // Light icons on the panel, the sync one too while sync is off.
              data: IconButtonThemeData(
                style: IconButton.styleFrom(
                  foregroundColor: ink,
                  disabledForegroundColor: ink.withValues(alpha: 0.6),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.spa_outlined, color: saffron),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Brahma',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: type.titleMedium?.copyWith(color: ink, fontWeight: FontWeight.w600),
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Quick search (Ctrl+K)',
                        icon: const Icon(Icons.search),
                        onPressed: onSearch,
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Help & FAQ',
                        icon: const Icon(Icons.help_outline),
                        onPressed: () =>
                            Navigator.of(context)
                                .push(MaterialPageRoute<void>(builder: (_) => const HelpPage())),
                      ),
                      const SyncIndicator(),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Settings',
                        icon: const Icon(Icons.settings_outlined),
                        onPressed: () =>
                            Navigator.of(context)
                                .push(MaterialPageRoute<void>(builder: (_) => const SettingsPage())),
                      ),
                    ],
                  ),
                  SizedBox(height: wide ? 36 : 24),
                  Text(
                    _greeting(),
                    style: (wide ? type.displaySmall : type.headlineMedium)?.copyWith(
                      color: ink,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    niceDate(today()),
                    style: type.titleMedium?.copyWith(color: ink.withValues(alpha: 0.78)),
                  ),
                  SizedBox(height: wide ? 20 : 16),
                  const _SentinelChip(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Sentinel's summary on the panel; opens the Sentinel page.
class _SentinelChip extends ConsumerWidget {
  const _SentinelChip();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = ref.watch(sentinelProvider);
    const ink = Colors.white;
    // Saffron for something to look at: the panel's own colours stay legible.
    final color = r.toFix.isEmpty ? ink : saffron;
    return Material(
      color: ink.withValues(alpha: 0.14),
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: () => openSentinel(context),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 16, 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(sentinelIcon(r.status), size: 18, color: color),
              const SizedBox(width: 8),
              Text(
                'Sentinel · ${sentinelSummary(r)}',
                style: Theme.of(context).textTheme.labelLarge?.copyWith(color: color),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// An app's card: Brahma's neutral frame, tinted with the app's colour, and
/// the app's figures.
class _AppCard extends ConsumerStatefulWidget {
  const _AppCard(this.app, {super.key, required this.onOpen, this.pinned = false});
  final SuiteApp app;
  final bool pinned;
  final void Function(SuiteApp app) onOpen;

  @override
  ConsumerState<_AppCard> createState() => _AppCardState();
}

class _AppCardState extends ConsumerState<_AppCard> {
  var _hover = false;

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final base = Theme.of(context);
    final scheme = base.colorScheme;
    final type = base.textTheme;
    final own = app.theme(ref, base.brightness).colorScheme;
    final accent = own.primary;
    final dark = base.brightness == Brightness.dark;
    final radius = BorderRadius.circular(24);
    final checkIds = [for (final c in app.securityChecks) c.id];
    final appHits = checkIds.isEmpty
        ? const <Finding>[]
        : ref.watch(sentinelProvider).actionableFor(checkIds);
    final appStatus = appHits.isEmpty ? Status.good : ref.watch(sentinelProvider).statusFor(checkIds);
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: Motion.short,
        curve: Motion.curve,
        decoration: BoxDecoration(
          borderRadius: radius,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: const Alignment(0.4, 1),
            colors: [
              Color.alphaBlend(accent.withValues(alpha: dark ? 0.16 : 0.09), scheme.surfaceContainerLow),
              scheme.surfaceContainerLow,
            ],
          ),
          border: Border.all(
            color: _hover ? accent.withValues(alpha: 0.6) : scheme.outlineVariant.withValues(alpha: 0.5),
          ),
          boxShadow: [
            if (_hover)
              BoxShadow(color: accent.withValues(alpha: 0.18), blurRadius: 24, offset: const Offset(0, 8)),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: radius,
            onTap: () => widget.onOpen(app),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [accent, Color.lerp(accent, Colors.black, 0.25)!],
                          ),
                        ),
                        child: Icon(app.icon, color: own.onPrimary),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    app.identity.name,
                                    style: type.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (widget.pinned) ...[
                                  const SizedBox(width: 6),
                                  Icon(Icons.push_pin, size: 14, color: accent),
                                ],
                              ],
                            ),
                            Text(
                              app.tagline,
                              style: type.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      if (appHits.isNotEmpty) ...[
                        Tooltip(
                          message:
                              'Sentinel: ${appHits.length} security ${appHits.length == 1 ? 'item' : 'items'} to look at',
                          child: InkWell(
                            borderRadius: BorderRadius.circular(999),
                            onTap: () => openSentinel(context),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(999),
                                color: appStatus.color.withValues(alpha: 0.16),
                                border: Border.all(color: appStatus.color.withValues(alpha: 0.5)),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(sentinelIcon(appStatus), size: 14, color: appStatus.color),
                                  const SizedBox(width: 4),
                                  Text(
                                    '${appHits.length}',
                                    style: type.labelSmall?.copyWith(
                                      color: appStatus.color,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      PopupMenuButton<String>(
                        tooltip: 'Quick actions for ${app.identity.name}',
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                        style: IconButton.styleFrom(tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                        icon: Icon(Icons.more_vert, size: 20, color: scheme.onSurfaceVariant),
                        onSelected: (value) {
                          if (value == 'open') {
                            widget.onOpen(app);
                          } else if (value == 'pin') {
                            ref.read(appPrefsProvider.notifier).togglePinned(app.identity.id);
                          } else if (value == 'hide') {
                            // Capture notifier before setEnabled unmounts this card so Undo is safe.
                            final prefsNotifier = ref.read(appPrefsProvider.notifier);
                            final messenger = ScaffoldMessenger.of(context);
                            prefsNotifier.setEnabled(app.identity.id, false);
                            messenger
                              ..hideCurrentSnackBar()
                              ..showSnackBar(
                                SnackBar(
                                  content: Text('Hid ${app.identity.name} from Home.'),
                                  action: SnackBarAction(
                                    label: 'Undo',
                                    onPressed: () => prefsNotifier.setEnabled(app.identity.id, true),
                                  ),
                                ),
                              );
                          } else if (value == 'sentinel') {
                            openSentinel(context);
                          } else if (value == 'backup') {
                            Navigator.of(context)
                                .push(MaterialPageRoute<void>(builder: (_) => const BackupPage()));
                          } else if (value.startsWith('custom:')) {
                            final idx = int.tryParse(value.substring('custom:'.length));
                            if (idx != null && idx >= 0 && idx < app.quickActions.length) {
                              app.quickActions[idx].onTap();
                            }
                          }
                        },
                        itemBuilder: (_) => [
                          for (var i = 0; i < app.quickActions.length; i++)
                            PopupMenuItem<String>(
                              value: 'custom:$i',
                              child: Row(
                                children: [
                                  Icon(app.quickActions[i].icon, size: 18),
                                  const SizedBox(width: 10),
                                  Flexible(
                                    child: Text(app.quickActions[i].label, overflow: TextOverflow.ellipsis),
                                  ),
                                ],
                              ),
                            ),
                          PopupMenuItem<String>(
                            value: 'open',
                            child: Row(
                              children: [
                                const Icon(Icons.open_in_new, size: 18),
                                const SizedBox(width: 10),
                                Flexible(
                                  child: Text('Open ${app.identity.name}', overflow: TextOverflow.ellipsis),
                                ),
                              ],
                            ),
                          ),
                          PopupMenuItem<String>(
                            value: 'pin',
                            child: Row(
                              children: [
                                Icon(widget.pinned ? Icons.push_pin_outlined : Icons.push_pin, size: 18),
                                const SizedBox(width: 10),
                                Flexible(
                                  child: Text(
                                    widget.pinned ? 'Unpin from top' : 'Pin to top',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const PopupMenuItem<String>(
                            value: 'hide',
                            child: Row(
                              children: [
                                Icon(Icons.visibility_off_outlined, size: 18),
                                SizedBox(width: 10),
                                Flexible(child: Text('Hide from Home', overflow: TextOverflow.ellipsis)),
                              ],
                            ),
                          ),
                          if (app.securityChecks.isNotEmpty)
                            const PopupMenuItem<String>(
                              value: 'sentinel',
                              child: Row(
                                children: [
                                  Icon(Icons.gpp_good_outlined, size: 18),
                                  SizedBox(width: 10),
                                  Flexible(child: Text('Sentinel checks', overflow: TextOverflow.ellipsis)),
                                ],
                              ),
                            ),
                          const PopupMenuItem<String>(
                            value: 'backup',
                            child: Row(
                              children: [
                                Icon(Icons.backup_outlined, size: 18),
                                SizedBox(width: 10),
                                Flexible(child: Text('Backup & restore', overflow: TextOverflow.ellipsis)),
                              ],
                            ),
                          ),
                        ],
                      ),
                      Hint(
                        'home.open',
                        child: AnimatedContainer(
                          duration: Motion.short,
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: _hover ? accent : scheme.surfaceContainerHighest,
                          ),
                          child: Icon(
                            Icons.arrow_forward,
                            size: 18,
                            color: _hover ? own.onPrimary : scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  // The figures in Brahma's type, with the app's colour as primary.
                  Theme(
                    data: base.copyWith(colorScheme: scheme.copyWith(primary: accent)),
                    child: Builder(builder: app.summary),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A linked app's card: the same frame as [_AppCard], without figures. It
/// opens the app's download page in the browser.
class _LinkedCard extends StatelessWidget {
  const _LinkedCard(this.app, {this.version});
  final LinkedApp app;
  final String? version;

  Future<void> _open(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    if (!await launchUrl(app.page, mode: LaunchMode.externalApplication)) {
      messenger.showSnackBar(SnackBar(content: Text('Could not open ${app.page}')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final type = Theme.of(context).textTheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent = app.color;
    final radius = BorderRadius.circular(24);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: const Alignment(0.4, 1),
          colors: [
            Color.alphaBlend(accent.withValues(alpha: dark ? 0.16 : 0.09), scheme.surfaceContainerLow),
            scheme.surfaceContainerLow,
          ],
        ),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: radius,
          onTap: () => _open(context),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [accent, Color.lerp(accent, Colors.black, 0.25)!],
                    ),
                  ),
                  child: Icon(app.icon, color: Colors.white),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              app.name,
                              style: type.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (version != null) ...[
                            const SizedBox(width: 8),
                            Flexible(
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(999),
                                  color: accent.withValues(alpha: 0.14),
                                ),
                                child: Text(
                                  version!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: type.labelSmall?.copyWith(
                                    color: accent,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      Text(
                        app.tagline,
                        style: type.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                Tooltip(
                  message: 'Opens in your browser',
                  child: Icon(Icons.open_in_new, size: 18, color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One-time welcome banner introducing the modular app picker on first launch.
class _WelcomeAppsCard extends StatelessWidget {
  const _WelcomeAppsCard({required this.onChoose, required this.onKeepAll});
  final VoidCallback onChoose;
  final VoidCallback onKeepAll;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final type = Theme.of(context).textTheme;
    return Card(
      color: scheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.apps_outlined, color: scheme.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Make Brahma yours',
                    style: type.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Pick which apps appear on Home, pin your favourites to the top, or drag to reorder. '
              'Hiding an app never deletes your encrypted data.',
              style: type.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            OverflowBar(
              alignment: MainAxisAlignment.end,
              spacing: 8,
              children: [
                TextButton(onPressed: onKeepAll, child: const Text('Keep all')),
                FilledButton.tonal(onPressed: onChoose, child: const Text('Choose apps')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Live status strip below the Home hero: Sentinel posture, active/pinned apps,
/// encrypted local backup status, and Quick Search (`Ctrl+K`).
class HomeGlanceStrip extends ConsumerWidget {
  const HomeGlanceStrip({
    super.key,
    required this.activeAppCount,
    required this.pinnedAppCount,
    required this.onManageApps,
    required this.onSearch,
  });

  final int activeAppCount;
  final int pinnedAppCount;
  final VoidCallback onManageApps;
  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final sentinel = ref.watch(sentinelProvider);
    final backupStatus = ref.watch(backupStatusProvider).value;
    final backupCount = backupStatus?.count ?? (ref.watch(localBackupCountProvider).value ?? 0);
    final backupOverdue = backupStatus?.isOverdue ?? false;

    final sentinelColor = sentinel.status == Status.good ? scheme.primary : sentinel.status.color;
    final appWord = activeAppCount == 1 ? 'app' : 'apps';
    final appsLabel = pinnedAppCount > 0
        ? '$activeAppCount $appWord · $pinnedAppCount pinned'
        : '$activeAppCount $appWord active';
    final String backupLabel;
    if (backupOverdue) {
      final days = backupStatus?.daysSinceLatest;
      backupLabel = days == null ? 'No local backup yet' : 'Backup overdue (${days}d)';
    } else if (backupCount > 0) {
      backupLabel = '$backupCount local ${backupCount == 1 ? 'backup' : 'backups'}';
    } else {
      backupLabel = 'Back up data';
    }
    final backupColor = backupOverdue
        ? Status.warning.color
        : (backupCount > 0 ? scheme.tertiary : scheme.secondary);
    final backupIcon = backupOverdue
        ? Icons.warning_amber_rounded
        : (backupCount > 0 ? Icons.verified_user_outlined : Icons.backup_outlined);

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        _GlancePill(
          icon: sentinelIcon(sentinel.status),
          label: 'Sentinel: ${sentinelSummary(sentinel)}',
          color: sentinelColor,
          onTap: () => openSentinel(context),
        ),
        _GlancePill(icon: Icons.apps_outlined, label: appsLabel, color: scheme.primary, onTap: onManageApps),
        _GlancePill(
          icon: backupIcon,
          label: backupLabel,
          color: backupColor,
          onTap: () =>
              Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const BackupPage())),
        ),
        _GlancePill(
          icon: Icons.search,
          label: 'Quick search (Ctrl+K)',
          color: scheme.onSurfaceVariant,
          onTap: onSearch,
        ),
      ],
    );
  }
}

class _GlancePill extends StatelessWidget {
  const _GlancePill({required this.icon, required this.label, required this.color, required this.onTap});

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final type = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      child: Material(
        color: scheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(999),
          side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.55)),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 16, color: color),
                  const SizedBox(width: 7),
                  Flexible(
                    child: Text(
                      label,
                      overflow: TextOverflow.ellipsis,
                      style: type.labelMedium?.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
