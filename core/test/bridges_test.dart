import 'package:brahma_core/brahma_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('study progress survives the round trip and the same progress gives the same text', () {
    const p = StudyProgress(
      learning: [
        (
          title: 'Care Certificate',
          kind: 'certification',
          provider: 'Skills for Health',
          finished: '2026-11-03',
        ),
      ],
      skills: [(name: 'SystmOne', category: 'Digital', level: 3)],
    );
    final again = StudyProgress.parse(p.encode());
    expect(again.learning, p.learning);
    expect(again.skills, p.skills);
    expect(again.encode(), p.encode());
  });

  test('damaged or newer progress reads as far as it can, never throws', () {
    for (final text in ['', 'not json', '[]', '{"learning": 3}', '{"skills": [1, "x", {}]}']) {
      final p = StudyProgress.parse(text);
      expect([...p.learning, ...p.skills], isEmpty, reason: text);
    }
    final newer = StudyProgress.parse(
      '{"learning":[{"title":"A","kind":"course","extra":1}],"skills":[{"name":"B","level":"high"}],"badges":[]}',
    );
    expect(newer.learning.single.title, 'A');
    expect(newer.skills.single, (name: 'B', category: '', level: 0));
  });

  test('shared learning notes round-trip and skip damaged entries', () {
    const notes = [
      SharedLearningNote(
        id: 'vidya.1',
        source: 'vidya',
        day: '2026-12-19',
        title: 'Pre-mortem checklist',
        body: 'Ask why the plan failed six months later.',
        tags: ['learned', 'decisions'],
        url: 'https://example.org/post',
        updated: '2026-12-19T01:00:00Z',
      ),
    ];
    final encoded = encodeSharedNotes(notes, source: 'vidya');
    final parsed = parseSharedNotes(encoded);
    expect(parsed, hasLength(1));
    expect(parsed.single.toJson(), notes.single.toJson());
    expect(encodeSharedNotes(parsed, source: 'vidya'), encoded);

    for (final bad in ['', 'not json', '[]', '{"notes": "nope"}']) {
      expect(parseSharedNotes(bad), isEmpty, reason: bad);
    }
    final mixed = parseSharedNotes(
      '{"notes":[{"id":"ok","title":"Valid","tags":["a",1,""],"extra":true},{"id":"","title":"No id"}]}',
    );
    expect(mixed, hasLength(1));
    expect(mixed.single.id, 'ok');
    expect(mixed.single.title, 'Valid');
    expect(mixed.single.tags, ['a']);
  });

  test('today summary round-trips stably and tolerates damaged JSON', () {
    const summary = TodaySummary(
      headline: '2 due today',
      items: [
        (label: 'Daily check-in', detail: 'One line on what you learned', urgent: false),
        (label: 'Interview follow-up', detail: 'Due today', urgent: true),
      ],
    );
    final again = TodaySummary.parse(summary.encode());
    expect(again.headline, summary.headline);
    expect(again.items, summary.items);
    expect(again.encode(), summary.encode());

    for (final bad in ['', 'not json', '[]', '{"items": 5}']) {
      final parsed = TodaySummary.parse(bad);
      expect(parsed.headline, isEmpty);
      expect(parsed.items, isEmpty);
    }
    final partial = TodaySummary.parse('{"headline":"Hi","items":[{"label":"Keep","urgent":"yes"},{}]}');
    expect(partial.items, [(label: 'Keep', detail: '', urgent: false)]);
  });
}
