// The profile interview: the question library, the queue (layers and
// sittings), follow-ups, honesty tags, the three wordings, red lines and
// the merge of answers given to Confirm your profile. Every person and
// employer here is made up.
import 'dart:io';

import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:flutter_test/flutter_test.dart';
import 'package:udyoga/db/database.dart';
import 'package:udyoga/domain/activity.dart';
import 'package:udyoga/domain/book.dart';
import 'package:udyoga/domain/companion.dart';
import 'package:udyoga/domain/companion_book.dart';
import 'package:udyoga/domain/json.dart';
import 'package:udyoga/domain/profile.dart';
import 'package:udyoga/domain/profile_interview.dart';
import 'package:udyoga/domain/todos.dart';

import 'support.dart';

final library = InterviewLibrary.parse(File(InterviewLibrary.assetPath).readAsStringSync());

const clerk = CandidateProfile(
  name: 'Sam Sample',
  country: 'GB',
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
  education: [Education(qualification: 'GCSEs', institution: 'Exampletown School', year: '2018')],
  certifications: ['Information governance training'],
);

void main() {
  group('the library', () {
    test('every entry is complete, cited and honest about its evidence', () {
      expect(library.questions.length, greaterThanOrEqualTo(20));
      expect(library.styles.keys, containsAll(['nhs', 'civil', 'digital', 'private', 'project']));
      final ids = <String>{};
      for (final q in library.questions) {
        expect(ids.add(q.id), isTrue, reason: 'duplicate ${q.id}');
        expect(q.question, isNotEmpty, reason: q.id);
        expect(q.why, isNotEmpty, reason: q.id);
        expect(q.how, isNotEmpty, reason: q.id);
        expect(q.where, isNotEmpty, reason: q.id);
        expect(q.framework, isNotEmpty, reason: q.id);
        expect(q.tailoring.keys.toSet(), library.styles.keys.toSet(), reason: q.id);
        if (q.scope != QuestionScope.merged) expect(q.sources, isNotEmpty, reason: q.id);
        for (final s in q.sources) {
          expect(s.url, startsWith('https://'), reason: q.id);
          expect(s.title, isNotEmpty, reason: q.id);
        }
        for (final c in q.checks) {
          expect(['action', 'result', 'number'], contains(c), reason: q.id);
          expect(q.followUps[c], isNotEmpty, reason: '${q.id} has no follow-up for $c');
        }
        if (q.scope == QuestionScope.job) expect(q.question, contains('{job}'), reason: q.id);
        if (q.scope == QuestionScope.target) expect(q.question, contains('{target}'), reason: q.id);
      }
    });

    test('covers each job, the once-only past questions and the Agenda for Change factors', () {
      final ids = library.questions.map((q) => q.id).toSet();
      expect(
        ids,
        containsAll([
          'job.duties',
          'job.wins',
          'job.numbers',
          'job.people',
          'job.tools',
          'job.learning',
          'past.qualifications',
          'past.training',
          'past.projects',
          'past.gaps',
          'past.change',
          'current.week',
          'current.communication',
          'current.knowledge',
          'current.analysis',
          'current.planning',
          'current.responsibility',
          'current.worklog',
          'current.month',
          'future.picture',
          'future.gap',
          'future.options',
          'future.ask',
        ]),
      );
      final perJob = library.questions.where((q) => q.scope == QuestionScope.job).length;
      expect(perJob, inInclusiveRange(8, 10));
      expect(library.merged, isNotNull);
    });

    test('gaps, career change and estimates are marked as advice from coaches', () {
      for (final id in ['past.gaps', 'past.change', 'job.numbers']) {
        expect(library.byId(id)!.evidence, EvidenceStrength.weak, reason: id);
      }
      expect(EvidenceStrength.weak.label, contains('advice from coaches, not from panels'));
    });

    test('sources are public pages, never a person\'s own staff or home page', () {
      for (final q in library.questions) {
        for (final s in q.sources) {
          final path = Uri.parse(s.url).path.toLowerCase();
          expect(path, isNot(contains('/staff/')), reason: s.url);
          expect(path, isNot(contains('~')), reason: s.url);
          expect(path, isNot(contains('%7e')), reason: s.url);
        }
      }
    });

    test('the merged check is Udyoga\'s own; duties advice is moderate, not strong', () {
      final merged = library.merged!;
      expect(merged.evidence, EvidenceStrength.own);
      expect(merged.evidence.label, isNot(contains('coaches')));
      expect(merged.framework, contains("Udyoga's own check"));
      expect(library.byId('job.duties')!.evidence, EvidenceStrength.moderate);
    });

    test('the Agenda for Change help says a factor scores higher, not that it lifts a band', () {
      final text = File(InterviewLibrary.assetPath).readAsStringSync();
      expect(text, isNot(contains('lifts a role')));
      expect(text, isNot(contains('mark of a higher band')));
      expect(library.byId('current.communication')!.why, contains('scores higher on this factor'));
    });

    test('the work log help matches the screens: chips to press, and the Coach page card', () {
      final q = library.byId('current.worklog')!;
      expect(q.how, contains("'If true for you, start with one'"));
      expect(q.how, isNot(contains('Tick')));
      expect(q.where.first, contains("Coach page, the card 'From your Sachiva work log'"));
    });

    test('the help names no people and no e-mail addresses', () {
      final text = File(InterviewLibrary.assetPath).readAsStringSync();
      // The made-up people in the tests, and any e-mail address.
      for (final word in ['Alex', 'Sam ', '@']) {
        expect(text.contains(word), isFalse, reason: word);
      }
    });
  });

  group('the queue', () {
    test('Past, then Current, then Future, each job most recent first, the month last', () {
      final q = interviewQueue(library, profile: clerk, month: '2026-12');
      expect(q.first.layer, InterviewLayer.past);
      expect(q.first.text, 'What did you do day to day as Ward Clerk, Sample Trust?');
      expect(q.first.prefill.single.text, 'Kept ward records up to date');
      // The layers never go backwards (the monthly question aside).
      final layers = [for (final i in q.take(q.length - 1)) i.layer.index];
      for (var k = 1; k < layers.length; k++) {
        expect(layers[k], greaterThanOrEqualTo(layers[k - 1]), reason: q[k].questionId);
      }
      expect(q.where((i) => i.layer == InterviewLayer.future), isNotEmpty);
      final shop = q.indexWhere((i) => i.subjectLabel == 'Shop Assistant, Example Stores');
      final once = q.indexWhere((i) => i.questionId == 'past.qualifications');
      expect(shop, greaterThan(0));
      expect(once, greaterThan(shop));
      expect(q[once].prefill.single.text, 'GCSEs, Exampletown School, 2018');
      expect(q.last.questionId, 'current.month');
      expect(q.last.subject, '2026-12');
      // A new month brings a new monthly question.
      final next = interviewQueue(library, profile: clerk, month: '2027-01').last;
      expect(next.answerId, isNot(q.last.answerId));
    });

    test('a job keeps its answers when its title or start date is edited; two alike jobs do not collide', () {
      final key = interviewJobs(clerk).first.key;
      expect(key, 'sample-trust.ward-clerk');
      // The start date edited: the same key.
      const moved = CandidateProfile(
        experience: [Experience(title: 'Ward Clerk', organisation: 'Sample Trust', start: '2021-09')],
      );
      expect(interviewJobs(moved).single.key, key);
      // The title edited: the key the answers were saved under is kept.
      const retitled = CandidateProfile(
        experience: [Experience(title: 'Senior Ward Clerk', organisation: 'Sample Trust')],
      );
      expect(interviewJobs(retitled).single.key, 'sample-trust.senior-ward-clerk');
      expect(interviewJobs(retitled, known: [key]).single.key, key);
      final before = interviewQueue(library, profile: clerk, month: '2026-12').first;
      final after = interviewQueue(library, profile: retitled, month: '2026-12', knownSubjects: [key]).first;
      expect(after.answerId, before.answerId);
      expect(after.subjectLabel, 'Senior Ward Clerk, Sample Trust');
      // Another employer never takes it.
      const elsewhere = CandidateProfile(
        experience: [Experience(title: 'Ward Clerk', organisation: 'Example Health')],
      );
      expect(interviewJobs(elsewhere, known: [key]).single.key, 'example-health.ward-clerk');
      // The same job held twice: two keys, two sets of answers.
      const twice = CandidateProfile(
        experience: [
          Experience(title: 'Ward Clerk', organisation: 'Sample Trust', start: '2024-01'),
          Experience(title: 'Ward Clerk', organisation: 'Sample Trust', start: '2020-01'),
        ],
      );
      expect(interviewJobs(twice).map((j) => j.key), [key, '$key.2']);
    });

    test('with no jobs on the profile it asks about the most recent job', () {
      final q = interviewQueue(library, profile: const CandidateProfile(), month: '2026-12');
      expect(q.first.text, contains('your most recent job'));
    });

    test('a sitting is five questions; skipped and later ones come back last', () {
      final q = interviewQueue(library, profile: clerk, month: '2026-12');
      expect(nextQuestions(q, {}).length, sittingSize);
      final skipped = _row(q[0], status: 'skipped');
      final later = _row(q[1], status: 'later');
      final done = _row(q[2]);
      final next = nextQuestions(q, {
        for (final r in [skipped, later, done]) r.id: r,
      }, n: q.length);
      expect(next.first.key, q[3].key);
      expect(next.map((i) => i.key), isNot(contains(q[2].key)));
      expect(next[next.length - 2].key, q[0].key);
      expect(next.last.key, q[1].key);
      final progress = layerProgress(q, {
        for (final r in [skipped, later, done]) r.id: r,
      });
      expect(progress[InterviewLayer.past]!.answered, 1);
      expect(progress[InterviewLayer.past]!.later, 1);
    });

    test('open Confirm your profile questions are merged in first', () {
      final old = ProfileQuestion(
        id: 'q1',
        hlc: '',
        deleted: false,
        topic: 'Start date',
        question: 'When did you start at Sample Trust?',
        why: 'Your CV and reference differ.',
        choices: '["2022","2023"]',
        status: 'open',
        answer: '',
        asked: '2026-12-01',
        applied: false,
      );
      final q = interviewQueue(library, profile: clerk, oldQuestions: [old], month: '2026-12');
      expect(q.first.old, old);
      expect(q.first.text, 'When did you start at Sample Trust?');
      expect(q.first.question.options.take(2), ['2022', '2023']);
      expect(q.first.question.why, startsWith('Your CV and reference differ.'));
    });
  });

  group('follow-ups', () {
    final wins = library.byId('job.wins')!;

    test('a thin answer gets at most two, in order', () {
      final f = followUpsFor(wins, 'The ward got busier');
      expect(f.length, maxFollowUps);
      expect(f.first, wins.followUps['action']);
      expect(f.last, wins.followUps['result']);
    });

    test('a full answer gets none, and facts get none', () {
      expect(followUpsFor(wins, 'I cleared a backlog of 200 letters, so patients heard sooner.'), isEmpty);
      expect(followUpsFor(library.byId('past.qualifications')!, 'none'), isEmpty);
    });

    test('a number in words counts', () {
      expect(missingParts('I booked about twenty a day', ['number']), isEmpty);
    });
  });

  group('wordings', () {
    test('three wordings from the person\'s own words only', () {
      final w = builtInWordings(
        'i dealt with lots of calls from patients and made sure the diary was right',
        followUps: ['about 30 a day, so fewer patients were missed'],
        role: 'Ward Clerk',
        organisation: 'Sample Trust',
      );
      expect(w.plain, startsWith('I dealt with lots of calls'));
      expect(w.corporate, startsWith('In my role as Ward Clerk at Sample Trust, I handled many calls'));
      expect(w.corporate, contains('ensured'));
      expect(w.cv, 'About 30 a day, so fewer patients were missed');
      for (final v in [w.plain, w.corporate, w.cv]) {
        expect(
          wordingRedLines('i dealt with lots of calls about 30 a day so fewer patients were missed', v),
          isEmpty,
        );
      }
    });

    test('the CV line drops the "I" and stays short', () {
      final w = builtInWordings('I trained new starters on the booking system.');
      expect(w.cv, 'Trained new starters on the booking system');
      final long = builtInWordings('I ${List.filled(40, 'word').join(' ')}');
      expect(long.cv.split(' ').length, lessThanOrEqualTo(30));
    });
  });

  group('red lines', () {
    test('a figure the person did not give is declined', () {
      expect(wordingRedLines('I answered calls', 'Answered 50 calls a day'), [RedLine.inventedFigure]);
      expect(wordingRedLines('I answered calls', 'Answered hundreds of calls'), [RedLine.inventedFigure]);
      expect(wordingRedLines('I answered 1,200 calls', 'Answered 1200 calls'), isEmpty);
    });

    test('a bigger part than the person said is declined', () {
      expect(wordingRedLines('I helped with the go-live', 'Led the go-live'), [RedLine.inflatedRole]);
      expect(wordingRedLines('I led the go-live', 'Led the go-live'), isEmpty);
    });

    test('"helped" dropped from what the person said is declined', () {
      expect(wordingRedLines('I helped set up the new rota', 'Set up the new rota'), [RedLine.inflatedRole]);
      expect(wordingRedLines('I helped set up the new rota', 'Helped set up the new rota'), isEmpty);
      expect(wordingRedLines('I supported the audit', 'Carried out the audit'), [RedLine.inflatedRole]);
    });

    test('"lead" counts only as a verb, not as a title', () {
      expect(strengthOf('I lead the morning huddle'), LineStrength.led);
      expect(strengthOf('I was the team lead for rotas'), LineStrength.did);
      expect(strengthOf('I booked rooms for the lead nurse'), LineStrength.did);
      expect(wordingRedLines('I was the ward lead', 'I was the ward lead'), isEmpty);
      expect(wordingRedLines('I was the ward lead', 'I lead the ward'), [RedLine.inflatedRole]);
      expect(
        wordingRedLines('I typed letters for the lead nurse', 'Typed letters for the lead nurse'),
        isEmpty,
      );
    });

    test('numbers written in words count as figures', () {
      expect(figuresIn('about twenty-five a day'), {'25'});
      expect(figuresIn('two hundred and fifty letters'), {'250'});
      expect(figuresIn('one of the team, three and four'), {'3', '4'});
      expect(wordingRedLines('I answered calls', 'Answered twenty calls a day'), [RedLine.inventedFigure]);
      expect(wordingRedLines('I answered twelve calls', 'Answered 12 calls'), isEmpty);
      expect(wordingRedLines('I answered 100 calls', 'Answered a hundred calls'), isEmpty);
      expect(wordingRedLines('I was one of the team', 'One of the team'), isEmpty);
    });

    test('UK equivalence and right to work are never added', () {
      expect(wordingRedLines('BSc from abroad', 'UK-equivalent BSc'), [RedLine.ukEquivalence]);
      expect(wordingRedLines('I can work in the UK', 'I have settled status'), [RedLine.rightToWork]);
      for (final claim in [
        'I am eligible to work in the UK',
        'Full right to work',
        'No sponsorship required',
        "I don't need sponsorship",
        'I do not require visa sponsorship',
      ]) {
        expect(wordingRedLines('I can start in January', claim), [RedLine.rightToWork], reason: claim);
      }
      expect(wordingRedLines('I am eligible to work in the UK', 'Eligible to work in the UK'), isEmpty);
    });

    test('AI wordings that cross a line fall back to Udyoga\'s own and say why', () {
      const source = 'I helped set up the new booking system';
      final fallback = builtInWordings(source);
      final checked = checkedAiWordings(
        source,
        const Wordings(
          plain: 'I led the new booking system',
          corporate: 'I supported the new system',
          cv: '',
        ),
        fallback,
      );
      expect(checked.wordings.plain, fallback.plain);
      expect(checked.declined['plain'], [RedLine.inflatedRole]);
      expect(checked.wordings.corporate, 'I supported the new system');
      expect(checked.wordings.cv, fallback.cv);
      expect(checked.wordings.origin, 'ai');
    });

    test('an AI wording that repeats a removed contact detail falls back to Udyoga\'s own', () {
      const source = 'I kept the ward diary';
      final fallback = builtInWordings(source);
      final checked = checkedAiWordings(
        source,
        const Wordings(
          plain: 'I kept the ward diary for [removed]',
          corporate: 'I kept the ward diary',
          cv: '',
        ),
        fallback,
      );
      expect(checked.wordings.plain, fallback.plain);
      expect(checked.wordings.corporate, 'I kept the ward diary');
    });

    test('verb strength and the defend-it question', () {
      expect(strengthOf('I led the pilot'), LineStrength.led);
      expect(strengthOf('I assisted the manager'), LineStrength.supported);
      expect(strengthOf('I booked clinics'), LineStrength.did);
      expect(strengthOf('GCSEs, 2018', kind: 'fact'), LineStrength.fact);
      expect(defendQuestion('Booked 40 clinics', LineStrength.did), contains('40'));
      expect(defendQuestion('Supported the audit', LineStrength.supported), contains('your own part'));
      expect(colleagueMessage('Booked clinics', organisation: 'Sample Trust'), contains('"Booked clinics"'));
    });
  });

  group('estimates', () {
    test('a low, rounded-down yearly figure with its working', () {
      const e = Estimate(12, EstimatePeriod.day, daysPerWeek: 4);
      expect(e.raw, 1920);
      expect(e.yearly, 1900);
      expect(e.phrase, 'about 1,900 a year');
      expect(
        e.working,
        contains('12 on a quiet day × 4 days a week × 40 weeks = 1,920, rounded down to 1,900'),
      );
      expect(const Estimate(3, EstimatePeriod.month).yearly, 27);
      expect(const Estimate(25, EstimatePeriod.week).yearly, 1000);
    });
  });

  group('on the book', () {
    late CareerBook book;
    setUp(() async => book = CareerBook(await Store.open(memoryDatabase())));

    test('an answer is saved with its wordings and tag, and follow-ups reword it', () async {
      final item = interviewQueue(library, profile: clerk, month: '2026-12').first;
      final id = await book.saveInterviewAnswer(item, 'I booked clinic appointments');
      expect(id, item.answerId);
      var a = (await book.interviewAnswer(id))!;
      expect(a.tag, 'said');
      expect(a.layer, 'past');
      expect(a.subjectLabel, 'Ward Clerk, Sample Trust');
      expect(wordingsOf(a).corporate, startsWith('In my role as Ward Clerk at Sample Trust'));
      await book.addInterviewFollowUp(id, 'Roughly how many?', 'about 40 a week', item: item);
      a = (await book.interviewAnswer(id))!;
      expect(followUpAnswers(a), ['about 40 a week']);
      expect(wordingsOf(a).plain, contains('About 40 a week.'));
      // A worked-out figure in a follow-up makes the answer an estimate.
      await book.addInterviewFollowUp(
        id,
        'How many a year?',
        'about 1,900 a year',
        item: item,
        estimated: true,
      );
      a = (await book.interviewAnswer(id))!;
      expect(a.tag, 'estimated');
      expect(objs(decodeList(a.followUps)).last['estimated'], isTrue);
      // Saving again keeps one row.
      await book.saveInterviewAnswer(item, 'I booked clinic appointments', tag: EvidenceTag.estimated);
      expect((await book.interviewAnswers()).length, 1);
      expect((await book.interviewAnswer(id))!.tag, 'estimated');
    });

    test('a suggestion never reaches the profile until it is confirmed', () async {
      final item = interviewQueue(library, profile: clerk, month: '2026-12').first;
      final id = await book.saveInterviewAnswer(
        item,
        'I booked clinics',
        tag: EvidenceTag.suggested,
        source: 'ai',
      );
      final line = await book.keepEvidenceLine(id, version: 'cv', body: 'Booked clinics');
      var lines = await book.evidenceLines();
      expect(lines.single.tag, 'suggested');
      expect(lines.single.confirmed, isFalse);
      expect(exportableLines(lines), isEmpty);
      expect(await book.addLineToProfile(line), RedLine.unconfirmedSuggestion);
      expect((await book.profile()).achievements, isEmpty);
      await book.confirmEvidenceLine(line);
      lines = await book.evidenceLines();
      expect(lines.single.tag, 'said');
      expect(exportableLines(lines).single.body, 'Booked clinics');
      expect(await book.addLineToProfile(line), isNull);
      expect((await book.profile()).achievements, ['Booked clinics']);
      expect((await book.evidenceLines()).single.used, 'profile');
      expect((await book.interviewAnswer(id))!.chosen, 'cv');
      // Both are queued for sync like the rest of Udyoga.
      final queued = await book.db.select(book.db.outbox).get();
      expect(
        queued.map((o) => o.entity).toSet(),
        containsAll(['career_interview_answers', 'career_evidence_lines']),
      );
    });

    test('an AI wording kept from a said answer is Suggested until confirmed', () async {
      final item = interviewQueue(library, profile: clerk, month: '2026-12').first;
      final id = await book.saveInterviewAnswer(item, 'I booked clinics');
      await book.keepEvidenceLine(id, version: 'plain', body: 'I booked clinics.', fromAi: true);
      await book.keepEvidenceLine(id, version: 'cv', body: 'Booked clinics');
      final lines = await book.evidenceLines();
      expect(lines.map((l) => l.tag), containsAll(['suggested', 'said']));
      expect(exportableLines(lines).single.body, 'Booked clinics');
      expect(lines.firstWhere((l) => l.body == 'Booked clinics').sourceLink, 'answer:$id');
    });

    test('an estimate in a follow-up never turns a suggestion into the person\'s own', () async {
      final item = interviewQueue(library, profile: clerk, month: '2026-12').first;
      final id = await book.saveInterviewAnswer(
        item,
        'I booked clinics',
        tag: EvidenceTag.suggested,
        source: 'ai',
      );
      await book.addInterviewFollowUp(id, 'How many?', 'about 40 a week', item: item, estimated: true);
      expect((await book.interviewAnswer(id))!.tag, 'suggested');
    });

    test('a suggested answer to an old question reaches Confirm your profile only once confirmed', () async {
      await book.addQuestions(const [
        QuestionDraft(topic: 'Notice', question: 'What is your notice period?'),
      ], today: '2026-12-01');
      final item = interviewQueue(
        library,
        profile: clerk,
        oldQuestions: await book.questions(),
        month: '2026-12',
      ).first;
      expect(item.old, isNotNull);
      final id = await book.saveInterviewAnswer(item, 'Four weeks', tag: EvidenceTag.suggested, source: 'ai');
      expect((await book.questions()).single.status, 'open');
      expect(await book.settled(), isEmpty);
      expect(await book.unapplied(), isEmpty);
      final line = await book.keepEvidenceLine(id, version: 'plain', body: 'Four weeks');
      expect((await book.questions()).single.status, 'open', reason: 'kept, but not confirmed');
      await book.confirmEvidenceLine(line);
      final notice = (await book.questions()).single;
      expect(notice.status, 'answered');
      expect(notice.answer, 'Four weeks');
      expect(await book.settled(), ['Notice: Four weeks']);
      expect((await book.interviewAnswer(id))!.tag, 'said');
    });

    test('do later makes one to-do per question, ticked done when it is answered', () async {
      final q = interviewQueue(library, profile: clerk, month: '2026-12');
      await book.interviewLater(q[0], today: '2026-12-15', due: '2026-12-22');
      await book.interviewLater(q[0], today: '2026-12-16', due: '2026-12-23');
      var todo = (await book.todos()).single;
      expect(todo.id, ProfileInterviewBook.laterTodoId(q[0].answerId));
      expect(todo.target, '2026-12-23');
      await book.saveInterviewAnswer(q[0], 'I booked clinics', now: DateTime(2026, 12, 18, 9));
      todo = (await book.todos()).single;
      expect(todo.status, 'done');
      expect(todo.done, '2026-12-18');
    });

    test('help edits to old questions are kept for each question, not shared', () async {
      await book.addQuestions(const [
        QuestionDraft(topic: 'Start date', question: 'When did you start?'),
        QuestionDraft(topic: 'Notice', question: 'What is your notice period?'),
      ], today: '2026-12-01');
      final q = interviewQueue(
        library,
        profile: clerk,
        oldQuestions: await book.questions(),
        month: '2026-12',
      );
      expect(q[0].questionId, isNot(q[1].questionId));
      await book.saveHelpEdit(q[0].questionId, (why: null, how: 'Check your contract', where: null));
      final edits = await book.helpEdits();
      expect(q[0].question.withEdits(edits[q[0].questionId]).how, 'Check your contract');
      expect(edits[q[1].questionId], isNull);
      expect(edits[library.merged!.id], isNull);
    });

    test('do later saves a to-do with where to look; skip comes back', () async {
      final q = interviewQueue(library, profile: clerk, month: '2026-12');
      await book.interviewLater(q[0], today: '2026-12-15', due: '2026-12-22');
      await book.skipInterviewQuestion(q[1]);
      final todo = (await book.todos()).single;
      expect(todo.title, 'Find the answer: ${q[0].text}');
      expect(todo.why, contains('Where to look: Your job description or contract'));
      final answers = {for (final a in await book.interviewAnswers()) a.id: a};
      expect(answers[q[0].answerId]!.status, 'later');
      expect(nextQuestions(q, answers).first.key, q[2].key);
      // An answered question is never put back to later.
      await book.saveInterviewAnswer(q[2], 'I booked clinics');
      await book.skipInterviewQuestion(q[2]);
      expect((await book.interviewAnswer(q[2].answerId))!.status, 'answered');
    });

    test('answers given to Confirm your profile are merged once; open ones are answered there too', () async {
      await book.addQuestions(const [
        QuestionDraft(topic: 'Start date', question: 'When did you start?', choices: ['2022', '2023']),
        QuestionDraft(topic: 'Notice', question: 'What is your notice period?'),
      ], today: '2026-12-01');
      final qs = await book.questions(status: 'open');
      final start = qs.firstWhere((q) => q.topic == 'Start date');
      await book.answerQuestion(start, '2022', today: '2026-12-02');
      expect(await book.mergeOldAnswers(), 1);
      expect(await book.mergeOldAnswers(), 0);
      final merged = (await book.interviewAnswers()).single;
      expect(merged.answer, '2022');
      expect(merged.topic, 'confirm');
      expect(merged.source, 'question');
      expect(merged.sourceLink, 'question:${start.id}');

      final queue = interviewQueue(
        library,
        profile: clerk,
        oldQuestions: await book.questions(status: 'open'),
        month: '2026-12',
      );
      expect(queue.first.text, 'What is your notice period?');
      await book.saveInterviewAnswer(queue.first, 'Four weeks');
      final notice = (await book.questions()).firstWhere((q) => q.topic == 'Notice');
      expect(notice.status, 'answered');
      expect(notice.answer, 'Four weeks');
      expect(await book.unapplied(), isNotEmpty);
      expect(await book.mergeOldAnswers(), 0, reason: 'already in the interview');
    });

    test('answers given to Confirm your profile count in the queue and stay in step', () async {
      await book.addQuestions(const [
        QuestionDraft(topic: 'Start date', question: 'When did you start?'),
        QuestionDraft(topic: 'Notice', question: 'What is your notice period?'),
      ], today: '2026-12-01');
      final start = (await book.questions()).firstWhere((q) => q.topic == 'Start date');
      await book.answerQuestion(start, '2022', today: '2026-12-02');
      await book.mergeOldAnswers();
      Future<Map<String, InterviewAnswerRow>> answers() async => {
        for (final a in await book.interviewAnswers()) a.id: a,
      };
      final queue = interviewQueue(
        library,
        profile: clerk,
        oldQuestions: await book.questions(),
        month: '2026-12',
      );
      expect(queue.take(2).map((i) => i.text), ['When did you start?', 'What is your notice period?']);
      expect(layerProgress(queue, await answers())[InterviewLayer.past]!.answered, 1);
      expect(nextQuestions(queue, await answers()).first.text, 'What is your notice period?');

      // Changed in Confirm your profile: changed here too.
      await book.answerQuestion(
        (await book.questions()).firstWhere((q) => q.id == start.id),
        '2021',
        today: '2026-12-03',
      );
      expect(await book.mergeOldAnswers(), 1);
      expect((await book.interviewAnswer(queue.first.answerId))!.answer, '2021');

      // Answered again in the interview: that answer wins, and both agree.
      await book.saveInterviewAnswer(queue.first, 'March 2021');
      expect((await book.questions()).firstWhere((q) => q.id == start.id).answer, 'March 2021');
      expect(await book.mergeOldAnswers(), 0);
      expect((await book.interviewAnswer(queue.first.answerId))!.answer, 'March 2021');
    });

    test('the AI switch is on by default and can be turned off; help edits are kept', () async {
      expect(await book.interviewAi(), isTrue);
      await book.setInterviewAi(false);
      expect(await book.interviewAi(), isFalse);
      await book.saveHelpEdit('job.duties', (why: null, how: 'My own tip', where: ['My folder']));
      final edits = await book.helpEdits();
      final edited = library.byId('job.duties')!.withEdits(edits['job.duties']);
      expect(edited.how, 'My own tip');
      expect(edited.where, ['My folder']);
      expect(edited.why, library.byId('job.duties')!.why);
    });

    test('a sitting is logged by counts only', () async {
      final s = sittingSummary(answered: 3, later: 1, skipped: 1);
      expect(s.title, 'Profile interview: 3 answered');
      expect(s.detail, '1 for later, 1 skipped');
      await book.addStep(ActivityKind.profileInterview, s.title, detail: s.detail);
      expect((await book.activity(kind: ActivityKind.profileInterview)).single.title, s.title);
    });

    test('both tables are synced', () {
      expect(book.db.syncedTables, containsAll(['career_interview_answers', 'career_evidence_lines']));
    });
  });
}

InterviewAnswerRow _row(InterviewItem i, {String status = 'answered'}) => InterviewAnswerRow(
  id: i.answerId,
  hlc: '',
  deleted: false,
  layer: i.layer.name,
  topic: i.topic,
  questionId: i.questionId,
  subject: i.subject,
  subjectLabel: i.subjectLabel,
  answer: status == 'answered' ? 'An answer' : '',
  followUps: '[]',
  tag: 'said',
  source: 'you',
  sourceLink: '',
  wordings: '{}',
  chosen: '',
  status: status,
  created: '2026-12-15T10:00:00',
  changed: '2026-12-15T10:00:00',
);
