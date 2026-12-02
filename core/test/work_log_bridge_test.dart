import 'dart:convert';
import 'dart:io';

import 'package:brahma_core/brahma_core.dart';
import 'package:flutter_test/flutter_test.dart';

// The fixture is Sachiva's docs/fixtures/work-log-v1.json, made by a Sachiva
// test from synthetic data. Copy it again when Sachiva changes it.
String fixture() => File('test/fixtures/work-log-v1.json').readAsStringSync();

void main() {
  test('the row id, version and file name match Sachiva', () {
    expect(WorkLog.rowId, 'sachiva.worklog');
    expect(WorkLog.current, 1);
    expect(WorkLog.fileName, 'sachiva-work-log.json');
  });

  test('reads every part of the Sachiva fixture', () {
    final log = WorkLog.parse(fixture());
    expect(log.version, 1);
    expect(log.readable, isTrue);
    expect(log.isEmpty, isFalse);
    expect(log.source, 'sachiva');
    expect(log.asOf, '2026-11-30');
    expect((log.from, log.to), ('2024-12-01', '2026-11-30'));

    expect(log.entries, hasLength(12));
    final first = log.entries.first;
    expect(first.id, 'e0002');
    expect(first.day, '2024-12-01');
    expect(first.activity, 'cancellation_slots');
    expect(first.quantity, 4);
    expect(first.ofTotal, isNull);
    expect(first.unit, 'cancellation slots');
    expect(first.competencies, ['prioritising', 'service', 'pressure']);
    expect(first.ksf, ['core4', 'g5']);
    final partial = log.entries.firstWhere((e) => e.id == 'e0003');
    expect((partial.quantity, partial.ofTotal, partial.polarity), (12.0, 16.0, 'positive'));
    expect(partial.outcome, 'so no RTT breaches');
    final notDone = log.entries.firstWhere((e) => e.id == 'e0010');
    expect(notDone.negated, isTrue);
    expect(notDone.quantity, isNull);
    expect(log.entries.firstWhere((e) => e.id == 'e0011').text, contains('[health number]'));

    expect(log.counts, hasLength(19));
    final year = log.counts.firstWhere(
      (c) =>
          c.period == 'year' &&
          c.key == '2026' &&
          c.activity == 'cancellation_slots' &&
          c.unit == 'cancellation slots',
    );
    expect((year.amount, year.counted, year.times), (42.0, 3, 0));
    expect(log.counts.where((c) => c.unit == null), isNotEmpty);

    expect(log.achievements, hasLength(17));
    expect(log.achievements.first.title, '10 cancellation slots filled');
    expect(log.achievements.first.threshold, 10);
    expect(log.achievements.first.entryText, 'Filled 4 cancellation slots');

    expect(log.gap?.id, 'competency:accuracy');
    expect(log.gap?.since, isNull);
    expect(log.gap?.ksf, isNull);

    final story = log.stories.single;
    expect(story.id, 'story-a');
    expect(story.entryIds, ['e0003', 'e0005']);
    expect(story.situation.first.text, 'There were 16 cancellation slots.');
    expect(story.task, isEmpty);
    expect(story.action.map((s) => s.from), ['entry', 'entry', 'ai']);
    expect(story.result, hasLength(4));
    expect(story.confirmed, isTrue);
    expect(story.competencies, ['prioritising', 'service', 'pressure']);
    expect(story.questions.single.id, 'missing:task');
    expect(story.questions.single.entryId, isNull);

    expect(log.profile, (myBand: 'Band 3', aimingFor: 'Band 4'));
    expect(log.entriesOn('2026-11-05').map((e) => e.id), ['e0012']);
    expect(log.entriesOn('2026-01-01'), isEmpty);
  });

  test('fields it does not know are ignored', () {
    final json = jsonDecode(fixture()) as Map<String, Object?>;
    json['newThing'] = {'x': 1};
    final entries = json['entries']! as List;
    (entries.first as Map)['mood'] = 'good';
    final stories = json['stories']! as List;
    ((stories.first as Map)['action'] as List).add({'text': 'Extra.', 'from': 'you', 'tone': 'calm'});
    final log = WorkLog.parse(jsonEncode(json));
    expect(log.readable, isTrue);
    expect(log.entries, hasLength(12));
    expect(log.stories.single.action.last, (text: 'Extra.', entryId: null, from: 'you', we: false));
  });

  test('damaged JSON reads as empty and never throws', () {
    for (final text in ['', 'not json', '{', '[]', '3', 'null', '"text"', '{"v": "1"}']) {
      final log = WorkLog.parse(text);
      expect(log.isEmpty, isTrue, reason: text);
      expect(log.readable, isFalse, reason: text);
      expect(log.version, 0, reason: text);
    }
  });

  test('another version reads as empty but keeps its number', () {
    final json = jsonDecode(fixture()) as Map<String, Object?>;
    json['v'] = 2;
    final log = WorkLog.parse(jsonEncode(json));
    expect(log.version, 2);
    expect(log.readable, isFalse);
    expect(log.isEmpty, isTrue);
    expect(log.source, isEmpty);
  });

  test('missing or wrongly typed fields read as empty, the rest still reads', () {
    final log = WorkLog.parse(
      jsonEncode({
        'v': 1,
        'window': 'none',
        'entries': [
          1,
          'x',
          {'text': 'no id'},
          {'id': 'e1', 'quantity': 'many', 'competencies': 'teamwork', 'negated': 'yes'},
        ],
        'counts': [
          {'key': '2026', 'activity': 'booking', 'amount': null, 'counted': 2.0},
          {'key': '', 'activity': 'booking'},
        ],
        'achievements': [
          {'id': 'a', 'title': ''},
          {'id': 'b', 'title': 'B', 'threshold': 'ten'},
        ],
        'gap': {'id': 'ksf:core2'},
        'stories': [
          {
            'id': 's',
            'situation': 'x',
            'action': [
              {},
              {'text': 'Did it.'},
            ],
            'questions': [
              {'id': 'q'},
            ],
          },
        ],
        'profile': {'myBand': 3},
      }),
    );
    expect(log.readable, isTrue);
    expect((log.source, log.asOf, log.from, log.to), ('', '', '', ''));
    final e = log.entries.single;
    expect(e.id, 'e1');
    expect(e.day, isEmpty);
    expect(e.quantity, isNull);
    expect(e.competencies, isEmpty);
    expect(e.negated, isFalse);
    expect(log.counts.single, (
      period: '',
      key: '2026',
      activity: 'booking',
      unit: null,
      amount: 0.0,
      counted: 2,
      times: 0,
    ));
    expect(log.achievements.single.id, 'b');
    expect(log.achievements.single.threshold, isNull);
    expect(log.gap, isNull);
    final s = log.stories.single;
    expect(s.situation, isEmpty);
    expect(s.action.single.text, 'Did it.');
    expect(s.questions, isEmpty);
    expect(s.confirmed, isFalse);
    expect(log.profile, isNull);
    expect(const WorkLog().isEmpty, isTrue);
  });
}
