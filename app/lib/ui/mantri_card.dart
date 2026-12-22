import 'package:brahma_core/brahma_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/mantri.dart';

/// Mantri on this PC: open it, see the words it knows and teach it one.
class MantriCard extends ConsumerStatefulWidget {
  const MantriCard({super.key});

  @override
  ConsumerState<MantriCard> createState() => _MantriCardState();
}

class _MantriCardState extends ConsumerState<MantriCard> {
  static const _shown = 12;
  final _word = TextEditingController();
  var _saving = false;

  @override
  void dispose() {
    _word.dispose();
    super.dispose();
  }

  Future<void> _teach(Mantri mantri) async {
    if (_saving) return;
    setState(() => _saving = true);
    final done = await guarded(context, () => mantri.add(_word.text));
    if (!mounted) return;
    if (done) _word.clear();
    setState(() => _saving = false);
    ref.invalidate(mantriWordsProvider);
  }

  @override
  Widget build(BuildContext context) {
    final mantri = ref.watch(mantriProvider);
    if (mantri == null) return const SizedBox.shrink();
    return SectionCard(
      title: 'Mantri dictation',
      child: AsyncView(
        ref.watch(mantriWordsProvider),
        onRetry: () => ref.invalidate(mantriWordsProvider),
        builder: (words) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Hold a key, speak, and Mantri types it in whichever app you are using.'),
            const SizedBox(height: 12),
            if (words == null) ...[
              const Text('Mantri is not installed on this PC. Run its installer, then check again.'),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () => ref.invalidate(mantriWordsProvider),
                child: const Text('Check again'),
              ),
            ] else ...[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: () => guarded(context, mantri.open),
                    icon: const Icon(Icons.mic_none, size: 18),
                    label: const Text('Open Mantri'),
                  ),
                  OutlinedButton.icon(
                    onPressed: words.isEmpty ? null : () => guarded(context, mantri.openWords),
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: const Text('Change or delete words'),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text('Words it knows (${words.length})', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 4),
              Text(
                words.isEmpty
                    ? 'None yet. Add names and terms it gets wrong.'
                    : words.take(_shown).join(', ') +
                          (words.length > _shown ? ' and ${words.length - _shown} more' : ''),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _word,
                maxLength: Mantri.maxWord,
                onSubmitted: (_) => _teach(mantri),
                decoration: InputDecoration(
                  labelText: 'Teach it a word or name',
                  helperText: 'Kept in a plain text file on this PC.',
                  suffixIcon: IconButton(
                    onPressed: _saving ? null : () => _teach(mantri),
                    icon: const Icon(Icons.add),
                    tooltip: 'Teach this word',
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
