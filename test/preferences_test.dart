import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:flutter_test/flutter_test.dart';
import 'package:udyoga/domain/book.dart';
import 'package:udyoga/domain/preferences.dart';
import 'package:udyoga/domain/profile.dart';

import 'support.dart';

PrefQuestion q(String id) => prefQuestions.singleWhere((x) => x.id == id);

void main() {
  late CareerBook book;
  setUp(() async {
    book = CareerBook(await Store.open(memoryDatabase()));
    await book.saveProfile(sampleProfile);
  });

  group('each answer changes the targets', () {
    const t = Targets(roles: ['Ward Clerk'], exclusions: ['agency x'], notes: 'Right to work: yes');

    test('roles, places, work mode, pay', () {
      expect(q('roles').apply(t, 'Care Navigator; Patient Access Co-ordinator').roles, [
        'Care Navigator',
        'Patient Access Co-ordinator',
      ]);
      final places = q('places').apply(t, 'Leeds | 20 | Wakefield\nLetchworth');
      expect(places.homeAreas.map((a) => a.place), ['Leeds', 'Letchworth']);
      expect(places.homeAreas.first.radiusMiles, 20);
      expect(q('workModes').apply(t, 'Remote').workModes, ['remote']);
      expect(q('workModes').apply(t, 'Any of them').workModes, isEmpty);
      final pay = q('salary').apply(t, '£30,000');
      expect((pay.salaryMin, pay.salaryCurrency), (30000, 'GBP'));
      expect(q('salary').apply(pay, 'No minimum').salaryMin, isNull);
    });

    test('hours go into one notes line, replaced on a change', () {
      var n = q('hours').apply(t, 'Part time');
      expect(n.notes, 'Right to work: yes\nHours: Part time');
      n = q('hours').apply(n, 'Full time');
      expect(n.notes, 'Right to work: yes\nHours: Full time');
      expect(q('hours').apply(n, 'Either').notes, 'Right to work: yes');
    });

    test('days only hides night work, and a wider answer lifts it; own words stay', () {
      final days = q('shifts').apply(t, 'Days only');
      expect(days.exclusions, containsAll(['agency x', ...nightWords]));
      final any = q('shifts').apply(days, 'Any, nights and weekends too');
      expect(any.exclusions, ['agency x']);
      // Setting the avoid list keeps the night words but replaces the rest.
      final avoid = q('avoid').apply(days, 'agency y');
      expect(avoid.exclusions, [...nightWords, 'agency y']);
      expect(q('avoid').apply(avoid, 'none').exclusions, nightWords);
    });
  });

  test('the next question is the first unanswered, then the stalest past 120 days', () {
    expect(nextPrefQuestion({}, '2026-12-14')!.id, prefQuestions.first.id);
    final all = {for (final x in prefQuestions) x.id: (answer: 'a', on: '2026-12-01')};
    expect(nextPrefQuestion(all, '2026-12-14'), isNull);
    all['hours'] = (answer: 'a', on: '2026-06-01');
    all['shifts'] = (answer: 'a', on: '2026-05-01');
    expect(nextPrefQuestion(all, '2026-12-14')!.id, 'shifts');
  });

  test('answering saves to the profile, records the answer and says what changed', () async {
    final changes = await book.answerPref(q('workModes'), 'Remote', today: '2026-12-14');
    expect(changes, ['Work: remote']);
    expect((await book.profile()).targets.workModes, ['remote']);
    final answers = await book.prefAnswers();
    expect(answers['workModes'], (answer: 'Remote', on: '2026-12-14'));
    expect(await book.prefAi(), isFalse);
    await book.setPrefAi(true);
    expect(await book.prefAi(), isTrue);
  });
}
