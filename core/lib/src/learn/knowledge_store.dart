import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../db/synced_database.dart';
import '../help/ask_ai.dart';
import 'knowledge.dart';
import 'knowledge_use.dart';
import 'observation.dart';
import 'suggestions.dart';
import 'workflow_engine.dart' show startedByWorkflow;

/// The time, for learning and workflows; tests override it.
final learnClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Time that only ever moves forward while the app runs, whatever happens to
/// the clock. For limits; it means nothing after a restart.
final learnTicksProvider = Provider<Duration Function()>((ref) {
  final watch = Stopwatch()..start();
  return () => watch.elapsed;
});

/// Runs a notifier's changes one after another, so two at once cannot
/// overwrite each other.
mixin SerialWork {
  Future<void> _queue = Future<void>.value();

  Future<T> serialized<T>(Future<T> Function() action) {
    final run = _queue.then((_) => action());
    _queue = run.then<void>((_) {}, onError: (_) {});
    return run;
  }
}

/// Puts saved text that could not be read aside, so the next save does not
/// destroy the only copy. Earlier copies stay. False when that failed.
Future<bool> keepDamaged(SyncedDatabase db, String key, String raw) async {
  try {
    final copies = await _copies(db, key);
    if (copies.contains(raw)) return true;
    if (copies.length >= _maxCopies) return false;
    await _setCopies(db, key, [...copies, raw]);
    return true;
  } catch (_) {
    return false; // Starting works without the copy.
  }
}

const _maxCopies = 5;

Future<List<String>> _copies(SyncedDatabase db, String key) async {
  final saved = await db.localSetting('$key.damaged') ?? '';
  if (saved.isEmpty) return const [];
  try {
    final j = jsonDecode(saved);
    if (j is List && j.isNotEmpty && j.every((c) => c is String)) return j.cast<String>();
  } on FormatException {
    // One copy from before there could be more.
  }
  return [saved];
}

Future<void> _setCopies(SyncedDatabase db, String key, List<String> copies) =>
    db.setLocalSetting('$key.damaged', copies.isEmpty ? '' : jsonEncode(copies));

/// Removes every copy [keepDamaged] made of [key].
Future<void> dropDamaged(SyncedDatabase db, String key) async {
  if ((await db.localSetting('$key.damaged') ?? '').isNotEmpty) await _setCopies(db, key, const []);
}

/// Takes the entry with [id], or with one of the [texts], out of the copies
/// [keepDamaged] made of [key], whose entries are in [list] or, when that is
/// empty, are the whole. A copy too damaged to do that goes altogether if it
/// mentions the entry.
Future<void> removeFromDamaged(
  SyncedDatabase db,
  String key,
  String list,
  String id,
  List<String> texts,
) async {
  final copies = await _copies(db, key);
  if (copies.isEmpty) return;
  // As they stand in the JSON, so "Likes tea" is not found in "Likes teapots".
  final marks = [
    for (final t in [id, ...texts]) jsonEncode(t),
  ];
  bool mentions(String s) => marks.any(s.contains);
  final kept = [
    for (final copy in copies)
      if (!mentions(copy)) copy else ?_without(copy, list, mentions),
  ];
  await _setCopies(db, key, kept);
}

String? _without(String copy, String list, bool Function(String s) mentions) {
  try {
    final j = jsonDecode(copy);
    final entries = list.isEmpty ? j : (j as Map<String, Object?>)[list];
    (entries as List).removeWhere((e) => mentions(jsonEncode(e)));
    final left = jsonEncode(j);
    return mentions(left) ? null : left;
  } catch (_) {
    return null;
  }
}

/// What the "What Brahma has learned" screen shows.
class KnowledgeState {
  const KnowledgeState({
    this.knowledge = const Knowledge(),
    this.learning = true,
    this.damaged = false,
    this.notSetAside = false,
    this.confirmedAi,
    this.clock,
  });
  final Knowledge knowledge;

  /// The user's switch, on by default. Off: nothing is learned, and what is
  /// known stays and can still be edited.
  final bool learning;

  /// Some saved items could not be read; a copy of them was set aside.
  final bool damaged;

  /// With [damaged]: making that copy failed, so the next change overwrites
  /// what could not be read.
  final bool notSetAside;

  /// The local AI the user said keeps questions at home.
  final LocalAi? confirmedAi;
  final DateTime Function()? clock;

  /// What to show. Without a [clock] nothing counts as faded.
  List<KnowledgeItem> get items => clock == null ? knowledge.items : knowledge.visible(clock!());

  /// Old guesses that are no longer used but still kept, until they are seen
  /// again or room is needed. Show them apart, so nothing kept is hidden.
  List<KnowledgeItem> get faded {
    final now = clock?.call();
    return [
      if (now != null)
        for (final i in knowledge.items)
          if (i.isFaded(now)) i,
    ];
  }

  KnowledgeState _with({
    Knowledge? knowledge,
    bool? learning,
    bool? damaged,
    LocalAi? Function()? confirmedAi,
  }) => KnowledgeState(
    knowledge: knowledge ?? this.knowledge,
    learning: learning ?? this.learning,
    damaged: damaged ?? this.damaged,
    notSetAside: (damaged ?? true) && notSetAside,
    confirmedAi: confirmedAi == null ? this.confirmedAi : confirmedAi(),
    clock: clock,
  );
}

/// Keeps what is known about the user in this device's encrypted settings
/// (never synced).
class KnowledgeStore extends AsyncNotifier<KnowledgeState> with SerialWork {
  static const _key = 'learn.knowledge.v1';

  /// On its own, so damage to the items can never switch learning back on.
  static const _learning = 'learn.on';

  /// Deletions, on their own so damage to the items cannot undo them.
  static const _forgotten = 'learn.forgotten.v1';
  static const _localAi = 'learn.local_ai.v1';

  @override
  Future<KnowledgeState> build() async {
    final db = ref.watch(coreSessionProvider).db;
    final raw = await db.localSetting(_key);
    final learning = await db.localSetting(_learning) != 'off';
    final gone = await db.localSetting(_forgotten) ?? '';
    final confirmed = _readAi(await db.localSetting(_localAi));
    var (:knowledge, :damaged) = Knowledge.parse(raw);
    var safe = !damaged || await keepDamaged(db, _key, raw!);
    if (gone.isNotEmpty) {
      final read = knowledge.withForgotten(gone, now: _now());
      knowledge = read.knowledge;
      if (read.damaged) {
        damaged = true;
        safe = await keepDamaged(db, _forgotten, gone) && safe;
      }
    }
    return KnowledgeState(
      knowledge: knowledge.settled(_now()),
      learning: learning,
      damaged: damaged,
      notSetAside: !safe,
      confirmedAi: confirmed,
      clock: _now,
    );
  }

  static LocalAi? _readAi(String? raw) {
    try {
      if (jsonDecode(raw ?? '') case {'address': final String address, 'model': final String model}) {
        return LocalAi(address, model);
      }
    } on FormatException {
      // Not confirmed, so the user is asked again.
    }
    return null;
  }

  DateTime _now() => ref.read(learnClockProvider)();

  Future<KnowledgeState> _current() async => state.value ?? await future;

  Future<void> _save(KnowledgeState cur, Knowledge next) async {
    if (!ref.mounted || identical(cur.knowledge, next)) return;
    final db = ref.read(coreSessionProvider).db;
    // Deletions first: if this is cut off, the item is dropped when read.
    final gone = next.encodedForgotten;
    if (gone != cur.knowledge.encodedForgotten || cur.damaged || await db.localSetting(_forgotten) == null) {
      await db.setLocalSetting(_forgotten, gone);
    }
    await db.setLocalSetting(_key, next.encodedItems);
    if (!ref.mounted) return;
    state = AsyncData(cur._with(knowledge: next));
  }

  /// [gone] is the item the user is getting rid of, which then also leaves
  /// the copies of damaged data.
  Future<void> _change(Knowledge Function(Knowledge k, DateTime now) change, {String? gone}) =>
      serialized(() async {
        if (!ref.mounted) return;
        final cur = await _current();
        if (!ref.mounted) return;
        final next = change(cur.knowledge, _now());
        final item = gone == null ? null : cur.knowledge.byId(gone);
        if (item != null && next.byId(item.id)?.sentence != item.sentence) {
          await removeFromDamaged(ref.read(coreSessionProvider).db, _key, 'items', item.id, [item.sentence]);
        }
        await _save(cur, next);
      });

  /// Takes in one sign of what the user likes or does.
  Future<LearnOutcome> learn(LearnEvidence evidence) => serialized(() async {
    if (!ref.mounted) return LearnOutcome.nothing;
    final cur = await _current();
    if (!ref.mounted) return LearnOutcome.nothing;
    if (!cur.learning) return LearnOutcome.paused;
    final (next, outcome) = cur.knowledge.learn(evidence, now: _now());
    await _save(cur, next);
    return outcome;
  });

  /// Learns from [observation] when it is something the user did (see
  /// [evidenceFrom]).
  Future<void> observe(Observation observation) async {
    for (final e in evidenceFrom(observation)) {
      await learn(e);
    }
  }

  /// Learns from the user's answer to a suggestion about [topic]: took it
  /// ([chosen] is [suggested]), changed it (another [chosen]) or refused it
  /// ([chosen] is null). [id] names the event, so it counts once.
  Future<void> recordChoice({
    required String topic,
    required String suggested,
    required String? chosen,
    required String source,
    required String id,
  }) async {
    LearnEvidence say(
      KnowledgeKind kind,
      String topic,
      String value,
      String sentence, {
      bool supports = true,
    }) => LearnEvidence(
      kind: kind,
      topic: topic,
      value: value,
      sentence: sentence,
      source: source,
      at: _now(),
      id: id,
      supports: supports,
      strength: LearnStrength.strong,
    );
    LearnEvidence picks(String value, {bool supports = true}) =>
        say(KnowledgeKind.habit, topic, value, 'Usually picks $value for $topic', supports: supports);
    LearnEvidence refuses(String value, {bool supports = true}) {
      final what = '$value for $topic';
      return say(KnowledgeKind.dislike, what, '', 'Does not want $what', supports: supports);
    }

    if (chosen == null || chosen.trim().isEmpty) {
      await learn(picks(suggested, supports: false));
      await learn(refuses(suggested));
    } else {
      // Another answer to the same topic also weakens the suggested one.
      await learn(picks(chosen));
      await learn(refuses(chosen, supports: false));
    }
  }

  /// Adds something the user says about themselves. Works while learning is
  /// off. Throws a [LearnException] when it cannot be kept.
  Future<void> remember(
    KnowledgeKind kind,
    String sentence, {
    String topic = '',
    String value = '',
    bool personal = false,
  }) =>
      _change((k, now) => k.state(kind, sentence, topic: topic, value: value, personal: personal, now: now));

  /// Puts item [id] in the user's own words.
  Future<void> edit(String id, String sentence, {KnowledgeKind? kind, String? topic, String? value}) =>
      _change(
        (k, now) => k.edit(id, sentence, kind: kind, topic: topic, value: value, now: now),
        gone: id,
      );

  /// Removes one item for good; the same evidence will not bring it back.
  /// A copy of damaged data that still holds it loses it too, or goes
  /// altogether when it cannot be read well enough for that.
  Future<void> delete(String id) => _change((k, _) => k.delete(id), gone: id);

  /// Removes everything: what is known, the habits being counted towards
  /// workflow suggestions, and the copy of damaged data if there is one.
  Future<void> deleteAll() async {
    await _change((k, now) => k.deleteAll(now: now));
    if (ref.mounted) await ref.read(workflowHabitsProvider.notifier).forget();
    await serialized(() async {
      if (!ref.mounted) return;
      final db = ref.read(coreSessionProvider).db;
      await dropDamaged(db, _key);
      await dropDamaged(db, _forgotten);
      if (!ref.mounted) return;
      final cur = await _current();
      if (ref.mounted) state = AsyncData(cur._with(damaged: false));
    });
  }

  /// Lets item [id] go to an online AI, or not. Off for every new item.
  Future<void> setOnline(String id, bool allowed) => _change((k, _) => k.setOnline(id, allowed));

  /// The learning switch.
  Future<void> setLearning(bool on) => serialized(() async {
    if (!ref.mounted) return;
    final cur = await _current();
    if (!ref.mounted) return;
    await ref.read(coreSessionProvider).db.setLocalSetting(_learning, on ? 'on' : 'off');
    if (!ref.mounted) return;
    state = AsyncData(cur._with(learning: on));
  });

  /// The user says [ai] answers on their own computer or network and sends
  /// nothing on. Holds for exactly that address and model until another is
  /// confirmed. Call it only from the button the user presses, with what the
  /// question showed ([localAiQuestionProvider]).
  Future<void> confirmLocalAi(LocalAi ai) async {
    if (startedByWorkflow) throw const LearnException('Only you can do that, not a workflow.');
    if (LocalAi.of(await ref.read(helpAiProvider.future)) != ai) {
      throw const LearnException('The AI settings changed. Look at the question again.');
    }
    await _setLocalAi(ai);
  }

  /// Takes the yes back: the local AI counts as online again.
  Future<void> forgetLocalAi() => _setLocalAi(null);

  Future<void> _setLocalAi(LocalAi? ai) => serialized(() async {
    if (!ref.mounted) return;
    final cur = await _current();
    if (!ref.mounted) return;
    await ref
        .read(coreSessionProvider)
        .db
        .setLocalSetting(_localAi, ai == null ? '' : jsonEncode({'address': ai.address, 'model': ai.model}));
    if (ref.mounted) state = AsyncData(cur._with(confirmedAi: () => ai));
  });

  /// Everything known, as text for the user to save.
  Future<String> export() async => (await _current()).knowledge.export(now: _now());

  /// Text to put before an Ask AI [question], keeping to what the user lets
  /// the chosen AI see. Pass the [setup] the question will really be sent
  /// with, so a change of AI in between cannot send it elsewhere.
  Future<KnowledgeContext> contextFor(String question, {int maxChars = 1200, HelpAiSetup? setup}) async {
    final HelpAiSetup ai = setup ?? await ref.read(helpAiProvider.future);
    final cur = await _current();
    return contextForAi(
      cur.knowledge,
      setup: ai,
      now: _now(),
      question: question,
      maxChars: maxChars,
      confirmed: cur.confirmedAi,
    );
  }
}

final knowledgeProvider = AsyncNotifierProvider<KnowledgeStore, KnowledgeState>(KnowledgeStore.new);

/// The question to put to the user about their local AI, or null when there
/// is none: "Does [LocalAi.model] at [LocalAi.address] answer on your own
/// computer or network, without sending questions on?" On yes call
/// [KnowledgeStore.confirmLocalAi]; until then it only gets the items the
/// user allowed online.
final localAiQuestionProvider = Provider<LocalAi?>((ref) {
  final setup = ref.watch(helpAiProvider).value, known = ref.watch(knowledgeProvider).value;
  if (setup == null || known == null) return null;
  final ai = LocalAi.of(setup);
  return ai == known.confirmedAi ? null : ai;
});
