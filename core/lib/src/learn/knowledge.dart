import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

import 'observation.dart';

/// What sort of thing is known. A like and a dislike are two answers to the
/// same question, so they contradict each other.
enum KnowledgeKind {
  like('Likes'),
  dislike('Dislikes'),
  fact('Facts'),
  habit('Habits'),
  correction('Corrections'),
  word('Personal words');

  const KnowledgeKind(this.label);
  final String label;

  String get _group => switch (this) {
    dislike => like.name,
    // Both give the answer to a question: "receipt category" is Groceries.
    habit => fact.name,
    _ => name,
  };

  static KnowledgeKind? named(Object? name) => values.where((k) => k.name == name).firstOrNull;
}

/// How much one piece of [LearnEvidence] says.
enum LearnStrength {
  weak(start: 0.2, step: 0.15),
  normal(start: 0.3, step: 0.25),

  /// The user answered a direct question, e.g. took or refused a suggestion.
  strong(start: 0.5, step: 0.4);

  const LearnStrength({required this.start, required this.step});
  final double start, step;
}

/// One sign that something is true of the user, or not.
class LearnEvidence {
  const LearnEvidence({
    required this.kind,
    required this.topic,
    required this.sentence,
    required this.source,
    required this.at,
    required this.id,
    this.value = '',
    this.supports = true,
    this.strength = LearnStrength.normal,
    this.sensitivity = Sensitivity.normal,
  });

  final KnowledgeKind kind;

  /// What it is about, e.g. "receipt category".
  final String topic;

  /// The answer, e.g. "Groceries". Two answers to one topic contradict.
  final String value;

  /// The plain sentence the user will read.
  final String sentence;

  /// Where it came from, e.g. "artha".
  final String source;
  final DateTime at;

  /// The event behind it. The same event never counts twice, and never
  /// brings back something the user deleted.
  final String id;

  /// False when this speaks against the item.
  final bool supports;
  final LearnStrength strength;
  final Sensitivity sensitivity;
}

/// One thing Brahma knows, as a plain sentence.
class KnowledgeItem {
  const KnowledgeItem({
    required this.id,
    required this.kind,
    required this.topic,
    required this.value,
    required this.sentence,
    required this.source,
    required this.stated,
    required this.confidence,
    required this.confirmed,
    required this.firstSeen,
    required this.lastSeen,
    this.allowOnline = false,
    this.personal = false,
    this.evidence = const [],
  });

  final String id;
  final KnowledgeKind kind;
  final String topic, value, sentence, source;

  /// The user wrote or edited this. It never fades, and nothing inferred can
  /// change it.
  final bool stated;

  /// 0 to 1, as it was at [lastSeen]; see [confidenceAt].
  final double confidence;

  /// How many times it was seen.
  final int confirmed;
  final DateTime firstSeen, lastSeen;

  /// The user said this one may be sent to an online AI.
  final bool allowOnline;
  final bool personal;

  /// Marks of the latest events behind it (hashes, never their content).
  final List<String> evidence;

  /// Confidence now: a guess keeps it for 30 days, then halves every 30 days
  /// for each time it was confirmed (up to a year).
  double confidenceAt(DateTime now) {
    if (stated) return 1;
    final idle = now.difference(lastSeen).inHours / 24 - 30;
    if (idle <= 0) return confidence;
    return confidence * pow(0.5, idle / (30 * confirmed.clamp(1, 12)));
  }

  /// Too old or too unsure to show or use. It is kept, so one wrong clock
  /// reading loses nothing, and comes back when it is seen again.
  bool isFaded(DateTime now) => confidenceAt(now) < _forget;

  /// Whether this and [other] cannot both be true.
  bool _contradicts(KnowledgeItem other) {
    if (id == other.id) return false;
    final sameTopic = normalised(topic) == normalised(other.topic);
    if (kind == other.kind) return sameTopic;
    if (kind._group == other.kind._group) {
      if (kind._group == KnowledgeKind.like.name) return sameTopic;
      return sameTopic &&
          value.isNotEmpty &&
          other.value.isNotEmpty &&
          normalised(value) != normalised(other.value);
    }
    return _refuses(other) || other._refuses(this);
  }

  /// A dislike of exactly what [other] says the user picks.
  bool _refuses(KnowledgeItem other) {
    if (kind != KnowledgeKind.dislike || other.kind._group != KnowledgeKind.fact.name) return false;
    final what = normalised(topic), pick = normalised(other.value);
    return pick.isNotEmpty && (what == pick || what == '$pick for ${normalised(other.topic)}');
  }

  /// Sure enough to act on or to tell an AI.
  bool isReliable(DateTime now) => confidenceAt(now) >= reliable;

  static const reliable = 0.5, _forget = 0.1, _most = 0.95, _maxEvidence = 12;

  KnowledgeItem _with({
    double? confidence,
    int? confirmed,
    DateTime? lastSeen,
    bool? allowOnline,
    bool? personal,
    List<String>? evidence,
  }) => KnowledgeItem(
    id: id,
    kind: kind,
    topic: topic,
    value: value,
    sentence: sentence,
    source: source,
    stated: stated,
    confidence: confidence ?? this.confidence,
    confirmed: confirmed ?? this.confirmed,
    firstSeen: firstSeen,
    lastSeen: lastSeen ?? this.lastSeen,
    allowOnline: allowOnline ?? this.allowOnline,
    personal: personal ?? this.personal,
    evidence: evidence ?? this.evidence,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'kind': kind.name,
    'topic': topic,
    if (value.isNotEmpty) 'value': value,
    'sentence': sentence,
    'source': source,
    if (stated) 'stated': true,
    'confidence': confidence,
    'confirmed': confirmed,
    'firstSeen': firstSeen.toUtc().toIso8601String(),
    'lastSeen': lastSeen.toUtc().toIso8601String(),
    if (allowOnline) 'online': true,
    if (personal) 'personal': true,
    if (evidence.isNotEmpty) 'evidence': evidence,
  };

  /// Null for anything damaged, so one bad item never costs the others.
  static KnowledgeItem? fromJson(Object? j) {
    if (j is! Map) return null;
    final kind = KnowledgeKind.named(j['kind']);
    final topic = j['topic'], sentence = j['sentence'], confidence = j['confidence'];
    final first = _time(j['firstSeen']), last = _time(j['lastSeen']);
    if (kind == null || topic is! String || topic.isEmpty || sentence is! String || sentence.isEmpty) {
      return null;
    }
    if (confidence is! num || !confidence.isFinite || first == null || last == null) return null;
    final value = j['value'] is String ? j['value'] as String : '';
    final confirmed = j['confirmed'];
    return KnowledgeItem(
      id: knowledgeId(kind, topic, value),
      kind: kind,
      topic: clip(topic, maxTopic),
      value: clip(value, maxTopic),
      sentence: clip(sentence, maxSentence),
      source: j['source'] is String ? clip(j['source'] as String, Observation.maxName) : '',
      stated: j['stated'] == true,
      confidence: confidence.toDouble().clamp(0, 1),
      confirmed: confirmed is int && confirmed > 0 ? confirmed : 1,
      firstSeen: first,
      lastSeen: last,
      allowOnline: j['online'] == true,
      personal: j['personal'] == true,
      evidence: _strings(j['evidence']).take(_maxEvidence).toList(),
    );
  }

  static const maxSentence = 240, maxTopic = 120;
}

DateTime? _time(Object? v) => v is String ? DateTime.tryParse(v)?.toLocal() : null;
List<String> _strings(Object? v) => v is List ? v.whereType<String>().toList() : const [];

final _marks = RegExp(r'''[\s.,;:!?"'()\[\]<>_/\\-]+''');

/// Lower case, without punctuation: how topics, values and options compare.
String normalised(String s) => s.toLowerCase().replaceAll(_marks, ' ').trim();

/// Names one event. Two sources may both have an event "12".
String eventMark(String source, String kind, String id) => hashMark(jsonEncode([source, kind, id]));

String hashMark(String s) => sha256.convert(utf8.encode(s)).toString().substring(0, 24);

/// The same knowledge always has the same id, whoever reports it.
String knowledgeId(KnowledgeKind kind, String topic, String value) =>
    hashMark(jsonEncode([kind.name, normalised(topic), normalised(value)]));

final _apostrophe = RegExp('[\u2018\u2019\u02bc]');
final _preference = RegExp(
  r"^(?:i|the user|user)?\s*(?:really |also |always )?"
  r"(do not|don't|dont|does not|doesn't|never)?\s*(?:really )?"
  r'(like|likes|love|loves|prefer|prefers|enjoy|enjoys|dislike|dislikes|hate|hates|avoid|avoids)\s+(.+)$',
  caseSensitive: false,
);

/// Reads "I don't like tea" as a dislike of "tea", so the user can write a
/// plain sentence and have it work.
({KnowledgeKind kind, String topic})? readPreference(String sentence) {
  final m = _preference.firstMatch(sentence.trim().replaceAll(_apostrophe, "'"));
  if (m == null) return null;
  final against = switch (m[2]!.toLowerCase()[0]) {
    'd' || 'h' || 'a' => true,
    _ => false,
  };
  final kind = against != (m[1] != null) ? KnowledgeKind.dislike : KnowledgeKind.like;
  return (kind: kind, topic: m[3]!.replaceFirst(RegExp(r'[.!]+$'), ''));
}

/// False for a clock that has plainly lost its time (an empty battery gives
/// 1970): then no saved time is corrected to it.
bool isPlausibleTime(DateTime now) => now.year >= 2026;

/// What became of one piece of evidence.
enum LearnOutcome {
  learned,
  confirmed,
  weakened,
  paused,
  secret,
  deleted,
  repeated,
  outranked,
  full,
  nothing,
}

/// Everything known, with the rules for changing it. Immutable; the store
/// saves each new one.
class Knowledge {
  const Knowledge({
    this.items = const [],
    this.forgotten = const [],
    this.counted = const [],
    this.forgottenUntil,
    this.forgottenAt,
  });

  final List<KnowledgeItem> items;

  /// Marks of deleted items and the events behind them, newest first. Only
  /// hashes: what the user deleted is really gone.
  final List<String> forgotten;

  /// Marks of the latest events that counted, each with its item, newest
  /// first: the same event never counts twice, also after a restart.
  final List<String> counted;

  /// After "delete all": nothing that happened before this is learned. It
  /// never moves to an earlier time.
  final DateTime? forgottenUntil;

  /// Set when [forgottenUntil] turned out to be ahead of the clock, which was
  /// wrong then or is now: the time that was noticed. Until the clock gets
  /// to [forgottenUntil], what happens after this can be learned.
  final DateTime? forgottenAt;

  static const maxItems = 500, maxForgotten = 4000, maxCounted = 1000;

  KnowledgeItem? byId(String id) => items.where((i) => i.id == id).firstOrNull;

  /// The items worth showing and using at [now].
  List<KnowledgeItem> visible(DateTime now) => [
    for (final i in items)
      if (!i.isFaded(now)) i,
  ];

  /// Items whose sentence, topic or source has every word of [query]; with
  /// [now] only those that have not faded.
  List<KnowledgeItem> search(String query, {DateTime? now}) {
    final words = normalised(query).split(' ').where((w) => w.isNotEmpty);
    return [
      for (final i in now == null ? items : visible(now))
        if (normalised('${i.sentence} ${i.topic} ${i.value} ${i.kind.label} ${i.source}') case final all
            when words.every(all.contains))
          i,
    ];
  }

  /// What an event's mark starts with in [forgotten], to tell it from an
  /// item's.
  static const _event = 'e:';

  /// At most [maxForgotten], newest first. The marks of events go before
  /// those of items: an item's alone keeps it from being learned again.
  static List<String> _mostImportant(Iterable<String> marks) {
    var room = maxForgotten - marks.where((m) => !m.startsWith(_event)).length;
    return [
      for (final m in marks)
        if (!m.startsWith(_event) || room-- > 0) m,
    ].take(maxForgotten).toList();
  }

  Knowledge _copy({
    List<KnowledgeItem>? items,
    List<String>? forgotten,
    List<String>? counted,
    DateTime? forgottenAt,
  }) => Knowledge(
    items: items ?? this.items,
    forgotten: _mostImportant(forgotten ?? this.forgotten),
    counted: (counted ?? this.counted).take(maxCounted).toList(),
    forgottenUntil: forgottenUntil,
    forgottenAt: forgottenAt ?? this.forgottenAt,
  );

  /// This with dates ahead of the clock brought back to [now]: they were
  /// saved while it was wrong, and would keep a guess fresh until then.
  Knowledge settled(DateTime now) {
    if (!isPlausibleTime(now) || !items.any((i) => i.lastSeen.isAfter(now))) return this;
    return _copy(
      items: [
        for (final i in items)
          if (i.lastSeen.isAfter(now)) i._with(lastSeen: now) else i,
      ],
    );
  }

  /// Whether something that happened at [at] is from before "delete all".
  bool _isForgotten(DateTime at, DateTime now) {
    final until = forgottenUntil, noticed = forgottenAt;
    if (until == null || at.isAfter(until)) return false;
    if (noticed == null || !until.isAfter(now) || !isPlausibleTime(now)) return true;
    return !at.isAfter(noticed) || at.isAfter(now);
  }

  /// The state after [e], and what was done with it.
  (Knowledge, LearnOutcome) learn(LearnEvidence e, {required DateTime now}) {
    // "Delete all" was pressed while the clock was ahead, or it is behind
    // now. Without this nothing could be learned until the clock gets there.
    if (forgottenUntil case final until?
        when until.isAfter(now) &&
            isPlausibleTime(now) &&
            (forgottenAt == null || forgottenAt!.isAfter(now))) {
      return _copy(forgottenAt: now.subtract(const Duration(microseconds: 1)))._learn(e, now);
    }
    return _learn(e, now);
  }

  (Knowledge, LearnOutcome) _learn(LearnEvidence e, DateTime now) {
    final topic = oneLine(e.topic, KnowledgeItem.maxTopic), value = oneLine(e.value, KnowledgeItem.maxTopic);
    final sentence = oneLine(e.sentence, KnowledgeItem.maxSentence);
    if (normalised(topic).isEmpty || sentence.isEmpty) return (this, LearnOutcome.nothing);
    // The whole of what was sent, before anything was cut off the end.
    if (e.sensitivity == Sensitivity.secret || anyLooksSecret(e.topic, e.value, [e.sentence])) {
      return (this, LearnOutcome.secret);
    }
    final id = knowledgeId(e.kind, topic, value), mark = eventMark(e.source, e.kind.name, e.id);
    if (forgotten.contains(id) || forgotten.contains('$_event$mark') || _isForgotten(e.at, now)) {
      return (this, LearnOutcome.deleted);
    }
    final current = items;
    final same = byId(id);
    // An item keeps only its latest events; the marks of all are longer.
    final once = hashMark('$mark $id');
    if (counted.contains(once) || (same?.evidence.contains(mark) ?? false)) {
      return (this, LearnOutcome.repeated);
    }
    final marks = [mark, ...?same?.evidence].take(KnowledgeItem._maxEvidence).toList();
    // Reports can arrive late or out of order, and clocks can be wrong.
    final at = e.at.isAfter(now) ? now : e.at;
    DateTime latest(KnowledgeItem i) =>
        at.isAfter(i.lastSeen) || (i.lastSeen.isAfter(now) && isPlausibleTime(now)) ? at : i.lastSeen;

    if (!e.supports) {
      if (same == null) return (this, LearnOutcome.nothing);
      if (same.stated) return (this, LearnOutcome.outranked);
      final weaker = _weaker(same, marks);
      return (_replace(current, same, weaker)._counting(once), LearnOutcome.weakened);
    }

    final fresh = KnowledgeItem(
      id: id,
      kind: e.kind,
      topic: topic,
      value: value,
      sentence: sentence,
      source: oneLine(e.source, Observation.maxName),
      stated: false,
      confidence: e.strength.start,
      confirmed: 1,
      firstSeen: at,
      lastSeen: at,
      personal: e.sensitivity == Sensitivity.personal,
      evidence: marks,
    );
    if (!(same?.stated ?? false) && current.any((i) => i.stated && i._contradicts(fresh))) {
      return (this, LearnOutcome.outranked);
    }
    // Between guesses only other answers of the same kind count against each
    // other; a refusal already weakens the habit by itself.
    final against = [
      for (final i in current)
        if (!i.stated &&
            i._contradicts(fresh) &&
            (i.kind == e.kind ||
                const {KnowledgeKind.like, KnowledgeKind.dislike}.containsAll([i.kind, e.kind])))
          i,
    ];
    if (same != null) {
      final was = same.confidenceAt(now), faded = same.isFaded(now);
      final more = was + (1 - was) * e.strength.step;
      final item = same._with(
        confidence: same.stated ? 1 : min(faded ? max(more, e.strength.start) : more, KnowledgeItem._most),
        confirmed: same.confirmed + 1,
        lastSeen: latest(same),
        personal: same.personal || e.sensitivity == Sensitivity.personal,
        evidence: marks,
      );
      return (
        _weakenAll(current, against)._replaceIn(same, item)._counting(once),
        faded ? LearnOutcome.learned : LearnOutcome.confirmed,
      );
    }
    final next = _weakenAll(current, against);
    final room = _makeRoom(next.items, now);
    if (room == null) return (this, LearnOutcome.full);
    return (_copy(items: [fresh, ...room])._counting(once), LearnOutcome.learned);
  }

  Knowledge _counting(String once) => _copy(counted: [once, ...counted]);

  /// The date stays: it says when this was last seen to be true.
  static KnowledgeItem _weaker(KnowledgeItem i, List<String> marks) =>
      i._with(confidence: i.confidence * 0.6, evidence: marks);

  /// What is dropped here was spoken against too often. The clock has no say
  /// in it.
  Knowledge _weakenAll(List<KnowledgeItem> current, List<KnowledgeItem> against) => _copy(
    items: [
      for (final i in current)
        if (!against.contains(i))
          i
        else if (_weaker(i, i.evidence) case final w when w.confidence >= KnowledgeItem._forget)
          w,
    ],
  );

  Knowledge _replace(List<KnowledgeItem> current, KnowledgeItem old, KnowledgeItem item) => _copy(
    items: [
      for (final i in current)
        if (i.id != old.id) i else if (item.confidence >= KnowledgeItem._forget) item,
    ],
  );

  Knowledge _replaceIn(KnowledgeItem old, KnowledgeItem item) => _replace(items, old, item);

  /// [current] with room for one more: the weakest guess goes first, the
  /// longest unseen when equal. Null when only the user's own words are left,
  /// which are never dropped.
  static List<KnowledgeItem>? _makeRoom(List<KnowledgeItem> current, DateTime now) {
    if (current.length < maxItems) return current;
    final guesses = current.where((i) => !i.stated).toList()
      ..sort((a, b) {
        final c = a.confidenceAt(now).compareTo(b.confidenceAt(now));
        return c != 0 ? c : a.lastSeen.compareTo(b.lastSeen);
      });
    final drop = guesses.take(current.length - maxItems + 1).map((i) => i.id).toSet();
    if (current.length - drop.length >= maxItems) return null;
    return [
      for (final i in current)
        if (!drop.contains(i.id)) i,
    ];
  }

  /// Adds what the user says about themselves. It replaces anything that
  /// contradicts it, and lifts an earlier deletion of the same thing.
  Knowledge state(
    KnowledgeKind kind,
    String sentence, {
    String topic = '',
    String value = '',
    String source = 'you',
    bool personal = false,
    required DateTime now,
  }) {
    final said = oneLine(sentence, KnowledgeItem.maxSentence);
    if (said.isEmpty) throw const LearnException('Write a sentence first.');
    if (anyLooksSecret(topic, value, [sentence])) {
      throw const LearnException(
        'That looks like a password, card number or key, so it is not kept here. Use a password manager for it.',
      );
    }
    var about = oneLine(topic, KnowledgeItem.maxTopic);
    if (normalised(about).isEmpty) {
      about = clip(said, KnowledgeItem.maxTopic);
      if (kind == KnowledgeKind.like || kind == KnowledgeKind.dislike) {
        if (readPreference(said) case final read?) {
          kind = read.kind;
          about = clip(read.topic, KnowledgeItem.maxTopic);
        }
      }
    }
    if (normalised(about).isEmpty) throw const LearnException('Write a sentence with words in it.');
    final answer = oneLine(value, KnowledgeItem.maxTopic);
    final id = knowledgeId(kind, about, answer);
    final same = byId(id);
    final item = KnowledgeItem(
      id: id,
      kind: kind,
      topic: about,
      value: answer,
      sentence: said,
      source: oneLine(source, Observation.maxName),
      stated: true,
      confidence: 1,
      confirmed: (same?.confirmed ?? 0) + 1,
      firstSeen: same?.firstSeen ?? now,
      lastSeen: now,
      // Allowing a sentence online says nothing about a different sentence.
      allowOnline: same != null && same.sentence == said && same.allowOnline,
      personal: personal || (same?.personal ?? false),
      evidence: same?.evidence ?? const [],
    );
    // The user's own earlier words go only when they answer the same
    // question; guesses go whenever they cannot be true any more.
    final others = [
      for (final i in items)
        if (i.id != id && !(i._contradicts(item) && (!i.stated || i.kind._group == kind._group))) i,
    ];
    final room = _makeRoom(others, now);
    if (room == null) {
      throw const LearnException('Brahma already keeps $maxItems things you wrote. Delete some first.');
    }
    return _copy(
      items: [item, ...room],
      forgotten: [
        for (final f in forgotten)
          if (f != id) f,
      ],
    );
  }

  /// Replaces item [id] with the user's own wording. The old version counts
  /// as deleted, so it is not learned again. Pass [topic] and [value] when the
  /// user changed those too; a like or dislike is read from the sentence.
  Knowledge edit(
    String id,
    String sentence, {
    KnowledgeKind? kind,
    String? topic,
    String? value,
    required DateTime now,
  }) {
    final old = byId(id);
    if (old == null) throw const LearnException('That item is no longer here.');
    final unchanged = oneLine(sentence, KnowledgeItem.maxSentence) == old.sentence;
    // Facts and habits stay about the same thing, so new guesses about it
    // cannot appear next to the user's words.
    final about =
        topic ??
        switch (old.kind) {
          KnowledgeKind.like || KnowledgeKind.dislike || KnowledgeKind.word => unchanged ? old.topic : '',
          _ => old.topic,
        };
    final answer = value ?? (unchanged ? old.value : '');
    final next = delete(id)
        .state(kind ?? old.kind, sentence, topic: about, value: answer, personal: old.personal, now: now);
    if (!unchanged || !old.allowOnline) return next;
    return next.setOnline(next.items.first.id, true);
  }

  Knowledge delete(String id) {
    final gone = byId(id);
    if (gone == null) return this;
    return _copy(
      items: [
        for (final i in items)
          if (i.id != id) i,
      ],
      forgotten: {gone.id, for (final mark in gone.evidence) '$_event$mark', ...forgotten}.toList(),
    );
  }

  Knowledge deleteAll({required DateTime now}) {
    final until = forgottenUntil, ahead = until != null && until.isAfter(now);
    return Knowledge(
      forgotten: _mostImportant({for (final i in items) i.id, ...forgotten}),
      forgottenUntil: ahead ? until : now,
      forgottenAt: ahead && isPlausibleTime(now) ? now : null,
    );
  }

  /// Lets item [id] be sent to an online AI, or not.
  Knowledge setOnline(String id, bool allowed) =>
      _copy(items: [for (final i in items) i.id == id ? i._with(allowOnline: allowed) : i]);

  Map<String, Object?> toJson() => {
    'items': [for (final i in items) i.toJson()],
    'counted': counted,
    ..._deletions,
  };
  Map<String, Object?> get _deletions => {
    'forgotten': forgotten,
    if (forgottenUntil != null) 'forgottenUntil': forgottenUntil!.toUtc().toIso8601String(),
    if (forgottenAt != null) 'forgottenAt': forgottenAt!.toUtc().toIso8601String(),
  };

  /// The two halves the store saves apart, so damage to one leaves the other.
  String get encodedItems => jsonEncode({
    'items': [for (final i in items) i.toJson()],
    'counted': counted,
  });
  String get encodedForgotten => jsonEncode(_deletions);

  /// This with the deletions from [raw]. When some cannot be read, nothing
  /// from before [now] is learned: better to miss something than to bring
  /// back what the user deleted.
  ({Knowledge knowledge, bool damaged}) withForgotten(String raw, {required DateTime now}) {
    Object? j;
    try {
      j = jsonDecode(raw);
    } on FormatException {
      // Counts as damaged below.
    }
    final saved = j is Map ? j['forgotten'] : null, until = j is Map ? j['forgottenUntil'] : null;
    final marks = _strings(saved), time = _time(until);
    final damaged = saved is! List || marks.length < saved.length || (until != null && time == null);
    final all = _mostImportant({...marks, ...forgotten});
    return (
      knowledge: Knowledge(
        // Saving was cut off halfway through a deletion. What the user says
        // again lifts its mark before it is saved, so this never drops that.
        items: [
          for (final i in items)
            if (!all.contains(i.id)) i,
        ],
        forgotten: all,
        counted: counted,
        forgottenUntil: damaged && (time == null || time.isBefore(now)) ? now : time,
        forgottenAt: damaged ? null : _time(j is Map ? j['forgottenAt'] : null),
      ),
      damaged: damaged,
    );
  }

  /// Reads what can be read. [damaged] is true when something could not.
  static ({Knowledge knowledge, bool damaged}) parse(String? raw) {
    if (raw == null || raw.isEmpty) return (knowledge: const Knowledge(), damaged: false);
    final Object? j;
    try {
      j = jsonDecode(raw);
    } on FormatException {
      return (knowledge: const Knowledge(), damaged: true);
    }
    if (j is! Map || j['items'] is! List) return (knowledge: const Knowledge(), damaged: true);
    final saved = j['items'] as List;
    final items = <String, KnowledgeItem>{};
    for (final item in saved.map(KnowledgeItem.fromJson).nonNulls) {
      items.putIfAbsent(item.id, () => item);
    }
    return (
      knowledge: Knowledge(
        items: items.values.take(maxItems).toList(),
        forgotten: _mostImportant(_strings(j['forgotten'])),
        counted: _strings(j['counted']).take(maxCounted).toList(),
        forgottenUntil: _time(j['forgottenUntil']),
        forgottenAt: _time(j['forgottenAt']),
      ),
      damaged: items.length < saved.length,
    );
  }

  /// A copy for the user to keep, as readable JSON. Deleted things are not in it.
  String export({required DateTime now}) => const JsonEncoder.withIndent('  ').convert({
    'format': 'brahma-knowledge/v1',
    'exportedAt': now.toUtc().toIso8601String(),
    'items': [
      for (final i in items)
        {
          'kind': i.kind.name,
          'sentence': i.sentence,
          'topic': i.topic,
          if (i.value.isNotEmpty) 'value': i.value,
          'from': i.source,
          'youSaidSo': i.stated,
          'confidence': double.parse(i.confidenceAt(now).toStringAsFixed(2)),
          'timesConfirmed': i.confirmed,
          'firstSeen': i.firstSeen.toUtc().toIso8601String(),
          'lastSeen': i.lastSeen.toUtc().toIso8601String(),
        },
    ],
  });
}

/// The evidence in [o], if it teaches anything: only what the user did
/// themselves, and only the kinds in [ObservationKinds].
List<LearnEvidence> evidenceFrom(Observation o) {
  if (!o.byUser || o.sensitivity == Sensitivity.secret) return const [];
  final topic = oneLine(o.facts['topic'] ?? '', KnowledgeItem.maxTopic);
  final value = oneLine(o.facts['value'] ?? '', KnowledgeItem.maxTopic);
  if (topic.isEmpty || o.factLooksSecret('topic') || o.factLooksSecret('value')) return const [];
  LearnEvidence say(KnowledgeKind kind, String sentence, {String value = ''}) => LearnEvidence(
    kind: kind,
    topic: o.facts['topic']!,
    value: value.isEmpty ? '' : o.facts['value']!,
    sentence: sentence,
    source: o.source,
    at: o.at,
    id: o.id,
    sensitivity: o.sensitivity,
  );
  return switch (o.kind) {
    ObservationKinds.like => [say(KnowledgeKind.like, 'Likes $topic')],
    ObservationKinds.dislike => [say(KnowledgeKind.dislike, 'Dislikes $topic')],
    ObservationKinds.word => [say(KnowledgeKind.word, 'Uses the word "$topic"')],
    ObservationKinds.choice when value.isNotEmpty => [
      say(KnowledgeKind.habit, 'Usually picks $value for $topic', value: value),
    ],
    ObservationKinds.correction when value.isNotEmpty => [
      say(KnowledgeKind.correction, 'Changes "$topic" to "$value"', value: value),
    ],
    _ => const [],
  };
}
