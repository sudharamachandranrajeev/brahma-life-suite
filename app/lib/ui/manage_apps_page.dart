import 'package:brahma_core/brahma_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/app_prefs.dart';
import '../app/apps.dart';
import '../app/linked_releases.dart';
import '../app/managed_apps.dart';
import '../app/providers.dart';
import '../app/suite_events.dart';
import 'mantri_card.dart';

/// Asks the user for explicit confirmation when a companion app release has not
/// published a `SHA256SUMS` file.
Future<bool> confirmUnverifiedReleaseDialog(
  BuildContext context, {
  required String appName,
  required String tag,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Install $appName $tag without checksum?'),
      content: SizedBox(
        width: 420,
        child: Text(
          '$appName $tag does not publish a SHA256SUMS file, so Brahma cannot verify its '
          'download checksum. It will still download over HTTPS directly from GitHub.',
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Install anyway')),
      ],
    ),
  );
  return ok == true;
}

/// Lets the user install, update, launch, uninstall, pin, reorder, and show/hide
/// all Brahma modules and companion apps inside the suite.
class ManageAppsPage extends ConsumerStatefulWidget {
  const ManageAppsPage({super.key});

  @override
  ConsumerState<ManageAppsPage> createState() => _ManageAppsPageState();
}

class _ManageAppsPageState extends ConsumerState<ManageAppsPage> {
  var _checkingUpdates = false;
  var _updatingAll = false;

  Future<void> _checkForUpdates() async {
    if (_checkingUpdates) return;
    setState(() => _checkingUpdates = true);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final db = ref.read(coreSessionProvider).db;
      await clearLinkedReleasesCache(db);
      if (!mounted) return;
      ref.invalidate(linkedReleaseDetailsProvider);
      ref.invalidate(linkedReleasesProvider);
      final details = await ref.read(linkedReleaseDetailsProvider.future);
      if (!mounted) return;
      final installed = ref.read(managedAppsProvider).installed;
      final updates = [
        for (final app in linkedApps)
          if (installed[app.id] case final inst?)
            if (details[app.repo] case final rel?
                when rel.canInstall && isNewerReleaseVersion(rel.version, inst.version))
              app,
      ];
      if (messenger != null && messenger.mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              updates.isEmpty
                  ? 'Checked latest releases — all installed companion apps are up to date.'
                  : '${updates.length} companion ${updates.length == 1 ? 'app update' : 'app updates'} available.',
            ),
          ),
        );
      }
    } on Object {
      if (messenger != null && messenger.mounted) {
        messenger.showSnackBar(const SnackBar(content: Text('Could not check for app updates right now.')));
      }
    } finally {
      if (mounted) setState(() => _checkingUpdates = false);
    }
  }

  Future<void> _updateAll(List<({LinkedApp app, LinkedReleaseInfo release})> outdated) async {
    if (_updatingAll || outdated.isEmpty) return;
    setState(() => _updatingAll = true);
    try {
      for (final item in outdated) {
        if (!mounted) return;
        await _installCompanion(context, ref, item.app, item.release);
      }
    } finally {
      if (mounted) setState(() => _updatingAll = false);
    }
  }

  Future<void> _installCompanion(
    BuildContext context,
    WidgetRef ref,
    LinkedApp app,
    LinkedReleaseInfo release,
  ) async {
    var allowUnverified = false;
    if (app.updateKeys.isEmpty && release.checksumsUrl == null) {
      final ok = await confirmUnverifiedReleaseDialog(context, appName: app.name, tag: release.tag);
      if (!ok || !context.mounted) return;
      allowUnverified = true;
    }
    await ref
        .read(managedAppsProvider.notifier)
        .installOrUpdate(app, release, allowUnverified: allowUnverified);
  }

  Future<void> _confirmUninstallSuite(BuildContext context, WidgetRef ref, SuiteApp app) async {
    final result = await showDialog<({bool confirmed, bool deleteData})>(
      context: context,
      builder: (_) => _UninstallDialog(
        appName: app.identity.name,
        description:
            'Removing ${app.identity.name} hides it from Home and pauses its background checks on this device.',
        deleteDataLabel: 'Also delete local ${app.identity.name} database on next restart (cannot be undone)',
      ),
    );
    if (result == null || !result.confirmed || !context.mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await ref.read(managedAppsProvider.notifier).uninstallSuiteModule(app, deleteData: result.deleteData);
      if (messenger != null && messenger.mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              result.deleteData
                  ? 'Removed ${app.identity.name} from Home. Restart Brahma to finish deleting its local database.'
                  : 'Removed ${app.identity.name} from Home (saved data kept safely).',
            ),
          ),
        );
      }
    } on Object catch (e) {
      if (messenger != null && messenger.mounted) {
        final msg = e is ManagedAppException ? e.message : 'Could not remove ${app.identity.name}.';
        messenger.showSnackBar(SnackBar(content: Text(msg)));
      }
    }
  }

  Future<void> _confirmUninstallCompanion(BuildContext context, WidgetRef ref, LinkedApp app) async {
    final result = await showDialog<({bool confirmed, bool deleteData})>(
      context: context,
      builder: (_) => _UninstallDialog(
        appName: app.name,
        description:
            'Uninstalls ${app.name} from Brahma\'s managed apps folder. You can install it again anytime.',
        deleteDataLabel: 'Also delete local app data saved by ${app.name}',
      ),
    );
    if (result == null || !result.confirmed || !context.mounted) return;
    await ref.read(managedAppsProvider.notifier).uninstallCompanion(app, deleteData: result.deleteData);
  }

  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(appPrefsProvider).value ?? const AppPrefs();
    final notifier = ref.read(appPrefsProvider.notifier);
    final reporter = ref.read(suiteReporterProvider);
    final allSuite = prefs.orderedSuiteApps(ref.watch(suiteProvider).apps);
    final linkedDetails =
        ref.watch(linkedReleaseDetailsProvider).value ?? const <String, LinkedReleaseInfo>{};
    final managed = ref.watch(managedAppsProvider);
    final outdated = [
      for (final app in linkedApps)
        if (managed.installed[app.id] case final inst?)
          if (linkedDetails[app.repo] case final rel?
              when rel.canInstall && isNewerReleaseVersion(rel.version, inst.version))
            (app: app, release: rel),
    ];
    final scheme = Theme.of(context).colorScheme;
    final type = Theme.of(context).textTheme;
    return PageScaffold(
      title: 'Manage apps',
      actions: [
        IconButton(
          tooltip: 'Check for updates',
          icon: _checkingUpdates
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.refresh),
          onPressed: _checkingUpdates ? null : _checkForUpdates,
        ),
        if (prefs.isCustomized) TextButton(onPressed: notifier.resetDefaults, child: const Text('Reset')),
      ],
      children: [
        Card(
          margin: const EdgeInsets.only(bottom: 16),
          color: scheme.surfaceContainerLow,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.lock_outline, color: scheme.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Install, update, pin, or uninstall Brahma apps right here. Companion apps '
                    'install cleanly inside Brahma\'s own apps folder, and uninstalling always asks '
                    'before deleting any saved data.',
                    style: type.bodyMedium,
                  ),
                ),
              ],
            ),
          ),
        ),
        SectionCard(
          title: 'Apps inside Brahma',
          padding: const EdgeInsets.only(bottom: 8),
          child: ReorderableListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            itemCount: allSuite.length,
            onReorderItem: (oldIndex, newIndex) => notifier.reorder(allSuite, oldIndex, newIndex),
            itemBuilder: (context, index) {
              final app = allSuite[index];
              final id = app.identity.id;
              final enabled = !prefs.isHidden(id);
              final pinned = prefs.isPinned(id);
              final version = suiteAppVersions[id];
              final own = app.theme(ref, Theme.of(context).brightness).colorScheme;
              return ListTile(
                key: ValueKey('suite:$id'),
                leading: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    color: own.primary.withValues(alpha: enabled ? 1 : 0.35),
                  ),
                  child: Icon(app.icon, size: 20, color: own.onPrimary),
                ),
                title: Row(
                  children: [
                    Flexible(child: Text(app.identity.name, overflow: TextOverflow.ellipsis)),
                    if (version != null) ...[
                      const SizedBox(width: 8),
                      Flexible(
                        child: _VersionPill(label: 'v$version', color: own.primary),
                      ),
                    ],
                  ],
                ),
                subtitle: Text(app.tagline, maxLines: 1, overflow: TextOverflow.ellipsis),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: pinned ? 'Unpin from top' : 'Pin to top',
                      icon: Icon(
                        pinned ? Icons.push_pin : Icons.push_pin_outlined,
                        color: pinned ? scheme.primary : scheme.onSurfaceVariant,
                        size: 20,
                      ),
                      onPressed: () {
                        notifier.togglePinned(id);
                        reporter.pinnedApp(app.identity.name, pinned: !pinned).ignore();
                      },
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Uninstall ${app.identity.name}',
                      icon: Icon(Icons.delete_outline, color: scheme.onSurfaceVariant, size: 20),
                      onPressed: () => _confirmUninstallSuite(context, ref, app),
                    ),
                    Switch(
                      value: enabled,
                      onChanged: (v) async {
                        await notifier.setEnabled(id, v);
                        reporter.showedApp(app.identity.name, shown: v).ignore();
                        if (v) {
                          try {
                            await cancelPendingModulePurge(moduleId: id, dataDir: await appDataDirectory());
                          } on Object {
                            // Best-effort cancellation of any pending DB purge.
                          }
                        }
                      },
                    ),
                    ReorderableDragStartListener(
                      index: index,
                      child: Padding(
                        padding: const EdgeInsets.only(left: 2),
                        child: Icon(Icons.drag_handle, color: scheme.onSurfaceVariant),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        if (linkedApps.isNotEmpty)
          SectionCard(
            title: 'More Brahma apps',
            padding: const EdgeInsets.only(bottom: 8),
            child: Column(
              children: [
                if (outdated.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                    child: Row(
                      children: [
                        Icon(Icons.system_update_alt, size: 18, color: Status.warning.color),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${outdated.length} ${outdated.length == 1 ? 'update' : 'updates'} available',
                            style: type.labelLarge?.copyWith(color: Status.warning.color),
                          ),
                        ),
                        FilledButton.tonal(
                          onPressed: _updatingAll || managed.jobs.isNotEmpty
                              ? null
                              : () => _updateAll(outdated),
                          child: Text('Update all (${outdated.length})'),
                        ),
                      ],
                    ),
                  ),
                for (final app in linkedApps)
                  _CompanionAppTile(
                    app: app,
                    release: linkedDetails[app.repo],
                    installed: managed.installed[app.id],
                    job: managed.jobs[app.id],
                    error: managed.errors[app.id],
                    shownOnHome: !prefs.isHidden(AppPrefs.linkedAppKey(app)),
                    onToggleHome: (v) {
                      notifier.setEnabled(AppPrefs.linkedAppKey(app), v);
                      reporter.showedApp(app.name, shown: v).ignore();
                    },
                    onInstallOrUpdate: (release) => _installCompanion(context, ref, app, release),
                    onLaunch: () async {
                      final messenger = ScaffoldMessenger.maybeOf(context);
                      try {
                        await ref.read(managedAppsProvider.notifier).launch(app);
                      } on Object catch (e) {
                        if (messenger != null && messenger.mounted) {
                          final msg = e is ManagedAppException ? e.message : 'Could not open ${app.name}.';
                          messenger.showSnackBar(SnackBar(content: Text(msg)));
                        }
                      }
                    },
                    onUninstall: () => _confirmUninstallCompanion(context, ref, app),
                  ),
              ],
            ),
          ),
        const MantriCard(),
      ],
    );
  }
}

class _VersionPill extends StatelessWidget {
  const _VersionPill({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
    decoration: BoxDecoration(borderRadius: BorderRadius.circular(999), color: color.withValues(alpha: 0.14)),
    child: Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: Theme.of(context).textTheme.labelSmall?.copyWith(color: color, fontWeight: FontWeight.w600),
    ),
  );
}

class _CompanionAppTile extends StatelessWidget {
  const _CompanionAppTile({
    required this.app,
    required this.release,
    required this.installed,
    required this.job,
    required this.error,
    required this.shownOnHome,
    required this.onToggleHome,
    required this.onInstallOrUpdate,
    required this.onLaunch,
    required this.onUninstall,
  });

  final LinkedApp app;
  final LinkedReleaseInfo? release;
  final InstalledAppRecord? installed;
  final ManagedAppJob? job;
  final String? error;
  final bool shownOnHome;
  final ValueChanged<bool> onToggleHome;
  final void Function(LinkedReleaseInfo release) onInstallOrUpdate;
  final VoidCallback onLaunch;
  final VoidCallback onUninstall;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final type = Theme.of(context).textTheme;
    final hasUpdate =
        installed != null && release != null && isNewerReleaseVersion(release!.version, installed!.version);
    final canInstall = release != null && release!.canInstall;
    final versionLabel = hasUpdate
        ? 'v${installed!.version} → ${release!.tag}'
        : (release?.tag ?? (installed != null ? 'v${installed!.version}' : null));

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  color: app.color.withValues(alpha: shownOnHome ? 1 : 0.35),
                ),
                child: Icon(app.icon, size: 20, color: Colors.white),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            app.name,
                            overflow: TextOverflow.ellipsis,
                            style: type.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                          ),
                        ),
                        if (versionLabel != null) ...[
                          const SizedBox(width: 8),
                          Flexible(
                            child: _VersionPill(
                              label: versionLabel,
                              color: hasUpdate ? Status.warning.color : app.color,
                            ),
                          ),
                        ],
                        if (installed?.signatureVerified == true) ...[
                          const SizedBox(width: 6),
                          Tooltip(
                            message: 'Ed25519 signature verified',
                            child: Icon(Icons.verified_outlined, size: 16, color: Status.good.color),
                          ),
                        ],
                      ],
                    ),
                    Text(
                      app.tagline,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: type.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              Tooltip(
                message: shownOnHome ? 'Shown on Home' : 'Hidden from Home',
                child: Switch(value: shownOnHome, onChanged: onToggleHome),
              ),
            ],
          ),
          if (job != null) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(value: job!.progress, minHeight: 5),
            ),
            const SizedBox(height: 4),
            Text(
              job!.progress != null ? '${job!.message} (${(job!.progress! * 100).round()}%)' : job!.message,
              style: type.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ] else ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (hasUpdate && canInstall)
                  FilledButton.icon(
                    onPressed: () => onInstallOrUpdate(release!),
                    icon: const Icon(Icons.system_update_alt, size: 16),
                    label: const Text('Update'),
                  ),
                if (installed != null)
                  FilledButton.tonalIcon(
                    onPressed: onLaunch,
                    icon: const Icon(Icons.open_in_new, size: 16),
                    label: const Text('Open'),
                  ),
                if (installed == null && canInstall)
                  FilledButton.tonalIcon(
                    onPressed: () => onInstallOrUpdate(release!),
                    icon: const Icon(Icons.download_outlined, size: 16),
                    label: const Text('Get'),
                  ),
                if (installed != null)
                  OutlinedButton.icon(
                    onPressed: onUninstall,
                    icon: const Icon(Icons.delete_outline, size: 16),
                    label: const Text('Uninstall'),
                  ),
                if (installed == null && !canInstall)
                  Text(
                    'No release for this device yet',
                    style: type.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                  ),
              ],
            ),
          ],
          if (error != null && job == null) ...[
            const SizedBox(height: 6),
            Text(error!, style: type.bodySmall?.copyWith(color: scheme.error)),
          ],
        ],
      ),
    );
  }
}

class _UninstallDialog extends StatefulWidget {
  const _UninstallDialog({required this.appName, required this.description, required this.deleteDataLabel});

  final String appName;
  final String description;
  final String deleteDataLabel;

  @override
  State<_UninstallDialog> createState() => _UninstallDialogState();
}

class _UninstallDialogState extends State<_UninstallDialog> {
  var _deleteData = false;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('Uninstall ${widget.appName}?'),
    content: SizedBox(
      width: 420,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.description),
          const SizedBox(height: 12),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: _deleteData,
            onChanged: (v) => setState(() => _deleteData = v ?? false),
            title: Text(widget.deleteDataLabel, style: Theme.of(context).textTheme.bodyMedium),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop((confirmed: false, deleteData: false)),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () => Navigator.of(context).pop((confirmed: true, deleteData: _deleteData)),
        child: const Text('Uninstall'),
      ),
    ],
  );
}

/// Settings card that opens [ManageAppsPage] and shows how many apps are on.
class ManageAppsCard extends ConsumerWidget {
  const ManageAppsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(appPrefsProvider).value ?? const AppPrefs();
    final total = ref.watch(suiteProvider).apps.length + linkedApps.length;
    final shown =
        prefs.visibleSuiteApps(ref.watch(suiteProvider).apps).length +
        prefs.visibleLinkedApps(linkedApps).length;
    return SectionCard(
      title: 'Apps',
      padding: EdgeInsets.zero,
      child: ListTile(
        leading: const Icon(Icons.apps_outlined),
        title: const Text('Choose & manage apps'),
        subtitle: Text('$shown of $total apps shown on Home — install, update, or uninstall'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () =>
            Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ManageAppsPage())),
      ),
    );
  }
}
