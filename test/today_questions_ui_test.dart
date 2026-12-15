// Confirm your profile questions are now asked in the profile interview
// (profile interview plan, Release 2): Today and the Coach page count them
// and open the interview, where each can be answered, picked from its
// choices or marked Not relevant, with nothing lost.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:udyoga/domain/companion.dart';
import 'package:udyoga/domain/companion_book.dart';
import 'package:udyoga/domain/profile_interview.dart';
import 'package:udyoga/ui/coach_page.dart';
import 'package:udyoga/ui/profile_interview_page.dart';
import 'package:udyoga/ui/today_page.dart';

import 'app_harness.dart';

final _library = InterviewLibrary.parse(File(InterviewLibrary.assetPath).readAsStringSync());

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
  testWidgets('Today counts the profile questions and opens the interview, where they are asked first', (
    tester,
  ) async {
    final app = AppHarness(tester)..desktop();
    await app.open(seed: (book) => book.addQuestions(_questions, today: '2026-11-30'));
    await app.run(
      home: const TodayPage(),
      overrides: [interviewLibraryProvider.overrideWith((ref) async => _library)],
    );

    expect(find.text('3 questions to confirm your profile.'), findsOneWidget);
    expect(find.text('Type an answer'), findsNothing, reason: 'answered in the interview now');
    await app.tap(find.byKey(const ValueKey('today.confirm')));
    expect(find.byType(ProfileInterviewPage), findsOneWidget);

    // The first old question, with its choices as starts.
    expect(find.text('When did you start at Example Clinic?'), findsWidgets);
    expect(find.text('From Confirm your profile'), findsOneWidget);
    await app.tap(find.widgetWithText(ActionChip, '2023'));
    await app.tap(find.byKey(const ValueKey('interview.save')));
    var answered = await tester.runAsync(() => app.book.questions(status: 'answered'));
    expect(answered!.single.answer, '2023');
    expect(answered.single.topic, 'Start date');

    // Kept or skipped wordings, the next old question comes up: Not relevant
    // dismisses it in Confirm your profile too.
    if (find.byKey(const ValueKey('interview.keep')).evaluate().isNotEmpty) {
      await app.tap(find.byKey(const ValueKey('interview.keep')));
    }
    expect(find.text('What is your notice period?'), findsWidgets);
    await app.tap(find.byKey(const ValueKey('interview.notRelevant')));
    final dismissed = await tester.runAsync(() => app.book.questions(status: 'dismissed'));
    expect(dismissed!.single.topic, 'Notice');
    final open = await tester.runAsync(() => app.book.questions(status: 'open'));
    expect(open!.map((q) => q.topic), ['Licence']);
    answered = await tester.runAsync(() => app.book.questions(status: 'answered'));
    expect(answered!.single.answer, '2023', reason: 'nothing given before is lost');
    await app.close();
  });

  testWidgets('the Coach page sends open questions to the interview and keeps Update profile', (
    tester,
  ) async {
    final app = AppHarness(tester)..desktop();
    await app.open(
      seed: (book) async {
        await book.addQuestions(_questions, today: '2026-11-30');
        final q = (await book.questions(status: 'open')).first;
        await book.answerQuestion(q, '2022', today: '2026-12-01');
      },
    );
    await app.run(
      home: const CoachPage(),
      overrides: [interviewLibraryProvider.overrideWith((ref) async => _library)],
    );
    expect(find.text('Update profile (1)'), findsOneWidget);
    expect(find.textContaining('2 questions to confirm your profile.'), findsOneWidget);
    await app.tap(find.byKey(const ValueKey('coach.confirmInInterview')));
    expect(find.byType(ProfileInterviewPage), findsOneWidget);
    expect(find.text('What is your notice period?'), findsWidgets);
    await app.close();
  });
}
