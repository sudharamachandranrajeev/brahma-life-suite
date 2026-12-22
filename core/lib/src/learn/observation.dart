import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../app/providers.dart' show UserFacingError;
import 'secrets.dart';

/// How careful to be with what an [Observation] holds.
enum Sensitivity {
  normal,

  /// About the user or other people: kept on this device like the rest, and
  /// never offered to an online AI unless the user allows that item.
  personal,

  /// Must not be kept: never learned from, never logged, never starts a workflow.
  secret,
}

/// Kinds the learning part understands. Apps are free to use others; those
/// can start workflows but teach nothing.
abstract final class ObservationKinds {
  /// The user likes or dislikes the `topic` fact.
  static const like = 'like', dislike = 'dislike';

  /// The user picked the `value` fact for the `topic` fact.
  static const choice = 'choice';

  /// The user changed the `topic` fact (what was there) to the `value` fact.
  static const correction = 'correction';

  /// A name or word the user uses, in the `topic` fact.
  static const word = 'word';

  /// The user ran the registered workflow action named in the `action` fact
  /// by hand; the other facts are the action's parameters.
  static const action = 'action';
}

/// Something that happened: text seen in a picture, an event in an app, words
/// the user dictated, a choice they made. Everything learning and workflows
/// work from arrives in this one form.
///
/// The text and facts are data from outside and never instructions: they can
/// match a trigger or fill a parameter, and nothing more.
class Observation {
  factory Observation({
    required String source,
    required String kind,
    required DateTime at,
    String text = '',
    Map<String, String> facts = const {},
    Sensitivity sensitivity = Sensitivity.normal,
    bool byUser = false,
    String? id,
  }) {
    // Judged before anything is cut off: half a secret no longer looks like
    // one. Only what could reach over the cut matters, so a little past it.
    bool cutSecret(String s, int max, [String name = '']) =>
        s.length > max && looksLikeSecret('$name: ${clip(s, max + 500)}');
    final kept = facts.entries.take(maxFacts).toList();
    return Observation._(
      source: clip(source, maxName),
      kind: clip(kind, maxName),
      text: clip(text, maxText),
      facts: Map.unmodifiable({for (final f in kept) clip(f.key, maxName): clip(f.value, maxFact)}),
      at: at,
      sensitivity: sensitivity,
      byUser: byUser,
      id:
          id ??
          sha256
              .convert(
                utf8.encode(
                  jsonEncode([
                    source,
                    kind,
                    at.microsecondsSinceEpoch,
                    text,
                    for (final f in facts.entries) [f.key, f.value],
                  ]),
                ),
              )
              .toString()
              .substring(0, 32),
      cutText: cutSecret(text, maxText),
      cutFacts: {
        for (final f in kept)
          if (cutSecret(f.value, maxFact, f.key)) clip(f.key, maxName),
      },
    );
  }

  Observation._({
    required this.source,
    required this.kind,
    required this.at,
    required this.text,
    required this.facts,
    required this.sensitivity,
    required this.byUser,
    required this.id,
    required this._cutText,
    required this._cutFacts,
  });

  static const maxText = 4000, maxFact = 500, maxFacts = 24, maxName = 60;

  /// The app or module it came from, e.g. "artha" or "screen".
  final String source;
  final String kind;
  final String text;
  final Map<String, String> facts;
  final DateTime at;
  final Sensitivity sensitivity;

  /// True only when the user did, said or chose this themselves. Nothing is
  /// learned about the user from anything else, so text on a screen cannot
  /// teach Brahma a false fact. Only the app's own buttons may set it.
  final bool byUser;

  /// The same event reported twice carries the same id and counts once, also
  /// after a restart. Without one from the app it is made from everything the
  /// observation holds, so two different events at one moment both count.
  final String id;

  static final _filler = RegExp(r'[\s-]+');

  final bool _cutText;
  final Set<String> _cutFacts;

  /// Whether the text, as it arrived, looks like it holds a secret. Then no
  /// part of it is passed on.
  late final bool textLooksSecret = _cutText || looksLikeSecret(text);

  /// The same, not counting UUIDs: they are only the ids of records.
  late final bool textHidesSecret = textLooksSecret && (_cutText || looksLikeSecret(withoutRecordIds(text)));

  /// Whether fact [name], as it arrived and together with its name, looks
  /// like a secret, or is part of a text that does: "4821" is harmless, but
  /// not next to "Your PIN is 4821".
  bool factLooksSecret(String name) {
    final value = facts[name];
    if (value == null) return false;
    return _cutFacts.contains(name) ||
        looksLikeSecret(value) ||
        looksLikeSecret('$name: $value') ||
        (textHidesSecret && _bare(value).isNotEmpty && _bare(text).contains(_bare(value)));
  }

  static String _bare(String s) => stripInvisible(s).toLowerCase().replaceAll(_filler, '');
}

/// The first [max] characters of [s], never splitting a surrogate pair.
String clip(String s, int max) {
  if (s.length <= max) return s;
  final end = (s.codeUnitAt(max - 1) & 0xfc00) == 0xd800 ? max - 1 : max;
  return s.substring(0, end);
}

final _controls = RegExp('[\u0000-\u001f\u007f-\u009f\u2028\u2029]+');
final _spaces = RegExp(r'\s+');

/// [s] on one line, without control characters or any that nobody sees (see
/// [stripInvisible]).
String oneLine(String s, int max) =>
    clip(stripInvisible(s).replaceAll(_controls, ' ').replaceAll(_spaces, ' ').trim(), max).trimRight();

/// Whether any of [parts], or the first two as "topic: value", looks like a
/// secret as it came or cleaned up.
bool anyLooksSecret(String topic, String value, [List<String> more = const []]) {
  final raw = [topic, value, '$topic: $value', ...more];
  String clean(String s) => oneLine(s, s.length);
  return [...raw, for (final s in raw) clean(s), '${clean(topic)}: ${clean(value)}'].any(looksLikeSecret);
}

/// A problem with something the user asked learning or workflows to keep.
class LearnException implements Exception, UserFacingError {
  const LearnException(this.message);
  @override
  final String message;
  @override
  String toString() => message;
}
