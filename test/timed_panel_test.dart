import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:interview_engine/interview_engine.dart';
import 'package:udyoga/db/database.dart';
import 'package:udyoga/domain/common_questions.dart';
import 'package:udyoga/domain/timed_panel.dart';
import 'package:udyoga/ui/interview_page.dart';
import 'package:udyoga/ui/spoken_round_page.dart';

import 'app_harness.dart';
import 'spoken_round_ui_test.dart' show FakeEngines;

Story _story(String id, String title, List<String> competencies, {bool confirmed = true}) => Story(
  id: id,
  hlc: '',
  deleted: false,
  title: title,
  situation: '',
  task: '',
  action: 'I did a thing.',
  result: '',
  competencies: jsonEncode(competencies),
  source: 'manual',
  imported: '',
  criteria: '[]',
  confirmed: confirmed,
  added: '2026-11-01',
  tags: '[]',
);

const _profile = RoleProfile(
  id: 'p1',
  title: 'Ward clerk',
  employer: 'Example Clinic',
  criteria: [
    Criterion(id: 'c1', text: 'Keeps accurate records'),
    Criterion(id: 'c2', text: 'Calm under pressure'),
  ],
);

void main() {
  group('timed panel questions', () {
    test('criteria first, then the story bank, then common questions; each with its fixed time', () {
      final qs = timedPanelQuestions(
        profile: _profile,
        stories: [
          _story('1', 'Busy Monday clinic', ['pressure', 'prioritising'], confirmed: false),
          _story('2', 'Weekend rota', ['pressure']),
          _story('3', 'New booking system', ['systems']),
        ],
        count: 6,
        minutes: 2,
      );
      expect(qs, hasLength(6));
      expect(criteriaOf(qs[0]), ['c1']);
      expect(criteriaOf(qs[1]), ['c2']);
      expect(qs.every((q) => q.category != 'Settler'), isTrue, reason: 'no settler in a timed panel');
      // Pressure has two stories, so it comes first, naming a confirmed one.
      expect(qs[2].question, contains('under real pressure'));
      expect(qs[2].why, contains('"Weekend rota"'));
      expect({qs[3].question, qs[4].question}, hasLength(2));
      expect(qs[5].question, commonQuestions.first.question);
      for (final q in qs) {
        expect(countdownOf(q), const Duration(minutes: 2));
        expect(q.j['fixedTime'], isTrue);
      }
    });

    test('defaults are 5 x 3 minutes; limits hold; no closing question', () {
      final qs = timedPanelQuestions();
      expect(qs, hasLength(5));
      expect(countdownOf(qs.first), const Duration(minutes: 3));
      expect(qs.any((q) => q.question.startsWith('Do you have any questions')), isFalse);
      expect(countdownOf(timedPanelQuestions(count: 1, minutes: 99).single), const Duration(minutes: 5));
      expect(timedPanelQuestions(count: 0, minutes: 0).single.j['seconds'], 60);
      expect(countdownOf(commonQuestions.first), isNull, reason: 'other rounds have no countdown');
    });
  });

  testWidgets('the Interview page starts a timed panel with a clock on each question', (tester) async {
    final app = AppHarness(tester)..desktop();
    await app.open();
    final engines = FakeEngines();
    await app.run(
      home: const InterviewPage(),
      overrides: [spokenEnginesProvider.overrideWith((ref) async => engines)],
    );
    await app.tapText('Timed panel');
    expect(find.text('5 questions'), findsOneWidget);
    expect(find.text('3 minutes'), findsOneWidget);
    await app.tapText('Start');
    expect(find.text('Timed panel · 5 questions'), findsOneWidget);

    await app.tapText('Start the round');
    expect(find.text('Clock'), findsOneWidget);
    expect(find.textContaining('Time for this question: 2:5'), findsOneWidget);
    for (var i = 0; i < 5; i++) {
      await app.tapText('Skip');
    }
    expect(find.text('Timed panel: 5 questions, 3 minutes each.'), findsOneWidget);
    await app.close();
  });
}
