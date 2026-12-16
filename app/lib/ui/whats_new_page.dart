import 'package:brahma_core/brahma_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/release_notes.dart';

/// Settings card opening the in-app "What's new" release notes screen.
class WhatsNewCard extends StatelessWidget {
  const WhatsNewCard({super.key});

  @override
  Widget build(BuildContext context) => SectionCard(
    title: "What's new",
    child: ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.new_releases_outlined),
      title: const Text('Release notes (v$latestReleaseVersion)'),
      subtitle: const Text('See what changed in recent Brahma Suite updates.'),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const WhatsNewPage())),
    ),
  );
}

/// Dismissible Home banner shown once after Brahma updates to a newer version.
class WhatsNewBanner extends ConsumerStatefulWidget {
  const WhatsNewBanner({super.key});

  @override
  ConsumerState<WhatsNewBanner> createState() => _WhatsNewBannerState();
}

class _WhatsNewBannerState extends ConsumerState<WhatsNewBanner> {
  var _busy = false;

  Future<void> _openAndDismiss() async {
    if (_busy) return;
    setState(() => _busy = true);
    final navigator = Navigator.of(context);
    try {
      await ref.read(whatsNewAvailableProvider.notifier).dismiss();
    } on Object {
      // Still let the user read static release notes even if persisting dismiss failed.
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (!navigator.mounted) return;
    await navigator.push(MaterialPageRoute<void>(builder: (_) => const WhatsNewPage()));
  }

  Future<void> _dismissOnly() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await guarded(context, () => ref.read(whatsNewAvailableProvider.notifier).dismiss());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final show = ref.watch(whatsNewAvailableProvider).value ?? false;
    if (!show) return const SizedBox.shrink();

    final latest = brahmaReleaseNotes.first;
    final scheme = Theme.of(context).colorScheme;
    final type = Theme.of(context).textTheme;

    return Card(
      margin: const EdgeInsets.only(top: 14),
      color: Color.alphaBlend(scheme.primaryContainer.withValues(alpha: 0.45), scheme.surfaceContainerLow),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: scheme.primary.withValues(alpha: 0.35)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.new_releases_outlined, color: scheme.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    "What's new in Brahma v${latest.version}",
                    style: type.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(latest.highlights.first, style: type.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonal(
                  onPressed: _busy ? null : _openAndDismiss,
                  child: const Text("See what's new"),
                ),
                TextButton(onPressed: _busy ? null : _dismissOnly, child: const Text('Dismiss')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Full scrollable list of plain-English Brahma Suite release notes.
class WhatsNewPage extends StatelessWidget {
  const WhatsNewPage({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final type = Theme.of(context).textTheme;
    return PageScaffold(
      title: "What's new",
      children: [
        for (var i = 0; i < brahmaReleaseNotes.length; i++)
          Card(
            margin: const EdgeInsets.only(bottom: 14),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        'v${brahmaReleaseNotes[i].version}',
                        style: type.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      if (i == 0)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: scheme.primaryContainer,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            'Latest',
                            style: type.labelSmall?.copyWith(
                              color: scheme.onPrimaryContainer,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      Text(
                        brahmaReleaseNotes[i].date,
                        style: type.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  for (final item in brahmaReleaseNotes[i].highlights)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('• ', style: type.bodyMedium?.copyWith(color: scheme.primary)),
                          Expanded(child: Text(item, style: type.bodyMedium)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
