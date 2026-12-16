import 'dart:io';
import 'dart:typed_data';

import 'package:brahma_core/brahma_core.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/backup.dart';
import '../app/backup_reminder.dart';
import '../app/providers.dart';
import '../app/storage.dart';

/// Settings card linking to [BackupPage].
class BackupCard extends StatelessWidget {
  const BackupCard({super.key});

  @override
  Widget build(BuildContext context) => SectionCard(
    title: 'Backup & restore',
    child: ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.backup_outlined),
      title: const Text('Encrypted local backups'),
      subtitle: const Text('Create, verify, or restore a passphrase-encrypted backup of all Brahma apps.'),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const BackupPage())),
    ),
  );
}

/// Wizard for creating, verifying, and restoring passphrase-encrypted `.brahma-backup` archives.
class BackupPage extends ConsumerStatefulWidget {
  const BackupPage({super.key, this.dataDirOverride});

  /// Optional override for widget tests.
  final Directory? dataDirOverride;

  @override
  ConsumerState<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends ConsumerState<BackupPage> {
  final _passCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  var _obscure = true;
  var _includeDatabaseKey = true;
  var _busy = false;
  String? _statusMessage;
  List<File> _backups = const [];
  var _loadingList = true;

  @override
  void initState() {
    super.initState();
    _refreshList();
  }

  @override
  void dispose() {
    _passCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<Directory> _dataDir() async => widget.dataDirOverride ?? appDataDirectory();

  Future<void> _refreshList() async {
    try {
      final dir = await _dataDir();
      final files = await listLocalBackups(dir);
      if (mounted) {
        setState(() {
          _backups = files;
          _loadingList = false;
        });
      }
    } on Object {
      if (mounted) setState(() => _loadingList = false);
    }
  }

  Future<void> _createBackup() async {
    if (_busy) return;
    final pass = _passCtrl.text;
    final confirm = _confirmCtrl.text;
    if (pass.length < minPasswordLength) {
      _showSnack('Use a passphrase of at least $minPasswordLength characters.');
      return;
    }
    if (pass != confirm) {
      _showSnack('Passphrases do not match.');
      return;
    }

    setState(() {
      _busy = true;
      _statusMessage = 'Checkpointing databases and encrypting with Argon2id + XChaCha20-Poly1305…';
    });
    final container = ProviderScope.containerOf(context, listen: false);
    try {
      final dir = await _dataDir();
      final dbKey = _includeDatabaseKey && widget.dataDirOverride == null
          ? await container.read(coreSessionProvider).keys.databaseKey(create: false)
          : null;
      final created = await createEncryptedBackup(
        dataDir: dir,
        passphrase: pass,
        databaseKey: dbKey,
        beforeSnapshot: widget.dataDirOverride == null
            ? () => container.read(suiteProvider).checkpointAll()
            : null,
      );
      ({int deletedCount, int bytesFreed}) pruned = (deletedCount: 0, bytesFreed: 0);
      try {
        final prefs = await container.read(backupReminderPrefsProvider.future);
        if (prefs.maxLocalBackups > 0) {
          pruned = await pruneOldBackups(
            dataDir: dir,
            keepCount: prefs.maxLocalBackups,
            keepFile: created.file,
          );
        }
      } on Object {
        // Best-effort pruning; never fail a completed backup.
      }
      container.invalidate(localBackupCountProvider);
      container.invalidate(backupStatusProvider);
      container.invalidate(storageSummaryProvider);
      if (!mounted) return;
      _passCtrl.clear();
      _confirmCtrl.clear();
      await _refreshList();
      if (!mounted) return;
      final name = pathBasename(created.file.path);
      final mode = created.manifest.includesDatabaseKey ? 'portable across devices' : 'same-device only';
      final pruneNote = pruned.deletedCount > 0
          ? ' Pruned ${pruned.deletedCount} older ${pruned.deletedCount == 1 ? 'backup' : 'backups'} (${formatBytes(pruned.bytesFreed)} freed).'
          : '';
      setState(() {
        _statusMessage =
            'Saved $name (${created.manifest.fileNames.length} files, ${formatBytes(created.manifest.totalBytes)}, $mode).$pruneNote';
      });
    } on Object catch (e) {
      if (mounted) {
        setState(() => _statusMessage = null);
        _showSnack('Backup failed: $e');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String?> _askPassphrase({
    required String title,
    required String actionLabel,
    String? note,
    String labelText = 'Backup passphrase',
  }) => showDialog<String>(
    context: context,
    builder: (_) =>
        _PassphraseDialog(title: title, actionLabel: actionLabel, note: note, labelText: labelText),
  );

  Future<void> _verifyAll() async {
    if (_busy || _backups.isEmpty) return;
    final pass = await _askPassphrase(
      title: 'Verify all local backups',
      actionLabel: 'Verify all',
      labelText: 'Backup passphrase (optional)',
      note:
          'Checks every saved .brahma-backup archive without changing any files. '
          'Leave blank for a fast structural check, or enter your backup passphrase to verify '
          'each archive\'s encryption tag.',
    );
    if (pass == null || !mounted || _busy) return;

    setState(() {
      _busy = true;
      _statusMessage = 'Checking local backups…';
    });
    try {
      final dir = await _dataDir();
      final report = await checkAllLocalBackups(
        dataDir: dir,
        passphrase: pass.isEmpty ? null : pass,
        onProgress: (done, total, fileName) {
          if (!mounted || fileName.isEmpty) return;
          setState(() => _statusMessage = 'Checking ${done + 1} of $total: $fileName…');
        },
      );
      if (!mounted) return;
      setState(() => _statusMessage = null);
      final total = report.checks.length;
      final title = total == 0
          ? 'No local backups found'
          : report.allHealthy
          ? 'All $total ${total == 1 ? 'backup looks' : 'backups look'} healthy'
          : '${report.healthyCount} of $total backups healthy — ${report.issueCount} '
                '${report.issueCount == 1 ? 'issue' : 'issues'} found';
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: SizedBox(
            width: 460,
            child: report.checks.isEmpty
                ? const Text('No .brahma-backup files were found in your backups folder.')
                : SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          report.verifiedWithPassphrase
                              ? 'Verified with Argon2id + XChaCha20-Poly1305 authentication tags.'
                              : 'Checked regular-file safety, size limits, and encrypted archive headers.',
                          style: Theme.of(ctx).textTheme.bodySmall,
                        ),
                        const SizedBox(height: 12),
                        for (final c in report.checks)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  c.ok ? Icons.check_circle_outline : Icons.warning_amber_rounded,
                                  size: 20,
                                  color: c.ok ? Status.good.color : Status.warning.color,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${c.fileName} (${formatBytes(c.sizeBytes)})',
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(ctx).textTheme.titleSmall,
                                      ),
                                      Text(
                                        c.detail,
                                        style: Theme.of(ctx).textTheme.bodySmall
                                            ?.copyWith(color: Theme.of(ctx).colorScheme.onSurfaceVariant),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
          ),
          actions: [FilledButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('OK'))],
        ),
      );
    } on Object {
      if (mounted) {
        setState(() => _statusMessage = null);
        _showSnack('Could not complete backup health check.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verify(File file) async {
    if (_busy) return;
    final pass = await _askPassphrase(
      title: 'Verify backup',
      actionLabel: 'Verify',
      note: 'Checks the passphrase and cryptographic integrity tag without changing any files.',
    );
    if (pass == null || pass.isEmpty || !mounted || _busy) return;

    setState(() {
      _busy = true;
      _statusMessage = 'Verifying ${pathBasename(file.path)}…';
    });
    try {
      final manifest = await verifyEncryptedBackup(backupFile: file, passphrase: pass);
      if (!mounted) return;
      setState(() => _statusMessage = null);
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Backup verified'),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Created (UTC): ${manifest.createdAtUtc}'),
                Text('Files: ${manifest.fileNames.length} (${formatBytes(manifest.totalBytes)})'),
                Text(
                  'Portability: ${manifest.includesDatabaseKey ? 'Cross-device (includes encrypted database key)' : 'Same-device only'}',
                ),
                const SizedBox(height: 10),
                for (final name in manifest.fileNames)
                  Text('• $name', style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
              ],
            ),
          ),
          actions: [FilledButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('OK'))],
        ),
      );
    } on Object catch (e) {
      if (mounted) {
        setState(() => _statusMessage = null);
        _showSnack('Verification failed: $e');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restore(File file) async {
    if (_busy) return;
    final pass = await _askPassphrase(
      title: 'Restore backup',
      actionLabel: 'Restore now',
      note:
          'Brahma will close its open databases cleanly, save a pre-restore snapshot of your '
          'current files, and write the restored databases. Close and reopen Brahma immediately '
          'after restore completes.',
    );
    if (pass == null || pass.isEmpty || !mounted || _busy) return;

    setState(() {
      _busy = true;
      _statusMessage = 'Restoring ${pathBasename(file.path)}…';
    });
    final container = ProviderScope.containerOf(context, listen: false);
    var closedDatabases = false;
    try {
      final dir = await _dataDir();
      final result = await restoreEncryptedBackup(
        backupFile: file,
        dataDir: dir,
        passphrase: pass,
        keyVault: widget.dataDirOverride == null ? container.read(coreSessionProvider).keys : null,
        beforeWrite: widget.dataDirOverride == null
            ? () async {
                closedDatabases = true;
                await container.read(suiteProvider).close();
              }
            : null,
      );
      await _refreshList();
      if (!mounted) return;
      final snap = result.snapshotDir == null ? null : pathBasename(result.snapshotDir!.path);
      final keyNote = result.databaseKeyRestored ? 'Database encryption key restored to your keychain. ' : '';
      final summary =
          'Restored ${result.restoredFiles} files. '
          '$keyNote'
          '${snap != null && snap.isNotEmpty ? 'Previous files saved in backups/$snap. ' : ''}'
          'Please close and reopen Brahma now.';
      setState(() => _statusMessage = summary);
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          title: const Text('Restore complete — restart Brahma'),
          content: Text(summary),
          actions: [FilledButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('OK'))],
        ),
      );
    } on Object catch (e) {
      if (mounted) {
        if (closedDatabases) {
          final warning =
              'Restore failed ($e). Your previous database files were rolled back, '
              'but open databases were already closed — please close and reopen Brahma now.';
          setState(() => _statusMessage = warning);
          await showDialog<void>(
            context: context,
            barrierDismissible: false,
            builder: (ctx) => AlertDialog(
              title: const Text('Restore failed — restart Brahma'),
              content: Text(warning),
              actions: [FilledButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('OK'))],
            ),
          );
        } else {
          setState(() => _statusMessage = null);
          _showSnack('Restore failed: $e');
        }
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _importFromFile() async {
    if (_busy) return;
    final container = ProviderScope.containerOf(context, listen: false);
    setState(() => _busy = true);
    try {
      final picked = await FilePicker.pickFile(
        dialogTitle: 'Select a .brahma-backup file',
        type: FileType.any,
      );
      if (picked == null) return;
      if (picked.path case final pickedPath?) {
        if (await FileSystemEntity.isLink(pickedPath)) {
          throw FileSystemException('Refusing to read symlinked backup file', pickedPath);
        }
        final stat = await File(pickedPath).stat();
        if (stat.type != FileSystemEntityType.file) {
          throw CryptoException('Not a regular backup file');
        }
        if (stat.size > maxBackupFileBytes) {
          throw CryptoException('Backup file exceeds the maximum supported size');
        }
      }
      final length = await picked.length();
      if (length != null && length > maxBackupFileBytes) {
        throw CryptoException('Backup file exceeds the maximum supported size');
      }
      final builder = BytesBuilder(copy: false);
      var totalBytes = 0;
      await for (final chunk in picked.readAsByteStream()) {
        totalBytes += chunk.length;
        if (totalBytes > maxBackupFileBytes) {
          throw CryptoException('Backup file exceeds the maximum supported size');
        }
        builder.add(chunk);
      }
      final bytes = builder.takeBytes();
      final dir = await _dataDir();
      final imported = await importBackupBytes(fileName: picked.name, bytes: bytes, dataDir: dir);
      container.invalidate(localBackupCountProvider);
      container.invalidate(backupStatusProvider);
      container.invalidate(storageSummaryProvider);
      if (!mounted) return;
      await _refreshList();
      if (!mounted) return;
      setState(() {
        _statusMessage = 'Imported ${pathBasename(imported.path)}. You can Verify or Restore it below.';
      });
    } on Object catch (e) {
      if (mounted) _showSnack('Import failed: $e');
    } finally {
      try {
        await FilePicker.clearTemporaryFiles();
      } on Object {
        // Best-effort cleanup of Android file_picker cache.
      }
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exportCopy(File file) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final name = pathBasename(file.path);
      final bytes = await readValidatedBackupBytes(file);
      final saved = await FilePicker.saveFile(
        dialogTitle: 'Save encrypted backup copy',
        fileName: name,
        bytes: bytes,
        mimeType: 'application/json',
      );
      if (saved != null && mounted) {
        _showSnack('Saved copy $name.');
      }
    } on Object catch (e) {
      if (mounted) _showSnack('Export failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setMaxLocalBackups(int maxCount) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await ref.read(backupReminderPrefsProvider.notifier).setMaxLocalBackups(maxCount);
    } on Object {
      if (mounted) _showSnack('Could not update backup retention setting.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pruneNow(int keepCount) async {
    if (_busy || keepCount <= 0) return;
    final dir = await _dataDir();
    final liveBackups = await listLocalBackups(dir);
    if (!mounted || _busy) return;
    final excess = liveBackups.length - keepCount;
    if (excess <= 0) {
      await _refreshList();
      if (mounted) setState(() => _statusMessage = 'No older backups needed pruning.');
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Prune older backups?'),
        content: Text(
          'This removes the $excess oldest local .brahma-backup ${excess == 1 ? 'file' : 'files'} '
          'and keeps your $keepCount newest backups. Your live databases and pre-restore snapshots '
          'are never touched.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Prune')),
        ],
      ),
    );
    if (confirmed != true || !mounted || _busy) return;
    final container = ProviderScope.containerOf(context, listen: false);
    setState(() {
      _busy = true;
      _statusMessage = 'Pruning older backups…';
    });
    try {
      final result = await pruneOldBackups(dataDir: dir, keepCount: keepCount);
      if (!mounted) return;
      setState(() {
        _statusMessage = result.deletedCount > 0
            ? 'Pruned ${result.deletedCount} older ${result.deletedCount == 1 ? 'backup' : 'backups'} (${formatBytes(result.bytesFreed)} freed).'
            : 'No older backups needed pruning.';
      });
    } on Object {
      if (mounted) {
        setState(() => _statusMessage = null);
        _showSnack('Could not prune older backups.');
      }
    } finally {
      container.invalidate(localBackupCountProvider);
      container.invalidate(backupStatusProvider);
      container.invalidate(storageSummaryProvider);
      if (mounted) {
        await _refreshList();
        if (mounted) setState(() => _busy = false);
      }
    }
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final type = Theme.of(context).textTheme;
    final reminder = ref.watch(backupReminderPrefsProvider).value ?? const BackupReminderPrefs();
    return PageScaffold(
      title: 'Backup & restore',
      children: [
        if (_statusMessage != null)
          Card(
            color: scheme.secondaryContainer,
            margin: const EdgeInsets.only(bottom: 16),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  if (_busy)
                    const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  else
                    Icon(Icons.check_circle_outline, color: scheme.onSecondaryContainer),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      _statusMessage!,
                      style: type.bodyMedium?.copyWith(color: scheme.onSecondaryContainer),
                    ),
                  ),
                ],
              ),
            ),
          ),
        SectionCard(
          title: 'Create encrypted backup',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Packs all local Brahma .sqlite databases and .keybackup files into one encrypted '
                '.brahma-backup file (Argon2id + XChaCha20-Poly1305). Turn on the database key '
                'option below to restore cleanly on a new computer or after a fresh install.',
                style: type.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Include database key (portable across devices)'),
                subtitle: const Text(
                  'Seals your local database encryption key inside the passphrase-protected archive.',
                ),
                value: _includeDatabaseKey,
                onChanged: _busy ? null : (v) => setState(() => _includeDatabaseKey = v),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _passCtrl,
                enabled: !_busy,
                obscureText: _obscure,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  labelText: 'Backup passphrase (at least $minPasswordLength characters)',
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    tooltip: _obscure ? 'Show passphrase' : 'Hide passphrase',
                    icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                    onPressed: () => setState(() => _obscure = !_obscure),
                  ),
                ),
              ),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: _passCtrl,
                builder: (context, value, _) {
                  if (value.text.isEmpty) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: _PassphraseStrengthMeter(assessment: assessBackupPassphrase(value.text)),
                  );
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _confirmCtrl,
                enabled: !_busy,
                obscureText: _obscure,
                autocorrect: false,
                enableSuggestions: false,
                decoration: const InputDecoration(
                  labelText: 'Confirm backup passphrase',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: _busy ? null : _createBackup,
                icon: const Icon(Icons.lock_outline),
                label: const Text('Create encrypted backup'),
              ),
            ],
          ),
        ),
        SectionCard(
          title: 'Backup reminder & retention',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Remind when local backup is overdue'),
                subtitle: Text(
                  'Shows a Sentinel check and Home badge if no backup has been created in '
                  '${reminder.intervalDays} ${reminder.intervalDays == 1 ? 'day' : 'days'}.',
                ),
                value: reminder.enabled,
                onChanged: _busy
                    ? null
                    : (v) => guarded(
                        context,
                        () => ref.read(backupReminderPrefsProvider.notifier).setEnabled(v),
                      ),
              ),
              if (reminder.enabled)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: SizedBox(
                    width: double.infinity,
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 12,
                      runSpacing: 8,
                      children: [
                        const Text('Remind every'),
                        SegmentedButton<int>(
                          segments: const [
                            ButtonSegment(value: 7, label: Text('7d')),
                            ButtonSegment(value: 14, label: Text('14d')),
                            ButtonSegment(value: 30, label: Text('30d')),
                          ],
                          selected: {
                            backupReminderIntervals.contains(reminder.intervalDays)
                                ? reminder.intervalDays
                                : 14,
                          },
                          onSelectionChanged: _busy
                              ? null
                              : (s) => guarded(
                                  context,
                                  () =>
                                      ref.read(backupReminderPrefsProvider.notifier).setIntervalDays(s.first),
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
              const Divider(height: 24),
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    const Text('Keep local backups'),
                    SegmentedButton<int>(
                      emptySelectionAllowed: !backupRetentionOptions.contains(reminder.maxLocalBackups),
                      segments: const [
                        ButtonSegment(value: 0, label: Text('Unlimited')),
                        ButtonSegment(value: 5, label: Text('Last 5')),
                        ButtonSegment(value: 10, label: Text('Last 10')),
                      ],
                      selected: backupRetentionOptions.contains(reminder.maxLocalBackups)
                          ? {reminder.maxLocalBackups}
                          : const {},
                      onSelectionChanged: _busy
                          ? null
                          : (s) {
                              if (s.isNotEmpty) _setMaxLocalBackups(s.first);
                            },
                    ),
                  ],
                ),
              ),
              if (reminder.maxLocalBackups > 0 && !backupRetentionOptions.contains(reminder.maxLocalBackups))
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    'Custom retention: keeping last ${reminder.maxLocalBackups} '
                    '${reminder.maxLocalBackups == 1 ? 'backup' : 'backups'}.',
                    style: type.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ),
              if (reminder.maxLocalBackups > 0 && _backups.length > reminder.maxLocalBackups) ...[
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _pruneNow(reminder.maxLocalBackups),
                  icon: const Icon(Icons.auto_delete_outlined, size: 18),
                  label: Text(
                    'Prune ${_backups.length - reminder.maxLocalBackups} older '
                    '${_backups.length - reminder.maxLocalBackups == 1 ? 'backup' : 'backups'} now',
                  ),
                ),
              ],
            ],
          ),
        ),
        SectionCard(
          title: 'Saved local backups',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _importFromFile,
                    icon: const Icon(Icons.file_open_outlined, size: 18),
                    label: const Text('Import from file…'),
                  ),
                  if (_backups.isNotEmpty)
                    OutlinedButton.icon(
                      onPressed: _busy ? null : _verifyAll,
                      icon: const Icon(Icons.verified_outlined, size: 18),
                      label: const Text('Verify all'),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              if (_loadingList)
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_backups.isEmpty)
                Text(
                  'No local backups yet. Create one above or import a .brahma-backup file from another drive.',
                  style: type.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                )
              else
                LayoutBuilder(
                  builder: (context, constraints) {
                    final compact = constraints.maxWidth < 520;
                    return Column(
                      children: [
                        for (final file in _backups)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: compact
                                ? Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          const Icon(Icons.inventory_2_outlined),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Text(
                                              pathBasename(file.path),
                                              overflow: TextOverflow.ellipsis,
                                              style: type.titleSmall,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      Align(
                                        alignment: AlignmentDirectional.centerEnd,
                                        child: Wrap(
                                          spacing: 6,
                                          runSpacing: 6,
                                          crossAxisAlignment: WrapCrossAlignment.center,
                                          children: [
                                            IconButton(
                                              tooltip: 'Save a copy to another folder',
                                              icon: const Icon(Icons.save_alt, size: 20),
                                              onPressed: _busy ? null : () => _exportCopy(file),
                                            ),
                                            OutlinedButton(
                                              onPressed: _busy ? null : () => _verify(file),
                                              child: const Text('Verify'),
                                            ),
                                            FilledButton.tonal(
                                              onPressed: _busy ? null : () => _restore(file),
                                              child: const Text('Restore'),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  )
                                : Row(
                                    children: [
                                      const Icon(Icons.inventory_2_outlined),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Text(
                                          pathBasename(file.path),
                                          overflow: TextOverflow.ellipsis,
                                          style: type.titleSmall,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      IconButton(
                                        tooltip: 'Save a copy to another folder',
                                        icon: const Icon(Icons.save_alt, size: 20),
                                        onPressed: _busy ? null : () => _exportCopy(file),
                                      ),
                                      const SizedBox(width: 4),
                                      OutlinedButton(
                                        onPressed: _busy ? null : () => _verify(file),
                                        child: const Text('Verify'),
                                      ),
                                      const SizedBox(width: 6),
                                      FilledButton.tonal(
                                        onPressed: _busy ? null : () => _restore(file),
                                        child: const Text('Restore'),
                                      ),
                                    ],
                                  ),
                          ),
                      ],
                    );
                  },
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PassphraseStrengthMeter extends StatelessWidget {
  const _PassphraseStrengthMeter({required this.assessment});

  final PassphraseAssessment assessment;

  Color _color(ColorScheme scheme) => switch (assessment.level) {
    PassphraseStrength.tooShort || PassphraseStrength.weak => Status.serious.color,
    PassphraseStrength.fair => Status.warning.color,
    PassphraseStrength.strong || PassphraseStrength.veryStrong => Status.good.color,
  };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final type = Theme.of(context).textTheme;
    final color = _color(scheme);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: assessment.score,
            minHeight: 6,
            backgroundColor: scheme.surfaceContainerHighest,
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Strength: ${assessment.label}',
          style: type.labelMedium?.copyWith(color: color, fontWeight: FontWeight.w600),
        ),
        Text(assessment.hint, style: type.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
      ],
    );
  }
}

class _PassphraseDialog extends StatefulWidget {
  const _PassphraseDialog({
    required this.title,
    required this.actionLabel,
    this.note,
    this.labelText = 'Backup passphrase',
  });

  final String title;
  final String actionLabel;
  final String? note;
  final String labelText;

  @override
  State<_PassphraseDialog> createState() => _PassphraseDialogState();
}

class _PassphraseDialogState extends State<_PassphraseDialog> {
  final _ctrl = TextEditingController();
  var _obscure = true;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: SizedBox(
      width: 420,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.note != null) ...[
            Text(widget.note!, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _ctrl,
            obscureText: _obscure,
            autocorrect: false,
            enableSuggestions: false,
            autofocus: true,
            decoration: InputDecoration(
              labelText: widget.labelText,
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                tooltip: _obscure ? 'Show passphrase' : 'Hide passphrase',
                icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                onPressed: () => setState(() => _obscure = !_obscure),
              ),
            ),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
      FilledButton(onPressed: () => Navigator.of(context).pop(_ctrl.text), child: Text(widget.actionLabel)),
    ],
  );
}
