// Future and progress (profile interview plan, Release 3): counts by layer
// and by target role, before and after, the plain statement and routes
// where essentials are unmet, the four gap actions, learning gaps that
// reach Vidya only once approved, and the week's summary on Today. Every
// person and employer here is made up.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:udyoga/domain/book.dart';
import 'package:udyoga/domain/interview_future.dart';
import 'package:udyoga/domain/json.dart';
import 'package:udyoga/domain/profile.dart';
import 'package:udyoga/domain/profile_interview.dart';
import 'package:udyoga/domain/todos.dart';
import 'package:udyoga/ui/interview_future_page.dart';
import 'package:udyoga/ui/profile_interview_page.dart';

import 'app_harness.dart';

final _library = InterviewLibrary.parse(File(InterviewLibrary.assetPath).readAsStringSync());

const _clerk = CandidateProfile(
  name: 'Sam Sample',
  country: 'GB',
  experience: [Experience(title: 'Ward Clerk', organisation: 'Sample Trust', start: '2022-01')],
);

const _admin = 'target:family:admin';

List<Override> _overrides() => [interviewLibraryProvider.overrideWith((ref) async => _library)];

/// One answer about the clerk's job and the line kept from it.
Future<void> _seed(CareerBook book) async {
  await book.saveProfile(_clerk);
  final q = interviewQueue(_library, profile: _clerk, month: '2026-12');
  final id = await book.saveInterviewAnswer(
    q.firstWhere((i) => i.questionId == 'job.duties'),
    'took minutes at team meetings',
  );
  await book.keepEvidenceLine(
    id,
    version: 'plain',
    body: 'I took minutes at team meetings and typed up the follow up actions.',
  );
}

void main() {
  testWidgets('counts by layer and role, before and after, unmet essentials, routes and gap actions', (
    tester,
  ) async {
    final app = AppHarness(tester)..desktop();
    // Tall enough that every card is built.
    tester.view.physicalSize = const Size(1400, 6000);
    await app.open(seed: _seed);
    await app.run(home: const InterviewFuturePage(), overrides: _overrides());

    expect(
      tester.widget<Text>(find.byKey(const ValueKey('future.strength.past'))).data,
      'Past: 1 answer, 1 line kept, 1 ready for a CV or form',
    );
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('future.count.$_admin'))).data,
      'Band 4 or 5 administration and coordination: 1 of 11 criteria have written evidence that may fit '
      '(1 piece of your evidence).',
    );
    expect(find.text('Before: took minutes at team meetings'), findsOneWidget);
    expect(
      find.text('After: I took minutes at team meetings and typed up the follow up actions.'),
      findsOneWidget,
    );
    // Never a score on the person.
    expect(find.textContaining('%'), findsNothing);

    // Essentials unmet: said plainly, with the rule and routes that lead there.
    await app.tapText('Band 4 or 5 administration and coordination');
    expect(
      find.textContaining('Udyoga found no written evidence that matches 6 essential criteria'),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('future.rule.$_admin')), findsOneWidget);
    expect(find.byKey(const ValueKey('future.routes.$_admin')), findsOneWidget);
    expect(
      find.text('May fit (You said): I took minutes at team meetings and typed up the follow up actions.'),
      findsOneWidget,
    );

    // Build it at work: one to-do.
    await app.tap(find.byKey(const ValueKey('future.build.$_admin.admin.qualification')));
    final todos = await tester.runAsync(() => app.book.todos());
    expect(
      todos!.map((t) => t.title),
      contains(startsWith('Build evidence at work: A level 3 qualification')),
    );

    // Nothing goes to Vidya until a gap is approved.
    final send = find.byKey(const ValueKey('future.vidya.send'));
    expect(tester.widget<ButtonStyleButton>(send).onPressed, isNull);

    // A gap Udyoga did not offer, added by the person.
    const coordination = 'Coordinating meetings, diaries, rotas or a service for other people';
    final added = vidyaGapKey(_admin, coordination);
    expect(find.byKey(ValueKey('future.vidya.$added')), findsNothing);
    await app.tap(find.byKey(const ValueKey('future.learn.$_admin.admin.coordination')));
    expect(find.byKey(ValueKey('future.vidya.$added')), findsOneWidget);

    // Approve it and send: only it goes.
    await app.tap(find.byKey(ValueKey('future.vidya.$added')));
    await app.tap(send);
    final rows = await tester.runAsync(() => app.book.db.select(app.book.db.bridgeStudyPlans).get());
    final plan = decodeObject(rows!.single.plan);
    final topics = [
      for (final c in plan['courses'] as List)
        for (final t in (c as Json)['topics'] as List) (t as Json)['title'],
    ];
    expect(topics, [coordination]);
    expect(find.byKey(const ValueKey('future.vidya.sent')), findsOneWidget);
    expect(tester.widget<ButtonStyleButton>(send).onPressed, isNull, reason: 'nothing changed since');

    // Unticked: Vidya is out of date, says what is left there, and can take it back.
    await app.tap(find.byKey(ValueKey('future.vidya.$added')));
    expect(find.text('Changed since last sent: press Send to update Vidya.'), findsOneWidget);
    expect(find.byKey(const ValueKey('future.vidya.stale')), findsOneWidget);
    expect(find.text('Take back from Vidya'), findsOneWidget);
    await app.tap(send);
    final after = await tester.runAsync(() => app.book.db.select(app.book.db.bridgeStudyPlans).get());
    expect((after!.single.plan, after.single.deleted), ('{}', true));
    expect(find.byKey(const ValueKey('future.vidya.sent')), findsNothing);
    await app.close();
  });

  testWidgets('Today shows the week; the profile card opens Future and progress', (tester) async {
    final app = AppHarness(tester)..desktop();
    await app.open(seed: _seed);
    await app.run(
      home: Scaffold(body: ListView(children: const [ProfileInterviewCard(), InterviewTodayCard()])),
      overrides: _overrides(),
    );
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('today.interviewWeek'))).data,
      'This week in your profile interview: 1 answer, 1 line kept (1 ready for a CV).',
    );
    expect(find.byKey(const ValueKey('today.interview')), findsOneWidget);
    await app.tap(find.byKey(const ValueKey('profile.interviewFuture')));
    expect(find.text('Profile strength by layer'), findsOneWidget);
    await app.close();
  });
}
