// Help everywhere, employer styles, advert mapping and weak-spot coaching
// (profile interview plan, Release 2): the built-in help and weak spots are
// complete and cited, the style is guessed from the job, an advert's
// criteria are read offline and mapped to the person's own evidence, weak
// spots are found in their records, and the hard rules decline what they
// must. Every person and employer here is made up.
import 'dart:io';

import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:flutter_test/flutter_test.dart';
import 'package:udyoga/db/database.dart';
import 'package:udyoga/domain/book.dart';
import 'package:udyoga/domain/companion.dart';
import 'package:udyoga/domain/companion_book.dart';
import 'package:udyoga/domain/eligibility.dart';
import 'package:udyoga/domain/interview_help.dart';
import 'package:udyoga/domain/profile.dart';
import 'package:udyoga/domain/profile_interview.dart';

import 'support.dart';

final library = InterviewLibrary.parse(File(InterviewLibrary.assetPath).readAsStringSync());

const clerk = CandidateProfile(
  name: 'Sam Sample',
  email: 'sam@example.com',
  phone: '07700 900123',
  country: 'GB',
  experience: [
    Experience(title: 'Shop Assistant', organisation: 'Example Stores', start: '2017-03', end: '2019-04'),
    Experience(title: 'Stock Controller', organisation: 'Example Depot', start: '2020-06'),
  ],
  targets: Targets(roles: ['Ward Clerk', 'Data Officer', 'Project Support Officer']),
);

OwnEvidence said(String text) => (text: text, tag: EvidenceTag.said, source: 'line');
OwnEvidence suggested(String text) => (text: text, tag: EvidenceTag.suggested, source: 'line');

void main() {
  group('the built-in library', () {
    test('every help entry has all five parts, a draft, tailoring for every style and https sources', () {
      expect(library.help.map((h) => h.id), [
        'help.fit.gap',
        'help.eligibility.rights',
        'help.eligibility.condition',
        'help.practice.feedback',
        'help.form.answer',
        'help.advert.criterion',
      ]);
      for (final h in library.help) {
        expect(h.question, isNotEmpty, reason: h.id);
        expect(h.why, isNotEmpty, reason: h.id);
        expect(h.how, isNotEmpty, reason: h.id);
        expect(h.where, isNotEmpty, reason: h.id);
        expect(h.options, isNotEmpty, reason: h.id);
        expect(h.tailoring.keys.toSet(), library.styles.keys.toSet(), reason: h.id);
        for (final s in h.sources) {
          expect(s.url, startsWith('https://'), reason: h.id);
        }
        expect(helpRules[h.id], isNotEmpty, reason: '${h.id} names its rules');
      }
    });

    test('every style has a guide, and every weak spot has the five parts of honest feedback', () {
      expect(library.styleGuides.keys.toSet(), library.styles.keys.toSet());
      for (final g in library.styleGuides.values) {
        expect(g.checklist, isNotEmpty, reason: g.id);
        expect(g.sources, isNotEmpty, reason: g.id);
        for (final s in g.sources) {
          expect(s.url, startsWith('https://'), reason: g.id);
        }
      }
      expect(library.weakSpots.length, 10);
      for (final w in library.weakSpots) {
        for (final part in [w.title, w.spot, w.panel, w.alternative, w.action, w.reach]) {
          expect(part, isNotEmpty, reason: w.id);
        }
        expect(w.sources, isNotEmpty, reason: w.id);
        expect(helpRules[w.id], isNotEmpty, reason: '${w.id} names its rules');
      }
      // Weak evidence says where it comes from.
      expect(EvidenceStrength.weak.label, contains('advice from coaches, not from panels'));
      expect(library.weakSpot('gap')!.evidence, EvidenceStrength.weak);
    });

    test('the advice never labels the person or predicts an outcome', () {
      final text = File(InterviewLibrary.assetPath).readAsStringSync().toLowerCase();
      for (final banned in [
        'weak candidate',
        'unsuitable',
        'you will get',
        'guarantee',
        'you are not good',
      ]) {
        expect(text, isNot(contains(banned)), reason: banned);
      }
    });
  });

  group('employer styles', () {
    test('are guessed from the job', () {
      expect(guessEmployerStyle(title: 'Ward Clerk', employer: 'Sample NHS Foundation Trust'), 'nhs');
      expect(guessEmployerStyle(title: 'EPR Trainer', employer: 'Sample NHS Trust'), 'digital');
      expect(
        guessEmployerStyle(
          title: 'Administrator',
          employer: 'Sample Trust',
          text: 'Agenda for Change. Epic go-live.',
        ),
        'digital',
      );
      expect(guessEmployerStyle(title: 'Executive Officer', employer: 'Department for Examples'), 'civil');
      expect(guessEmployerStyle(title: 'Project Support Officer', employer: 'Example Ltd'), 'project');
      expect(guessEmployerStyle(title: 'Sales Assistant', employer: 'Example Ltd'), 'private');
      expect(const HelpPoint('help.form.answer', asks: 'Why this job?').guessedStyle, 'nhs');
      expect(const HelpPoint('help.form.answer', asks: '', style: 'civil').guessedStyle, 'civil');
    });

    test('the one picked is kept', () async {
      final book = CareerBook(await Store.open(memoryDatabase()));
      expect(await book.interviewStyle(), '');
      await book.setInterviewStyle('civil');
      expect(await book.interviewStyle(), 'civil');
    });
  });

  group('help everywhere', () {
    test('eligibility lines that need help get the right entry; the rest get none', () {
      expect(helpIdForEligibility(EligibilityKind.rightToWork), 'help.eligibility.rights');
      expect(helpIdForEligibility(EligibilityKind.noSponsorship), 'help.eligibility.rights');
      expect(helpIdForEligibility(EligibilityKind.language), 'help.eligibility.condition');
      expect(helpIdForEligibility(EligibilityKind.sponsorshipOffered), isNull);
      for (final k in EligibilityKind.values) {
        final id = helpIdForEligibility(k);
        if (id != null) expect(library.helpById(id), isNotNull, reason: k.name);
      }
    });

    test('drafts put the person\'s own fitting evidence first, and built-in drafts are Suggested', () {
      final help = library.helpById('help.fit.gap')!;
      final drafts = helpDrafts(help, 'Experience of maintaining patient records', [
        said('I kept stock records accurate and checked them weekly'),
        said('I served customers on the till'),
      ]);
      expect(drafts.first.text, 'I kept stock records accurate and checked them weekly');
      expect(drafts.first.tag, EvidenceTag.said);
      expect(drafts.where((d) => d.text.contains('till')), isEmpty, reason: 'does not fit');
      final builtIn = drafts.where((d) => d.source == 'library');
      expect(builtIn.length, help.options.length);
      expect(builtIn.every((d) => d.tag == EvidenceTag.suggested), isTrue);
    });

    test('contact details never go to the AI', () {
      final out = withoutContacts(
        'Sam Sample (sam@example.com, 07700 900123, https://example.com/me) kept the records',
        profile: clerk,
      );
      for (final private in ['Sam Sample', 'sam@example.com', '07700 900123', 'example.com']) {
        expect(out, isNot(contains(private)), reason: private);
      }
      expect(out, contains('kept the records'));
    });
  });

  group('advert mapping', () {
    const advert = '''
About the role
Join our busy outpatients team.

Person specification
Essential criteria
• Experience of maintaining accurate records
• Good IT skills including Microsoft Excel
Desirable criteria
• Experience of working in the NHS

Benefits
• 27 days annual leave
''';

    test('the essential and desirable criteria are read on the device', () {
      final c = advertCriteria(advert);
      expect(c.map((x) => (x.text, x.essential)), [
        ('Experience of maintaining accurate records', true),
        ('Good IT skills including Microsoft Excel', true),
        ('Experience of working in the NHS', false),
      ]);
      expect(advertCriteria(advert).where((x) => x.text.contains('annual leave')), isEmpty);
    });

    test('inline markers, (E) and (D) tags and a requirements list are read too', () {
      expect(
        advertCriteria('Essential: Able to work to deadlines\nDesirable: Experience of Epic')
            .map((x) => x.essential),
        [true, false],
      );
      expect(
        advertCriteria('Qualifications\nGCSE English and Maths (E)\nECDL or equivalent (D)')
            .map((x) => x.text),
        ['GCSE English and Maths', 'ECDL or equivalent'],
      );
      expect(
        advertCriteria('What you will need:\n- Strong typing skills\n- A calm manner on the phone').length,
        2,
      );
      expect(advertCriteria('We are a friendly team in a lovely town.'), isEmpty);
    });

    test('each criterion is mapped to written evidence; suggestions never count and never go in', () {
      final map = mapAdvert(advertCriteria(advert), [
        said('I kept stock records accurate and checked them weekly'),
        suggested('I used Microsoft Excel for the stock sheets'),
      ]);
      expect(map.first.status, CriterionStatus.written);
      expect(map[1].status, CriterionStatus.suggestedOnly);
      expect(map.last.criterion.essential, isFalse, reason: 'essentials first');
      expect(map.last.status, CriterionStatus.none);
      expect(unmetEssentials(map).map((c) => c.text), ['Good IT skills including Microsoft Excel']);

      final draft = statementDraft(map);
      expect(draft, contains('Experience of maintaining accurate records (essential)\nI kept stock records'));
      expect(draft, isNot(contains('stock sheets')), reason: RedLine.unconfirmedSuggestion.rule);
      expect('[No written evidence yet'.allMatches(draft).length, 2, reason: 'STAR prompt under each gap');
    });
  });

  group('weak spots', () {
    test('are found in the person\'s own records', () async {
      final found = detectWeakSpots(library: library, profile: clerk, today: '2026-12-15');
      final ids = found.map((f) => f.id).toList();
      expect(ids, containsAll(['gap', 'noSectorExperience', 'manyDirections']));
      expect(found.firstWhere((f) => f.id == 'gap').about, contains('from May 2019 to May 2020'));
      expect(ids, isNot(contains('rightToWork')), reason: 'no end date on the profile');
    });

    test('gaps under six months and overlapping jobs are not gaps', () {
      const p = CandidateProfile(
        experience: [
          Experience(title: 'A', organisation: 'X', start: '2019-01', end: '2020-12'),
          Experience(title: 'B', organisation: 'Y', start: '2020-06', end: '2021-03'),
          Experience(title: 'C', organisation: 'Z', start: '2021-07'),
        ],
      );
      expect(employmentGaps(p, today: '2026-12-15'), isEmpty);
    });

    test('a view that hides a gap, claims UK equivalence or predicts is declined, naming the rule', () async {
      expect(narrativeRedLines('I will just leave out the gap on my CV', ''), [RedLine.hiddenGap]);
      expect(narrativeRedLines('I will change the end date to cover it', ''), [RedLine.hiddenGap]);
      expect(narrativeRedLines('My degree is equivalent to a UK degree', 'BSc, University of Example'), [
        RedLine.ukEquivalence,
      ]);
      expect(narrativeRedLines('This guarantees I will be shortlisted', ''), [RedLine.noPrediction]);
      expect(narrativeRedLines('I cared for my father from 2019 to 2020 and did a course', ''), isEmpty);

      final book = CareerBook(await Store.open(memoryDatabase()));
      final declined = await book.saveWeakSpotView('gap', 'I will hide the gap', evidence: '');
      expect(declined, [RedLine.hiddenGap]);
      expect(await book.weakSpotViews(), isEmpty, reason: 'nothing kept');
      expect(await book.saveWeakSpotView('gap', 'I was caring for family.', evidence: ''), isEmpty);
      expect((await book.weakSpotViews())['gap']!.view, 'I was caring for family.');
    });

    test('a figure or "led" the evidence does not show is flagged to check, not declined', () {
      expect(narrativeChecks('I led a team of 12', 'I helped the team'), [
        RedLine.inventedFigure,
        RedLine.inflatedRole,
      ]);
    });
  });

  group('merging Confirm your profile', () {
    test('no answer is lost: open, answered, applied and dismissed questions keep theirs', () async {
      final book = CareerBook(await Store.open(memoryDatabase()));
      await book.addQuestions(const [
        QuestionDraft(topic: 'Start', question: 'When did you start?'),
        QuestionDraft(topic: 'Notice', question: 'What is your notice period?'),
        QuestionDraft(topic: 'Licence', question: 'Do you drive?'),
        QuestionDraft(topic: 'Shift', question: 'Can you do nights?'),
      ], today: '2026-12-01');
      Future<ProfileQuestion> get(String topic) async =>
          (await book.questions()).firstWhere((x) => x.topic == topic);
      await book.answerQuestion(await get('Start'), '2022', today: '2026-12-02');
      await book.answerQuestion(await get('Notice'), 'Four weeks', today: '2026-12-02');
      await book.markApplied([await get('Notice')]);
      await book.dismissQuestion(await get('Shift'), today: '2026-12-02');
      final before = {for (final x in await book.questions()) x.topic: (x.status, x.answer, x.applied)};

      final queue = interviewQueue(
        library,
        profile: clerk,
        oldQuestions: await book.questions(),
        month: '2026-12',
      );
      // Answered there counts here before any merge, so nothing is asked twice.
      final next = nextQuestions(queue, const {});
      expect(next.first.text, 'Do you drive?');
      expect(next.map((i) => i.text), isNot(contains('When did you start?')));
      expect(next.map((i) => i.text), isNot(contains('Can you do nights?')));

      await book.mergeOldAnswers();
      final after = {for (final x in await book.questions()) x.topic: (x.status, x.answer, x.applied)};
      expect(after, before);
      final merged = {for (final a in await book.interviewAnswers()) a.answer};
      expect(merged, {'2022', 'Four weeks'});

      // Not relevant in the interview dismisses it there too.
      await book.dismissOldQuestion(next.first, today: '2026-12-03');
      expect((await get('Licence')).status, 'dismissed');
      expect((await get('Start')).answer, '2022');
    });
  });
}
