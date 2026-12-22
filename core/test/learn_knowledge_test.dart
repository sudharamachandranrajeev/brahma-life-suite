import 'dart:convert';

import 'package:brahma_core/brahma_core.dart';
import 'package:flutter_test/flutter_test.dart';

import 'learn_support.dart';

final _start = DateTime(2026, 6, 1, 9);
var _events = 0;

LearnEvidence _picks(
  String value, {
  DateTime? at,
  String? id,
  bool supports = true,
  String topic = 'category',
}) => LearnEvidence(
  kind: KnowledgeKind.habit,
  topic: topic,
  value: value,
  sentence: 'Usually picks $value for $topic',
  source: 'artha',
  at: at ?? _start,
  id: id ?? 'event ${_events++}',
  supports: supports,
);

Knowledge _learn(Knowledge k, List<LearnEvidence> all, {DateTime? now}) =>
    all.fold(k, (k, e) => k.learn(e, now: now ?? _start).$1);

void main() {
  group('confidence', () {
    test('rises with repeated evidence and counts each event once', () {
      var k = _learn(const Knowledge(), [_picks('Groceries', id: 'a')]);
      expect(k.items.single.confidence, 0.3);
      expect(k.items.single.isReliable(_start), isFalse);
      final (again, outcome) = k.learn(_picks('Groceries', id: 'a'), now: _start);
      expect(outcome, LearnOutcome.repeated);
      expect(again.items.single.confirmed, 1);
      k = _learn(k, [_picks('groceries'), _picks('Groceries')]);
      expect(k.items.single.confirmed, 3);
      expect(k.items.single.isReliable(_start), isTrue);
      k = _learn(k, [for (var i = 0; i < 40; i++) _picks('Groceries')]);
      expect(k.items.single.confidence, lessThanOrEqualTo(0.95));
    });

    test('falls when contradicted, and drops out in the end', () {
      var k = _learn(const Knowledge(), [_picks('Groceries'), _picks('Groceries')]);
      final before = k.items.single.confidence;
      k = _learn(k, [_picks('Rent')]);
      expect(k.items.firstWhere((i) => i.value == 'Groceries').confidence, lessThan(before));
      k = _learn(k, [for (var i = 0; i < 5; i++) _picks('Rent')]);
      expect(k.items.single.value, 'Rent');
      k = _learn(k, [for (var i = 0; i < 6; i++) _picks('Rent', supports: false)]);
      expect(k.items, isEmpty);
    });

    test('like and dislike contradict each other', () {
      LearnEvidence say(KnowledgeKind kind) => LearnEvidence(
        kind: kind,
        topic: 'tea',
        sentence: '${kind.label} tea',
        source: 'x',
        at: _start,
        id: '${kind.name}${_events++}',
      );
      final k = _learn(const Knowledge(), [say(KnowledgeKind.like), say(KnowledgeKind.dislike)]);
      expect(k.items.firstWhere((i) => i.kind == KnowledgeKind.like).confidence, closeTo(0.18, 0.001));
    });

    test('old unconfirmed guesses fade; confirmed ones last longer; the user\'s words stay', () {
      var k = _learn(const Knowledge(), [
        _picks('Once', topic: 'one'),
        for (var i = 0; i < 6; i++) _picks('Often', topic: 'two'),
      ]);
      k = k.state(KnowledgeKind.fact, 'I live near the sea', now: _start);
      KnowledgeItem of(String topic) => k.items.firstWhere((i) => i.topic == topic);
      final soon = _start.add(const Duration(days: 20)), later = _start.add(const Duration(days: 100));
      expect(of('one').confidenceAt(soon), of('one').confidence);
      expect(of('one').confidenceAt(later), lessThan(0.1));
      expect(of('two').confidenceAt(later), greaterThan(0.5));
      expect(k.items.firstWhere((i) => i.stated).confidenceAt(later), 1);
      // The faded one is hidden, not erased.
      k = _learn(k, [_picks('New', topic: 'three', at: later)], now: later);
      expect(k.visible(later).map((i) => i.topic), isNot(contains('one')));
      expect(k.items.map((i) => i.topic), contains('one'));
    });
  });

  group('the user\'s own words', () {
    test('win over earlier and later guesses', () {
      var k = _learn(const Knowledge(), [for (var i = 0; i < 8; i++) _picks('Groceries')]);
      k = k.state(
        KnowledgeKind.habit,
        'I put food under Household',
        topic: 'category',
        value: 'Household',
        now: _start,
      );
      expect(k.items.single.value, 'Household');
      final (after, outcome) = k.learn(_picks('Groceries'), now: _start);
      expect(outcome, LearnOutcome.outranked);
      expect(after.items.single.stated, isTrue);
      expect(k.learn(_picks('Household', supports: false), now: _start).$2, LearnOutcome.outranked);
    });

    test('plain sentences are read as likes and dislikes', () {
      expect(readPreference('I like green tea.'), (kind: KnowledgeKind.like, topic: 'green tea'));
      expect(readPreference("I don't like coffee"), (kind: KnowledgeKind.dislike, topic: 'coffee'));
      expect(readPreference('Hates long meetings'), (kind: KnowledgeKind.dislike, topic: 'long meetings'));
      expect(readPreference('Tea is a drink'), isNull);
      final k = const Knowledge().state(KnowledgeKind.like, 'I do not like coffee', now: _start);
      expect(k.items.single.kind, KnowledgeKind.dislike);
      expect(k.items.single.topic, 'coffee');
    });

    test('an edit replaces the guess, outranks new ones and the old wording stays gone', () {
      var k = _learn(const Knowledge(), [_picks('Groceries', id: 'g')]);
      k = k.edit(k.items.single.id, 'I decide the category each time', now: _start);
      expect(k.items.single.stated, isTrue);
      expect(k.items.single.sentence, 'I decide the category each time');
      expect(k.learn(_picks('Groceries'), now: _start).$2, LearnOutcome.deleted);
      expect(k.learn(_picks('Rent'), now: _start).$2, LearnOutcome.outranked);
    });

    test('allowing one sentence online does not carry over to different words', () {
      var k = const Knowledge().state(KnowledgeKind.like, 'I like tea', now: _start);
      k = k.setOnline(k.items.single.id, true);
      expect(k.edit(k.items.single.id, 'I like tea', now: _start).items.single.allowOnline, isTrue);
      expect(k.edit(k.items.single.id, 'I like tea in bed', now: _start).items.single.allowOnline, isFalse);
    });
  });

  test('a full store drops the weakest guess, never the user\'s words', () {
    var k = const Knowledge().state(KnowledgeKind.fact, 'I am careful with money', now: _start);
    k = _learn(k, [for (var i = 0; i < Knowledge.maxItems - 1; i++) _picks('v', topic: 'topic $i')]);
    k = _learn(k, [_picks('v', topic: 'topic 0')]);
    expect(k.items, hasLength(Knowledge.maxItems));
    // "topic 1" is now the weakest seen longest ago.
    final later = _start.add(const Duration(days: 1));
    k = _learn(k, [
      for (var i = 2; i < Knowledge.maxItems - 1; i++) _picks('v', topic: 'topic $i', at: later),
      _picks('v', topic: 'new', at: later),
    ], now: later);
    expect(k.items, hasLength(Knowledge.maxItems));
    final topics = {for (final i in k.items) i.topic};
    expect(topics, containsAll(['new', 'topic 0', 'I am careful with money']));
    expect(topics, isNot(contains('topic 1')));

    var mine = const Knowledge();
    for (var i = 0; i < Knowledge.maxItems; i++) {
      mine = mine.state(KnowledgeKind.fact, 'Fact number $i', now: _start);
    }
    expect(mine.learn(_picks('x'), now: _start).$2, LearnOutcome.full);
    expect(() => mine.state(KnowledgeKind.fact, 'One more', now: _start), throwsA(isA<LearnException>()));
  });

  group('secrets', () {
    test('are recognised', () {
      for (final s in [
        'my password is swordfish',
        'Password: hunter2',
        'password hunter2',
        'the PIN is 4821',
        'your verification code is 482913',
        'card 4111 1111 1111 1111',
        'pay with 4111-1111-1111-1111 12/27 123',
        'number 4111 1111 1111 1111 1227',
        'AKIAIOSFODNN7EXAMPLE',
        'use sk-abcdefgh12345678 here',
        'Bearer abcdef.123456',
        'https://me:pa55@example.com/x',
        'eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxIn0.abc',
        '-----BEGIN PRIVATE KEY-----',
        'Hunter2!x9',
        'x7Kp2mQ9',
        'recovery key: anything',
        VaultCrypto.newRecoveryKey(),
        VaultCrypto.newRecoveryKey().replaceAll('-', ' '),
        VaultCrypto.newRecoveryKey().replaceAll('-', ''),
        VaultCrypto.newRecoveryKey().toLowerCase(),
        'pass\u200bword: hunter2',
      ]) {
        expect(looksLikeSecret(s), isTrue, reason: s);
      }
    });

    test('are not seen in ordinary text', () {
      for (final s in [
        'Usually picks Groceries for receipt category',
        'Meeting on 2026-06-01 at 09:30 in room 12',
        'I like well-known long-term plans',
        'Invoice 20261 for 1,250.00',
        'receipt_2026_12_22_final.pdf',
        'https://example.com/a/page',
        'Works at Acme since 2019',
        'Uses the word "Udyoga"',
        'iPhone15 case',
      ]) {
        expect(looksLikeSecret(s), isFalse, reason: s);
      }
    });

    test('are never kept, wherever they hide', () {
      final long = '${'a' * 200} password: hunter2';
      for (final e in [
        _picks('4111 1111 1111 1111'),
        _picks('hunter', topic: 'password'),
        _picks('x', topic: long),
        LearnEvidence(
          kind: KnowledgeKind.fact,
          topic: 't',
          sentence: 'fine',
          source: 'x',
          at: _start,
          id: 's',
          sensitivity: Sensitivity.secret,
        ),
      ]) {
        final (k, outcome) = const Knowledge().learn(e, now: _start);
        expect(outcome, LearnOutcome.secret);
        expect(k.items, isEmpty);
      }
      expect(
        () => const Knowledge().state(KnowledgeKind.fact, 'My password is hunter2', now: _start),
        throwsA(isA<LearnException>()),
      );
    });
  });

  group('deleting', () {
    test('the same evidence never brings an item back, but the user can', () {
      var k = _learn(const Knowledge(), [_picks('Groceries', id: 'a'), _picks('Groceries', id: 'b')]);
      k = k.delete(k.items.single.id);
      expect(k.items, isEmpty);
      expect(jsonEncode(k.toJson()), isNot(contains('Groceries')));
      expect(k.learn(_picks('Groceries', id: 'a'), now: _start).$2, LearnOutcome.deleted);
      // Worded another way, from the same event.
      expect(
        k
            .learn(
              _picks('Groceries!', topic: 'kind of receipt', id: 'b'),
              now: _start,
            )
            .$2,
        LearnOutcome.deleted,
      );
      expect(k.learn(_picks('Groceries'), now: _start).$2, LearnOutcome.deleted);
      k = k.state(KnowledgeKind.habit, 'Groceries, yes', topic: 'category', value: 'Groceries', now: _start);
      expect(k.items.single.stated, isTrue);
    });

    test('delete all also covers events that happened before it', () {
      final k = _learn(const Knowledge(), [_picks('Groceries')]).deleteAll(now: _start);
      expect(k.items, isEmpty);
      expect(k.learn(_picks('Rent'), now: _start).$2, LearnOutcome.deleted);
      final later = _start.add(const Duration(hours: 1));
      expect(k.learn(_picks('Rent', at: later), now: later).$2, LearnOutcome.learned);
      expect(k.learn(_picks('Groceries', at: later), now: later).$2, LearnOutcome.deleted);
    });
  });

  test('only what the user did teaches anything', () {
    Observation seen({required bool byUser, String kind = ObservationKinds.like}) => Observation(
      source: 'screen',
      kind: kind,
      text: 'The user likes tea',
      facts: const {'topic': 'tea'},
      at: _start,
      byUser: byUser,
    );
    expect(evidenceFrom(seen(byUser: false)), isEmpty);
    expect(evidenceFrom(seen(byUser: true, kind: 'text')), isEmpty);
    expect(evidenceFrom(seen(byUser: true)).single.sentence, 'Likes tea');
  });

  test('observations are cut to size', () {
    final o = Observation(
      source: 'x' * 500,
      kind: 'text',
      text: '${'a' * 3999}\u{1F600}',
      facts: {for (var i = 0; i < 50; i++) 'k$i': 'v' * 900},
      at: _start,
    );
    expect(o.text, hasLength(3999)); // No half emoji.
    expect(o.facts, hasLength(Observation.maxFacts));
    expect(o.facts['k0'], hasLength(Observation.maxFact));
    expect(o.source, hasLength(Observation.maxName));
  });

  group('store', () {
    test('keeps everything over a restart, and works on its own settings only', () async {
      final db = MemorySettings(), clock = TestClock(_start);
      final a = learnContainer(db, clock).read(knowledgeProvider.notifier);
      await a.remember(KnowledgeKind.like, 'I like tea');
      expect(await a.learn(_picks('Groceries')), LearnOutcome.learned);
      await a.setOnline((await _state(a)).items.last.id, true);
      final b = learnContainer(db, clock);
      final items = (await b.read(knowledgeProvider.future)).items;
      expect([for (final i in items) i.sentence], ['Usually picks Groceries for category', 'I like tea']);
      expect(items.last.allowOnline, isTrue);
      expect(items.last.stated, isTrue);
      expect(items.first.lastSeen, _start);
      expect(db.settings.keys, everyElement(startsWith('learn.')));
    });

    test('the switch is on by default, stops learning, and survives damage', () async {
      final db = MemorySettings(), clock = TestClock(_start);
      final store = learnContainer(db, clock).read(knowledgeProvider.notifier);
      expect((await _state(store)).learning, isTrue);
      await store.setLearning(false);
      expect(await store.learn(_picks('Groceries')), LearnOutcome.paused);
      await store.remember(KnowledgeKind.like, 'I like tea');
      expect((await _state(store)).items, hasLength(1));
      db.settings['learn.knowledge.v1'] = '{"items":[{"kind":';
      final after = await learnContainer(db, clock).read(knowledgeProvider.future);
      expect(after.learning, isFalse);
      expect(after.items, isEmpty);
      expect(after.damaged, isTrue);
      expect(jsonDecode(db.settings['learn.knowledge.v1.damaged']!), ['{"items":[{"kind":']);
    });

    test('one damaged item does not cost the others', () async {
      final db = MemorySettings(), clock = TestClock(_start);
      final store = learnContainer(db, clock).read(knowledgeProvider.notifier);
      await store.remember(KnowledgeKind.like, 'I like tea');
      final saved = jsonDecode(db.settings['learn.knowledge.v1']!) as Map<String, Object?>;
      (saved['items']! as List).addAll([
        7,
        {'kind': 'like', 'topic': 'x'},
        {'kind': 'nope'},
      ]);
      db.settings['learn.knowledge.v1'] = jsonEncode(saved);
      final after = await learnContainer(db, clock).read(knowledgeProvider.future);
      expect(after.items.single.sentence, 'I like tea');
      expect(after.damaged, isTrue);
      for (final bad in ['[]', '3', '"x"', '{"items":4}', 'not json']) {
        db.settings['learn.knowledge.v1'] = bad;
        expect((await learnContainer(db, clock).read(knowledgeProvider.future)).items, isEmpty);
      }
    });

    test('search, export and delete all', () async {
      final db = MemorySettings(), clock = TestClock(_start);
      final store = learnContainer(db, clock).read(knowledgeProvider.notifier);
      await store.remember(KnowledgeKind.like, 'I like green tea');
      await store.remember(KnowledgeKind.fact, 'I work nights');
      expect((await _state(store)).knowledge.search('TEA green').single.topic, 'green tea');
      expect((await _state(store)).knowledge.search(''), hasLength(2));
      final export = jsonDecode(await store.export()) as Map<String, Object?>;
      expect(export['items'], hasLength(2));
      await store.deleteAll();
      expect((await _state(store)).items, isEmpty);
      expect(db.settings.values.join(), isNot(contains('tea')));
    });

    test('changes made at the same time all count, and a failed save changes nothing', () async {
      final db = MemorySettings(), clock = TestClock(_start);
      final store = learnContainer(db, clock).read(knowledgeProvider.notifier);
      await Future.wait([for (var i = 0; i < 5; i++) store.remember(KnowledgeKind.fact, 'Fact number $i')]);
      expect((await _state(store)).items, hasLength(5));
      db.failWrites = true;
      await expectLater(store.remember(KnowledgeKind.fact, 'Another'), throwsStateError);
      expect((await _state(store)).items, hasLength(5));
      db.failWrites = false;
      await store.remember(KnowledgeKind.fact, 'Another');
      expect((await _state(store)).items, hasLength(6));
    });

    test('answers to a suggestion teach: yes, changed and no', () async {
      final db = MemorySettings(), clock = TestClock(_start);
      final store = learnContainer(db, clock).read(knowledgeProvider.notifier);
      Future<void> answer(String? chosen, String id) =>
          store.recordChoice(topic: 'category', suggested: 'Food', chosen: chosen, source: 'artha', id: id);
      List<String> order(Knowledge k) => [
        for (final r in rankOptions(k, ['Food', 'Rent'], label: (s) => s, topic: 'category', now: _start))
          r.option,
      ];
      await answer(null, '1');
      final refused = (await _state(store)).knowledge;
      expect(refused.items.single.sentence, 'Does not want Food for category');
      expect(order(refused), ['Rent', 'Food']);
      await answer('Food', '2');
      await answer('Food', '3');
      expect(order((await _state(store)).knowledge), ['Food', 'Rent']);
      await answer('Rent', '4');
      await answer('Rent', '5');
      expect(order((await _state(store)).knowledge), ['Rent', 'Food']);
    });
  });

  group('using it', () {
    test('ranks by likes, dislikes and habits, and keeps the order otherwise', () {
      var k = const Knowledge();
      List<String> rank(List<String> options, [String topic = '']) => [
        for (final r in rankOptions(k, options, label: (s) => s, topic: topic, now: _start)) r.option,
      ];
      expect(rank(['b', 'a', 'c']), ['b', 'a', 'c']);
      expect(bestOption(k, ['b', 'a'], label: (s) => s, now: _start), isNull);
      k = k.state(KnowledgeKind.like, 'I like tea', now: _start);
      k = k.state(KnowledgeKind.dislike, 'I hate coffee', now: _start);
      expect(rank(['Coffee shop', 'Steam room', 'Green tea']), ['Green tea', 'Steam room', 'Coffee shop']);
      final best = bestOption(k, ['Water', 'Green tea'], label: (s) => s, now: _start);
      expect(best!.option, 'Green tea');
      expect(best.because.single.sentence, 'I like tea');
      k = _learn(k, [for (var i = 0; i < 4; i++) _picks('Rent')]);
      expect(rank(['Food', 'Rent'], 'Category'), ['Rent', 'Food']);
      expect(rank(['Food', 'Rent'], 'colour'), ['Food', 'Rent']);
    });

    test('an online AI gets only what the user allowed', () {
      var k = const Knowledge()
          .state(KnowledgeKind.like, 'I like tea', now: _start)
          .state(KnowledgeKind.fact, 'I work nights', now: _start);
      k = _learn(k, [_picks('Groceries')]); // Still a guess: stays out.
      const local = HelpAiSetup(via: HelpAi.local, model: 'm');
      const online = HelpAiSetup(via: HelpAi.gemini);
      KnowledgeContext ask(HelpAiSetup s, [String q = '']) =>
          contextForAi(k, setup: s, question: q, now: _start, confirmed: LocalAi.of(local));
      expect(ask(local).used, hasLength(2));
      expect(ask(local).text, isNot(contains('Groceries')));
      expect(ask(local, 'Which tea?').used.first.topic, 'tea');
      expect(ask(online).text, isEmpty);
      expect(ask(online).heldBack, 2);
      k = k.setOnline(k.items.firstWhere((i) => i.topic == 'tea').id, true);
      expect(ask(online).used.single.topic, 'tea');
      expect(ask(online).heldBack, 1);
    });

    test('what counts as online', () {
      for (final via in HelpAi.values.where((v) => v != HelpAi.local)) {
        expect(isOnlineAi(HelpAiSetup(via: via)), isTrue);
      }
      bool online(String base, [String model = 'm']) =>
          isOnlineAi(HelpAiSetup(via: HelpAi.local, base: base, model: model));
      // Local servers can pass questions on, so each waits for a yes.
      expect(online(''), isTrue);
      expect(online('http://192.168.1.5:1234/v1'), isTrue);
      expect(online('https://ai.example.com/v1'), isTrue);
      expect(online('http://192.168.1.5.example.com/v1'), isTrue);
      expect(online('nonsense'), isTrue);
      expect(online('', 'gpt-oss:120b-cloud'), isTrue);
    });

    test('the context keeps to its size', () {
      var k = const Knowledge();
      for (var i = 0; i < 60; i++) {
        k = k.state(KnowledgeKind.fact, 'Fact number $i ${'long ' * 20}', now: _start);
      }
      const setup = HelpAiSetup(via: HelpAi.gemini);
      for (final i in k.items) {
        k = k.setOnline(i.id, true);
      }
      for (final max in [0, 50, 200, 700, 5000]) {
        final c = contextForAi(k, setup: setup, now: _start, maxChars: max);
        expect(c.text.length, lessThanOrEqualTo(max));
        expect(c.used.length, lessThanOrEqualTo(12));
      }
    });

    test('the store follows the chosen AI', () async {
      final db = MemorySettings(), clock = TestClock(_start);
      db.settings['ai.help'] = '{"via":"gemini"}';
      final store = learnContainer(db, clock).read(knowledgeProvider.notifier);
      await store.remember(KnowledgeKind.like, 'I like tea');
      expect((await store.contextFor('tea?')).text, isEmpty);
      db.settings['ai.help'] = '{"via":"local"}';
      final local = learnContainer(db, clock).read(knowledgeProvider.notifier);
      final first = await local.contextFor('tea?');
      expect(first.text, isEmpty);
      await local.confirmLocalAi(first.unconfirmed!);
      expect((await local.contextFor('tea?')).text, contains('- I like tea'));
    });
  });
}

Future<KnowledgeState> _state(KnowledgeStore store) async {
  // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
  return store.state.value ?? await store.future;
}
