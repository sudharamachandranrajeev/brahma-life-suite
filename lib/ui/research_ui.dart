import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../domain/research_mode.dart';

/// Whether research mode is on, on this device. Off until the person turns
/// it on and accepts the warning.
final researchModeProvider = FutureProvider<bool>((ref) async {
  ref.watch(revisionProvider);
  return await ref.watch(sessionProvider).db.localSetting(researchModeKey) == 'on';
});

/// Settings > Research mode: the switch and its warning.
class ResearchModeCard extends ConsumerWidget {
  const ResearchModeCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on = ref.watch(researchModeProvider).value ?? false;
    final muted = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant);
    return SectionCard(
      title: 'Research mode',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SwitchListTile(
            key: const ValueKey('research.switch'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Keep the LinkedIn and Facebook screens I scroll past'),
            subtitle: Text(
              on
                  ? 'On, on this device. While LinkedIn or Facebook is open in Udyoga, each new screen you scroll '
                        'to is kept as a research note, linked to the employer when that is clear.'
                  : 'Off. Turn it on to keep research notes while you browse LinkedIn or Facebook in Udyoga.',
            ),
            value: on,
            onChanged: (v) => setResearchMode(context, ref, v),
          ),
          Text(
            'Udyoga never scrolls, clicks or opens pages on these sites. Text inside pictures is not read there: '
            'the sites do not let a page script read their pictures, so only the picture descriptions are kept.',
            style: muted,
          ),
        ],
      ),
    );
  }
}

/// Turns research mode on (after the warning) or off.
Future<void> setResearchMode(BuildContext context, WidgetRef ref, bool on) async {
  if (on) {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Turn on research mode?'),
        content: const SizedBox(width: 480, child: SingleChildScrollView(child: Text(researchModeWarning))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
            key: const ValueKey('research.accept'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('I understand, turn it on'),
          ),
        ],
      ),
    );
    if (ok != true) return;
  }
  await ref.read(sessionProvider).db.setLocalSetting(researchModeKey, on ? 'on' : 'off');
  ref.invalidate(researchModeProvider);
}
