import 'dart:io';

import 'package:brahma_core/brahma_core.dart';
import 'package:flutter/material.dart';

import '../app/app_prefs.dart';

/// Returns up to 9 visible pinned apps in display order for `Ctrl+1..9` launching.
List<SuiteApp> pinnedAppsForShortcuts(List<SuiteApp> visibleApps, AppPrefs prefs) => [
  for (final app in visibleApps)
    if (prefs.isPinned(app.identity.id)) app,
].take(9).toList();

/// Displays the Brahma Suite keyboard shortcuts cheat sheet.
Future<void> showShortcutsDialog(BuildContext context, {List<SuiteApp> pinnedApps = const []}) =>
    showDialog<void>(
      context: context,
      builder: (_) => ShortcutsDialog(pinnedApps: pinnedApps),
    );

class ShortcutsDialog extends StatelessWidget {
  const ShortcutsDialog({super.key, this.pinnedApps = const []});

  final List<SuiteApp> pinnedApps;

  static String get _mod => Platform.isMacOS ? '⌘' : 'Ctrl';

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final type = Theme.of(context).textTheme;
    final mod = _mod;

    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.keyboard_outlined, size: 22),
          SizedBox(width: 10),
          Expanded(child: Text('Keyboard shortcuts')),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Suite navigation', style: type.labelLarge?.copyWith(color: scheme.primary)),
              const SizedBox(height: 8),
              _ShortcutRow(keys: '$mod + K', label: 'Open Quick Search'),
              _ShortcutRow(keys: '$mod + /  or  ?', label: 'Show keyboard shortcuts'),
              const _ShortcutRow(keys: 'Esc', label: 'Close dialog'),
              const SizedBox(height: 16),
              Text('Pinned apps ($mod + 1…9)', style: type.labelLarge?.copyWith(color: scheme.primary)),
              const SizedBox(height: 8),
              if (pinnedApps.isEmpty)
                Text(
                  'Pin apps from Manage apps or any app card menu (⋮) to launch them instantly with $mod+1 through $mod+9.',
                  style: type.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                )
              else
                for (var i = 0; i < pinnedApps.length && i < 9; i++)
                  _ShortcutRow(keys: '$mod + ${i + 1}', label: 'Open ${pinnedApps[i].identity.name}'),
            ],
          ),
        ),
      ),
      actions: [FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Done'))],
    );
  }
}

class _ShortcutRow extends StatelessWidget {
  const _ShortcutRow({required this.keys, required this.label});

  final String keys;
  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final type = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(child: Text(label, style: type.bodyMedium)),
          const SizedBox(width: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Text(keys, style: type.labelSmall?.copyWith(fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}
