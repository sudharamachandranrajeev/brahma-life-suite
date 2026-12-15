import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:udyoga/domain/companion.dart';
import 'package:udyoga/domain/companion_book.dart';
import 'package:udyoga/ui/coach_page.dart';
import 'package:udyoga/ui/today_page.dart';

import 'app_harness.dart';

const _questions = [
  QuestionDraft(
    topic: 'Start date',
    question: 'When did you start at Example Clinic?',
    why: 'Your CV and a reference differ.',
    choices: ['2022', '2023'],
  ),
  QuestionDraft(topic: 'Notice', question: 'What is your notice period?'),
  QuestionDraft(topic: 'Licence', question: 'Do you hold a driving licence?', choices: ['Yes', 'No']),
];

void main() {
  testWidgets('Today shows the first two profile questions with the Coach answer controls', (tester) async {
    final app = AppHarness(tester)..desktop();
    await app.open(seed: (book) => book.addQuestions(_questions, today: '2026-11-30'));
    await app.run(home: const TodayPage());

    expect(find.text('3 questions to confirm your profile.'), findsOneWidget);
    expect(find.byType(ProfileQuestionTile), findsNWidgets(2));
    expect(find.text('When did you start at Example Clinic?'), findsOneWidget);
    expect(find.text('What is your notice period?'), findsOneWidget);
    expect(find.text('Do you hold a driving licence?'), findsNothing);
    expect(find.text('Not relevant'), findsNWidgets(2));
    expect(find.text('Type an answer'), findsNWidgets(2));
    expect(find.text('See the other 1 on the Coach page'), findsOneWidget);

    // A choice answers it here, and the next question takes its place.
    await app.tap(find.widgetWithText(ActionChip, '2023'));
    final open = await tester.runAsync(() => app.book.questions(status: 'open'));
    expect(open!.map((q) => q.topic), ['Notice', 'Licence']);
    expect(find.text('2 questions to confirm your profile.'), findsOneWidget);
    expect(find.text('Do you hold a driving licence?'), findsOneWidget);
    expect(find.text('Update your profile on the Coach page'), findsOneWidget);

    await app.tapText('Update your profile on the Coach page');
    expect(find.byType(CoachPage), findsOneWidget);
    await app.close();
  });
}
