import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'knowledge_store.dart';
import 'observation.dart';
import 'suggestions.dart';
import 'workflow_engine.dart';

/// The one place apps report to. Each [Observation] goes to what is known
/// about the user, to the habits behind workflow suggestions, and to the
/// workflows it may start. Everything works without an AI.
class Learning {
  const Learning(this._ref);
  final Ref _ref;

  /// Takes [o] in and returns the ids of the workflow runs it started, once
  /// each has finished or waits for a yes. What is learned is saved first;
  /// [wanted] is asked after that, and when it says no, because the user has
  /// switched the source off meanwhile, no workflow hears of [o].
  Future<List<String>> report(Observation o, {bool Function()? wanted}) async {
    // What a workflow does says nothing about the user.
    if (!insideWorkflow) {
      try {
        await _ref.read(knowledgeProvider.notifier).observe(o);
        await _ref.read(workflowHabitsProvider.notifier).note(o);
      } catch (_) {
        // Trouble saving what was learned must not stop the user's workflows.
      }
    }
    if (!_ref.mounted || wanted?.call() == false) return const [];
    return _ref.read(workflowProvider.notifier).observe(o);
  }
}

final learningProvider = Provider<Learning>(Learning.new);
