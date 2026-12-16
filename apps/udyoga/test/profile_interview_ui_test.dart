// The profile interview screen: one card per question, follow-ups, the
// three wordings, the "I can't answer this" help, do later, the evidence
// ledger and the sitting's end; without an AI and with a fake one. Every
// person and employer here is made up.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:interview_engine/interview_engine.dart' show defaultTranscriber;
import 'package:interview_engine/testing.dart';
import 'package:udyoga/app/providers.dart';
import 'package:udyoga/domain/activity.dart';
import 'package:udyoga/domain/advisor.dart';
import 'package:udyoga/domain/ai.dart';
import 'package:udyoga/domain/json.dart';
import 'package:udyoga/domain/profile.dart';
import 'package:udyoga/domain/profile_interview.dart';
import 'package:udyoga/domain/todos.dart';
import 'package:udyoga/ui/profile_interview_page.dart';
import 'package:udyoga/ui/spoken_round_page.dart' show spokenEnginesProvider;

import 'app_harness.dart';

final _library = InterviewLibrary.parse(File(InterviewLibrary.assetPath).readAsStringSync());

const _clerk = CandidateProfile(
  name: 'Sam Sample',
  country: 'GB',
  location: 'Exampletown',
  currentEmployer: 'Sample Trust',
  experience: [Experience(title: 'Ward Clerk', organisation: 'Sample Trust', start: '2022-01')],
);

/// Answers the interview's two AI requests by the shape of their schema.
class _FakeAi implements Ai {
  final asked = <String>[];

  /// Everything each request sent, to check nothing else leaves the device.
  final sent = <String>[];

  @override
  String get model => 'test';

  @override
  Future<AiResult> ask({
    required String system,
    required List<Json> content,
    required Json schema,
    bool web = false,
    int searches = 8,
    String effort = 'high',
    int maxTokens = 32000,
    void Function(String status)? onProgress,
  }) async {
    sent.add('$system\n${jsonEncode(content)}');
    final keys = (schema['properties'] as Map).keys.toSet();
    if (keys.contains('ideas')) {
      asked.add('ideas');
      return const AiResult({
        'ideas': ['I covered the ward desk when a colleague was off'],
      });
    }
    asked.add('assist');
    return const AiResult({
      'followUps': <String>[],
      // Crosses a red line: the person never said they led anything.
      'plain': 'I led the ward records team',
      'corporate': 'In my role I kept the ward records up to date, 30 a day.',
      'cv': 'Kept ward records up to date, 30 a day',
      'check': 'Be ready to say how you counted 30.',
    });
  }
}

List<Override> _overrides({Ai? ai, FakeSpokenEngines? engines}) => [
  interviewLibraryProvider.overrideWith((ref) async => _library),
  if (ai != null) advisorProvider.overrideWith((ref) async => Advisor(ai, today: '2026-12-15')),
  if (engines != null) spokenEnginesProvider.overrideWith((ref) async => engines),
];

void main() {
  testWidgets('without an AI: answer, follow-ups, wordings, help, do later, skip and the sitting\'s end', (
    tester,
  ) async {
    final app = AppHarness(tester)..desktop();
    await app.open(seed: (b) => b.saveProfile(_clerk));
    await app.run(home: const ProfileInterviewPage(), overrides: _overrides());

    expect(find.text('Question 1 of 5'), findsOneWidget);
    expect(find.text('What did you do day to day as Ward Clerk, Sample Trust?'), findsOneWidget);
    expect(find.byKey(const ValueKey('interview.ai')), findsNothing, reason: 'no AI set up');
    expect(find.byKey(const ValueKey('interview.progress.past')), findsOneWidget);

    // A thin answer: no "I" and no number, so two follow-ups.
    await app.enter('Your answer', 'Kept ward records up to date');
    await app.tap(find.byKey(const ValueKey('interview.save')));
    final duties = _library.byId('job.duties')!;
    expect(find.text(duties.followUps['action']!), findsOneWidget);
    expect(find.text('Follow-up 1 of 2. Skip it if it does not apply.'), findsOneWidget);
    await app.enter('Your follow-up answer', 'I updated them every morning');
    await app.tapText('Add this');
    expect(find.text(duties.followUps['number']!), findsOneWidget);
    await app.tapText('Skip this one');

    // Three wordings of the person's own words.
    expect(find.text('Three wordings of your own words. Pick one and edit it.'), findsOneWidget);
    expect(find.text('Plain'), findsOneWidget);
    expect(find.text('Corporate'), findsOneWidget);
    await app.tap(find.byKey(const ValueKey('interview.version.cv')));
    expect(find.text('Kept ward records up to date'), findsWidgets);
    expect(find.text('You said'), findsOneWidget);
    expect(find.byKey(const ValueKey('interview.defend')), findsOneWidget);
    await app.tap(find.byKey(const ValueKey('interview.keep')));

    // The ledger keeps it; question 2 is next.
    expect(find.text('Your evidence'), findsOneWidget);
    expect(find.text('Add to my profile'), findsOneWidget);
    expect(find.text('Question 2 of 5'), findsOneWidget);

    // Stuck: the help says why, how, where, how to tailor, and the sources.
    await app.tap(find.byKey(const ValueKey('interview.help')));
    expect(find.byKey(const ValueKey('interview.helpSheet')), findsOneWidget);
    for (final heading in [
      'What it asks',
      'Why it matters',
      'How to answer',
      'Where to find it',
      'How to tailor it',
      'If true for you, pick one',
      'Where this advice comes from',
    ]) {
      expect(find.text(heading), findsOneWidget, reason: heading);
    }
    expect(find.text('Ideas from your own records'), findsNothing, reason: 'no AI set up');
    expect(find.textContaining('NHS trust: '), findsOneWidget);
    await app.tap(find.byKey(const ValueKey('interview.later')));
    expect(find.text('Question 3 of 5'), findsOneWidget);
    final todos = await tester.runAsync(() => app.book.todos());
    expect(todos!.single.title, startsWith('Find the answer: As Ward Clerk, Sample Trust'));

    // Picking a start fills the answer to edit.
    await app.tap(find.byKey(const ValueKey('interview.help')));
    final option = _library.byId('job.numbers')!.options.first;
    await app.tap(find.widgetWithText(ActionChip, option).last);
    expect(find.widgetWithText(TextField, 'Your answer'), findsOneWidget);
    expect(find.text(option), findsWidgets);

    // Weak advice says so.
    await app.tap(find.byKey(const ValueKey('interview.help')));
    expect(find.textContaining('advice from coaches, not from panels'), findsOneWidget);
    Navigator.of(tester.element(find.byKey(const ValueKey('interview.helpSheet')))).pop();
    await app.settle();

    for (var i = 3; i <= 5; i++) {
      await app.tapText('Skip for now');
    }
    expect(find.text('Sitting done'), findsOneWidget);
    expect(find.textContaining('1 answered, 1 saved for later, 3 skipped'), findsOneWidget);
    final steps = await tester.runAsync(() => app.book.activity(kind: ActivityKind.profileInterview));
    expect(steps!.single.title, 'Profile interview: 1 answered');
    expect(steps.single.detail, '1 for later, 3 skipped');

    // The next sitting starts with questions not yet asked.
    await app.tapText('Another 5 questions');
    expect(find.text('Question 1 of 5'), findsOneWidget);
    await app.close();
  });

  testWidgets(
    'with a fake AI: a red-line wording is declined, suggestions need confirming, ideas are Suggested',
    (tester) async {
      final app = AppHarness(tester)..desktop();
      final ai = _FakeAi();
      await app.open(seed: (b) => b.saveProfile(_clerk));
      await app.run(
        home: const ProfileInterviewPage(),
        overrides: _overrides(ai: ai),
      );
      expect(find.byKey(const ValueKey('interview.ai')), findsOneWidget);

      // A full answer: no built-in follow-ups, so straight to the AI's wordings.
      await app.enter('Your answer', 'I kept the ward records up to date, 30 a day');
      await app.tap(find.byKey(const ValueKey('interview.save')));
      expect(ai.asked, ['assist']);
      expect(
        find.text('Three wordings from the AI, checked against what you said. Pick one and edit it.'),
        findsOneWidget,
      );
      // "Led" was never said: Udyoga's own plain wording is used, and it says why.
      expect(find.byKey(const ValueKey('interview.declined')), findsOneWidget);
      expect(find.textContaining(RedLine.inflatedRole.rule), findsOneWidget);
      expect(find.text('I led the ward records team'), findsNothing);
      expect(find.text('The AI notes: Be ready to say how you counted 30.'), findsOneWidget);

      // The AI's corporate wording is a suggestion until confirmed.
      await app.tap(find.byKey(const ValueKey('interview.version.corporate')));
      expect(find.text('Suggested'), findsOneWidget);
      expect(find.byKey(const ValueKey('interview.confirm')), findsOneWidget);
      await app.tap(find.byKey(const ValueKey('interview.keep')));
      var lines = await tester.runAsync(() => app.book.evidenceLines());
      expect(lines!.single.tag, 'suggested');
      expect(find.text('Confirm it is true'), findsOneWidget);
      expect(find.text('Add to my profile'), findsNothing);

      await app.tapText('Confirm it is true');
      await app.tapText('Add to my profile');
      final profile = await tester.runAsync(() => app.book.profile());
      expect(profile!.achievements, ['In my role I kept the ward records up to date, 30 a day.']);
      lines = await tester.runAsync(() => app.book.evidenceLines());
      expect(lines!.single.used, 'profile');

      // Stuck on question 2: ideas from the person's own records, marked Suggested.
      await app.tap(find.byKey(const ValueKey('interview.help')));
      await app.tap(find.byKey(const ValueKey('interview.ideas')));
      expect(ai.asked.last, 'ideas');
      await app.tapText('Suggested: I covered the ward desk when a colleague was off');
      await app.tap(find.byKey(const ValueKey('interview.save')));
      final answers = await tester.runAsync(() => app.book.interviewAnswers());
      final picked = answers!.firstWhere((a) => a.questionId == 'job.wins');
      expect(picked.tag, 'suggested');
      expect(picked.source, 'ai');
      await app.close();
    },
  );

  testWidgets('an answer with any part from the AI stays Suggested; the AI is sent only this job', (
    tester,
  ) async {
    final app = AppHarness(tester)..desktop();
    final ai = _FakeAi();
    const withLines = CandidateProfile(
      name: 'Sam Sample',
      email: 'sam@example.com',
      location: 'Exampletown',
      experience: [
        Experience(
          title: 'Ward Clerk',
          organisation: 'Sample Trust',
          start: '2022-01',
          highlights: ['Kept ward records up to date'],
        ),
        Experience(title: 'Shop Assistant', organisation: 'Example Stores', start: '2019-05', end: '2021-12'),
      ],
    );
    await app.open(
      seed: (b) async {
        await b.saveProfile(withLines);
        // An answer about another job, which must not be sent for ideas.
        final shop = interviewQueue(
          _library,
          profile: withLines,
          month: '2026-12',
        ).firstWhere((i) => i.subjectLabel == 'Shop Assistant, Example Stores');
        await b.saveInterviewAnswer(shop, 'I ran the till on Saturdays');
        // An earlier answer about this job, sent for ideas without contact details.
        final wins = interviewQueue(
          _library,
          profile: withLines,
          month: '2026-12',
        ).firstWhere((i) => i.questionId == 'job.wins' && i.subjectLabel == 'Ward Clerk, Sample Trust');
        await b.saveInterviewAnswer(wins, 'Sam Sample was thanked at sam@example.com for the ward rota');
      },
    );
    await app.run(
      home: const ProfileInterviewPage(),
      overrides: _overrides(ai: ai),
    );

    // An idea from the AI, then a line from the CV after it.
    await app.tap(find.byKey(const ValueKey('interview.help')));
    await app.tap(find.byKey(const ValueKey('interview.ideas')));
    await app.tapText('Suggested: I covered the ward desk when a colleague was off');
    await app.tap(find.widgetWithText(ActionChip, 'Kept ward records up to date'));
    await app.tap(find.byKey(const ValueKey('interview.save')));
    final answers = await tester.runAsync(() => app.book.interviewAnswers());
    final duties = answers!.firstWhere(
      (a) => a.questionId == 'job.duties' && a.subjectLabel == 'Ward Clerk, Sample Trust',
    );
    expect(duties.answer, contains('I covered the ward desk'));
    expect(duties.answer, contains('Kept ward records up to date'));
    expect(duties.tag, 'suggested');
    expect(duties.source, 'ai');

    // Only the question, the answer and this job went to the AI.
    expect(ai.asked, ['ideas', 'assist']);
    expect(ai.sent.first, contains('for the ward rota'));
    for (final sent in ai.sent) {
      expect(sent, contains('Ward Clerk at Sample Trust'));
      for (final private in [
        'Sam Sample',
        'sam@example.com',
        'Exampletown',
        'ran the till',
        'Example Stores',
      ]) {
        expect(sent, isNot(contains(private)), reason: private);
      }
    }
    await app.close();
  });

  testWidgets('a follow-up can be an estimate, worked out on the spot, and is tagged You estimated', (
    tester,
  ) async {
    final app = AppHarness(tester)..desktop();
    await app.open(seed: (b) => b.saveProfile(_clerk));
    await app.run(home: const ProfileInterviewPage(), overrides: _overrides());
    await app.enter('Your answer', 'Kept ward records up to date');
    await app.tap(find.byKey(const ValueKey('interview.save')));
    await app.tapText('Skip this one');
    // The number follow-up has the estimate box and Work out a number.
    expect(find.byKey(const ValueKey('interview.followUpEstimate')), findsOneWidget);
    await app.tap(find.byKey(const ValueKey('interview.followUpNumber')));
    await app.enter('How many in a quiet day?', '12');
    await app.tapText('Use this figure');
    expect(find.text('about 2,400 a year'), findsOneWidget);
    expect(
      tester.widget<CheckboxListTile>(find.byKey(const ValueKey('interview.followUpEstimate'))).value,
      isTrue,
    );
    await app.tap(find.byKey(const ValueKey('interview.followUpAdd')));
    expect(find.text('You estimated'), findsOneWidget);
    final answers = await tester.runAsync(() => app.book.interviewAnswers());
    expect(answers!.single.tag, 'estimated');
    await app.close();
  });

  testWidgets('the microphone stops when the question is skipped, so nothing lands in the next one', (
    tester,
  ) async {
    final app = AppHarness(tester)..desktop();
    await app.open(seed: (b) => b.saveProfile(_clerk));
    final engines = FakeSpokenEngines();
    await app.run(
      home: const ProfileInterviewPage(),
      overrides: _overrides(engines: engines),
    );
    await app.tap(find.byKey(const ValueKey('interview.speak')));
    expect(find.text('Stop'), findsOneWidget);
    final capture = engines.listener.captures.single;
    expect(capture.statuses.hasListener, isTrue);
    await app.tapText('Skip for now');
    expect(find.text('Question 2 of 5'), findsOneWidget);
    expect(capture.cancelled, isTrue);
    expect(capture.statuses.hasListener, isFalse, reason: 'the status subscription is cancelled');
    expect(engines.voice.closed, isTrue);
    expect(find.text('Speak'), findsOneWidget);
    expect(find.text('I rang the bank staff and every shift was covered.'), findsNothing);
    await app.close();
  });

  testWidgets('Speak writes what was heard into the answer', (tester) async {
    final app = AppHarness(tester)..desktop();
    await app.open(seed: (b) => b.saveProfile(_clerk));
    final engines = FakeSpokenEngines();
    await app.run(
      home: const ProfileInterviewPage(),
      overrides: _overrides(engines: engines),
    );
    await app.tap(find.byKey(const ValueKey('interview.speak')));
    expect(find.text('Stop'), findsOneWidget);
    await app.tap(find.byKey(const ValueKey('interview.speak')));
    expect(find.text('I rang the bank staff and every shift was covered.'), findsOneWidget);
    await app.close();
  });

  testWidgets('Speak without the speech models says where to get them; typing still works', (tester) async {
    final app2 = AppHarness(tester)..desktop();
    await app2.open(seed: (b) => b.saveProfile(_clerk));
    await app2.run(
      home: const ProfileInterviewPage(),
      overrides: _overrides(engines: FakeSpokenEngines(missingIds: [defaultTranscriber])),
    );
    await app2.tap(find.byKey(const ValueKey('interview.speak')));
    expect(find.textContaining('Speaking needs the speech models on this device'), findsOneWidget);
    await app2.close();
  });

  testWidgets('Profile and Today show the way in and the next question', (tester) async {
    final app = AppHarness(tester)..desktop();
    await app.open(seed: (b) => b.saveProfile(_clerk));
    await app.run(
      home: Scaffold(body: ListView(children: const [ProfileInterviewCard(), InterviewTodayCard()])),
      overrides: _overrides(),
    );
    expect(
      find.text('Next question: What did you do day to day as Ward Clerk, Sample Trust?'),
      findsOneWidget,
    );
    await app.tapText('Answer it');
    expect(find.text('Question 1 of 5'), findsOneWidget);
    await app.close();
  });
}
