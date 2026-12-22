import 'package:brahma_core/brahma_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// What the suite itself reports to learning and workflows. The hosted apps
/// report their own events to the same [learningProvider].
abstract final class SuiteEvents {
  static const brahma = 'brahma', sight = 'sight';

  /// A watched window shows something else.
  static const windowChanged = 'window changed';

  /// A watched window looks different, with the same words in it.
  static const pictureChanged = 'window picture changed';

  /// The user sent text they had read to the workflows.
  static const textSent = 'text sent';

  static const openApp = 'brahma.openApp';
}

/// Turns what happens in the suite into [Observation]s. The methods under
/// "by the user" are called only from the user's own taps; what was read from
/// a screen or a picture never counts as something the user said.
class SuiteReporter {
  SuiteReporter(this._ref);
  final Ref _ref;
  int _count = 0;

  Future<List<String>> _report(
    String source,
    String kind, {
    Map<String, String> facts = const {},
    String text = '',
    bool byUser = false,
    Sensitivity sensitivity = Sensitivity.normal,
    bool Function()? wanted,
  }) async {
    final at = _ref.read(learnClockProvider)();
    try {
      return await _ref
          .read(learningProvider)
          .report(
            Observation(
              source: source,
              kind: kind,
              at: at,
              text: text,
              facts: facts,
              byUser: byUser,
              sensitivity: sensitivity,
              // Two events in the same instant are still two events.
              id: '$source|$kind|${at.microsecondsSinceEpoch}|${_count++}',
            ),
            wanted: wanted,
          );
    } catch (_) {
      // Learning is extra: trouble with it never gets in the way of a tap.
      return const [];
    }
  }

  // By the user.

  Future<void> openedApp(String name) => _report(
    SuiteEvents.brahma,
    ObservationKinds.action,
    facts: {'action': SuiteEvents.openApp, 'app': name},
    byUser: true,
  );

  Future<void> _onHome(String name, String choice) => _report(
    SuiteEvents.brahma,
    ObservationKinds.choice,
    facts: {'topic': '$name on Home', 'value': choice},
    byUser: true,
  );

  Future<void> pinnedApp(String name, {required bool pinned}) =>
      _onHome(name, pinned ? 'pinned' : 'not pinned');

  Future<void> showedApp(String name, {required bool shown}) => _onHome(name, shown ? 'shown' : 'hidden');

  /// The user typed [query] into Quick Search and picked [picked].
  Future<void> choseResult(String query, String picked) => _report(
    SuiteEvents.brahma,
    ObservationKinds.choice,
    facts: {'topic': 'Quick Search "$query"', 'value': picked},
    byUser: true,
  );

  // From a screen or a picture.

  /// Names the watch a change comes from: titles change, and two windows can
  /// have the same one. For [dropChanges] only, so no screen offers it.
  static Map<String, String> _watch(int id) => {'watch': 'window $id'};

  /// [id] and [window] are the window's own number and its title.
  /// [added] and [removed] are the lines that came and went. No workflow
  /// hears of it when [wanted] says no by then.
  Future<void> windowChanged(
    int id,
    String window, {
    required List<String> added,
    required List<String> removed,
    bool Function()? wanted,
  }) => _report(
    SuiteEvents.sight,
    SuiteEvents.windowChanged,
    text: added.join('\n'),
    facts: {..._watch(id), 'window': window, 'new': added.join(' · '), 'gone': removed.join(' · ')},
    sensitivity: Sensitivity.personal,
    wanted: wanted,
  );

  Future<void> pictureChanged(int id, String window, {bool Function()? wanted}) => _report(
    SuiteEvents.sight,
    SuiteEvents.pictureChanged,
    facts: {..._watch(id), 'window': window},
    sensitivity: Sensitivity.personal,
    wanted: wanted,
  );

  /// Takes back the changes of window [id] that still wait for a workflow,
  /// whatever its title was. Text the user sent stays.
  Future<void> dropChanges(int id) async {
    try {
      await _ref.read(workflowProvider.notifier).dropHeld(SuiteEvents.sight, facts: _watch(id));
    } catch (_) {
      // They are out of the queue; only the saved number was not updated.
    }
  }

  /// The workflow runs it started.
  Future<List<String>> sentText(String text) =>
      _report(SuiteEvents.sight, SuiteEvents.textSent, text: text, sensitivity: Sensitivity.personal);
}

final suiteReporterProvider = Provider<SuiteReporter>(SuiteReporter.new);

/// The workflows to offer. A tap in Brahma's own screens never explains the
/// next tap, so habits "after" one of those are not offered.
final suiteSuggestionsProvider = Provider<List<WorkflowSuggestion>>(
  (ref) => [
    for (final s in ref.watch(workflowSuggestionsProvider))
      if (s.workflow.trigger case SeenTrigger(source: SuiteEvents.brahma)) ...[] else s,
  ],
);
