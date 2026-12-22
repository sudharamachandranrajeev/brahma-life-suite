import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../help/ask_ai.dart';
import '../help/ask_ai_ui.dart' show showAskAiSetup;
import 'capture.dart';
import 'picture.dart';
import 'see.dart';
import 'text.dart';
import 'watcher.dart';

/// Whether the user agreed to [sightMlKitNotice], kept on this device only.
class SightConsent {
  SightConsent(this._ref);
  final Ref _ref;
  static const _setting = 'sight.mlkit';

  Future<bool> given() async => await _ref.read(coreSessionProvider).db.localSetting(_setting) == 'yes';
  Future<void> give() => _ref.read(coreSessionProvider).db.setLocalSetting(_setting, 'yes');

  /// Takes it back: nothing is read until the user agrees again.
  Future<void> withdraw() => _ref.read(coreSessionProvider).db.setLocalSetting(_setting, 'no');
}

final sightConsentProvider = Provider<SightConsent>(SightConsent.new);

/// The app's Android text reader. Empty here, so that core carries no ML Kit:
/// an app that wants it adds the `sight_mlkit` package and its override.
final sightAndroidReaderProvider = Provider<MlKitSightReader?>((ref) => null);

/// This device's text reader, or null where there is none.
final sightReaderProvider = Provider<SightReader?>(
  (ref) => platformSightReader(
    mlKitConsent: () => ref.read(sightConsentProvider).given(),
    android: ref.watch(sightAndroidReaderProvider),
  ),
);

/// This device's screen capture.
final screenCaptureProvider = Provider<ScreenCapture>((ref) => platformScreenCapture());

/// Builds what looks at pictures from the user's Ask AI choice and key.
final sightSeerProvider = Provider<Future<SightSeer> Function(HelpAiSetup)>(
  (ref) =>
      (setup) async => SightSeer.from(await ref.read(helpAskerProvider)(setup)),
);

/// Lets the user pick a picture file or photo; null when they cancel. The
/// app supplies it, with whatever picker it already has.
typedef SightPicturePicker = Future<Uint8List?> Function();

/// What the user took from the sheet.
class SightResult {
  const SightResult({required this.text, this.seen});

  /// The text as the user left it (they can correct it first).
  final String text;

  /// What the AI said, when it was asked.
  final SightSeen? seen;
}

/// Opens "Read a picture or the screen". Completes with what the user chose
/// to use, or null. Closing it stops any watching.
///
/// [picture] is read at once, for a picture the app already has.
Future<SightResult?> showSightSheet(
  BuildContext context, {
  SightPicturePicker? pickPicture,
  Uint8List? picture,
  String question = '',
  bool screen = true,
}) => showModalBottomSheet<SightResult>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  constraints: const BoxConstraints(maxWidth: 720),
  builder: (_) => SightSheet(pickPicture: pickPicture, picture: picture, question: question, screen: screen),
);

/// The body of [showSightSheet], for apps that place it on a page.
class SightSheet extends ConsumerStatefulWidget {
  const SightSheet({
    super.key,
    this.pickPicture,
    this.picture,
    this.question = '',
    this.screen = true,
    this.onResult,
  });
  final SightPicturePicker? pickPicture;
  final Uint8List? picture;
  final String question;

  /// Offers the screen as well as pictures.
  final bool screen;

  /// Gets the result; null closes the sheet with it.
  final ValueChanged<SightResult>? onResult;

  @override
  ConsumerState<SightSheet> createState() => _SightSheetState();
}

class _SightSheetState extends ConsumerState<SightSheet> {
  final _text = TextEditingController();
  late final _question = TextEditingController(text: widget.question);

  List<SightWindow>? _windows;
  SightTarget? _target;
  SightFrame? _frame;

  /// Whether [_frame] has been read, even if it held no text.
  bool _read = false;
  String? _busy, _error;
  SightSeen? _seen;

  /// Whether the user changed the text; it is then theirs, and what a watcher
  /// reads waits in [_newer].
  bool _edited = false;
  String? _newer;

  /// Ends what is under way when the sheet closes.
  final _stopAll = SightStop();

  /// The AI [_checkReach] last looked at, and where it takes pictures.
  HelpAiSetup? _checkedFor;
  SightReach? _reach;

  SightWatcher? _watcher;
  StreamSubscription<SightEvent>? _watching;
  String? _watchNote;

  /// Whether ML Kit may read now, so that the user can take that back.
  bool _agreed = false;

  @override
  void initState() {
    super.initState();
    _loadAgreed();
    if (widget.picture case final bytes?) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _readPicture(() async => bytes));
    }
  }

  @override
  void dispose() {
    _stopAll.stop();
    _watching?.cancel();
    _watcher?.stop().ignore();
    _text.dispose();
    _question.dispose();
    super.dispose();
  }

  bool get _usesMlKit => switch (ref.read(sightReaderProvider)) {
    MlKitSightReader(isInApp: true) => true,
    _ => false,
  };

  Future<void> _loadAgreed() async {
    if (!_usesMlKit) return;
    try {
      final agreed = await ref.read(sightConsentProvider).given();
      if (mounted) setState(() => _agreed = agreed);
    } catch (_) {
      // Then it is asked before reading.
    }
  }

  Future<void> _withdraw() async {
    if (_watcher != null) _stop();
    await _run('Turning Google ML Kit off…', () async {
      await ref.read(sightConsentProvider).withdraw();
      if (mounted) setState(() => _agreed = false);
    });
  }

  /// Leaves nothing of an earlier picture: what is shown, sent and used must
  /// always be of the one chosen last. Call inside setState.
  void _clear() {
    _frame = null;
    _read = false;
    _seen = null;
    _edited = false;
    _newer = null;
    _text.clear();
  }

  void _choose(SightTarget target) => setState(() {
    _clear();
    _target = target;
    _error = null;
  });

  /// Runs one thing at a time, saying what it is, and shows its error.
  Future<void> _run(String doing, Future<void> Function() action) async {
    if (_busy != null || !mounted) return;
    setState(() {
      _busy = doing;
      _error = null;
    });
    try {
      await _stopAll.run(action);
    } catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  void _show(SightFrame frame) => setState(() {
    _clear();
    _frame = frame;
  });

  Future<void> _readFrame(SightFrame frame) async {
    final reader = ref.read(sightReaderProvider);
    if (reader == null) throw SightUnavailableException(sightNoReader);
    SightText text;
    try {
      text = await reader.read(frame);
    } on SightConsentNeededException {
      if (!mounted || !await _askConsent()) return;
      await ref.read(sightConsentProvider).give();
      if (mounted) setState(() => _agreed = true);
      text = await reader.read(frame);
    }
    if (!mounted) return;
    setState(() {
      _read = true;
      _text.text = text.text;
    });
  }

  Future<bool> _askConsent() async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Before the first picture'),
          content: Text(sightMlKitNotice(ref.read(appIdentityProvider).name)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Not now')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Use it')),
          ],
        ),
      ) ??
      false;

  Future<void> _readPicture(SightPicturePicker pick) => _run('Reading the picture…', () async {
    setState(() {
      _clear();
      _target = null;
    });
    final bytes = await pick();
    if (bytes == null) return;
    final frame = await decodeSightPicture(bytes);
    if (!mounted) return;
    _show(frame);
    await _readFrame(frame);
  });

  Future<void> _listWindows() => _run('Looking for open windows…', () async {
    final windows = await ref.read(screenCaptureProvider).windows();
    if (mounted) {
      setState(() {
        _windows = [
          for (final w in windows)
            if (!w.isOwn) w,
        ];
      });
    }
  });

  Future<void> _readTarget(SightTarget target) => _run('Reading ${target.label}…', () async {
    setState(_clear);
    final frame = await ref.read(screenCaptureProvider).capture(target);
    if (!mounted) return;
    _show(frame);
    await _readFrame(frame);
  });

  void _watch(SightTarget target) {
    final watcher = SightWatcher(
      target,
      capture: ref.read(screenCaptureProvider),
      reader: ref.read(sightReaderProvider),
    );
    _watching = watcher.events.listen(_onEvent);
    setState(() {
      _clear();
      _watcher = watcher;
      _error = null;
      _watchNote = 'Taking a first look…';
    });
    watcher.start();
  }

  void _onEvent(SightEvent event) {
    if (!mounted) return;
    final at = TimeOfDay.fromDateTime(event.at).format(context);
    setState(() {
      switch (event) {
        case SightChanged():
          _frame = event.frame;
          _read = true;
          _seen = null;
          if (_edited) {
            _newer = event.text.text == _text.text ? null : event.text.text;
          } else {
            _text.text = event.text.text;
          }
          _watchNote = event.first
              ? 'No change yet.'
              : event.textChanged && event.added.isNotEmpty
              ? 'Changed at $at. New: ${event.added.take(3).join(' · ')}'
              : event.textChanged
              ? 'Changed at $at. Some text has gone.'
              : 'The picture changed at $at.';
        case SightTrouble(:final message, :final retryIn):
          _watchNote = '$message Trying again in ${_wait(retryIn)}.';
        case SightEnded(:final message):
          _watcher = null;
          _watchNote = null;
          if (message != null) _error = 'Watching stopped. $message';
      }
    });
  }

  static String _wait(Duration d) =>
      d.inSeconds < 90 ? '${d.inSeconds} seconds' : '${(d.inSeconds / 60).round()} minutes';

  void _stop() {
    _watcher?.stop().ignore();
    _watching?.cancel();
    setState(() {
      _watcher = null;
      _watchNote = null;
    });
  }

  /// Finds out where [setup] takes a picture, before the user is told.
  Future<void> _checkReach(HelpAiSetup setup) async {
    _checkedFor = setup;
    _reach = null;
    var reach = SightReach.online;
    try {
      await _stopAll.run(() async {
        reach = await (await ref.read(sightSeerProvider)(setup)).checkReach();
      });
    } catch (_) {
      // Asking will say what is wrong; until then, expect the most.
    }
    if (!mounted || !identical(_checkedFor, setup)) return;
    setState(() => _reach = reach);
  }

  Future<void> _ask(HelpAiSetup setup) => _run('Asking ${setup.via.label}…', () async {
    final frame = _frame!;
    final told = _reach;
    // Made anew each time, as the key may have changed since.
    final seer = await ref.read(sightSeerProvider)(setup);
    final SightSeen seen;
    try {
      // The user pressed the button, so the key may be used now.
      if ((await seer.checkReach(mayUseKey: true)).isOnline && told != SightReach.online) {
        throw SightException(sightMayGoOnline);
      }
      seen = await seer.see(frame, question: _question.text);
    } finally {
      if (mounted && identical(_checkedFor, setup)) setState(() => _reach = seer.reach);
    }
    if (!mounted) return;
    if (!identical(_frame, frame)) {
      throw SightException(
        'The picture changed while the AI was answering, so its answer was left out. Ask again.',
      );
    }
    setState(() => _seen = seen);
  });

  void _use() {
    final result = SightResult(text: _text.text, seen: _seen);
    if (widget.onResult case final give?) {
      give(result);
    } else {
      Navigator.pop(context, result);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final idle = _busy == null;
    final watching = _watcher != null;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Read a picture or the screen', style: theme.textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(switch (ref.watch(sightReaderProvider)) {
            MlKitSightReader(isInApp: true) =>
              'Text is read on this phone. Google ML Kit tells Google that it was used, not what it read. The '
                  'picture is sent only when you ask an AI.',
            MlKitSightReader() => 'The picture is sent only when you ask an AI.',
            _ => 'Text is read on this device and nothing is saved. No picture or text is sent unless you ask an AI.',
          }, style: muted),
          if (_agreed)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: idle ? _withdraw : null,
                child: const Text('Stop using Google ML Kit'),
              ),
            ),
          const SizedBox(height: 12),
          if (watching) _watchingCard(theme) else ..._sources(theme, muted, idle),
          if (_busy case final doing?) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                const SizedBox(width: 12),
                Expanded(child: Text(doing)),
              ],
            ),
          ],
          if (_error case final error?) ...[
            const SizedBox(height: 12),
            SelectableText(error, style: TextStyle(color: theme.colorScheme.error)),
          ],
          if (_frame != null) ...[
            const SizedBox(height: 16),
            if (_read) ..._reading(muted),
            ..._asking(theme, muted, idle),
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton(
                onPressed: idle && (_text.text.trim().isNotEmpty || _seen != null) ? _use : null,
                child: const Text('Use this'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _sources(ThemeData theme, TextStyle? muted, bool idle) {
    final capture = ref.watch(screenCaptureProvider);
    final canCapture = widget.screen && capture.unsupported == null;
    final pick = widget.pickPicture;
    const whole = SightScreenArea();
    return [
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          if (pick != null)
            FilledButton.tonalIcon(
              onPressed: idle ? () => _readPicture(pick) : null,
              icon: const Icon(Icons.image_outlined),
              label: const Text('Choose a picture'),
            ),
          if (canCapture && capture.listsWindows)
            FilledButton.tonalIcon(
              onPressed: idle ? _listWindows : null,
              icon: const Icon(Icons.web_asset),
              label: const Text('Choose a window'),
            ),
          if (canCapture)
            OutlinedButton.icon(
              onPressed: idle ? () => _choose(whole) : null,
              icon: const Icon(Icons.desktop_windows_outlined),
              label: const Text('The whole screen'),
            ),
        ],
      ),
      if (widget.screen)
        if (capture.unsupported case final why?)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(why, style: muted),
          ),
      if (_windows case final windows?)
        if (windows.isEmpty)
          const Padding(padding: EdgeInsets.only(top: 12), child: Text('No other windows are open.'))
        else
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 220),
              child: Material(
                type: MaterialType.transparency,
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final w in windows)
                      ListTile(
                        dense: true,
                        selected: _target == w,
                        leading: Icon(_target == w ? Icons.check_circle : Icons.web_asset, size: 20),
                        title: Text(w.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                        onTap: idle ? () => _choose(w) : null,
                      ),
                  ],
                ),
              ),
            ),
          ),
      if (_target case final target?) ...[
        const SizedBox(height: 12),
        Text('Chosen: ${target.label}', maxLines: 2, overflow: TextOverflow.ellipsis),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: idle ? () => _readTarget(target) : null,
              icon: const Icon(Icons.text_fields),
              label: const Text('Read it now'),
            ),
            // Watching the whole screen would see this sheet, and each reading
            // shown here would count as a change.
            if (target is SightWindow)
              OutlinedButton.icon(
                onPressed: idle ? () => _watch(target) : null,
                icon: const Icon(Icons.visibility_outlined),
                label: const Text('Watch for changes'),
              ),
          ],
        ),
      ],
    ];
  }

  Widget _watchingCard(ThemeData theme) {
    final scheme = theme.colorScheme;
    return Semantics(
      liveRegion: true,
      child: Card(
        color: scheme.tertiaryContainer,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Icon(Icons.visibility, color: scheme.onTertiaryContainer),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Watching ${_watcher!.target.label}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(color: scheme.onTertiaryContainer),
                    ),
                    Text(
                      '${_watchNote ?? ''} Closing this stops it.'.trim(),
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(color: scheme.onTertiaryContainer),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(onPressed: _stop, icon: const Icon(Icons.stop), label: const Text('Stop')),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _reading(TextStyle? muted) => [
    if (_text.text.isEmpty) const Text('No text found in it.'),
    TextField(
      controller: _text,
      minLines: 2,
      maxLines: 8,
      onChanged: (_) => setState(() => _edited = true),
      decoration: const InputDecoration(
        labelText: 'Text found (you can correct it)',
        border: OutlineInputBorder(),
      ),
    ),
    if (_newer case final newer?)
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () => setState(() {
            _text.text = newer;
            _edited = false;
            _newer = null;
          }),
          icon: const Icon(Icons.refresh, size: 18),
          label: const Text('Your text was kept. Show the newer reading'),
        ),
      ),
    const SizedBox(height: 16),
  ];

  List<Widget> _asking(ThemeData theme, TextStyle? muted, bool idle) {
    final setup = ref.watch(helpAiProvider).value ?? const HelpAiSetup();
    final cannot = sightCannotSee(setup);
    if (cannot == null && !identical(_checkedFor, setup)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !identical(_checkedFor, setup)) _checkReach(setup);
      });
    }
    final reach = identical(_checkedFor, setup) ? _reach : null;
    return [
      Text('Ask an AI about it', style: theme.textTheme.titleSmall),
      const SizedBox(height: 8),
      if (cannot != null)
        Text(cannot, style: muted)
      else ...[
        TextField(
          controller: _question,
          minLines: 1,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'What do you want to know?',
            hintText: 'What does this show?',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(reach?.isOnline ?? true ? Icons.cloud_upload_outlined : Icons.home_outlined, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${setup.via.label}: ${reach?.about ?? 'Checking where the picture would go…'}',
                style: theme.textTheme.bodySmall,
              ),
            ),
          ],
        ),
      ],
      const SizedBox(height: 4),
      Wrap(
        spacing: 8,
        children: [
          if (cannot == null)
            FilledButton.tonal(
              onPressed: idle && reach != null ? () => _ask(setup) : null,
              child: Text(reach?.isOnline ?? true ? 'Send and ask' : 'Ask'),
            ),
          TextButton(onPressed: () => showAskAiSetup(context), child: const Text('Change AI')),
        ],
      ),
      if (_seen case final seen?) ...[const SizedBox(height: 8), SightSeenView(seen)],
    ];
  }
}

/// What the AI said, as plain text the user can copy.
class SightSeenView extends StatelessWidget {
  const SightSeenView(this.seen, {super.key});
  final SightSeen seen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sure = seen.confidence;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (seen.summary.isNotEmpty) SelectableText(seen.summary),
            if (seen.visibleText.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: SelectableText('It says: ${seen.visibleText}', style: theme.textTheme.bodySmall),
              ),
            for (final f in seen.facts)
              Padding(padding: const EdgeInsets.only(top: 4), child: SelectableText('${f.name}: ${f.value}')),
            if (seen.nextStep case final next?)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: SelectableText('Suggestion: $next', style: theme.textTheme.titleSmall),
              ),
            const SizedBox(height: 8),
            Text(
              [
                if (sure != null) 'The AI says it is ${(sure * 100).round()}% sure.',
                'An AI can be wrong: check what matters.',
              ].join(' '),
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}
