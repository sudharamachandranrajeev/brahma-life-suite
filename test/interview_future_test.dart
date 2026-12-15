// The Future layer (profile interview plan, Release 3): target roles, the
// gap analysis for each, learning gaps that reach Vidya only once
// approved, and the progress views (counts, never a score on the person).
// Every person and employer here is made up.
import 'dart:convert';
import 'dart:io';

import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:flutter_test/flutter_test.dart';
import 'package:udyoga/domain/book.dart';
import 'package:udyoga/domain/interview_future.dart';
import 'package:udyoga/domain/interview_help.dart';
import 'package:udyoga/domain/json.dart';
import 'package:udyoga/domain/profile.dart';
import 'package:udyoga/domain/profile_interview.dart';
import 'package:udyoga/domain/search_plans.dart';
import 'package:udyoga/domain/todos.dart';

import 'support.dart';

final library = InterviewLibrary.parse(File(InterviewLibrary.assetPath).readAsStringSync());

const clerk = CandidateProfile(
  name: 'Sam Sample',
  email: 'sam@example.com',
  country: 'GB',
  experience: [Experience(title: 'Ward Clerk', organisation: 'Sample Trust', start: '2022-01')],
  targets: Targets(roles: ['Project Support Officer', 'Gardener', 'project support officer']),
);

const plans = [
  SearchPlan.byDefault,
  SearchPlan(id: 'p1', name: 'Digital', roles: ['Clinical Systems Trainer', 'Gardener']),
  SearchPlan(id: 'p2', name: 'Paused', roles: ['Medical Secretary'], paused: true),
];

OwnEvidence said(String text) => (text: text, tag: EvidenceTag.said, source: 'line');

void main() {
  group('the library', () {
    test('three target families, each with cited criteria, essentials and feeder routes', () {
      expect(library.targets.map((t) => t.id), ['admin', 'digital', 'project']);
      for (final t in library.targets) {
        expect(t.criteria.where((c) => c.essential), isNotEmpty, reason: t.id);
        expect(t.feeders, isNotEmpty, reason: t.id);
        expect(t.sources, isNotEmpty, reason: t.id);
        for (final s in t.sources) {
          expect(s.url, startsWith('https://'), reason: t.id);
        }
      }
      // Epic credentials come with the job: no course is offered for them.
      final epic = library.target('digital')!.criteria.firstWhere((c) => c.id == 'digital.epic');
      expect(epic.learn, isFalse);
      expect(library.byId('future.gap')!.scope, QuestionScope.target);
    });

    test('a title goes to its most specific family', () {
      expect(familyOf(library, 'Project Support Officer')?.id, 'project');
      expect(familyOf(library, 'Project Coordinator')?.id, 'project');
      expect(familyOf(library, 'Clinical Systems Trainer')?.id, 'digital');
      expect(familyOf(library, 'Medical Secretary')?.id, 'admin');
      expect(familyOf(library, 'Admin Officer')?.id, 'admin');
      expect(familyOf(library, 'EPR Trainer')?.id, 'digital');
      expect(familyOf(library, 'Gardener'), isNull);
    });

    test('a family matches whole words only, never a word inside another', () {
      for (final title in [
        'Badminton coach',
        'Police officer',
        'Finance officer',
        'Digital marketing executive',
        'Epicure chef',
      ]) {
        expect(familyOf(library, title), isNull, reason: title);
      }
    });
  });

  group('target roles', () {
    test('built-in first, then My preferences, then active search plans, each once', () {
      final targets = interviewTargets(library, profile: clerk, plans: plans);
      expect(targets.map((t) => (t.label, t.origin)), [
        ('Band 4 or 5 administration and coordination', TargetOrigin.builtIn),
        ('Epic and NHS digital', TargetOrigin.builtIn),
        ('Project coordination and support', TargetOrigin.builtIn),
        ('Gardener', TargetOrigin.preferences),
      ]);
      // Keys never look like job keys (which have a dot).
      for (final t in targets) {
        expect(t.key, isNot(contains('.')), reason: t.key);
      }
      // A saved role with no advert that fits a family is checked there, once.
      expect(targets[0].covers, isEmpty, reason: 'the paused plan is left out');
      expect(targets[1].covers, ['Clinical Systems Trainer']);
      expect(targets[2].covers, ['Project Support Officer']);
      // A role that fits no family has no criteria until an advert is checked.
      expect(targets[3].criteria, isEmpty);
    });

    test("an advert checked for the same title gives the role that advert's criteria", () {
      final targets = interviewTargets(
        library,
        profile: clerk,
        adverts: [
          (
            title: 'PROJECT SUPPORT OFFICER',
            criteria: const [AdvertCriterion('c1', 'Experience of SharePoint')],
          ),
        ],
      );
      final pso = targets.firstWhere((t) => t.label == 'Project Support Officer');
      expect(targets.firstWhere((t) => t.key == familyTargetKey('project')).covers, isEmpty);
      expect(pso.fromAdvert, isTrue);
      expect(pso.criteria.single.text, 'Experience of SharePoint');
      expect(pso.typical(pso.criteria.single), isNull);
    });

    test('the queue asks the gap question once per target, between Current and the month', () {
      final targets = interviewTargets(library, profile: clerk);
      final q = interviewQueue(
        library,
        profile: clerk,
        month: '2026-12',
        targets: [for (final t in targets) t.queue],
      );
      final gaps = q.where((i) => i.questionId == 'future.gap').toList();
      expect(gaps.length, targets.length);
      expect(gaps.first.text, contains('Band 4 or 5 administration and coordination'));
      expect(gaps.first.prefill.length, library.target('admin')!.criteria.length);
      expect(gaps.first.prefill.first.source, 'target');
      expect(q.last.questionId, 'current.month');
      expect(
        q.indexWhere((i) => i.layer == InterviewLayer.future),
        greaterThan(
          q.lastIndexWhere((i) => i.layer == InterviewLayer.current && i.questionId != 'current.month'),
        ),
      );
    });
  });

  group('gap analysis', () {
    final admin = interviewTargets(library, profile: const CandidateProfile()).first;

    test('counts criteria with written evidence and says plainly when essentials are unmet', () {
      final g = analyseTarget(admin, [
        said('I took minutes at team meetings and typed up the follow up actions'),
        (
          text: 'Kept patient information confidential under data protection rules',
          tag: EvidenceTag.suggested,
          source: 'line',
        ),
      ]);
      expect(g.map.length, admin.criteria.length);
      expect(g.shown, 1);
      expect(g.evidence, 1);
      // A suggestion is never counted as written evidence.
      expect(g.unmet.map((c) => c.id), contains('admin.confidentiality'));
      expect(g.unmet.length, admin.criteria.where((c) => c.essential).length);
      final statement = unmetStatement(g)!;
      expect(statement, contains('Against typical criteria for ${admin.label}'));
      expect(statement, contains('Udyoga found no written evidence that matches 6 essential criteria'));
      expect(statement, contains('a route that leads here'));
      // Typical criteria are only typical: no forecast of the scoring.
      expect(statement, isNot(contains('likely')));
      final advert = InterviewTarget(
        key: roleTargetKey('Ward Clerk'),
        label: 'Ward Clerk',
        origin: TargetOrigin.preferences,
        criteria: const [AdvertCriterion('c1', 'Experience of SharePoint')],
        fromAdvert: true,
      );
      expect(
        unmetStatement(analyseTarget(advert, const [])),
        contains('Udyoga found no written evidence that matches 1 essential criterion of the advert'),
      );
      expect(unmetStatement(analyseTarget(advert, const [])), contains('likely to be scored low'));
      expect(g.routes, admin.family!.feeders);
      expect(g.missing.length, admin.criteria.length - 1);
    });

    test('a role with no family gets the general routes; a build tip is always given', () {
      final gardener = interviewTargets(library, profile: clerk).firstWhere((t) => t.label == 'Gardener');
      final g = analyseTarget(gardener, const []);
      expect(g.routes, genericFeeders);
      // Only the staff bank rests on what recruiters say; the rest says it is coaches' advice.
      expect(genericFeeders.where((f) => f.why.contains('Recruiters')).single.role, contains('staff bank'));
      expect(genericFeeders.last.why, startsWith('Advice from coaches, not from panels'));
      expect(unmetStatement(g), isNull);
      const c = AdvertCriterion('x', 'Experience of SharePoint');
      expect(buildTip(gardener, c), isNotEmpty);
      expect(buildTip(admin, admin.criteria.first), admin.family!.criteria.first.build);
    });

    test('Future answers are plans and gaps, never evidence', () async {
      final book = CareerBook(await Store.open(memoryDatabase()));
      await book.saveProfile(clerk);
      final q = interviewQueue(library, profile: clerk, month: '2026-12');
      await book.saveInterviewAnswer(
        q.firstWhere((i) => i.questionId == 'future.picture'),
        'Coordinating a busy outpatient service',
      );
      await book.saveInterviewAnswer(
        q.firstWhere((i) => i.questionId == 'job.duties'),
        'Booked outpatient appointments every day',
      );
      final own = ownEvidence(answers: await book.interviewAnswers());
      expect(own.map((e) => e.text), ['Booked outpatient appointments every day']);
      expect(privateQuestionIds, contains('future.gap'));
      await book.db.close();
    });
  });

  group('learning gaps for Vidya', () {
    late CareerBook book;
    setUp(() async {
      book = CareerBook(await Store.open(memoryDatabase()));
      await book.saveProfile(clerk);
    });
    tearDown(() => book.db.close());

    test('only gaps a course could close are offered; added ones and states are kept per gap', () async {
      final targets = interviewTargets(library, profile: const CandidateProfile());
      final gaps = [for (final t in targets) analyseTarget(t, const [])];
      var offered = vidyaGaps(gaps, const {});
      expect(offered.map((g) => g.criterion), isNot(contains('Epic certification or credentials')));
      expect(offered.every((g) => g.state == VidyaGapState.suggested), isTrue);
      final first = offered.first;
      final declined = offered[1].key;

      // The person adds one Udyoga did not offer, approves one and turns one down.
      final epicKey = vidyaGapKey(targets[1].key, 'Epic certification or credentials');
      await book.setVidyaGapState(epicKey, VidyaGapState.suggested);
      await book.setVidyaGapState(first.key, VidyaGapState.approved);
      await book.setVidyaGapState(declined, VidyaGapState.declined);
      final states = await book.vidyaGapStates([for (final g in offered) g.key, epicKey]);
      offered = vidyaGaps(gaps, states);
      expect(offered.map((g) => g.criterion), contains('Epic certification or credentials'));
      expect(offered.where((g) => g.approved).single.key, first.key);
      expect(offered.map((g) => g.key), isNot(contains(declined)));
    });

    test('nothing reaches Vidya until approved; only approved gaps are sent, never an answer', () async {
      final targets = interviewTargets(library, profile: const CandidateProfile());
      final gaps = [for (final t in targets) analyseTarget(t, const [])];
      final offered = vidyaGaps(gaps, const {});
      // The person's own gap answer, which must never leave with the plan.
      final q = interviewQueue(
        library,
        profile: clerk,
        month: '2026-12',
        targets: [for (final t in targets) t.queue],
      );
      await book.saveInterviewAnswer(
        q.firstWhere((i) => i.questionId == 'future.gap'),
        'Never typed minutes, private note 4471',
      );

      expect(await book.sendGapsToVidya(offered, now: '2026-12-15T09:00:00'), 0);
      expect(await book.db.select(book.db.bridgeStudyPlans).get(), isEmpty);
      expect(await book.vidyaGapsSent(), isNull);

      await book.setVidyaGapState(offered.first.key, VidyaGapState.approved);
      final approved = vidyaGaps(gaps, await book.vidyaGapStates([for (final g in offered) g.key]));
      expect(await book.sendGapsToVidya(approved, now: '2026-12-15T10:00:00'), 1);
      final row = (await book.db.select(book.db.bridgeStudyPlans).get()).single;
      expect((row.id, row.source), (interviewGapsPlanId, 'udyoga'));
      final plan = decodeObject(row.plan);
      expect(plan['format'], 'vidya-curriculum');
      final topics = [
        for (final c in plan['courses'] as List)
          for (final t in (c as Json)['topics'] as List) (t as Json)['title'],
      ];
      expect(topics, [offered.first.criterion]);
      expect(jsonEncode(plan), isNot(contains('Sam Sample')));
      expect(jsonEncode(plan), isNot(contains('private note 4471')));
      final sent = await book.vidyaGapsSent();
      expect(sent?.updated, '2026-12-15T10:00:00');
      expect(vidyaPlanChanged(approved, sent?.plan), isFalse);
      expect(staleVidyaTopics(approved, sent?.plan), isEmpty);
      expect(vidyaGapsText(approved), contains(offered.first.criterion));
      expect(vidyaGapsText(approved), isNot(contains(offered[1].criterion)));

      // Approval taken back: the plan in Vidya is out of date and says what is left over.
      await book.setVidyaGapState(offered.first.key, VidyaGapState.suggested);
      final none = vidyaGaps(gaps, await book.vidyaGapStates([for (final g in offered) g.key]));
      expect(vidyaPlanChanged(none, sent?.plan), isTrue);
      expect(staleVidyaTopics(none, sent?.plan).single.topic, offered.first.criterion);
      // Sending none takes it back the way sync does: emptied and marked deleted.
      expect(await book.sendGapsToVidya(none, now: '2026-12-15T11:00:00'), 0);
      expect(await book.vidyaGapsSent(), isNull);
      final gone = (await book.db.select(book.db.bridgeStudyPlans).get()).single;
      expect((gone.plan, gone.updated, gone.deleted), ('{}', '2026-12-15T11:00:00', true));
      expect(vidyaPlanChanged(none, null), isFalse);
    });

    test('an approval for a role renamed or removed is kept, shown and readable', () async {
      final key = vidyaGapKey(roleTargetKey('Old Role'), 'Taking minutes');
      await book.setVidyaGapState(
        key,
        VidyaGapState.approved,
        target: 'Old Role',
        criterion: 'Taking minutes',
        essential: true,
      );
      // A later change of state keeps the labels.
      await book.setVidyaGapState(key, VidyaGapState.approved);
      final orphans = await book.orphanVidyaGaps(const {});
      expect(orphans.map((g) => (g.target, g.criterion, g.essential, g.orphan)), [
        ('Old Role', 'Taking minutes', true, true),
      ]);
      expect(await book.orphanVidyaGaps({key}), isEmpty);
      await book.setVidyaGapState(key, VidyaGapState.suggested);
      expect(await book.orphanVidyaGaps(const {}), isEmpty);
    });

    test('Build it at work adds one to-do, however often it is pressed', () async {
      final admin = interviewTargets(library, profile: const CandidateProfile()).first;
      final c = admin.criteria.first;
      final a = await book.buildAtWork(admin, c, today: '2026-12-15', due: '2027-01-14');
      final b = await book.buildAtWork(admin, c, today: '2026-12-15', due: '2027-01-14');
      expect(a, b);
      final todos = await book.todos();
      expect(todos.where((t) => t.title == 'Build evidence at work: ${c.text}').length, 1);
      expect(todos.single.target, '2027-01-14');

      // One that exists is left as the person made it.
      await book.saveTodo(id: a, title: 'My own wording', due: '2027-02-01', today: '2026-12-16');
      expect(await book.buildAtWork(admin, c, today: '2026-12-17', due: '2027-01-16'), a);
      expect((await book.todos()).single.title, 'My own wording');

      // One the person deleted comes back under the same id, open again.
      await book.remove(book.db.careerGrowth, a);
      expect(await book.todos(), isEmpty);
      expect(await book.buildAtWork(admin, c, today: '2026-12-18', due: '2027-01-17'), a);
      final back = (await book.todos()).single;
      expect((back.id, back.status, back.target), (a, 'planned', '2027-01-17'));
      expect((await book.db.select(book.db.careerGrowth).get()).length, 1);
    });
  });

  group('progress', () {
    test('strength by layer, before and after, and the week are counts', () async {
      final book = CareerBook(await Store.open(memoryDatabase()));
      await book.saveProfile(clerk);
      final q = interviewQueue(library, profile: clerk, month: '2026-12');
      final at = DateTime(2026, 12, 14, 9);
      final duties = await book.saveInterviewAnswer(
        q.firstWhere((i) => i.questionId == 'job.duties'),
        'booked appointments',
        now: at,
      );
      await book.saveInterviewAnswer(
        q.firstWhere((i) => i.questionId == 'future.picture'),
        'Band 5',
        now: at,
      );
      await book.keepEvidenceLine(
        duties,
        version: 'plain',
        body: 'I booked outpatient appointments.',
        now: at,
      );
      await book.keepEvidenceLine(duties, version: 'ai', body: 'I managed bookings.', fromAi: true, now: at);
      final answers = await book.interviewAnswers();
      final lines = await book.evidenceLines();

      final s = strengthByLayer(answers, lines);
      expect(s[InterviewLayer.past], (answered: 1, lines: 2, ready: 1));
      expect(s[InterviewLayer.future], (answered: 1, lines: 0, ready: 0));
      expect(s[InterviewLayer.current], (answered: 0, lines: 0, ready: 0));

      final pairs = beforeAfter(answers, lines);
      expect(pairs.map((p) => (p.before, p.after, p.ready)).toSet(), {
        ('booked appointments', 'I booked outpatient appointments.', true),
        ('booked appointments', 'I managed bookings.', false),
      });
      expect(pairs.first.questionId, 'job.duties');
      expect(
        askedQuestion(library, 'job.duties', 'Ward Clerk, Sample Trust'),
        'What did you do day to day as Ward Clerk, Sample Trust?',
      );

      final week = weekSummary(answers, lines, since: '2026-12-09');
      expect(week, (answered: 2, kept: 2, ready: 1));
      expect(
        weekLine(week),
        'This week in your profile interview: 2 answers, 2 lines kept (1 ready for a CV).',
      );
      expect(weekLine(weekSummary(answers, lines, since: '2026-12-15')), isNull);

      // Editing last week's answer this week does not count it again.
      await book.saveInterviewAnswer(
        q.firstWhere((i) => i.questionId == 'job.duties'),
        'booked appointments and letters',
        now: DateTime(2026, 12, 15, 9),
      );
      final edited = await book.interviewAnswers();
      expect(weekSummary(edited, lines, since: '2026-12-15').answered, 0);
      await book.db.close();
    });

    test('answers about a role no longer in the targets are shown, not counted', () async {
      final book = CareerBook(await Store.open(memoryDatabase()));
      await book.saveProfile(clerk);
      final old = interviewTargets(
        library,
        profile: const CandidateProfile(targets: Targets(roles: ['Florist'])),
      );
      final q = interviewQueue(
        library,
        profile: clerk,
        month: '2026-12',
        targets: [for (final t in old) t.queue],
      );
      await book.saveInterviewAnswer(
        q.firstWhere((i) => i.questionId == 'future.gap' && i.subjectLabel == 'Florist'),
        'Never pruned roses',
      );
      final answers = await book.interviewAnswers();
      final now = {for (final t in interviewTargets(library, profile: clerk)) t.key};
      expect(strengthByLayer(answers, const [])[InterviewLayer.future]!.answered, 1);
      expect(strengthByLayer(answers, const [], targetKeys: now)[InterviewLayer.future]!.answered, 0);
      expect(orphanTargetAnswers(answers, now).single.answer, 'Never pruned roses');
      expect(orphanTargetAnswers(answers, {for (final t in old) t.key}), isEmpty);
      await book.db.close();
    });
  });
}
