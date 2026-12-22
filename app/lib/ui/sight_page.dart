import 'dart:typed_data';

import 'package:brahma_core/brahma_core.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/sight_watches.dart';
import '../app/suite_events.dart';
import 'learned_page.dart';
import 'smart_cards.dart';
import 'workflow_editor_page.dart';

Future<Uint8List?> _pickPicture() async {
  try {
    final picked = await FilePicker.pickFile(dialogTitle: 'Choose a picture to read', type: FileType.image);
    if (picked == null) return null;
    final bytes = BytesBuilder(copy: false);
    final most = SightLimits.here.bytes;
    await for (final chunk in picked.readAsByteStream()) {
      bytes.add(chunk);
      if (bytes.length > most) {
        throw SightException('That picture file is too large (over ${most ~/ (1024 * 1024)} MB).');
      }
    }
    return bytes.takeBytes();
  } finally {
    try {
      await FilePicker.clearTemporaryFiles();
    } on Object {
      // Best-effort cleanup of Android file_picker cache.
    }
  }
}

/// How the user picks a picture; tests override it.
final picturePickerProvider = Provider<SightPicturePicker>((ref) => _pickPicture);

String everyWords(Duration d) => d.inSeconds < 60
    ? 'every ${d.inSeconds} seconds'
    : d.inMinutes == 1
    ? 'every minute'
    : 'every ${d.inMinutes} minutes';

/// Reads a picture or a window, and watches the windows the user picks.
class SightPage extends ConsumerStatefulWidget {
  const SightPage({super.key});

  @override
  ConsumerState<SightPage> createState() => _SightPageState();
}

class _SightPageState extends ConsumerState<SightPage> {
  final _text = TextEditingController(), _find = TextEditingController();
  SightSeen? _seen;
  var _hasText = false, _busy = false;
  var _every = SightWatches.usual;

  @override
  void dispose() {
    _text.dispose();
    _find.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    await guarded(context, action);
    if (mounted) setState(() => _busy = false);
  }

  /// Sight can be switched off while something here is still going on. What
  /// comes after that is dropped.
  bool get _on => mounted && (ref.read(sightOnProvider).value ?? true);

  /// Core's sheet reads [picture], lets the user correct the text and ask an
  /// AI about it.
  Future<void> _read(Uint8List picture) async {
    final result = await showSightSheet(
      context,
      picture: picture,
      pickPicture: ref.read(picturePickerProvider),
      screen: false,
    );
    // The sheet may have asked about Google ML Kit, or taken the yes back.
    if (mounted) ref.invalidate(mlKitAgreedProvider);
    if (result == null || !_on) return;
    setState(() {
      _text.text = result.text;
      _seen = result.seen;
      _hasText = true;
      _find.clear();
    });
  }

  Future<void> _readPicture() => _run(() async {
    final bytes = await ref.read(picturePickerProvider)();
    if (bytes != null && _on) await _read(bytes);
  });

  Future<SightWindow?> _pickWindow(String title) async {
    final windows = await ref.read(screenCaptureProvider).windows();
    if (!mounted || !_on) return null;
    return showDialog<SightWindow>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(title),
        children: [
          if (!windows.any((w) => !w.isOwn))
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 24, vertical: 8),
              child: Text('No other windows are open.'),
            ),
          for (final w in windows)
            if (!w.isOwn)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(context, w),
                child: Row(
                  children: [
                    const Icon(Icons.web_asset, size: 20),
                    const SizedBox(width: 12),
                    Expanded(child: Text(w.title, maxLines: 2, overflow: TextOverflow.ellipsis)),
                  ],
                ),
              ),
        ],
      ),
    );
  }

  Future<void> _readWindow() => _run(() async {
    final window = await _pickWindow('Which window should Brahma read?');
    if (window == null || !_on) return;
    final frame = await ref.read(screenCaptureProvider).capture(window);
    if (!_on) return;
    final png = await frame.toPng();
    if (_on) await _read(png);
  });

  Future<void> _watchWindow() => _run(() async {
    final window = await _pickWindow('Which window should Brahma watch?');
    if (window == null || !_on) return;
    await ref.read(sightWatchesProvider.notifier).start(window, _every);
  });

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _text.text));
    if (mounted) showMessage(context, 'Copied.');
  }

  Future<void> _send() => _run(() async {
    final text = _text.text;
    if (ref.read(workflowProvider).value?.paused ?? false) {
      showMessage(context, 'Workflows are paused. Turn them on first.');
      return;
    }
    final before = ref.read(workflowProvider).value;
    final runs = await ref.read(suiteReporterProvider).sentText(text);
    if (!mounted) return;
    final after = ref.read(workflowProvider).value;
    // How many workflows have more of them than before.
    int more(Map<String, int>? was, Map<String, int>? now) =>
        (now ?? const {}).entries.where((e) => e.value > (was?[e.key] ?? 0)).length;
    final held = more(before?.held, after?.held), missed = more(before?.missed, after?.missed);
    final cut = text.length > Observation.maxText
        ? ' Only the first ${Observation.maxText} characters were used.'
        : '';
    if (runs.isNotEmpty || held > 0 || missed > 0) {
      String workflows(int n) => n == 1 ? '1 workflow' : '$n workflows';
      final waits = after?.waiting.isNotEmpty ?? false;
      showMessage(
        context,
        [
          if (runs.isNotEmpty) '${workflows(runs.length)} took it.',
          if (held > 0) '${workflows(held)} will take it after what came before, unless Brahma closes first.',
          if (missed > 0) '${workflows(missed)} left it out, because too much came.',
          if (cut.isNotEmpty) cut.trim(),
          waits
              ? 'Some need your yes: see Home or Workflows.'
              : 'The log under Workflows says what happened.',
        ].join(' '),
      );
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('No workflow took this text.'),
        action: SnackBarAction(
          label: 'Make one',
          onPressed: () {
            if (!mounted) return;
            openPage(
              context,
              WorkflowEditorPage(
                trigger: const SeenTrigger(source: SuiteEvents.sight, kind: SuiteEvents.textSent),
                sample: text,
              ),
            );
          },
        ),
      ),
    );
  });

  Future<void> _remember() async {
    final said = await showSentenceDialog(
      context,
      title: 'Remember this?',
      about: 'Put it in one sentence. It counts as your own words, so check it first.',
      sentence: _text.text.replaceAll(RegExp(r'\s+'), ' ').trim(),
      kind: KnowledgeKind.fact,
      action: 'Remember',
    );
    if (said == null || !mounted) return;
    final ok = await guarded(
      context,
      () => ref.read(knowledgeProvider.notifier).remember(said.kind, said.sentence),
    );
    if (ok && mounted) showMessage(context, 'Kept under "What Brahma has learned".');
  }

  /// Takes the yes to Google ML Kit back without reading anything first.
  Future<void> _withdrawMlKit() => _run(() async {
    // Watching reads text too.
    ref.read(sightWatchesProvider.notifier).stopAll();
    await ref.read(sightConsentProvider).withdraw();
    if (!mounted) return;
    ref.invalidate(mlKitAgreedProvider);
    showMessage(context, 'Google ML Kit is off. Brahma asks you before using it again.');
  });

  @override
  Widget build(BuildContext context) {
    final on = ref.watch(sightOnProvider).value ?? true;
    return PageScaffold(
      title: 'Sight',
      children: [
        Card(
          margin: const EdgeInsets.only(bottom: 16),
          child: SwitchListTile(
            title: const Text('Read and watch'),
            subtitle: const Text(
              'Brahma looks only at the picture or window you pick. Pictures are not saved. Turning this off '
              'stops every watch.',
            ),
            value: on,
            onChanged: (v) => guarded(context, () => ref.read(sightOnProvider.notifier).set(v)),
          ),
        ),
        // Also with Sight off: a yes can always be taken back.
        if (ref.watch(mlKitAgreedProvider).value ?? false)
          Card(
            margin: const EdgeInsets.only(bottom: 16),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'You agreed that Google ML Kit reads the text in pictures and tells Google that it was used. '
                    'Taking that back also stops every watch.',
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: _busy ? null : _withdrawMlKit,
                    child: const Text('Stop using Google ML Kit'),
                  ),
                ],
              ),
            ),
          ),
        if (on) ...[_reading(context), if (_hasText) _result(context), _watching(context)],
      ],
    );
  }

  Widget _reading(BuildContext context) {
    final capture = ref.watch(screenCaptureProvider);
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return SectionCard(
      title: 'Read the text in something',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonalIcon(
                onPressed: _busy ? null : _readPicture,
                icon: const Icon(Icons.image_outlined),
                label: const Text('Read a picture'),
              ),
              if (capture.unsupported == null && capture.listsWindows)
                FilledButton.tonalIcon(
                  onPressed: _busy ? null : _readWindow,
                  icon: const Icon(Icons.web_asset),
                  label: const Text('Read a window'),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'The text is read on this device. On Android, Google ML Kit reads it and tells Google that it was '
            'used, not what it read. You can also ask your AI what a picture shows; Brahma says where the '
            'picture goes before you send it.',
            style: TextStyle(color: muted),
          ),
        ],
      ),
    );
  }

  Widget _result(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final hasWords = _text.text.trim().isNotEmpty;
    final query = _find.text.trim().toLowerCase();
    final found = query.isEmpty
        ? const <String>[]
        : [
            for (final line in _text.text.split('\n'))
              if (line.toLowerCase().contains(query)) line.trim(),
          ];
    return SectionCard(
      title: 'Text found',
      trailing: IconButton(
        tooltip: 'Clear the text',
        icon: const Icon(Icons.close),
        onPressed: () => setState(() {
          _hasText = false;
          _seen = null;
          _text.clear();
          _find.clear();
        }),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const ValueKey('sight.text'),
            controller: _text,
            minLines: 2,
            maxLines: 10,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Text (you can correct it)',
              border: OutlineInputBorder(),
            ),
          ),
          if (_seen case final seen?) ...[const SizedBox(height: 12), SightSeenView(seen)],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: hasWords ? _copy : null,
                icon: const Icon(Icons.copy, size: 18),
                label: const Text('Copy'),
              ),
              OutlinedButton.icon(
                onPressed: hasWords && !_busy ? _send : null,
                icon: const Icon(Icons.account_tree_outlined, size: 18),
                label: const Text('Send to workflows'),
              ),
              OutlinedButton.icon(
                onPressed: hasWords ? _remember : null,
                icon: const Icon(Icons.lightbulb_outline, size: 18),
                label: const Text('Remember'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('sight.find'),
            controller: _find,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Find in this text',
              prefixIcon: Icon(Icons.search),
              border: OutlineInputBorder(),
            ),
          ),
          if (query.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              found.isEmpty
                  ? 'Not in this text.'
                  : '${found.length} ${found.length == 1 ? 'line' : 'lines'}:',
              style: muted,
            ),
            for (final line in found.take(20)) SelectableText(line),
          ],
        ],
      ),
    );
  }

  Widget _watching(BuildContext context) {
    final capture = ref.watch(screenCaptureProvider);
    final watches = ref.watch(sightWatchesProvider);
    final muted = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant);
    final cannot =
        capture.unsupported ??
        (capture.listsWindows ? null : 'This desktop does not let Brahma pick a window.');
    return SectionCard(
      title: 'Watch a window',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Your workflows are told when the window changes. If one is busy, up to ${WorkflowEngine.maxHeld} '
            'changes wait their turn; they are dropped when you stop watching. Watching pauses while Brahma is '
            'locked and ends when it closes.',
            style: muted,
          ),
          const SizedBox(height: 12),
          if (cannot != null)
            Text(cannot)
          else
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 260),
                  child: DropdownButton<Duration>(
                    value: _every,
                    // Large text wraps instead of running off a phone.
                    isExpanded: true,
                    itemHeight: null,
                    items: [
                      for (final d in SightWatches.intervals)
                        DropdownMenuItem(value: d, child: Text('Look ${everyWords(d)}')),
                    ],
                    onChanged: (d) => setState(() => _every = d ?? _every),
                  ),
                ),
                FilledButton.icon(
                  onPressed: _busy ? null : _watchWindow,
                  icon: const Icon(Icons.visibility_outlined),
                  label: const Text('Pick a window to watch'),
                ),
              ],
            ),
          for (final w in watches) _WatchTile(w, key: ValueKey(w.window.id)),
        ],
      ),
    );
  }
}

class _WatchTile extends ConsumerWidget {
  const _WatchTile(this.watch, {super.key});
  final SightWatch watch;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final watches = ref.read(sightWatchesProvider.notifier);
    final window = watch.window;
    final theme = Theme.of(context);
    final changed = watch.changedAt;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(watch.isOn ? Icons.visibility : Icons.visibility_off_outlined, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  window.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall,
                ),
                Text(switch (watch.status) {
                  WatchStatus.watching => 'Watching, ${everyWords(watch.every)}',
                  WatchStatus.paused => 'Paused while Brahma is locked',
                  WatchStatus.stopped => 'Stopped',
                }),
                Text(
                  changed == null
                      ? 'No change seen yet.'
                      : 'Last change ${shortTime(context, changed)}. ${watch.change}',
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
                if (watch.note.isNotEmpty) Text(watch.note, style: TextStyle(color: theme.colorScheme.error)),
                Wrap(
                  spacing: 8,
                  children: [
                    if (watch.isOn)
                      TextButton(onPressed: () => watches.stop(window.id), child: const Text('Stop'))
                    else
                      TextButton(
                        onPressed: () => guarded(context, () => watches.start(window, watch.every)),
                        child: const Text('Start'),
                      ),
                    TextButton(onPressed: () => watches.remove(window.id), child: const Text('Remove')),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
