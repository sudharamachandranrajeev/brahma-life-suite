import 'dart:io';

import 'package:brahma_core/brahma_core.dart';
import 'package:flutter/material.dart';

import '../app/backup.dart';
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
class BackupPage extends StatefulWidget {
  const BackupPage({super.key, this.dataDirOverride});

  /// Optional override for widget tests.
  final Directory? dataDirOverride;

  @override
  State<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends State<BackupPage> {
  final _passCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  var _obscure = true;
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
      _statusMessage = 'Encrypting local databases with Argon2id + XChaCha20-Poly1305…';
    });
    try {
      final dir = await _dataDir();
      final created = await createEncryptedBackup(dataDir: dir, passphrase: pass);
      _passCtrl.clear();
      _confirmCtrl.clear();
      await _refreshList();
      if (!mounted) return;
      final name = created.file.uri.pathSegments.last;
      setState(() {
        _statusMessage =
            'Saved $name (${created.manifest.fileNames.length} files, ${formatBytes(created.manifest.totalBytes)}).';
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

  Future<String?> _askPassphrase({required String title, required String actionLabel, String? note}) async {
    final ctrl = TextEditingController();
    var obscure = true;
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(title),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (note != null) ...[
                  Text(note, style: Theme.of(ctx).textTheme.bodySmall),
                  const SizedBox(height: 12),
                ],
                TextField(
                  controller: ctrl,
                  obscureText: obscure,
                  autofocus: true,
                  decoration: InputDecoration(
                    labelText: 'Backup passphrase',
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      tooltip: obscure ? 'Show passphrase' : 'Hide passphrase',
                      icon: Icon(obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                      onPressed: () => setDialogState(() => obscure = !obscure),
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.of(ctx).pop(ctrl.text), child: Text(actionLabel)),
          ],
        ),
      ),
    );
    ctrl.dispose();
    return result;
  }

  Future<void> _verify(File file) async {
    final pass = await _askPassphrase(
      title: 'Verify backup',
      actionLabel: 'Verify',
      note: 'Checks the passphrase and cryptographic integrity tag without changing any files.',
    );
    if (pass == null || pass.isEmpty) return;

    setState(() {
      _busy = true;
      _statusMessage = 'Verifying ${file.uri.pathSegments.last}…';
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
    final pass = await _askPassphrase(
      title: 'Restore backup',
      actionLabel: 'Restore now',
      note:
          'Your current local databases will be automatically saved in a pre-restore snapshot '
          'before restoring. Restart Brahma after restore so every app loads the restored files.',
    );
    if (pass == null || pass.isEmpty) return;

    setState(() {
      _busy = true;
      _statusMessage = 'Restoring ${file.uri.pathSegments.last}…';
    });
    try {
      final dir = await _dataDir();
      final result = await restoreEncryptedBackup(backupFile: file, dataDir: dir, passphrase: pass);
      await _refreshList();
      if (!mounted) return;
      final snap = result.snapshotDir?.uri.pathSegments.last;
      setState(() {
        _statusMessage =
            'Restored ${result.restoredFiles} files. '
            '${snap != null ? 'Previous files saved in backups/$snap. ' : ''}'
            'Please close and reopen Brahma now.';
      });
    } on Object catch (e) {
      if (mounted) {
        setState(() => _statusMessage = null);
        _showSnack('Restore failed: $e');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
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
                '.brahma-backup file (Argon2id + XChaCha20-Poly1305). Store a copy on another drive.',
                style: type.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _passCtrl,
                enabled: !_busy,
                obscureText: _obscure,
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
              const SizedBox(height: 10),
              TextField(
                controller: _confirmCtrl,
                enabled: !_busy,
                obscureText: _obscure,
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
          title: 'Saved local backups',
          child: _loadingList
              ? const Padding(
                  padding: EdgeInsets.all(12),
                  child: Center(child: CircularProgressIndicator()),
                )
              : _backups.isEmpty
              ? Text(
                  'No local backups yet. Create one above to keep a portable encrypted copy of your Brahma data.',
                  style: type.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                )
              : Column(
                  children: [
                    for (final file in _backups)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.inventory_2_outlined),
                        title: Text(file.uri.pathSegments.last),
                        trailing: Wrap(
                          spacing: 8,
                          children: [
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
                ),
        ),
      ],
    );
  }
}
