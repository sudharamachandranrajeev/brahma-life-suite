import 'package:brahma_core/brahma_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/linked_releases.dart';
import '../app/storage.dart';
import 'backup_page.dart';
import 'manage_apps_page.dart';

/// Shows per-app encrypted database sizes and lets the user safely clean
/// temporary cache files and cached security feeds.
class StoragePage extends ConsumerStatefulWidget {
  const StoragePage({super.key});

  @override
  ConsumerState<StoragePage> createState() => _StoragePageState();
}

class _StoragePageState extends ConsumerState<StoragePage> {
  var _busy = false;

  Future<void> _cleanCache() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final dataDir = await appDataDirectory();
      final cacheDir = await appCacheDirectory();
      final result = await clearCacheDirectory(cacheDir, dataDir: dataDir);
      if (!mounted) return;
      ref.invalidate(storageSummaryProvider);
      final msg = result.filesDeleted == 0
          ? 'Temporary cache is already clean.'
          : 'Freed ${formatBytes(result.bytesFreed)} (${result.filesDeleted} temporary '
                '${result.filesDeleted == 1 ? 'file' : 'files'} removed).';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } on Object catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(describeError(e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _refreshFeeds() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await clearCachedFeeds(ref.read(coreSessionProvider).db);
      if (!mounted) return;
      ref.invalidate(threatsProvider);
      ref.invalidate(osvReportProvider);
      ref.invalidate(linkedReleaseDetailsProvider);
      ref.invalidate(linkedReleasesProvider);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Cleared cached feeds. Fresh data will load on next check.')),
      );
    } on Object catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(describeError(e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openManageApps() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ManageAppsPage()));
      if (!mounted) return;
      ref.invalidate(storageSummaryProvider);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cleanManagedTemp() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final dataDir = await appDataDirectory();
      final result = await clearManagedAppTempFiles(dataDir);
      if (!mounted) return;
      ref.invalidate(storageSummaryProvider);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.filesDeleted == 0
                ? 'Installer temporary files are already empty.'
                : 'Removed ${result.filesDeleted} installer temp '
                      '${result.filesDeleted == 1 ? 'file' : 'files'} '
                      '(${formatBytes(result.bytesFreed)} freed).',
          ),
        ),
      );
    } on Object catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(describeError(e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openBackupManager() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const BackupPage()));
      if (mounted) ref.invalidate(storageSummaryProvider);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final summaryAsync = ref.watch(storageSummaryProvider);
    final scheme = Theme.of(context).colorScheme;
    final type = Theme.of(context).textTheme;
    return PageScaffold(
      title: 'Storage cleaner',
      actions: [
        IconButton(
          tooltip: 'Refresh sizes',
          icon: const Icon(Icons.refresh),
          onPressed: _busy ? null : () => ref.invalidate(storageSummaryProvider),
        ),
      ],
      children: [
        summaryAsync.when(
          loading: () => const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (e, _) => Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text('Could not read storage usage: ${describeError(e)}'),
            ),
          ),
          data: (s) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Card(
                margin: const EdgeInsets.only(bottom: 16),
                color: scheme.surfaceContainerLow,
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Row(
                    children: [
                      Icon(Icons.cleaning_services_outlined, size: 36, color: scheme.primary),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(formatBytes(s.totalBytes), style: type.headlineSmall),
                            Text(
                              '${formatBytes(s.totalDatabaseBytes)} data · '
                              '${formatBytes(s.backupBytes)} backups · '
                              '${formatBytes(s.cacheBytes)} cache',
                              style: type.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SectionCard(
                title: 'Temporary cache & saved feeds',
                padding: const EdgeInsets.only(bottom: 8),
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.delete_sweep_outlined),
                      title: const Text('Temporary cache'),
                      subtitle: Text(
                        s.cacheFileCount == 0
                            ? 'Nothing to clean.'
                            : '${formatBytes(s.cacheBytes)} across ${s.cacheFileCount} '
                                  '${s.cacheFileCount == 1 ? 'file' : 'files'}. Safe to remove.',
                      ),
                      trailing: FilledButton.tonal(
                        onPressed: _busy || s.cacheFileCount == 0 ? null : _cleanCache,
                        child: const Text('Clean'),
                      ),
                    ),
                    ListTile(
                      leading: const Icon(Icons.sync_outlined),
                      title: const Text('Cached security & release feeds'),
                      subtitle: const Text(
                        'Clears cached CISA threats, OSV advisories, and app version tags.',
                      ),
                      trailing: OutlinedButton(
                        onPressed: _busy ? null : _refreshFeeds,
                        child: const Text('Clear'),
                      ),
                    ),
                  ],
                ),
              ),
              SectionCard(
                title: 'Local encrypted backups',
                padding: const EdgeInsets.only(bottom: 8),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final compact = constraints.maxWidth < 480;
                    final subtitle = Text(
                      s.backupFileCount == 0
                          ? 'No local encrypted backups saved yet.'
                          : '${formatBytes(s.backupBytes)} across ${s.backupFileCount} '
                                '${s.backupFileCount == 1 ? 'backup' : 'backups'}. '
                                'Set retention limits or prune older copies in Backup & restore.',
                    );
                    final button = OutlinedButton(
                      onPressed: _busy ? null : _openBackupManager,
                      child: const Text('Manage & prune'),
                    );
                    if (compact) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          ListTile(
                            leading: const Icon(Icons.backup_outlined),
                            title: const Text('Saved .brahma-backup archives'),
                            subtitle: subtitle,
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                            child: Align(alignment: AlignmentDirectional.centerEnd, child: button),
                          ),
                        ],
                      );
                    }
                    return ListTile(
                      leading: const Icon(Icons.backup_outlined),
                      title: const Text('Saved .brahma-backup archives'),
                      subtitle: subtitle,
                      trailing: button,
                    );
                  },
                ),
              ),
              SectionCard(
                title: 'Companion apps',
                padding: const EdgeInsets.only(bottom: 8),
                child: Column(
                  children: [
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final compact = constraints.maxWidth < 480;
                        final subtitle = Text(
                          s.managedAppsCount == 0
                              ? 'No companion apps installed inside Brahma yet.'
                              : '${formatBytes(s.managedAppsBytes)} across ${s.managedAppsCount} '
                                    'installed ${s.managedAppsCount == 1 ? 'app' : 'apps'}.',
                        );
                        final button = OutlinedButton(
                          onPressed: _busy ? null : _openManageApps,
                          child: const Text('Manage apps'),
                        );
                        if (compact) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              ListTile(
                                leading: const Icon(Icons.apps_outlined),
                                title: const Text('Installed companion apps'),
                                subtitle: subtitle,
                              ),
                              Padding(
                                padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                                child: Align(alignment: AlignmentDirectional.centerEnd, child: button),
                              ),
                            ],
                          );
                        }
                        return ListTile(
                          leading: const Icon(Icons.apps_outlined),
                          title: const Text('Installed companion apps'),
                          subtitle: subtitle,
                          trailing: button,
                        );
                      },
                    ),
                    if (s.managedTempFileCount > 0)
                      ListTile(
                        leading: const Icon(Icons.cleaning_services_outlined),
                        title: const Text('Installer temporary downloads'),
                        subtitle: Text(
                          '${formatBytes(s.managedTempBytes)} across ${s.managedTempFileCount} '
                          '${s.managedTempFileCount == 1 ? 'file' : 'files'}. Safe to remove.',
                        ),
                        trailing: FilledButton.tonal(
                          onPressed: _busy ? null : _cleanManagedTemp,
                          child: const Text('Clean'),
                        ),
                      ),
                  ],
                ),
              ),
              SectionCard(
                title: 'Encrypted app databases',
                padding: const EdgeInsets.only(bottom: 8),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                      child: Row(
                        children: [
                          Icon(Icons.lock_outline, size: 16, color: scheme.onSurfaceVariant),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Protected — never modified or deleted by the cleaner.',
                              style: type.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (s.databases.isEmpty)
                      const ListTile(title: Text('No databases found yet.'))
                    else
                      for (final db in s.databases)
                        ListTile(
                          dense: true,
                          title: Text(db.name),
                          trailing: Text(
                            formatBytes(db.bytes),
                            style: type.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Settings card opening [StoragePage].
class StorageCard extends ConsumerWidget {
  const StorageCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary = ref.watch(storageSummaryProvider).value;
    final subtitle = summary == null
        ? 'Check database sizes and clean temporary cache'
        : summary.backupFileCount > 0
        ? '${formatBytes(summary.totalDatabaseBytes)} data · '
              '${formatBytes(summary.backupBytes)} backups · '
              '${formatBytes(summary.cacheBytes)} cache'
        : '${formatBytes(summary.totalDatabaseBytes)} data · ${formatBytes(summary.cacheBytes)} cache';
    return SectionCard(
      title: 'Storage',
      padding: EdgeInsets.zero,
      child: ListTile(
        leading: const Icon(Icons.storage_outlined),
        title: const Text('Storage cleaner'),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const StoragePage())),
      ),
    );
  }
}
