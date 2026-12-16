import 'dart:io';
import 'dart:typed_data';

import 'package:brahma_core/brahma_core.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/suite_profile.dart';

/// Settings card for exporting and importing Brahma Suite preferences as a JSON profile.
class SuiteProfileCard extends ConsumerStatefulWidget {
  const SuiteProfileCard({super.key});

  @override
  ConsumerState<SuiteProfileCard> createState() => _SuiteProfileCardState();
}

class _SuiteProfileCardState extends ConsumerState<SuiteProfileCard> {
  var _busy = false;

  Future<void> _export() async {
    if (_busy) return;
    setState(() => _busy = true);
    final container = ProviderScope.containerOf(context, listen: false);
    try {
      final profile = await captureSuiteProfile(container);
      if (!mounted) return;
      final bytes = profile.encodeBytes();
      final name = 'brahma-settings-${today()}.json';
      final saved = await FilePicker.saveFile(
        dialogTitle: 'Export Brahma settings profile',
        fileName: name,
        bytes: bytes,
        mimeType: 'application/json',
      );
      if (saved != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Exported $name.')));
      }
    } on Object catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Export failed: ${_friendlyError(e)}')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _import() async {
    if (_busy) return;
    setState(() => _busy = true);
    final container = ProviderScope.containerOf(context, listen: false);
    try {
      final picked = await FilePicker.pickFile(
        dialogTitle: 'Select a Brahma settings profile (.json)',
        type: FileType.any,
      );
      if (picked == null) return;
      if (picked.path case final pickedPath?) {
        final entityType = await FileSystemEntity.type(pickedPath, followLinks: false);
        if (entityType == FileSystemEntityType.link) {
          throw const FormatException('Refusing to read a symlinked file');
        }
        if (entityType != FileSystemEntityType.file) {
          throw const FormatException('Selected item is not a regular file');
        }
        final stat = await File(pickedPath).stat();
        if (stat.size > maxSuiteProfileBytes) {
          throw const FormatException('Settings profile exceeds the maximum supported size');
        }
      }
      final length = await picked.length();
      if (length != null && length > maxSuiteProfileBytes) {
        throw const FormatException('Settings profile exceeds the maximum supported size');
      }
      final builder = BytesBuilder(copy: false);
      var total = 0;
      await for (final chunk in picked.readAsByteStream()) {
        total += chunk.length;
        if (total > maxSuiteProfileBytes) {
          throw const FormatException('Settings profile exceeds the maximum supported size');
        }
        builder.add(chunk);
      }
      final profile = SuiteProfile.decodeBytes(builder.takeBytes());
      if (!mounted) return;

      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Apply settings profile?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('This updates your Brahma Suite preferences (no app data or keys are changed):'),
              const SizedBox(height: 10),
              Text('• Theme: ${profile.themeMode.name}'),
              Text(
                '• Pinned apps: ${profile.appPrefs.pinned.length}, hidden apps: ${profile.appPrefs.hidden.length}',
              ),
              Text(
                '• Sentinel digest: ${profile.digestPrefs.enabled ? profile.digestPrefs.cadence.name : 'off'}',
              ),
              Text(
                '• Backup reminder: ${profile.backupReminder.enabled ? 'every ${profile.backupReminder.intervalDays} ${profile.backupReminder.intervalDays == 1 ? 'day' : 'days'}' : 'off'}',
              ),
              Text(
                '• Backup retention: ${profile.backupReminder.maxLocalBackups == 0 ? 'unlimited' : 'keep last ${profile.backupReminder.maxLocalBackups} ${profile.backupReminder.maxLocalBackups == 1 ? 'backup' : 'backups'}'}',
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Apply')),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      await applySuiteProfile(container, profile);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Brahma Suite settings profile applied.')));
      }
    } on Object catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Import failed: ${_friendlyError(e)}')));
      }
    } finally {
      try {
        await FilePicker.clearTemporaryFiles();
      } on Object {
        // Best-effort cleanup of Android file_picker cache.
      }
      if (mounted) setState(() => _busy = false);
    }
  }

  String _friendlyError(Object e) => switch (e) {
    FormatException(:final message) when message.isNotEmpty => message,
    FileSystemException(:final message) when message.isNotEmpty => message,
    _ => 'Could not complete the operation.',
  };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final type = Theme.of(context).textTheme;
    return SectionCard(
      title: 'Settings profile',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Export or import your Brahma Suite preferences (theme, pinned/hidden apps, Sentinel digest, '
            'and backup reminder schedule) as a plain JSON file. No keys, tokens, or app data are included.',
            style: type.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: _busy ? null : _export,
                icon: const Icon(Icons.upload_file_outlined, size: 18),
                label: const Text('Export settings'),
              ),
              OutlinedButton.icon(
                onPressed: _busy ? null : _import,
                icon: const Icon(Icons.download_outlined, size: 18),
                label: const Text('Import settings…'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
