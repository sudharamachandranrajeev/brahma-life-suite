import 'package:brahma_core/brahma_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/app.dart';
import '../app/app_prefs.dart';
import '../app/apps.dart';
import '../app/backup.dart';
import '../app/backup_reminder.dart';
import '../app/linked_releases.dart';
import '../app/managed_apps.dart';
import '../app/providers.dart';
import '../app/suite_events.dart';
import '../app/suite_nav.dart';
import 'backup_page.dart';
import 'command_palette.dart';
import 'help_page.dart';
import 'learned_page.dart';
import 'manage_apps_page.dart';
import 'settings_page.dart';
import 'shortcuts_dialog.dart';
import 'sight_page.dart';
import 'smart_cards.dart';
import 'whats_new_page.dart';
import 'workflows_page.dart';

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

  bool get _isUnlocked => ref.read(appLockProvider).value?.locked == false;

  bool get _isEditingText {
    final ctx = FocusManager.instance.primaryFocus?.context;
    final editable = ctx?.findAncestorWidgetOfExactType<EditableText>();
    return editable != null && !editable.readOnly;
  }

  void _openSearch() {
    if (!_isTopRoute || !_isUnlocked) return;
    showCommandPalette(context, onOpenApp: _open);
  }

  void _openShortcuts(List<SuiteApp> pinnedApps) {
    if (!_isTopRoute || !_isUnlocked) return;
    showShortcutsDialog(context, pinnedApps: pinnedApps);
  }

  void _openPinned(List<SuiteApp> pinnedApps, int index) {
    if (!_isTopRoute || !_isUnlocked) return;
    if (index >= 0 && index < pinnedApps.length) {
      _open(pinnedApps[index]);
    }
  }

  KeyEventResult _handleKeyEvent(KeyEvent event, List<SuiteApp> pinnedShortcuts) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (!_isTopRoute || !_isUnlocked) return KeyEventResult.ignored;

    final hw = HardwareKeyboard.instance;
    final primaryMod = hw.isControlPressed || hw.isMetaPressed;
    final alt = hw.isAltPressed;

    if (primaryMod && !alt) {
      if (event.logicalKey == LogicalKeyboardKey.keyK) {
        _openSearch();
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.slash) {
        _openShortcuts(pinnedShortcuts);
        return KeyEventResult.handled;
      }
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
      final idx = digitKeys.indexOf(event.logicalKey);
      if (idx >= 0) {
        _openPinned(pinnedShortcuts, idx);
        return KeyEventResult.handled;
      }
    }

    if (!primaryMod && !alt && event.character == '?' && !_isEditingText) {
      _openShortcuts(pinnedShortcuts);
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  void _openManage() =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ManageAppsPage()));

  /// Opens [app] because the user asked for it.
  void _open(SuiteApp app) {
    openSuiteApp(Navigator.of(context), app);
    ref.read(suiteReporterProvider).openedApp(app.identity.name).ignore();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<AppPrefs>>(appPrefsProvider, (_, next) {
      if (next.hasValue) _startEnabled(next.value!);
    });
    ref.listen<AsyncValue<AppLockState>>(appLockProvider, (prev, next) {
      if ((prev?.value?.locked ?? true) && next.value?.locked == false && mounted && _isTopRoute) {
        _focusNode.requestFocus();
      }
    });
    final prefsAsync = ref.watch(appPrefsProvider);
    final prefs = prefsAsync.value ?? const AppPrefs();
    final showWelcome = prefsAsync.hasValue && !prefs.welcomed && !prefs.isCustomized;
    final linkedDetails =
        ref.watch(linkedReleaseDetailsProvider).value ?? const <String, LinkedReleaseInfo>{};
    final allSuite = ref.watch(suiteProvider).apps;
    final apps = prefs.visibleSuiteApps(allSuite);
    final linked = prefs.visibleLinkedApps(linkedApps);
    final type = Theme.of(context).textTheme;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final width = MediaQuery.sizeOf(context).width;
    final columns = width >= 1100 ? 3 : (width >= 700 ? 2 : 1);
    final gap = width >= 700 ? 16.0 : 12.0;
    final pinnedShortcuts = pinnedAppsForShortcuts(apps, prefs);
    return Focus(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: (_, event) => _handleKeyEvent(event, pinnedShortcuts),
      child: Scaffold(
        body: SafeArea(
          child: _UnderWatchingBar(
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
                  const WaitingApprovals(),
                  const SuiteNotesCard(),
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
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text('Your apps', style: type.titleSmall?.copyWith(color: muted)),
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
                              child: Text('All built-in apps are hidden. Turn on the ones you want to use.'),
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
                      [for (final app in linked) _LinkedCard(app, release: linkedDetails[app.repo])],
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
    );
  }
}

/// Keeps the watching mark above the page, wherever it is scrolled to.
class _UnderWatchingBar extends StatelessWidget {
  const _UnderWatchingBar({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      const WatchingBar(),
      Expanded(child: Center(child: child)),
    ],
  );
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
              Flexible(
                child: Text(
                  'Sentinel · ${sentinelSummary(r)}',
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(color: color),
                ),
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
                                if (suiteAppVersions[app.identity.id] case final ver?) ...[
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(999),
                                        color: accent.withValues(alpha: 0.14),
                                      ),
                                      child: Text(
                                        'v$ver',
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
                            ref
                                .read(suiteReporterProvider)
                                .pinnedApp(app.identity.name, pinned: !widget.pinned)
                                .ignore();
                          } else if (value == 'hide') {
                            // Capture notifier before setEnabled unmounts this card so Undo is safe.
                            final prefsNotifier = ref.read(appPrefsProvider.notifier);
                            final reporter = ref.read(suiteReporterProvider);
                            final messenger = ScaffoldMessenger.of(context);
                            prefsNotifier.setEnabled(app.identity.id, false);
                            reporter.showedApp(app.identity.name, shown: false).ignore();
                            messenger
                              ..hideCurrentSnackBar()
                              ..showSnackBar(
                                SnackBar(
                                  content: Text('Hid ${app.identity.name} from Home.'),
                                  action: SnackBarAction(
                                    label: 'Undo',
                                    onPressed: () {
                                      prefsNotifier.setEnabled(app.identity.id, true);
                                      reporter.showedApp(app.identity.name, shown: true).ignore();
                                    },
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

/// A companion Brahma app card managed directly inside the suite: shows latest
/// version, Get/Install when not installed, Update when a newer release exists,
/// and Open when installed and up to date.
class _LinkedCard extends ConsumerWidget {
  const _LinkedCard(this.app, {this.release});
  final LinkedApp app;
  final LinkedReleaseInfo? release;

  Future<void> _launch(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await ref.read(managedAppsProvider.notifier).launch(app);
    } on Object catch (e) {
      if (messenger != null && messenger.mounted) {
        final msg = e is ManagedAppException ? e.message : 'Could not open ${app.name}.';
        messenger.showSnackBar(SnackBar(content: Text(msg)));
      }
    }
  }

  Future<void> _installOrUpdate(BuildContext context, WidgetRef ref, LinkedReleaseInfo rel) async {
    var allowUnverified = false;
    if (app.updateKeys.isEmpty && rel.checksumsUrl == null) {
      final ok = await confirmUnverifiedReleaseDialog(context, appName: app.name, tag: rel.tag);
      if (!ok || !context.mounted) return;
      allowUnverified = true;
    }
    await ref.read(managedAppsProvider.notifier).installOrUpdate(app, rel, allowUnverified: allowUnverified);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final type = Theme.of(context).textTheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent = app.color;
    final radius = BorderRadius.circular(24);
    final managed = ref.watch(managedAppsProvider);
    final installed = managed.installed[app.id];
    final job = managed.jobs[app.id];
    final error = managed.errors[app.id];
    final hasUpdate =
        installed != null && release != null && isNewerReleaseVersion(release!.version, installed.version);
    final canInstall = release != null && release!.canInstall;
    final versionLabel = hasUpdate
        ? 'v${installed.version} → ${release!.tag}'
        : (release?.tag ?? (installed != null ? 'v${installed.version}' : null));

    VoidCallback? primaryTap;
    if (job == null) {
      if (hasUpdate && canInstall) {
        primaryTap = () => _installOrUpdate(context, ref, release!);
      } else if (installed != null) {
        primaryTap = () => _launch(context, ref);
      } else if (canInstall) {
        primaryTap = () => _installOrUpdate(context, ref, release!);
      }
    }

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
        border: Border.all(
          color: hasUpdate ? accent.withValues(alpha: 0.65) : scheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: radius,
          onTap: primaryTap,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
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
                              if (versionLabel != null) ...[
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(999),
                                      color: (hasUpdate ? Status.warning.color : accent).withValues(
                                        alpha: 0.16,
                                      ),
                                    ),
                                    child: Text(
                                      versionLabel,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: type.labelSmall?.copyWith(
                                        color: hasUpdate ? Status.warning.color : accent,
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
                    const SizedBox(width: 8),
                    if (job != null)
                      const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    else if (hasUpdate && canInstall)
                      FilledButton.tonal(onPressed: primaryTap, child: const Text('Update'))
                    else if (installed != null)
                      FilledButton.tonal(onPressed: primaryTap, child: const Text('Open'))
                    else if (canInstall)
                      OutlinedButton(onPressed: primaryTap, child: const Text('Get'))
                    else
                      // Two lines when the text is large, so the name keeps some room.
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 120),
                        child: Text(
                          'Coming soon',
                          style: type.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ),
                  ],
                ),
                if (job != null) ...[
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(value: job.progress, minHeight: 5),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    job.progress != null ? '${job.message} (${(job.progress! * 100).round()}%)' : job.message,
                    style: type.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                if (error != null && job == null) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Icon(Icons.error_outline, size: 16, color: scheme.error),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          error,
                          style: type.bodySmall?.copyWith(color: scheme.error),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (canInstall)
                        TextButton(
                          onPressed: () => _installOrUpdate(context, ref, release!),
                          child: const Text('Retry'),
                        ),
                    ],
                  ),
                ],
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
        _GlancePill(
          icon: Icons.visibility_outlined,
          label: 'Sight',
          color: scheme.primary,
          onTap: () => openPage(context, const SightPage()),
        ),
        _GlancePill(
          icon: Icons.account_tree_outlined,
          label: 'Workflows',
          color: scheme.primary,
          onTap: () => openPage(context, const WorkflowsPage()),
        ),
        _GlancePill(
          icon: Icons.lightbulb_outline,
          label: 'What Brahma has learned',
          color: scheme.primary,
          onTap: () => openPage(context, const LearnedPage()),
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
