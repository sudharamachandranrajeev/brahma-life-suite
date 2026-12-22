import 'dart:convert';

import 'package:brahma_core/brahma_core.dart';
import 'package:flutter_test/flutter_test.dart';

import 'learn_secret_examples.dart';
import 'learn_support.dart';

var _events = 0;

LearnEvidence _says(
  KnowledgeKind kind,
  String topic, {
  String value = '',
  DateTime? at,
  String? id,
  LearnStrength strength = LearnStrength.normal,
}) => LearnEvidence(
  kind: kind,
  topic: topic,
  value: value,
  sentence: 'About $topic: $value',
  source: 'artha',
  at: at ?? monday,
  id: id ?? 'e${_events++}',
  strength: strength,
);

KnowledgeStore _store(MemorySettings db, TestClock clock) =>
    learnContainer(db, clock).read(knowledgeProvider.notifier);

const _uuid = '3f2504e0-4f89-41d3-9a0c-0305e82c3301';

void main() {
  group('a local AI', () {
    const here = HelpAiSetup(via: HelpAi.local, base: 'http://localhost:1234/v1', model: 'm');

    test('counts as online until exactly that address and model is confirmed', () {
      final yes = LocalAi.of(here);
      expect(isOnlineAi(here), isTrue);
      expect(isOnlineAi(here, confirmed: yes), isFalse);
      for (final other in const [
        HelpAiSetup(via: HelpAi.local, base: 'http://localhost:1235/v1', model: 'm'),
        HelpAiSetup(via: HelpAi.local, base: 'http://localhost:1234/v1', model: 'n'),
      ]) {
        expect(isOnlineAi(other, confirmed: yes), isTrue);
      }
    });

    test('that is plainly online cannot be confirmed', () {
      for (final s in const [
        HelpAiSetup(via: HelpAi.local, base: 'https://ai.example.com/v1', model: 'm'),
        HelpAiSetup(via: HelpAi.local, base: 'http://localhost:11434/v1', model: 'big:120b-Cloud'),
        HelpAiSetup(via: HelpAi.gemini),
      ]) {
        expect(LocalAi.of(s), isNull);
        expect(isOnlineAi(s, confirmed: LocalAi(s.effectiveBase, s.effectiveModel)), isTrue);
      }
    });

    test('is asked about once, again after a change, and the yes can be taken back', () async {
      final db = MemorySettings(), clock = TestClock(monday);
      void use(String model) => db.settings['ai.help'] = jsonEncode({'via': 'local', 'model': model});
      Future<LocalAi?> question() async {
        final c = learnContainer(db, clock);
        await c.read(helpAiProvider.future);
        await c.read(knowledgeProvider.future);
        return c.read(localAiQuestionProvider);
      }

      use('m');
      final store = _store(db, clock);
      await store.remember(KnowledgeKind.like, 'I like tea');
      final asked = (await question())!;
      expect(asked.model, 'm');
      final held = await store.contextFor('tea');
      expect((held.text, held.heldBack, held.unconfirmed), ('', 1, asked));
      await expectLater(
        store.confirmLocalAi(const LocalAi('http://localhost:1', 'm')),
        throwsA(isA<LearnException>()),
      );
      await store.confirmLocalAi(asked);
      expect((await store.contextFor('tea')).used, hasLength(1));
      expect(await question(), isNull);
      use('other');
      expect((await question())!.model, 'other');
      expect((await _store(db, clock).contextFor('tea')).text, isEmpty);
      use('m');
      expect(await question(), isNull);
      await _store(db, clock).forgetLocalAi();
      expect(await question(), asked);
    });
  });

  group('secrets', () {
    test('are told from harmless sentences, whatever the wording', () {
      final wrong = [
        for (final s in mustRefuse)
          if (!looksLikeSecret(s)) 'missed: $s',
        for (final s in mustAllow)
          if (looksLikeSecret(s)) 'taken for a secret: $s',
      ];
      expect(wrong, isEmpty);
    });

    test('are looked for in long runs without spaces in no time', () {
      const n = 20000;
      for (final long in [
        'x${'=' * n}x',
        'x${'\u0928\u092e' * (n ~/ 2)}7',
        'x${'\u4e2d\u6587' * (n ~/ 2)}7',
        'x${'\u3042\u304b' * (n ~/ 2)}7',
        '${'password-' * (n ~/ 9)} y',
      ]) {
        final watch = Stopwatch()..start();
        looksLikeSecret(long);
        // It took minutes or, for the last, seconds; now under 0.1.
        expect(watch.elapsedMilliseconds, lessThan(1500), reason: long.substring(0, 12));
      }
    });

    test('are not hidden by characters nobody sees', () {
      for (final hidden in [
        '\u00ad',
        '\u061c',
        '\u200b',
        '\u202e',
        '\u{e0041}',
        '\u{e007f}',
        '\u034f',
        '\u180e',
        '\ufe0f',
        '\u{e0101}',
      ]) {
        expect(looksLikeSecret('4111 11${hidden}11 1111 1111'), isTrue);
        expect(looksLikeSecret('pass${hidden}word: hunter2'), isTrue);
        expect(noteParam.check('te${hidden}a'), 'tea');
      }
    });

    test('a card number next to dates is still caught', () {
      expect(looksLikeSecret('2026-01-05 4111 1111 1111 1111 2026-02-05'), isTrue);
    });

    test('an id parameter takes a UUID, free text does not', () {
      const uuid = _uuid;
      const id = ActionParam(id: 'record', label: 'Receipt', type: ParamType.id);
      expect(id.check(uuid), uuid);
      expect(id.check('receipt_12'), 'receipt_12');
      for (final bad in ['two words', '../x', 'a' * 65, 'x7Kp2mQ9']) {
        expect(() => id.check(bad), throwsA(isA<LearnException>()), reason: bad);
      }
      expect(looksLikeSecret('take $uuid'), isTrue);
      expect(() => noteParam.check(uuid), throwsA(isA<LearnException>()));
      const key = ActionParam(id: 'k', label: 'Secret', type: ParamType.id);
      expect(() => key.check(uuid), throwsA(isA<LearnException>()));
      const pass = ActionParam(id: 'p', label: 'Pass', type: ParamType.id);
      expect(pass.check(uuid), uuid);
      expect(const ActionParam(id: 'p', label: 'Pass').check('Monday'), 'Monday');
    });

    test('a secret that starts before the cut and ends after it is still seen', () {
      final o = Observation(
        source: 's',
        kind: 'k',
        at: monday,
        text: '${'word ' * 797}my key 4111 1111 1111 1111',
        facts: {'note': '${'word ' * 97}4111 1111 1111 1111', 'pin': '4821', 'ok': '4821'},
      );
      expect(looksLikeSecret(o.text), isFalse);
      expect(o.textLooksSecret, isTrue);
      expect(o.factLooksSecret('note'), isTrue);
      expect(o.factLooksSecret('pin'), isTrue);
      expect(o.factLooksSecret('ok'), isFalse);
    });
  });

  test('a fact is refused when the text it came with gives it away', () {
    Observation seen(String text, String fact) =>
        Observation(source: 's', kind: 'k', at: monday, text: text, facts: {'n': fact});
    expect(seen('Your PIN is 4821', '4821').factLooksSecret('n'), isTrue);
    expect(seen('Your code: 482-913', '482 913').factLooksSecret('n'), isTrue);
    expect(seen('Your PIN is 4821', 'Tesco').factLooksSecret('n'), isFalse);
    expect(seen('Table for 4821', '4821').factLooksSecret('n'), isFalse);
    // A record's id is no reason to refuse the rest.
    expect(seen('Saved $_uuid from Tesco', 'Tesco').factLooksSecret('n'), isFalse);
  });

  test('nothing spread over gaps, or over a topic and its value, is learned', () {
    for (final gap in ['  ', '\t', '\n', '\r\n', ' \u00ad']) {
      final card = List.filled(3, '1111').fold('4111', (a, b) => '$a$gap$b');
      for (final (topic, value, sentence) in [
        ('card', card, 'fine'),
        (card, '', 'fine'),
        ('card', '', 'pay with $card'),
      ]) {
        final e = LearnEvidence(
          kind: KnowledgeKind.fact,
          topic: topic,
          value: value,
          sentence: sentence,
          source: 'x',
          at: monday,
          id: 'gap',
        );
        final reason = jsonEncode([topic, value, sentence]);
        expect(const Knowledge().learn(e, now: monday).$2, LearnOutcome.secret, reason: reason);
        expect(
          () =>
              const Knowledge().state(KnowledgeKind.fact, sentence, topic: topic, value: value, now: monday),
          throwsA(isA<LearnException>()),
          reason: reason,
        );
      }
    }
  });

  test('a full list of deletions gives up the marks of events first', () {
    var k = const Knowledge();
    for (var i = 0; i < 40; i++) {
      final e = LearnEvidence(
        kind: KnowledgeKind.like,
        topic: 'old $i',
        sentence: 'Likes old $i',
        source: 'vani',
        at: monday,
        id: 'old $i',
      );
      k = k.learn(e, now: monday).$1;
      k = k.delete(k.items.single.id);
    }
    // Many more events than there is room for.
    final marks = [for (var i = 0; i < Knowledge.maxForgotten; i++) 'e:$i'];
    final saved = jsonEncode({
      'forgotten': [...marks, ...k.forgotten],
    });
    k = const Knowledge().withForgotten(saved, now: monday).knowledge;
    expect(k.forgotten, hasLength(Knowledge.maxForgotten));
    for (var i = 0; i < 40; i++) {
      final e = LearnEvidence(
        kind: KnowledgeKind.like,
        topic: 'old $i',
        sentence: 'Likes old $i',
        source: 'vani',
        at: monday,
        id: 'new $i',
      );
      expect(k.learn(e, now: monday).$2, LearnOutcome.deleted, reason: '$i');
    }
  });

  test('one event counts once, however many came since and over a restart', () async {
    final db = MemorySettings(), clock = TestClock(monday);
    var store = _store(db, clock);
    for (var i = 0; i < 20; i++) {
      await store.learn(_says(KnowledgeKind.habit, 'drink', value: 'Tea', id: 'event $i'));
    }
    store = _store(db, clock);
    expect(
      await store.learn(_says(KnowledgeKind.habit, 'drink', value: 'Tea', id: 'event 0')),
      LearnOutcome.repeated,
    );
    // The same id from another app is another event.
    final other = LearnEvidence(
      kind: KnowledgeKind.habit,
      topic: 'drink',
      value: 'Tea',
      sentence: 'Picks tea',
      source: 'vidya',
      at: monday,
      id: 'event 0',
    );
    expect(await store.learn(other), LearnOutcome.confirmed);
  });

  test('one repeated action counts once, also after a restart', () async {
    final db = MemorySettings();
    Observation did(String id) => Observation(
      source: 'app',
      kind: ObservationKinds.action,
      facts: {'action': 't.save', 'note': 'x'},
      at: monday,
      byUser: true,
      id: id,
    );
    for (var i = 0; i < 3; i++) {
      await Rig(db: db).container.read(learningProvider).report(did('one'));
    }
    Future<int> count() async =>
        (await Rig(db: db).container.read(workflowHabitsProvider.future)).counting.single.count;
    expect(await count(), 1);
    await Rig(db: db).container.read(learningProvider).report(did('two'));
    expect(await count(), 2);
  });

  group('a wrong clock', () {
    final far = DateTime(2031), later = monday.add(const Duration(days: 1));

    test('hides old guesses and erases none', () {
      var k = const Knowledge().learn(_says(KnowledgeKind.habit, 'a', value: 'x'), now: monday).$1;
      k = k
          .learn(
            _says(KnowledgeKind.habit, 'b', value: 'y', at: far),
            now: far,
          )
          .$1;
      expect(k.visible(far).map((i) => i.topic), ['b']);
      expect(k.items, hasLength(2));
      expect(k.visible(monday), hasLength(2));
    });

    test('ahead does not keep an item fresh for years', () {
      var k = const Knowledge()
          .learn(
            _says(KnowledgeKind.habit, 'a', value: 'x', at: far),
            now: far,
          )
          .$1;
      k = k.learn(_says(KnowledgeKind.habit, 'a', value: 'x'), now: monday).$1;
      expect(k.items.single.lastSeen, monday);
    });

    test('at "delete all" does not block learning until then', () {
      var k = const Knowledge().deleteAll(now: far);
      final (next, outcome) = k.learn(_says(KnowledgeKind.like, 'tea', at: later), now: later);
      expect(outcome, LearnOutcome.learned);
      k = next;
      expect(k.learn(_says(KnowledgeKind.like, 'jam'), now: later).$2, LearnOutcome.deleted);
    });

    test('never moves "delete all" to an earlier time', () {
      final june = DateTime(2026, 6, 1), january = DateTime(2026, 1, 10);
      Knowledge all(Knowledge k) => k.withForgotten(k.encodedForgotten, now: january).knowledge;
      var k = const Knowledge().deleteAll(now: june);
      // The clock falls back, and learning still works meanwhile.
      final (next, outcome) = k.learn(_says(KnowledgeKind.like, 'jam', at: january), now: january);
      expect(outcome, LearnOutcome.learned);
      expect(next.forgottenUntil, june);
      k = all(next);
      expect(
        k.learn(_says(KnowledgeKind.like, 'pie', at: DateTime(2026, 3)), now: january).$2,
        LearnOutcome.deleted,
      );
      // Then it is right again: what came before the deletion stays out.
      final july = DateTime(2026, 7);
      expect(
        k.learn(_says(KnowledgeKind.like, 'tea', at: DateTime(2026, 3)), now: july).$2,
        LearnOutcome.deleted,
      );
      expect(k.learn(_says(KnowledgeKind.like, 'tea', at: july), now: july).$2, LearnOutcome.learned);
      expect(k.deleteAll(now: january).forgottenUntil, june);
      expect(
        const Knowledge()
            .withForgotten('{"forgotten":3,"forgottenUntil":"2031-01-01"}', now: june)
            .knowledge
            .forgottenUntil,
        DateTime.parse('2031-01-01'),
      );
    });

    test('is corrected in saved dates when they are read', () async {
      final db = MemorySettings();
      await _store(db, TestClock(far)).learn(_says(KnowledgeKind.like, 'tea', at: far));
      final state = await _store(db, TestClock(monday)).future;
      expect(state.knowledge.items.single.lastSeen, monday);
      final lost = await _store(db, TestClock(DateTime(1970))).future;
      expect(lost.knowledge.items.single.lastSeen, far);
    });

    test('that lost its time altogether changes no dates', () {
      final empty = DateTime(1970);
      final k = const Knowledge().deleteAll(now: monday);
      expect(k.learn(_says(KnowledgeKind.like, 'tea', at: empty), now: empty).$1.forgottenUntil, monday);
    });
  });

  test('a faded item can be seen apart, and comes back when confirmed', () async {
    final db = MemorySettings(), clock = TestClock(monday);
    final c = learnContainer(db, clock), store = c.read(knowledgeProvider.notifier);
    await store.learn(_says(KnowledgeKind.like, 'tea', id: 'one'));
    clock.pass(const Duration(days: 200));
    final state = await c.read(knowledgeProvider.future);
    expect(state.items, isEmpty);
    expect(state.faded, hasLength(1));
    expect(await store.learn(_says(KnowledgeKind.like, 'tea', at: clock.now)), LearnOutcome.learned);
    expect((await c.read(knowledgeProvider.future)).items.single.confidence, greaterThanOrEqualTo(0.3));
  });

  test('a guess cannot stand against what the user stated, whatever its kind', () {
    var k = const Knowledge()
        .learn(_says(KnowledgeKind.habit, 'drink', value: 'Coffee'), now: monday)
        .$1
        .learn(_says(KnowledgeKind.habit, 'category', value: 'Rent'), now: monday)
        .$1;
    k = k.state(KnowledgeKind.dislike, 'I do not like coffee', now: monday);
    k = k.state(KnowledgeKind.fact, 'Always Food', topic: 'category', value: 'Food', now: monday);
    expect(k.items.every((i) => i.stated), isTrue);
    for (final e in [
      _says(KnowledgeKind.habit, 'drink', value: 'coffee'),
      _says(KnowledgeKind.habit, 'category', value: 'Rent'),
      _says(KnowledgeKind.like, 'coffee'),
    ]) {
      expect(k.learn(e, now: monday).$2, LearnOutcome.outranked, reason: e.sentence);
    }
    expect(
      k.learn(_says(KnowledgeKind.habit, 'category', value: 'Food'), now: monday).$2,
      LearnOutcome.learned,
    );
    expect(k.learn(_says(KnowledgeKind.habit, 'drink', value: 'Tea'), now: monday).$2, LearnOutcome.learned);
  });

  test('curly apostrophes read as a dislike; a pattern ends a line before \\r\\n', () {
    expect(readPreference('I don\u2019t like tea')!.kind, KnowledgeKind.dislike);
    expect(SafePattern(r'^total (?<n>\d+)$').match('hello\r\ntotal 42\r\nbye')!['n'], '42');
    expect(SafePattern(r'^(?<l>b.*)$').match('a\r\nbc\r\nd')!['l'], 'bc');
  });

  group('damage', () {
    test('to the items does not undo a deletion', () async {
      final db = MemorySettings(), clock = TestClock(monday);
      final store = _store(db, clock);
      await store.learn(_says(KnowledgeKind.like, 'tea', id: 'one'));
      await store.delete((await store.future).items.single.id);
      db.settings['learn.knowledge.v1'] = '{"items":[{"kin';
      final after = _store(db, clock);
      expect((await after.future).damaged, isTrue);
      expect(await after.learn(_says(KnowledgeKind.like, 'tea', id: 'one')), LearnOutcome.deleted);
      expect(await after.learn(_says(KnowledgeKind.like, 'tea', id: 'two')), LearnOutcome.deleted);
    });

    test('to the deletions is said, and nothing from before is learned', () async {
      final db = MemorySettings(), clock = TestClock(monday);
      final store = _store(db, clock);
      await store.learn(_says(KnowledgeKind.like, 'tea', id: 'one'));
      await store.remember(KnowledgeKind.like, 'I like jam');
      await store.delete((await store.future).items.last.id);
      clock.pass(const Duration(hours: 1));
      db.settings['learn.forgotten.v1'] = '{"forgotten":["abc';
      final c = learnContainer(db, clock), after = c.read(knowledgeProvider.notifier);
      final state = await after.future;
      expect((state.damaged, state.items.length), (true, 1));
      expect(db.settings['learn.forgotten.v1.damaged'], contains('abc'));
      expect(await after.learn(_says(KnowledgeKind.like, 'tea', id: 'one')), LearnOutcome.deleted);
      clock.pass(const Duration(minutes: 1));
      expect(await after.learn(_says(KnowledgeKind.like, 'pie', at: clock.now)), LearnOutcome.learned);
    });

    test('a deletion cut off halfway still holds', () async {
      final db = MemorySettings(), clock = TestClock(monday);
      final store = _store(db, clock);
      await store.learn(_says(KnowledgeKind.like, 'tea'));
      final before = db.settings['learn.knowledge.v1']!;
      await store.delete((await store.future).items.single.id);
      db.settings['learn.knowledge.v1'] = before; // As if the second write never came.
      expect((await _store(db, clock).future).items, isEmpty);
    });

    test('a deletion cut off halfway holds for the user\'s own words, one or all', () async {
      for (final all in [false, true]) {
        final db = MemorySettings(), clock = TestClock(monday);
        final store = _store(db, clock);
        await store.remember(KnowledgeKind.like, 'I like tea');
        final before = db.settings['learn.knowledge.v1']!;
        await (all ? store.deleteAll() : store.delete((await store.future).items.single.id));
        db.settings['learn.knowledge.v1'] = before;
        final after = _store(db, clock);
        expect((await after.future).items, isEmpty, reason: '$all');
        // Said again it stays.
        await after.remember(KnowledgeKind.like, 'I like tea');
        expect((await _store(db, clock).future).items, hasLength(1));
      }
    });

    test('copies add up, lose what the user deletes, and a failed copy is said', () async {
      final db = MemorySettings(), clock = TestClock(monday);
      final first = _store(db, clock);
      await first.remember(KnowledgeKind.like, 'I like tea');
      await first.remember(KnowledgeKind.like, 'I like teapots');
      final saved = jsonDecode(db.settings['learn.knowledge.v1']!) as Map<String, Object?>;
      (saved['items']! as List).add(7);
      final cutOff = jsonEncode(saved).replaceAll(',7]', '');
      db.settings['learn.knowledge.v1'] = cutOff;
      await _store(db, clock).future;
      await _store(db, clock).future; // The same damage again is one copy.
      db.settings['learn.knowledge.v1'] = jsonEncode(saved);
      final store = _store(db, clock);
      expect((await store.future).damaged, isTrue);
      List<Object?> copies() => jsonDecode(db.settings['learn.knowledge.v1.damaged']!) as List;
      expect(copies(), hasLength(2));
      await store.delete((await store.future).items.firstWhere((i) => i.topic == 'tea').id);
      // The unreadable copy went; the readable one lost only that item.
      expect(copies(), hasLength(1));
      expect(
        copies().single,
        allOf(contains('teapots'), isNot(contains('"tea"')), isNot(contains('like tea"'))),
      );

      db.settings['learn.knowledge.v1'] = 'oops';
      db.failWrites = true;
      final failed = await _store(db, clock).future;
      expect((failed.damaged, failed.notSetAside), (true, true));
    });

    test('to the counts keeps refusals; to the refusals starts counting again', () async {
      final db = MemorySettings();
      db.settings['learn.habits.v1'] = '{"counting":[{"action":';
      db.settings['learn.answered.v1'] = '["refused"]';
      final h = await Rig(db: db).container.read(workflowHabitsProvider.future);
      expect(h.answered, ['refused']);
      expect((h.damaged, h.notSetAside), (true, false));
      expect(db.settings['learn.habits.v1.damaged'], contains('counting'));

      final day = monday.toUtc().toIso8601String();
      db.settings['learn.habits.v1'] = jsonEncode({
        'counting': [
          {
            'action': 't.save', 'source': 'vani', 'kind': 'mail', 'minute': null, 'count': 3, //
            'days': ['2026-06-01'], 'lastSeen': day, 'values': <String, Object?>{},
          },
        ],
      });
      expect((await Rig(db: db).container.read(workflowHabitsProvider.future)).counting, hasLength(1));
      db.settings['learn.answered.v1'] = '["refu';
      final lost = await Rig(db: db).container.read(workflowHabitsProvider.future);
      expect((lost.counting.length, lost.damaged), (0, true));
    });

    test('to the counts and the refusals goes when the user deletes them', () async {
      final db = MemorySettings();
      db.settings['learn.habits.v1'] = '{"counting":[{"action":';
      db.settings['learn.answered.v1'] = '["refu';
      final container = Rig(db: db).container;
      await container.read(workflowHabitsProvider.future);
      expect(db.settings['learn.answered.v1.damaged'], contains('refu'));
      await container.read(workflowHabitsProvider.notifier).forget();
      expect(db.settings['learn.habits.v1.damaged'] ?? '', isNot(contains('counting')));
      expect(db.settings['learn.answered.v1.damaged'] ?? '', isNot(contains('refu')));
      expect((await Rig(db: db).container.read(workflowHabitsProvider.future)).damaged, isFalse);
    });
  });

  test('the default id tells two events at one moment apart', () {
    String id(String text, [Map<String, String> facts = const {}]) =>
        Observation(source: 's', kind: 'k', at: monday, text: text, facts: facts).id;
    expect(id('a'), id('a'));
    expect({
      id('a'),
      id('b'),
      id('a', {'x': '1'}),
      id('a', {'x': '2'}),
    }, hasLength(4));
  });
}
