import 'package:brahma_core/brahma_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/app_prefs.dart';
import '../app/apps.dart';
import '../app/providers.dart';

/// Lets the user choose which Brahma apps appear on the home screen, pin
/// favourites to the top, and reorder them. Disabling an app never deletes
/// its encrypted database.
class ManageAppsPage extends ConsumerWidget {
  const ManageAppsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(appPrefsProvider).value ?? const AppPrefs();
    final notifier = ref.read(appPrefsProvider.notifier);
    final allSuite = prefs.orderedSuiteApps(ref.watch(suiteProvider).apps);
    final scheme = Theme.of(context).colorScheme;
    final type = Theme.of(context).textTheme;
    return PageScaffold(
      title: 'Manage apps',
      actions: [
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
                    'Turn off any app you do not need right now. Hiding an app pauses its '
                    'background checks on this device, and your encrypted data stays safe.',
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
                title: Text(app.identity.name),
                subtitle: Text(app.tagline, maxLines: 1, overflow: TextOverflow.ellipsis),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: pinned ? 'Unpin from top' : 'Pin to top',
                      icon: Icon(
                        pinned ? Icons.push_pin : Icons.push_pin_outlined,
                        color: pinned ? scheme.primary : scheme.onSurfaceVariant,
                        size: 20,
                      ),
                      onPressed: () => notifier.togglePinned(id),
                    ),
                    Switch(value: enabled, onChanged: (v) => notifier.setEnabled(id, v)),
                    ReorderableDragStartListener(
                      index: index,
                      child: Padding(
                        padding: const EdgeInsets.only(left: 4),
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
                for (final app in linkedApps)
                  SwitchListTile(
                    secondary: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        color: app.color.withValues(
                          alpha: prefs.isHidden(AppPrefs.linkedAppKey(app)) ? 0.35 : 1,
                        ),
                      ),
                      child: Icon(app.icon, size: 20, color: Colors.white),
                    ),
                    title: Text(app.name),
                    subtitle: Text(app.tagline, maxLines: 1, overflow: TextOverflow.ellipsis),
                    value: !prefs.isHidden(AppPrefs.linkedAppKey(app)),
                    onChanged: (v) => notifier.setEnabled(AppPrefs.linkedAppKey(app), v),
                  ),
              ],
            ),
          ),
      ],
    );
  }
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
        title: const Text('Choose your apps'),
        subtitle: Text('$shown of $total apps shown on Home'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () =>
            Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ManageAppsPage())),
      ),
    );
  }
}
