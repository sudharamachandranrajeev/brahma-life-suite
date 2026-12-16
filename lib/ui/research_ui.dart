import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../domain/employer_notes.dart';
import '../domain/research_mode.dart';
import 'learn_ui.dart';

/// Whether research mode is on, on this device. Off until the person turns
/// it on and accepts the warning.
final researchModeProvider = FutureProvider<bool>((ref) async {
  ref.watch(revisionProvider);
  return await ref.watch(sessionProvider).db.localSetting(researchModeKey) == 'on';
});

/// Whether research mode reads text inside pictures, on this device. On
/// unless the person turns it off.
final researchOcrProvider = FutureProvider<bool>((ref) async {
  ref.watch(revisionProvider);
  return await ref.watch(sessionProvider).db.localSetting(researchOcrKey) != 'off';
});

/// How many research notes are kept (screens from research mode and pages
/// read with Read this page), on all devices.
final researchNoteCountProvider = FutureProvider<int>((ref) async {
  ref.watch(revisionProvider);
  return (await ref.watch(sessionProvider).book.employerNotes(kind: NoteKind.capture)).length;
});

/// Settings > Research: learning from employer pages, research mode's
/// switch, its warning, and deleting the research notes kept.
class ResearchModeCard extends ConsumerWidget {
  const ResearchModeCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on = ref.watch(researchModeProvider).value ?? false;
    final pictures = ref.watch(researchOcrProvider).value ?? true;
    final notes = ref.watch(researchNoteCountProvider).value ?? 0;
    final learn = ref.watch(learnBrowsingProvider).value ?? true;
    final muted = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant);
    return SectionCard(
      title: 'Research',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SwitchListTile(
            key: const ValueKey('learn.switch'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Learn from employer pages I open'),
            subtitle: Text(
              learn
                  ? 'On, on this device. Udyoga reads the employer and careers pages you open in its browser, and '
                        'keeps how they hire, tests, interviews, values, tips, benefits and role facts. It never '
                        'opens or clicks anything.'
                  : 'Off. Udyoga does not read the employer pages you open.',
            ),
            value: learn,
            onChanged: (v) => setLearnBrowsing(ref, v),
          ),
          const Divider(height: 24),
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
          SwitchListTile(
            key: const ValueKey('research.pictures'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Read text in pictures'),
            subtitle: Text(
              pictures
                  ? 'On. When a screen has large pictures, the text reader on this device (Tesseract or ML Kit, '
                        'as for Read this page) reads the text in them. Only the text is kept, never the picture. '
                        'Some devices cannot do this; then only the picture descriptions are kept.'
                  : 'Off. Only the picture descriptions are kept.',
            ),
            value: pictures,
            onChanged: (v) async {
              await ref.read(sessionProvider).db.setLocalSetting(researchOcrKey, v ? 'on' : 'off');
              ref.invalidate(researchOcrProvider);
            },
          ),
          Text('Udyoga never scrolls, clicks or opens pages on these sites.', style: muted),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(notes == 1 ? '1 research note kept' : '$notes research notes kept'),
              TextButton.icon(
                key: const ValueKey('research.deleteAll'),
                onPressed: notes == 0 ? null : () => deleteResearchNotes(context, ref, notes),
                icon: const Icon(Icons.delete_outline),
                label: const Text('Delete all research notes'),
              ),
            ],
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

/// Deletes every research note, on all devices, after asking.
Future<void> deleteResearchNotes(BuildContext context, WidgetRef ref, int count) async {
  final ok = await confirm(
    context,
    title: 'Delete all research notes?',
    message:
        'The $count ${count == 1 ? 'note' : 'notes'} kept from LinkedIn and Facebook screens are deleted on all '
        'your devices. Employer brief items from other pages stay.',
    action: 'Delete',
    destructive: true,
  );
  if (!ok) return;
  final n = await ref.mutate((s) => s.book.deleteEmployerNotes(kind: NoteKind.capture));
  if (context.mounted) showMessage(context, 'Deleted $n research ${n == 1 ? 'note' : 'notes'}.');
}
