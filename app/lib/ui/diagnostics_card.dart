import 'package:brahma_core/brahma_core.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/diagnostics.dart';

const _saveErrorMessage = 'Could not save diagnostics bundle.';

Future<String?> _saveDiagnosticsJson(DiagnosticsBundle bundle) async {
  final name = 'brahma-diagnostics-${today()}.json';
  final saved = await FilePicker.saveFile(
    dialogTitle: 'Save Brahma diagnostics bundle',
    fileName: name,
    bytes: bundle.encodeJsonBytes(),
    mimeType: 'application/json',
  );
  return saved != null ? name : null;
}

/// Shows a preview dialog of the privacy-redacted diagnostics summary with
/// one-tap Copy and Save JSON actions.
Future<void> showDiagnosticsPreviewDialog(BuildContext context, DiagnosticsBundle bundle) => showDialog<void>(
  context: context,
  builder: (ctx) => _DiagnosticsPreviewDialog(bundle: bundle),
);

class _DiagnosticsPreviewDialog extends StatefulWidget {
  const _DiagnosticsPreviewDialog({required this.bundle});

  final DiagnosticsBundle bundle;

  @override
  State<_DiagnosticsPreviewDialog> createState() => _DiagnosticsPreviewDialogState();
}

class _DiagnosticsPreviewDialogState extends State<_DiagnosticsPreviewDialog> {
  late final String _markdown = widget.bundle.toMarkdown();
  var _busy = false;

  Future<void> _copy() async {
    if (_busy) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await Clipboard.setData(ClipboardData(text: _markdown));
      if (messenger != null && messenger.mounted) {
        messenger.showSnackBar(const SnackBar(content: Text('Copied redacted diagnostics summary.')));
      }
    } on Object {
      if (messenger != null && messenger.mounted) {
        messenger.showSnackBar(const SnackBar(content: Text('Could not copy diagnostics summary.')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _saveJson() async {
    if (_busy) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final savedName = await _saveDiagnosticsJson(widget.bundle);
      if (savedName != null && messenger != null && messenger.mounted) {
        messenger.showSnackBar(SnackBar(content: Text('Saved $savedName.')));
      }
    } on Object {
      if (messenger != null && messenger.mounted) {
        messenger.showSnackBar(const SnackBar(content: Text(_saveErrorMessage)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Diagnostics & support bundle'),
    content: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 480, maxHeight: 420),
      child: SingleChildScrollView(child: SelectableText(_markdown)),
    ),
    actions: [
      TextButton(onPressed: _busy ? null : _copy, child: const Text('Copy summary')),
      TextButton(onPressed: _busy ? null : _saveJson, child: const Text('Save JSON…')),
      FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Done')),
    ],
  );
}

/// Settings card for previewing, copying, or exporting a privacy-redacted
/// diagnostics summary.
class DiagnosticsCard extends ConsumerStatefulWidget {
  const DiagnosticsCard({super.key});

  @override
  ConsumerState<DiagnosticsCard> createState() => _DiagnosticsCardState();
}

class _DiagnosticsCardState extends ConsumerState<DiagnosticsCard> {
  var _busy = false;

  Future<void> _preview() async {
    if (_busy) return;
    setState(() => _busy = true);
    final container = ProviderScope.containerOf(context, listen: false);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final bundle = await collectDiagnosticsBundle(container);
      if (!mounted) return;
      await showDiagnosticsPreviewDialog(context, bundle);
    } on Object {
      if (messenger != null && messenger.mounted) {
        messenger.showSnackBar(const SnackBar(content: Text('Could not collect diagnostics summary.')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _copy() async {
    if (_busy) return;
    setState(() => _busy = true);
    final container = ProviderScope.containerOf(context, listen: false);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final bundle = await collectDiagnosticsBundle(container);
      if (!mounted) return;
      await Clipboard.setData(ClipboardData(text: bundle.toMarkdown()));
      if (messenger != null && messenger.mounted) {
        messenger.showSnackBar(const SnackBar(content: Text('Copied redacted diagnostics summary.')));
      }
    } on Object {
      if (messenger != null && messenger.mounted) {
        messenger.showSnackBar(const SnackBar(content: Text('Could not copy diagnostics summary.')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _saveJson() async {
    if (_busy) return;
    setState(() => _busy = true);
    final container = ProviderScope.containerOf(context, listen: false);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final bundle = await collectDiagnosticsBundle(container);
      if (!mounted) return;
      final savedName = await _saveDiagnosticsJson(bundle);
      if (savedName != null && messenger != null && messenger.mounted) {
        messenger.showSnackBar(SnackBar(content: Text('Saved $savedName.')));
      }
    } on Object {
      if (messenger != null && messenger.mounted) {
        messenger.showSnackBar(const SnackBar(content: Text(_saveErrorMessage)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final type = Theme.of(context).textTheme;
    return SectionCard(
      title: 'Diagnostics & support bundle',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Includes app version, OS, database & cache sizes, backup freshness, '
            'and Sentinel posture counts. Never includes keys, tokens, emails, '
            'file paths, or personal data.',
            style: type.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: _busy ? null : _preview,
                icon: const Icon(Icons.visibility_outlined, size: 18),
                label: const Text('Preview'),
              ),
              OutlinedButton.icon(
                onPressed: _busy ? null : _copy,
                icon: const Icon(Icons.copy_outlined, size: 18),
                label: const Text('Copy summary'),
              ),
              OutlinedButton.icon(
                onPressed: _busy ? null : _saveJson,
                icon: const Icon(Icons.save_alt_outlined, size: 18),
                label: const Text('Save JSON…'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
