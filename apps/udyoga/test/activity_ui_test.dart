import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:udyoga/db/database.dart';
import 'package:udyoga/domain/activity.dart';
import 'package:udyoga/domain/book.dart';
import 'package:udyoga/domain/mail.dart';
import 'package:udyoga/domain/mail_match.dart';
import 'package:udyoga/domain/todos.dart';
import 'package:udyoga/ui/activity_ui.dart';
import 'package:udyoga/ui/answers_page.dart';
import 'package:udyoga/ui/applications_page.dart';
import 'package:udyoga/domain/question_inventory.dart';

import 'app_harness.dart';

/// Two made-up applications and a few steps.
Future<void> seed(CareerBook b) async {
  for (final (id, title, company) in [
    ('a1', 'Care Assistant', 'Sample Trust'),
    ('a2', 'Ward Clerk', 'Exampletown Health'),
  ]) {
    await b.save(
      b.db.jobApplications,
      JobApplicationsCompanion.insert(
        id: id,
        title: title,
        company: Value(company),
        stage: const Value('applied'),
        applied: const Value('2026-12-10'),
        updated: '2026-12-10',
      ),
      id,
    );
  }
  await b.addStep(
    ActivityKind.openPage,
    'Opened the job site',
    applicationId: 'a1',
    url: 'https://jobs.example/apply/1',
    at: DateTime(2026, 12, 11, 9),
  );
  await b.addStep(
    ActivityKind.followUp,
    'Chased the ward clerk post',
    applicationId: 'a2',
    at: DateTime(2026, 12, 12, 9),
  );
  await b.addStep(
    ActivityKind.callLogged,
    'Call with Sample Trust HR',
    applicationId: 'a1',
    at: DateTime(2026, 12, 13, 9),
  );
}

void main() {
  testWidgets('the application page shows its steps, logs a chase-up and keeps its rating', (tester) async {
    final app = AppHarness(tester)..desktop();
    await app.open(seed: seed);
    await app.run(home: const ApplicationPage('a1'));

    expect(find.text('Steps you took'), findsOneWidget);
    expect(find.text('Call with Sample Trust HR'), findsOneWidget);
    expect(find.text('Opened the job site'), findsOneWidget);
    expect(find.text('Chased the ward clerk post'), findsNothing, reason: 'another application');
    // Newest first.
    expect(
      tester.getTopLeft(find.text('Call with Sample Trust HR')).dy,
      lessThan(tester.getTopLeft(find.text('Opened the job site')).dy),
    );

    await app.tapText('I chased it up');
    expect(find.text('How did that go?'), findsOneWidget, reason: 'the one-line feedback prompt');
    await app.tap(find.byKey(const ValueKey('activity.feedback.4')));
    final chased = (await tester.runAsync(() => app.book.activity(applicationId: 'a1')))!.first;
    expect(
      (chased.kind, chased.title, chased.feedbackRating),
      (ActivityKind.followUp.name, 'Chased it up', 4),
    );
    expect(find.text('Kept: 4 of 5.'), findsOneWidget);
    await app.close();
  });

  testWidgets('the feedback prompt can be skipped: the step stays without a rating', (tester) async {
    final app = AppHarness(tester)..desktop();
    await app.open(seed: seed);
    await app.run(home: const ApplicationPage('a1'));
    await app.tapText('I chased it up');
    expect(find.text('How did that go?'), findsOneWidget);
    await tester.pump(const Duration(seconds: 11));
    await app.settle();
    expect(find.text('How did that go?'), findsNothing);
    final chased = (await tester.runAsync(() => app.book.activity(applicationId: 'a1')))!.first;
    expect((chased.title, chased.feedbackRating), ('Chased it up', null));
    await app.close();
  });

  testWidgets('Log a call keeps who, when, outcome and next step, and adds the to-do', (tester) async {
    final app = AppHarness(tester)..desktop();
    await app.open(seed: seed);
    await app.run(home: const ApplicationPage('a2'));

    await app.tap(find.byKey(const ValueKey('activity.logCall')));
    await app.tapText('Log it');
    expect(find.text('Say who the call was with, so you can find it later.'), findsOneWidget);

    await app.enter('Who', 'Robin Example, ward manager');
    await app.enter('Time', '15:45');
    await app.enter('Outcome', 'Invited to interview');
    await app.enter('Next step', 'Book the interview slot');
    await app.tap(find.byKey(const ValueKey('call.todo')));
    await app.tapText('Log it');

    final step = (await tester.runAsync(() => app.book.activity(applicationId: 'a2')))!.first;
    expect(step.kind, ActivityKind.callLogged.name);
    expect(step.title, 'Call with Robin Example, ward manager');
    expect(step.at.substring(11, 16), '15:45');
    expect(step.detail, 'Outcome: Invited to interview\nNext step: Book the interview slot');
    expect((await tester.runAsync(app.book.todos))!.single.title, 'Book the interview slot');
    expect(find.text('Call with Robin Example, ward manager'), findsOneWidget);
    await app.close();
  });

  testWidgets('the journal lists every step and filters by kind and by application', (tester) async {
    final app = AppHarness(tester)..desktop();
    await app.open(seed: seed);
    await app.run(home: const JournalPage());

    expect(find.text('3 steps'), findsOneWidget);
    expect(find.textContaining('Care Assistant at Sample Trust'), findsWidgets);

    await app.tap(find.byKey(const ValueKey('journal.kind')));
    await app.tapText('Call');
    expect(find.text('1 step'), findsOneWidget);
    expect(find.text('Call with Sample Trust HR'), findsOneWidget);
    expect(find.text('Opened the job site'), findsNothing);

    await app.tap(find.byKey(const ValueKey('journal.application')));
    await app.tapText('Ward Clerk at Exampletown Health');
    expect(find.text('No steps match'), findsOneWidget);
    expect(find.textContaining('Choose Every kind and Every application'), findsOneWidget);

    await app.tap(find.byKey(const ValueKey('journal.kind')));
    await app.tapText('Every kind');
    expect(find.text('1 step'), findsOneWidget);
    expect(find.text('Chased the ward clerk post'), findsOneWidget);
    await app.close();
  });

  testWidgets('the journal sits under Jobs and explains itself when empty', (tester) async {
    final app = AppHarness(tester)..desktop();
    await app.open();
    await app.run();
    await app.go('Journal');
    expect(find.text('Your journal is empty'), findsOneWidget);
    expect(find.textContaining('Start by logging a call'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await app.close();
  });

  testWidgets('Settings: problem reports are listed and cleared once fixed', (tester) async {
    final app = AppHarness(tester)..desktop();
    await app.open(
      seed: (b) =>
          b.reportProblem('mail', 'Mail check failed', 'Timed out', now: DateTime.utc(2026, 12, 16, 8)),
    );
    await app.run(
      home: const Scaffold(body: SingleChildScrollView(child: ProblemReportsCard())),
    );
    expect(find.text('1 open report'), findsOneWidget);
    expect(find.textContaining('Off. Choose a folder'), findsOneWidget);
    await app.tap(find.byKey(const ValueKey('reports.clear')));
    expect(find.text('Clear the problem reports?'), findsOneWidget);
    await app.tap(find.widgetWithText(FilledButton, 'Clear'));
    late List<ProblemReport> left;
    await tester.runAsync(() async => left = await app.book.problemReports());
    expect(left, isEmpty);
    expect(find.text('No open reports'), findsOneWidget);
    await app.close();
  });

  testWidgets('Settings rewrites the problem reports file when it opens, with a folder chosen', (
    tester,
  ) async {
    final app = AppHarness(tester)..desktop();
    late Directory dir;
    await tester.runAsync(() async => dir = await Directory.systemTemp.createTemp('udyoga-reports-'));
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}${Platform.pathSeparator}$reportsFileName');
    await app.open(
      seed: (b) async {
        await b.reportProblem('mail', 'Mail check failed', 'Timed out', now: DateTime.utc(2026, 12, 16, 8));
        await b.db.setLocalSetting(reportsFolderKey, dir.path);
      },
    );
    await tester.runAsync(() async {
      if (await file.exists()) await file.delete();
    });
    await app.run(
      home: const Scaffold(body: SingleChildScrollView(child: ProblemReportsCard())),
    );
    late String text;
    await tester.runAsync(() async {
      for (var i = 0; i < 50 && !await file.exists(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      text = await file.readAsString();
    });
    expect(text, contains('Mail check failed'));
    await app.close();
  });

  testWidgets('a possible confirmation e-mail asks: Yes, I applied, or Not this one', (tester) async {
    final app = AppHarness(tester)..desktop();
    late String id;
    await app.open(
      seed: (b) async {
        await b.save(
          b.db.jobApplications,
          JobApplicationsCompanion.insert(
            id: 'p1',
            title: 'Porter',
            company: const Value('Sample Trust'),
            updated: '2026-12-10',
          ),
          'p1',
        );
        await b.matchConfirmationMails([
          MailItem(
            messageId: '<s1@elsewhere.example>',
            from: 'jobs@elsewhere.example',
            fromName: 'Sample Trust',
            to: const ['alex@example.com'],
            subject: 'Application received: Porter',
            body: '',
            date: DateTime.utc(2026, 12, 11, 9),
          ),
        ]);
        id = (await b.activity(kind: ActivityKind.mailMatched)).single.id;
      },
    );
    await app.run(home: const ApplicationPage('p1'));
    expect(find.text('Possible confirmation e-mail: Porter'), findsOneWidget);
    expect(find.byKey(ValueKey('activity.undoMatch.$id')), findsNothing);
    await app.tap(find.byKey(ValueKey('activity.confirmMatch.$id')));
    late JobApplication a;
    await tester.runAsync(() async => a = await app.book.application('p1'));
    expect(a.stage, 'applied');
    expect(find.text('Confirmation e-mail: Porter'), findsOneWidget);
    expect(find.byKey(ValueKey('activity.confirmMatch.$id')), findsNothing);
    expect(find.byKey(ValueKey('activity.undoMatch.$id')), findsOneWidget);
    await app.close();
  });

  testWidgets('Answers: alike questions are offered; grouped or kept apart only when the person says', (
    tester,
  ) async {
    final app = AppHarness(tester)..desktop();
    late FormQuestion q1, q2, q3, q4;
    await app.open(
      seed: (b) async {
        q1 = await b.noteQuestion(
          question: 'Describe your experience of customer service at a busy hospital reception office',
          at: DateTime(2026, 12, 1),
        );
        q2 = await b.noteQuestion(
          question: 'Tell us about your customer service experience',
          at: DateTime(2026, 12, 2),
        );
        q3 = await b.noteQuestion(
          question: 'Describe your experience of rota planning at a busy hospital ward desk',
          at: DateTime(2026, 12, 3),
        );
        q4 = await b.noteQuestion(
          question: 'Tell us about your rota planning experience',
          at: DateTime(2026, 12, 4),
        );
      },
    );
    await app.run(home: const AnswersPage());
    final one = sameQuestionKey(q1.groupId, q2.groupId), two = sameQuestionKey(q3.groupId, q4.groupId);
    expect(find.byKey(const ValueKey('inventory.same')), findsOneWidget);
    expect(find.byKey(ValueKey('inventory.same.yes.$one')), findsOneWidget);
    expect(find.byKey(ValueKey('inventory.same.yes.$two')), findsOneWidget);
    expect(find.byKey(const ValueKey('inventory.same.ai')), findsNothing, reason: 'no AI set up');

    await app.tap(find.byKey(ValueKey('inventory.same.yes.$one')));
    await app.tap(find.byKey(ValueKey('inventory.same.no.$two')));
    late List<QuestionGroup> groups;
    await tester.runAsync(() async => groups = await app.book.questionGroups());
    expect(groups, hasLength(3));
    expect(groups.firstWhere((g) => g.id == q1.groupId).questions.map((q) => q.id), [q1.id, q2.id]);
    expect(find.byKey(const ValueKey('inventory.same')), findsNothing);
    await app.close();
  });
}
