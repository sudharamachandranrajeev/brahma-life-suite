import 'dart:convert';

import 'package:brahma_core/brahma_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A note a workflow left for the user, shown on Home until they clear it.
class SuiteNote {
  const SuiteNote({
    required this.id,
    required this.title,
    required this.text,
    required this.at,
    this.isAnswer = false,
  });

  final String id, title, text;
  final DateTime at;

  /// An answer from an AI, which ordinary notes do not push out.
  final bool isAnswer;

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'text': text,
    'at': at.toUtc().toIso8601String(),
    if (isAnswer) 'answer': true,
  };

  static SuiteNote? fromJson(Object? j) {
    if (j case {
      'id': final String id,
      'title': final String title,
      'text': final String text,
      'at': final String at,
    }) {
      final when = DateTime.tryParse(at);
      return when == null
          ? null
          : SuiteNote(id: id, title: title, text: text, at: when.toLocal(), isAnswer: j['answer'] == true);
    }
    return null;
  }
}

/// The notes on Home, newest first, in Brahma's encrypted local settings.
class SuiteNotes extends AsyncNotifier<List<SuiteNote>> {
  static const _key = 'suite.notes.v1';

  /// So many ordinary notes, and as many answers. The oldest go first when
  /// there are more.
  static const maxNotes = 20;

  /// An answer from an AI can be long; the rest is cut and marked.
  static const maxText = 6000;

  Future<void> _queue = Future<void>.value();
  int _count = 0;

  @override
  Future<List<SuiteNote>> build() async {
    final raw = await ref.watch(coreSessionProvider).db.localSetting(_key);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final j = jsonDecode(raw);
      return j is List ? _newest(j.map(SuiteNote.fromJson).nonNulls) : const [];
    } on FormatException {
      return const [];
    }
  }

  static List<SuiteNote> _newest(Iterable<SuiteNote> all) {
    var notes = 0, answers = 0;
    return [
      for (final n in all)
        if ((n.isAnswer ? ++answers : ++notes) <= maxNotes) n,
    ];
  }

  Future<void> _change(List<SuiteNote> Function(List<SuiteNote> now) change) {
    final run = _queue.then((_) async {
      final next = change(state.value ?? await future);
      await ref
          .read(coreSessionProvider)
          .db
          .setLocalSetting(_key, jsonEncode([for (final n in next) n.toJson()]));
      if (ref.mounted) state = AsyncData(next);
    });
    _queue = run.then<void>((_) {}, onError: (_) {});
    return run;
  }

  Future<void> add(String title, String text, {bool isAnswer = false}) {
    final at = ref.read(learnClockProvider)();
    final kept = text.length > maxText ? '${text.substring(0, maxText)}…' : text;
    final note = SuiteNote(
      id: '${at.microsecondsSinceEpoch}-${_count++}',
      title: title,
      text: hideSecret(kept),
      at: at,
      isAnswer: isAnswer,
    );
    return _change((now) => _newest([note, ...now]));
  }

  Future<void> remove(String id) => _change(
    (now) => [
      for (final n in now)
        if (n.id != id) n,
    ],
  );

  Future<void> clear() => _change((_) => const []);
}

final suiteNotesProvider = AsyncNotifierProvider<SuiteNotes, List<SuiteNote>>(SuiteNotes.new);
