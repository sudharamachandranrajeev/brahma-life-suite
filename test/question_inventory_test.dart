import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:flutter_test/flutter_test.dart';
import 'package:udyoga/domain/book.dart';
import 'package:udyoga/domain/pipeline.dart';
import 'package:udyoga/domain/question_inventory.dart';

import 'support.dart';

void main() {
  late CareerBook book;
  setUp(() async => book = CareerBook(await Store.open(memoryDatabase())));
  tearDown(() => book.db.close());

  Future<void> app(String id, String stage) => book.db.customStatement(
    "INSERT INTO job_applications (id, title, updated, stage) VALUES ('$id', 'Ward Clerk', '2026-12-01', '$stage')",
  );

  test('similar questions share a group; different ones do not', () {
    final a = normaliseQuestion('Why do you want to work for us? (max 250 words)');
    final b = normaliseQuestion('Why are you applying to work for our organisation?');
    final c = normaliseQuestion('Do you hold a full driving licence?');
    expect(questionSimilarity(a, b), greaterThanOrEqualTo(sameQuestionAt));
    expect(questionSimilarity(a, c), lessThan(sameQuestionAt));
  });

  test('a question is kept once, joins the closest group, and can be moved out', () async {
    final q1 = await book.noteQuestion(
      question: 'Why do you want to work for us?',
      host: 'jobs.example.com',
      applicationId: 'a1',
      wordLimit: 250,
      at: DateTime(2026, 12, 1),
    );
    final again = await book.noteQuestion(question: 'Why do you want to work for us?', applicationId: 'a1');
    expect(again.id, q1.id);
    final q2 = await book.noteQuestion(
      question: 'Why are you applying to work for our organisation?',
      applicationId: 'a2',
      at: DateTime(2026, 12, 2),
    );
    final q3 = await book.noteQuestion(question: 'Do you hold a full driving licence?', applicationId: 'a2');
    expect(q2.groupId, q1.groupId);
    expect(q3.groupId, q3.id);
    var groups = await book.questionGroups();
    expect(groups, hasLength(2));
    expect(groups.firstWhere((g) => g.id == q1.groupId).questions.map((q) => q.id), [q1.id, q2.id]);

    await book.regroupQuestion(q2.id, null);
    groups = await book.questionGroups();
    expect(groups, hasLength(3));
    await book.regroupQuestion(q2.id, q1.groupId);
    expect(await book.questionGroups(), hasLength(2));
    // Synced like the rest of the records.
    final queued = await book.db.select(book.db.outbox).get();
    expect(queued.map((o) => o.entity), contains('career_form_questions'));
  });

  test('questions and answers can be deleted, and the deletes sync', () async {
    final q1 = await book.noteQuestion(question: 'Why do you want to work for us?', applicationId: 'a1');
    final q2 = await book.noteQuestion(question: 'Why are you applying to work for our organisation?');
    final kept = await book.saveFormAnswer(groupId: q1.groupId, length: 'short', body: 'I value your care.');
    final other = await book.saveFormAnswer(groupId: q1.groupId, length: 'full', body: 'Longer words.');
    await book.recordAnswerUse(answerId: kept, questionId: q1.id, applicationId: 'a1');
    await book.deleteFormAnswer(other);
    expect((await book.formAnswers()).map((a) => a.id), [kept]);
    await book.deleteFormQuestion(q1.id);
    // The group still has a question, so its answer stays; the use record goes.
    expect((await book.questionGroups()).single.questions.map((q) => q.id), [q2.id]);
    expect(await book.formAnswers(), hasLength(1));
    expect(await book.answerUses(), isEmpty);
    await book.deleteFormQuestion(q2.id);
    expect(await book.questionGroups(), isEmpty);
    expect(await book.formAnswers(), isEmpty);
    final queued = (await book.db.select(book.db.outbox).get()).map((o) => '${o.entity}/${o.rowId}');
    expect(queued, containsAll(['career_form_questions/${q1.id}', 'career_form_answers/$other']));
  });

  test('wordings: suggested until approved, first approved is master, best fit is picked', () async {
    final q = await book.noteQuestion(question: 'Why do you want to work for us?', applicationId: 'a1');
    final short = await book.saveFormAnswer(groupId: q.groupId, length: 'short', body: 'I value your care.');
    final full = await book.saveFormAnswer(
      groupId: q.groupId,
      length: 'full',
      body: 'I value your care for patients, and I have kept ward records at Sample Trust for five years.',
      origin: 'ai',
    );
    var g = (await book.questionGroups()).single;
    expect(g.answered, isFalse);
    expect(pickWording(g), isNull);

    await book.approveFormAnswer(short);
    await book.approveFormAnswer(full);
    g = (await book.questionGroups()).single;
    expect(g.master('short')?.id, short);
    expect(g.master('full')?.id, full);
    // Both are masters of their length; the full one is picked when it fits.
    expect(pickWording(g)?.id, full);
    expect(pickWording(g, words: 10)?.id, short);
    expect(pickWording(g, chars: 5), isNull);

    final other = await book.saveFormAnswer(
      groupId: q.groupId,
      length: 'short',
      body: 'Your values match mine.',
    );
    await book.makeMasterAnswer(other);
    g = (await book.questionGroups()).single;
    expect(g.master('short')?.id, other);
    expect(g.answers.firstWhere((a) => a.id == short).master, isFalse);

    // Editing a wording sends it back to Suggested.
    await book.saveFormAnswer(groupId: q.groupId, length: 'short', body: 'Changed.', id: other);
    g = (await book.questionGroups()).single;
    expect(g.answers.firstWhere((a) => a.id == other).status, 'suggested');
  });

  test('each use is linked to its application and its outcome', () async {
    await app('a1', 'interview');
    await app('a2', 'rejected');
    await app('a3', 'applied');
    final q = await book.noteQuestion(question: 'Why do you want to work for us?', applicationId: 'a1');
    final id = await book.saveFormAnswer(
      groupId: q.groupId,
      length: 'full',
      body: 'Because ...',
      status: 'approved',
    );
    for (final a in ['a1', 'a2', 'a3']) {
      await book.recordAnswerUse(answerId: id, questionId: q.id, applicationId: a);
    }
    final r = (await book.wordingRecords())[id]!;
    expect((r.used, r.shortlisted, r.notShortlisted), (3, 1, 1));
    expect(r.rate, 0.5);
    expect(r.summary, 'Used 3 times, shortlisted 1 of 2');
    expect(outcomeOf(Stage.rejected, interviewed: true), UseOutcome.shortlisted);
    expect(outcomeOf(Stage.noReply), UseOutcome.notShortlisted);
  });

  test('a guide says what a question asks, why and where to look', () {
    final g = guideFor('Why do you want this job?', role: 'Ward Clerk', employer: 'Sample Trust');
    expect(g.asks, contains('Why you want'));
    expect(g.draft, contains('Ward Clerk'));
    expect(guideFor('Describe a time you solved a problem').draft, contains('Situation'));
    expect(guideFor('Something unusual').asks, contains('Something unusual'));
  });
}
