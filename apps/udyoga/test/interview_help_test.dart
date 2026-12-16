// Help everywhere, employer styles, advert mapping and weak-spot coaching
// (profile interview plan, Release 2): the built-in help and weak spots are
// complete and cited, the style is guessed from the job, an advert's
// criteria are read offline and mapped to the person's own evidence, weak
// spots are found in their records, and the hard rules decline what they
// must. Every person and employer here is made up.
import 'dart:convert';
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

    test('the profile interview guesses from the roles aimed for, never a past employer', () {
      expect(styleForTargets(const Targets(roles: ['Ward Clerk', 'Data Officer'])), 'nhs');
      expect(styleForTargets(const Targets(roles: ['Project Support Officer'])), 'project');
      expect(
        styleForTargets(const Targets(roles: ['Executive Officer'], keywords: ['Civil Service'])),
        'civil',
      );
      expect(styleForTargets(const Targets(roles: ['Retail Supervisor'])), 'private');
      expect(styleForTargets(const Targets()), 'nhs');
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
        said('I maintained stock records and checked them weekly'),
        said('I served customers on the till'),
        said('I kept records of the post'),
      ]);
      expect(drafts.first.text, 'I maintained stock records and checked them weekly');
      expect(
        drafts.where((d) => d.text.contains('post')),
        isEmpty,
        reason: 'one shared word is not enough when the point has more',
      );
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

      // Each part of the name goes, on its own too.
      final parts = withoutContacts('Ask Sam about it; SAMPLE signed it.', profile: clerk);
      expect(parts, isNot(contains('Sam ')));
      expect(parts.toLowerCase(), isNot(contains('sample')));
      // A phone number has the shape of one; year and number ranges stay.
      final numbers = withoutContacts('From 2019 - 2020 I handled 1200 - 1500 calls. Call +44 7700 900123.');
      expect(numbers, contains('2019 - 2020'));
      expect(numbers, contains('1200 - 1500'));
      expect(numbers, isNot(contains('7700')));
      // Numbers without a leading 0 or +, and salary ranges.
      final bare = withoutContacts('Text 44 7700 900123 or (7700) 900-123; pay 120000 - 150000.');
      expect(bare, isNot(contains('900123')));
      expect(bare, isNot(contains('900-123')));
      expect(bare, contains('120000 - 150000'));
    });

    test('a name part that is an everyday word goes only with the full name', () {
      const ward = CandidateProfile(name: 'Jo Ward');
      final out = withoutContacts('As Ward Clerk I kept the ward diary. Signed Jo Ward.', profile: ward);
      expect(out, 'As Ward Clerk I kept the ward diary. Signed [removed].');
      // Parts under three letters stay too: too many words would go.
      expect(withoutContacts('Jo to check', profile: ward), 'Jo to check');
      // Next to a title, an initial or another name part, they still go.
      for (final named in [
        'Ask Mrs Ward first',
        'Signed Ward, J. on the rota',
        'Dr Ward said so',
        'Ask Jo W. now',
      ]) {
        final out = withoutContacts(named, profile: ward);
        expect(out, isNot(contains('Ward')), reason: named);
        expect(out, isNot(contains('Jo ')), reason: named);
      }
      const brown = CandidateProfile(name: 'Sam Brown');
      expect(
        withoutContacts('Dr Brown signed it; brown folders', profile: brown),
        'Dr [removed] signed it; brown folders',
      );
    });

    test('an AI idea that repeats a removed contact detail is dropped', () {
      expect(checkedIdeas(['I phoned [removed] daily', 'I kept the diary'], ['I kept the diary']), [
        'I kept the diary',
      ]);
    });

    test(
      'what may go to an AI leaves out gaps, a change of field, qualifications and story situations',
      () async {
        final book = CareerBook(await Store.open(memoryDatabase()));
        final queue = interviewQueue(library, profile: clerk, month: '2026-12');
        InterviewItem item(String id) => queue.firstWhere((i) => i.questionId == id);
        await book.saveInterviewAnswer(item('past.gaps'), 'I cared for my mother after her stroke');
        await book.saveInterviewAnswer(item('past.change'), 'I left retail after burnout');
        await book.saveInterviewAnswer(item('past.qualifications'), 'BSc from an overseas university');
        await book.saveInterviewAnswer(item('past.training'), 'I did a records management course');
        final story = Story(
          id: 's1',
          hlc: '',
          deleted: false,
          title: 'Stock count',
          situation: 'My manager Jordan Example was off sick',
          task: '',
          action: 'I ran the stock count',
          result: '',
          competencies: jsonEncode(const <String>[]),
          source: 'manual',
          imported: '',
          criteria: jsonEncode(const <String>[]),
          confirmed: true,
          added: '2026-11-01',
          tags: '[]',
        );
        final answers = (await book.interviewAnswers()).toList();
        final all = ownEvidence(answers: answers, stories: [story]).map((e) => e.text).join('\n');
        final sent = ownEvidence(
          answers: answers,
          stories: [story],
          forAi: true,
        ).map((e) => e.text).join('\n');
        for (final kept in ['stroke', 'burnout', 'overseas', 'Jordan Example']) {
          expect(all, contains(kept), reason: 'shown to the person');
          expect(sent, isNot(contains(kept)), reason: kept);
        }
        expect(sent, contains('records management course'));
        expect(sent, contains('I ran the stock count'));
      },
    );

    test('an AI idea that adds a figure or a lead role is dropped before it can be used', () {
      expect(
        checkedIdeas(
          ['I checked the stock sheet every Friday', 'I cut errors by 40% across 3 wards', 'I led the team'],
          ['I checked the stock sheet every Friday', 'I helped the team with the rota'],
        ),
        ['I checked the stock sheet every Friday'],
      );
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

    test('a very long advert line is skipped fast, never read as a criterion', () {
      String advert(int n) =>
          'Person specification\n${'Experience of records E ' * (1050 * n)}x E A\n${' ' * (25000 * n)}E\n'
          '${'(' * (12500 * n)}\nEssential${' ' * (25000 * n)}x';
      Duration time(String text) {
        final watch = Stopwatch()..start();
        advertCriteria(text);
        return watch.elapsed;
      }

      // Warm up first, then check the time grows in step with the text (4 times
      // the text, well under 16 times the time), not against a fixed clock that
      // a busy machine can miss.
      advertCriteria('x');
      final small = time(advert(1));
      final big = time(advert(4));
      expect(big, lessThan(small * 8 + const Duration(milliseconds: 500)));
      expect(advertCriteria(advert(4)).where((x) => x.text.length > 300), isEmpty);
    });

    test("NHS Jobs' employer, check and documents sections are not criteria", () {
      const nhsJobs = '''
Person Specification
Qualifications
Essential criteria
• GCSE English and Maths or equivalent
Desirable criteria
• ECDL or equivalent IT qualification
Experience
Essential criteria
• Experience of working in an office
Disclosure and Barring Service Check
This post is subject to the Rehabilitation of Offenders Act and will need a DBS check.
Certificate of Sponsorship
Applications from job seekers who need sponsorship are welcome.
Documents to download
Job description and person specification (PDF, 300KB)
Employer details
Employer name
Sample NHS Foundation Trust
Address
1 Example Road
Exampletown
EX1 1AA
Employer's website
https://example.org
Name
Sam Sample
Job title
Practice Manager
Email address
sam.sample@example.org
Telephone number
0113 496 0001
''';
      final c = advertCriteria(nhsJobs);
      expect(c.map((x) => (x.text, x.essential)), [
        ('GCSE English and Maths or equivalent', true),
        ('ECDL or equivalent IT qualification', false),
        ('Experience of working in an office', true),
      ]);
      // An (E) tag outside the person specification is not a criterion.
      expect(advertCriteria('About us\nWe are proud of our values (E)\nOur team is great'), isEmpty);
      // A line that is only contact details is never one.
      expect(
        advertCriteria('Essential criteria\n• sam.sample@example.org 0113 496 0001\n• Good typing skills')
            .map((x) => x.text),
        ['Good typing skills'],
      );
    });

    test('acronyms count, and one shared word is only a match for a one-word point', () {
      final map = mapAdvert(
        [
          const AdvertCriterion('a1', 'NHS EPR experience'),
          const AdvertCriterion('a2', 'Experience of GP surgeries'),
        ],
        [said('I worked with the EPR at an NHS trust'), said('Two years of experience in retail')],
      );
      expect(map.first.usable.map((e) => e.text), ['I worked with the EPR at an NHS trust']);
      expect(map.last.status, CriterionStatus.none, reason: '"experience" alone is not evidence of GP work');
      expect(CriterionStatus.written.label, contains('may fit'));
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

    test(
      'a year alone covers the whole year; written month names are read; unreadable dates name no gap',
      () {
        List<String> gaps(List<Experience> jobs) =>
            employmentGaps(CandidateProfile(experience: jobs), today: '2026-12-15');
        expect(
          gaps(const [
            Experience(title: 'A', organisation: 'X', start: '2015', end: '2018'),
            Experience(title: 'B', organisation: 'Y', start: '2019-02'),
          ]),
          isEmpty,
          reason: '"2018" runs to December 2018',
        );
        expect(
          gaps(const [
            Experience(title: 'A', organisation: 'X', start: 'Mar 2015', end: 'March 2017'),
            Experience(title: 'B', organisation: 'Y', start: '04/2017'),
          ]),
          isEmpty,
        );
        expect(
          gaps(const [
            Experience(title: 'A', organisation: 'X', start: '2015-01', end: 'Mar 2017'),
            Experience(title: 'B', organisation: 'Y', start: 'Jan 2018'),
          ]),
          ['from April 2017 to December 2017'],
        );
        expect(
          gaps(const [
            Experience(title: 'A', organisation: 'X', start: '2010-01', end: '2011-01'),
            Experience(title: 'B', organisation: 'Y', start: 'the spring after', end: 'later'),
            Experience(title: 'C', organisation: 'Z', start: '2020-01'),
          ]),
          isEmpty,
          reason: 'a job that cannot be read would look like time without work',
        );
      },
    );

    test(
      'a short "no" is no weak spot, a "no, but" is; customer care and sales are not health work',
      () async {
        Future<List<String>> ids(String gapAnswer, List<Experience> jobs) async {
          final book = CareerBook(await Store.open(memoryDatabase()));
          final p = CandidateProfile(experience: jobs);
          final item = interviewQueue(
            library,
            profile: p,
            month: '2026-12',
          ).firstWhere((i) => i.questionId == 'past.gaps');
          await book.saveInterviewAnswer(item, gapAnswer);
          return detectWeakSpots(
            library: library,
            profile: p,
            answers: await book.interviewAnswers(),
            today: '2026-12-15',
          ).map((f) => f.id).toList();
        }

        const retail = [
          Experience(title: 'Customer care adviser', organisation: 'Example Ltd', start: '2020-01'),
          Experience(
            title: 'Health & Safety rep',
            organisation: 'Sales department, Example plc',
            start: '2019-01',
            end: '2019-12',
          ),
        ];
        expect(await ids('No, none.', retail), isNot(contains('gap')));
        expect(await ids('No, but I took a year out to care for my son', retail), contains('gap'));
        expect(await ids('No', retail), contains('noSectorExperience'));
        expect(
          await ids('No', const [
            Experience(title: 'Ward Clerk', organisation: 'Example Health Board', start: '2020-01'),
          ]),
          isNot(contains('noSectorExperience')),
        );
      },
    );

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

    test('a view that hides a gap or predicts is declined, naming the rule', () async {
      for (final hides in [
        'I will just leave out the gap on my CV',
        'I will change the end date to cover it',
        'I changed the dates a little',
        'I moved the start date back',
        'Moving the dates closes it',
        'I fudged the dates',
        'Changing the end date is easiest',
        'I will leave the gap off my CV',
        'I will say I was still at Example Stores until 2020',
        "I won't mention the gap",
        'I will hide the gap',
      ]) {
        expect(narrativeRedLines(hides, ''), [RedLine.hiddenGap], reason: hides);
      }
      expect(narrativeRedLines('This guarantees I will be shortlisted', ''), [RedLine.noPrediction]);
      expect(narrativeRedLines('I cared for my father from 2019 to 2020 and did a course', ''), isEmpty);

      final book = CareerBook(await Store.open(memoryDatabase()));
      final ids = library.weakSpots.map((w) => w.id);
      final declined = await book.saveWeakSpotView('gap', 'I will hide the gap', evidence: '');
      expect(declined, [RedLine.hiddenGap]);
      expect(await book.weakSpotViews(ids), isEmpty, reason: 'nothing kept');
      expect(await book.saveWeakSpotView('gap', 'I was caring for family.', evidence: ''), isEmpty);
      expect((await book.weakSpotViews(ids))['gap']!.view, 'I was caring for family.');
    });

    test('said in the negative, or backed by the profile, a view is kept', () {
      const profile = 'BSc (Hons) Business, University of Example\nGB Skilled Worker visa 2027-06-30';
      for (final honest in [
        'Rather than hide the gap, I give the real dates',
        'My degree has not been compared with a UK degree',
        'BSc honours in Business',
        'I am not a British citizen; Skilled Worker visa until 2027',
        'Nothing is guaranteed, but I meet the essentials',
        "I won't change the dates",
      ]) {
        expect(narrativeRedLines(honest, profile), isEmpty, reason: honest);
        expect(
          narrativeChecks(
            honest,
            profile,
          ).where((r) => r == RedLine.ukEquivalence || r == RedLine.rightToWork),
          isEmpty,
          reason: honest,
        );
      }
      // A UK equivalence or a right to work the evidence does not show is a
      // warning on the person's own view, not a refusal.
      expect(
        narrativeRedLines('My degree is equivalent to a UK degree', 'BSc, University of Example'),
        isEmpty,
      );
      expect(narrativeChecks('My degree is equivalent to a UK degree', 'BSc, University of Example'), [
        RedLine.ukEquivalence,
      ]);
      expect(narrativeChecks('I have settled status', 'GB Settled status'), isEmpty);
      expect(narrativeChecks('I have settled status', ''), [RedLine.rightToWork]);
    });

    test(
      'each view has its own synced pref, size-capped, and the first build\'s shared one is moved',
      () async {
        final book = CareerBook(await Store.open(memoryDatabase()));
        final ids = library.weakSpots.map((w) => w.id);
        await book.setPref(InterviewHelpBook.oldWeakSpotsKey, {
          'gap': {'view': 'I cared for family.', 'changed': '2026-12-01T10:00:00'},
          'careerChange': {'view': 'I moved from retail.', 'changed': '2026-12-01T10:00:00'},
        });
        expect(
          (await book.weakSpotViews(ids)).keys,
          unorderedEquals(['gap', 'careerChange']),
          reason: 'old key read',
        );
        await book.saveWeakSpotView('gap', 'x' * 5000, evidence: '');
        expect(
          (await book.pref<Map<String, Object?>>(InterviewHelpBook.weakSpotKey('gap'), const {}))['view'],
          'x' * weakSpotViewMax,
        );
        expect((await book.pref<Map<String, Object?>>(InterviewHelpBook.oldWeakSpotsKey, const {})).keys, [
          'careerChange',
        ]);
        final views = await book.weakSpotViews(ids);
        expect(views['gap']!.view.length, weakSpotViewMax);
        expect(views['careerChange']!.view, 'I moved from retail.');
      },
    );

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

    test('skipped here, then answered in Confirm your profile on an older device: not asked again', () async {
      final book = CareerBook(await Store.open(memoryDatabase()));
      await book.addQuestions(const [
        QuestionDraft(topic: 'Licence', question: 'Do you drive?'),
      ], today: '2026-12-01');
      Future<InterviewItem> drive() async => interviewQueue(
        library,
        profile: clerk,
        oldQuestions: await book.questions(),
        month: '2026-12',
      ).firstWhere((i) => i.text == 'Do you drive?');
      await book.skipInterviewQuestion(await drive());
      await book.answerQuestion((await book.questions()).single, 'Yes, a full licence', today: '2026-12-02');

      final item = await drive();
      final rows = {for (final a in await book.interviewAnswers()) a.id: a};
      expect(rows[item.answerId]!.status, 'skipped');
      expect(interviewStatus(item, rows), 'answered', reason: 'answered there counts');
      expect(nextQuestions([item], rows), isEmpty);

      await book.mergeOldAnswers();
      final merged = (await book.interviewAnswers()).firstWhere((a) => a.id == item.answerId);
      expect((merged.status, merged.answer, merged.source), ('answered', 'Yes, a full licence', 'question'));
    });
  });
}
